import AppKit
import CoreGraphics
import Darwin
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import AITaskMonitor

// Optional evidence from an isolated hosted Mac; never capture a user's screen.
final class NativeWindowCaptureTests: XCTestCase {
    @available(macOS 14.0, *)
    @MainActor
    func testCaptureOwnSyntheticWindowWhenScreenAccessIsAvailable() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["GITHUB_ACTIONS"] == "true", environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS", environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              environment["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw XCTSkip("Native capture is restricted to the isolated hosted Mac runner")
        }
        let output = try claudeSyntheticDirectory(prefix: "aitm-native-window-")
        guard CGPreflightScreenCaptureAccess() else {
            throw XCTSkip("Screen Recording permission is unavailable; no permission was requested")
        }
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.prohibited)
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }

        let agents = [
            CodexAgentDetail(id: "assistant-1", title: "Curie", activity: "Checking event processing",
                             isActive: false, isUnconfirmed: true),
            CodexAgentDetail(id: "assistant-2", title: "Noether", activity: "Comparing the results",
                             isActive: false, isUnconfirmed: true)
        ]
        let task = MonitoredTask(id: "synthetic-task", provider: .codex, title: "Review event loading",
            activity: "", isActive: true, progress: 50, progressKind: .exact,
            steps: [TaskStep(title: "Inspect the event source", status: .done),
                    TaskStep(title: "Check data processing", status: .active),
                    TaskStep(title: "Compare the results", status: .pending)],
            updatedAt: .distantPast, codexAgentCount: agents.count, codexAgents: agents,
            lastKnownActivity: "Checking the event source", lastActivityIdentityConfirmed: true)
        let store = TaskStore(codexReader: CodexTaskReader(codexHome: output.appendingPathComponent("missing-codex")),
                              claudeReader: ClaudeTaskReader(eventFile: output.appendingPathComponent("missing-claude")),
                              previewTasks: [task])
        store.toggleCodexGroup(task.id)
        var settingsIconSize: CGSize?
        var compactDotsFrame: CGRect?
        var compactWarningLayout: (CGRect, CGRect)?
        var compactActivityLayout: (CGRect, CGRect)?
        let observeSettingsIcon: (CGSize) -> Void = { settingsIconSize = $0 }
        let observeCompactDots: (CGRect) -> Void = { compactDotsFrame = $0 }
        let observeWarningLayout: (CGRect, CGRect) -> Void = { compactWarningLayout = ($0, $1) }
        let observeActivityLayout: (CGRect, CGRect) -> Void = { compactActivityLayout = ($0, $1) }
        let host = NSHostingView(rootView: RootView().environmentObject(store)
            .environment(\.settingsIconSizeObserver, observeSettingsIcon)
            .environment(\.compactDotsFrameObserver, observeCompactDots)
            .environment(\.compactWarningLayoutObserver, observeWarningLayout)
            .environment(\.activityStatusLayoutObserver, observeActivityLayout))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 560, height: 700),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }

        func capture(_ name: String) async throws {
                try await Task.sleep(nanoseconds: 400_000_000)
                host.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                let available: SCShareableContent
                do {
                    available = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                } catch {
                    throw XCTSkip("ScreenCaptureKit could not enumerate the isolated runner window: \(error)")
                }
                guard window.windowNumber > 0,
                      let ownWindow = available.windows.first(where: {
                          $0.windowID == CGWindowID(window.windowNumber) &&
                              $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
                      }) else {
                    throw XCTSkip("The isolated runner did not expose this test process's own window")
                }
                let filter = SCContentFilter(desktopIndependentWindow: ownWindow)
                let configuration = SCStreamConfiguration()
                let scale = window.screen?.backingScaleFactor ?? 1
                configuration.width = max(1, Int(window.frame.width * scale))
                configuration.height = max(1, Int(window.frame.height * scale))
                configuration.showsCursor = false
                let image: CGImage
                do {
                    image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
                } catch {
                    throw XCTSkip("ScreenCaptureKit could not capture the isolated runner window: \(error)")
                }
                XCTAssertGreaterThan(image.width, 100)
                XCTAssertGreaterThan(image.height, 100)
                let bitmap = NSBitmapImageRep(cgImage: image)
                var colors: Set<String> = []
                for x in stride(from: 0, to: bitmap.pixelsWide, by: max(1, bitmap.pixelsWide / 24)) {
                    for y in stride(from: 0, to: bitmap.pixelsHigh, by: max(1, bitmap.pixelsHigh / 24)) {
                        guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                        colors.insert("\(Int(color.redComponent * 255)),\(Int(color.greenComponent * 255)),\(Int(color.blueComponent * 255)),\(Int(color.alphaComponent * 255))")
                    }
                }
                guard colors.count > 1, let png = bitmap.representation(using: .png, properties: [:]) else {
                    XCTFail("The system capture was empty or could not be encoded")
                    return
                }
                let file = output.appendingPathComponent(name)
                try codexAtomicFixtureWrite(png, to: file)
                print("Native synthetic window capture: \(file.lastPathComponent)")
        }

        func findField(_ text: String, in view: NSView) -> TruncatingTextField? {
            if let field = view as? TruncatingTextField, field.stringValue == text { return field }
            return view.subviews.lazy.compactMap { findField(text, in: $0) }.first
        }

        func descendants(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap(descendants)
        }

        var compactPlanFrames: [String: (dots: CGRect, window: NSRect)] = [:]
        var compactActionFrames: [String: CGRect] = [:]
        var compactHeaderFrames: [String: (title: CGRect, progress: CGRect)] = [:]
        var compactCountWindowFrames: [String: NSRect] = [:]
        for scenario in ["full", "full-tabs", "compact", "compact-plan", "compact-no-plan", "compact-source", "compact-source-loop", "compact-empty-source", "compact-loop", "compact-agent-loop", "compact-extra-loop", "full-loop", "full-loop-source", "full-agent-loop-collapsed", "full-agent-loop", "full-source-warning", "full-overflow-top", "full-overflow-bottom",
                         "full-overflow-realistic-top", "full-overflow-realistic-bottom",
                         "compact-count-0", "compact-count-1", "compact-count-2", "compact-count-12", "compact-count-24",
                         "compact-count-1-after-24", "compact-count-0-after-1",
                         "full-count-0", "full-count-1", "full-count-2", "full-count-12", "full-count-24",
                         "full-count-1-after-24", "full-count-0-after-1",
                         "compact-count-0-ru", "compact-count-1-ru", "compact-count-2-ru", "compact-count-12-ru", "compact-count-24-ru",
                         "compact-count-1-after-24-ru", "compact-count-0-after-1-ru",
                         "full-count-0-ru", "full-count-1-ru", "full-count-2-ru", "full-count-12-ru", "full-count-24-ru",
                         "full-count-1-after-24-ru", "full-count-0-after-1-ru"] {
            AppLanguage.previewOverride = scenario.hasSuffix("-ru") ? .ru : .en
            store.isCompact = scenario.hasPrefix("compact")
            if scenario == "full-tabs" {
                let secondTask = MonitoredTask(id: "second-synthetic-task", provider: .claude,
                    title: "Review access settings", activity: "Checking permissions", isActive: true,
                    progress: nil, progressKind: .none, steps: [], updatedAt: .distantPast)
                store.testReplacePreviewTasks([task, secondTask])
                XCTAssertEqual(store.providers.count, 2, "The capture must include the provider tabs")
            } else if scenario == "compact-plan" || scenario == "compact-no-plan" || scenario == "compact-source" || scenario == "compact-source-loop" || scenario == "compact-loop" || scenario == "compact-agent-loop" || scenario == "compact-extra-loop" {
                let secondTask = MonitoredTask(id: "second-synthetic-task", provider: .claude,
                    title: "Review access settings", activity: "Checking permissions", isActive: true,
                    progress: nil, progressKind: .none, steps: [], updatedAt: .distantPast)
                var selectedTask = task
                if scenario == "compact-loop" || scenario == "compact-source-loop" || scenario == "compact-extra-loop" {
                    selectedTask.loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
                }
                if scenario == "compact-agent-loop" {
                    var agentDetails = agents
                    agentDetails[0].loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
                    selectedTask.codexAgents = agentDetails
                }
                if scenario == "compact-extra-loop" {
                    selectedTask.progressBasis = .task
                    XCTAssertNotNil(selectedTask.compactExtraAgentStepLabel)
                }
                let hasSourceWarning = scenario == "compact-source" || scenario == "compact-source-loop"
                store.testSetExternalAvailability(previous: [selectedTask, secondTask],
                    unavailable: hasSourceWarning ? [.kimi, .deepseek] : [],
                    partiallyUnavailable: hasSourceWarning ? [.deepseek] : [])
                store.selectCompactTask(dot: store.compactDots[scenario == "compact-no-plan" ? 1 : 0])
            } else if scenario == "compact-empty-source" {
                store.testSetExternalAvailability(previous: [], unavailable: [.kimi])
            } else if scenario == "full-loop" || scenario == "full-loop-source" {
                var loopTask = task
                loopTask.loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
                store.testSetExternalAvailability(previous: [loopTask],
                    unavailable: scenario == "full-loop-source" ? [.kimi, .deepseek] : [],
                    partiallyUnavailable: scenario == "full-loop-source" ? [.deepseek] : [])
            } else if scenario == "full-agent-loop" || scenario == "full-agent-loop-collapsed" {
                let shouldExpand = scenario == "full-agent-loop"
                if store.isCodexGroupExpanded(task.id) != shouldExpand { store.toggleCodexGroup(task.id) }
                var agentTask = task
                var agentDetails = agents
                agentDetails[0].loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
                agentTask.codexAgents = agentDetails
                store.testSetExternalAvailability(previous: [agentTask], unavailable: [], partiallyUnavailable: [])
            } else if scenario == "full-source-warning" {
                store.testSetExternalAvailability(previous: [task], unavailable: [.kimi, .deepseek],
                                                  partiallyUnavailable: [.deepseek])
            } else if scenario == "full" || scenario == "compact" {
                store.testReplacePreviewTasks([task])
            } else if scenario.hasPrefix("compact-count-") || scenario.hasPrefix("full-count-") {
                let parts = scenario.split(separator: "-")
                let count = try XCTUnwrap(parts.count > 2 ? Int(parts[2]) : nil)
                var counted = task
                counted.codexAgentCount = count
                counted.codexAgents = (0..<count).map { index in
                    CodexAgentDetail(id: "count-agent-\(index)", title: "Assistant \(index + 1)",
                                     activity: "Checking synthetic item \(index + 1)",
                                     isActive: true, isUnconfirmed: false)
                }
                store.testReplacePreviewTasks([counted])
                if scenario.hasPrefix("full-count-"), !store.isCodexGroupExpanded(task.id) {
                    store.toggleCodexGroup(task.id)
                }
            } else if scenario.hasPrefix("full-overflow-") {
                var overflowing = task
                if scenario.contains("-realistic-") {
                    let third = CodexAgentDetail(id: "assistant-3", title: "Averroes",
                                                activity: "Reviewing error handling",
                                                isActive: false, isUnconfirmed: true)
                    overflowing.codexAgents = agents + [third]
                    overflowing.steps = [
                        TaskStep(title: "Review the event source", status: .done),
                        TaskStep(title: "Check the loading pipeline", status: .done),
                        TaskStep(title: "Check data processing", status: .active),
                        TaskStep(title: "Compare the results", status: .pending),
                        TaskStep(title: "Verify error handling", status: .pending),
                        TaskStep(title: "Summarize the findings", status: .pending)
                    ]
                } else {
                    let more = (3...12).map { number in
                        CodexAgentDetail(id: "assistant-\(number)", title: "Assistant \(number)",
                                         activity: "Checking synthetic item \(number)",
                                         isActive: false, isUnconfirmed: true)
                    }
                    overflowing.codexAgents = agents + more
                }
                overflowing.codexAgentCount = overflowing.codexAgents?.count
                store.testSetExternalAvailability(previous: [overflowing], unavailable: [], partiallyUnavailable: [])
            }
            for (label, appearanceName) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                window.appearance = NSAppearance(named: appearanceName)
                try await Task.sleep(nanoseconds: 900_000_000)
                host.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                if !scenario.hasPrefix("compact") {
                    let icon = try XCTUnwrap(settingsIconSize, "The settings icon must report its canvas")
                    XCTAssertEqual(icon.width, 16, accuracy: 0.5)
                    XCTAssertEqual(icon.height, 16, accuracy: 0.5)
                }
                if scenario.hasPrefix("compact-count-") || scenario.hasPrefix("full-count-") {
                    let parts = scenario.split(separator: "-")
                    let expected = try XCTUnwrap(parts.count > 2 ? Int(parts[2]) : nil)
                    let shown = try XCTUnwrap(store.tasks.first)
                    XCTAssertEqual(shown.codexAgentCount, expected)
                    XCTAssertEqual(shown.codexAgents?.count, expected)
                    XCTAssertEqual(shown.codexAgentCountLabel == nil, expected == 0)
                    if scenario.hasPrefix("compact-count-") {
                        if let baseline = compactCountWindowFrames[label] {
                            XCTAssertEqual(window.frame.height, baseline.height, accuracy: 0.5)
                            XCTAssertEqual(window.frame.maxY, baseline.maxY, accuracy: 0.5)
                        } else {
                            compactCountWindowFrames[label] = window.frame
                        }
                        let progress = try XCTUnwrap(shown.compactProgressLabel)
                        let field = try XCTUnwrap(findField(progress, in: host))
                        XCTAssertGreaterThanOrEqual(field.visibleRect.height, field.bounds.height - 1)
                        XCTAssertEqual(field.maximumNumberOfLines, 1)
                    }
                }
                if scenario == "compact-plan" || scenario == "compact-no-plan" || scenario == "compact-source" || scenario == "compact-source-loop" || scenario == "compact-loop" || scenario == "compact-agent-loop" {
                    let dots = try XCTUnwrap(compactDotsFrame, "The compact dots must be visible")
                    if scenario == "compact-plan" {
                        compactPlanFrames[label] = (dots: dots, window: window.frame)
                        let action = try XCTUnwrap(findField(task.displayedActivity, in: host))
                        compactActionFrames[label] = host.convert(action.bounds, from: action)
                        let title = try XCTUnwrap(findField(task.title, in: host))
                        let progressLabel = try XCTUnwrap(task.compactProgressLabel)
                        let progress = try XCTUnwrap(findField(progressLabel, in: host))
                        compactHeaderFrames[label] = (host.convert(title.bounds, from: title),
                                                      host.convert(progress.bounds, from: progress))
                        let layout = try XCTUnwrap(compactActivityLayout)
                        XCTAssertEqual(layout.0.midY, layout.1.midY, accuracy: 1)
                    } else {
                        let planned = try XCTUnwrap(compactPlanFrames[label])
                        XCTAssertEqual(dots.minY, planned.dots.minY, accuracy: 0.5)
                        XCTAssertEqual(window.frame.height, planned.window.height, accuracy: 0.5)
                        XCTAssertEqual(window.frame.maxY, planned.window.maxY, accuracy: 0.5)
                    }
                    if scenario == "compact-loop" || scenario == "compact-agent-loop" || scenario == "compact-source" || scenario == "compact-source-loop" {
                        let isSource = scenario == "compact-source" || scenario == "compact-source-loop"
                        let message = isSource ? store.compactUnavailableMessage
                            : LoopWarning(threshold: 5, windowMinutes: 10).description
                        let field = try XCTUnwrap(findField(message, in: host),
                                                  "The warning must appear in the task action row")
                        XCTAssertGreaterThanOrEqual(field.visibleRect.height, field.bounds.height - 1)
                        XCTAssertNil(findField(task.displayedActivity, in: host),
                                     "The warning must replace the current action")
                        let textFrame = host.convert(field.bounds, from: field)
                        let baseline = try XCTUnwrap(compactActionFrames[label])
                        XCTAssertEqual(textFrame.midY, baseline.midY, accuracy: 1)
                        XCTAssertFalse(descendants(host).compactMap { $0 as? NSButton }.contains { $0.title == "Hide" },
                                       "A compact warning must not show a hide button")
                        if scenario == "compact-source-loop" {
                            XCTAssertNil(findField(LoopWarning(threshold: 5, windowMinutes: 10).description, in: host),
                                         "The source warning must precede the loop warning")
                        }
                        if scenario == "compact-agent-loop" {
                            XCTAssertNil(findField(agents[0].title, in: host),
                                         "Compact warnings must not expose the assistant's name")
                        }
                        let title = try XCTUnwrap(findField(task.title, in: host))
                        let titleFrame = host.convert(title.bounds, from: title)
                        let progressLabel = try XCTUnwrap(task.compactProgressLabel)
                        let progress = try XCTUnwrap(findField(progressLabel, in: host))
                        let progressFrame = host.convert(progress.bounds, from: progress)
                        let header = try XCTUnwrap(compactHeaderFrames[label])
                        XCTAssertEqual(titleFrame.minX, header.title.minX, accuracy: 0.5)
                        XCTAssertEqual(titleFrame.minY, header.title.minY, accuracy: 0.5)
                        XCTAssertEqual(titleFrame.width, header.title.width, accuracy: 0.5)
                        XCTAssertEqual(progressFrame.minX, header.progress.minX, accuracy: 0.5)
                        XCTAssertEqual(progressFrame.minY, header.progress.minY, accuracy: 0.5)
                        XCTAssertEqual(progressFrame.maxX, header.progress.maxX, accuracy: 0.5)
                        let layout = try XCTUnwrap(compactWarningLayout)
                        XCTAssertEqual(layout.0.width, 16, accuracy: 0.5)
                        XCTAssertEqual(layout.0.height, 16, accuracy: 0.5)
                        XCTAssertEqual(layout.0.midY, layout.1.midY, accuracy: 1)
                    }
                }
                if scenario == "compact-extra-loop" {
                    let dots = try XCTUnwrap(compactDotsFrame)
                    let planned = try XCTUnwrap(compactPlanFrames[label])
                    XCTAssertEqual(dots.minY, planned.dots.minY, accuracy: 0.5)
                    let message = LoopWarning(threshold: 5, windowMinutes: 10).description
                    let field = try XCTUnwrap(findField(message, in: host))
                    XCTAssertGreaterThanOrEqual(field.visibleRect.height, field.bounds.height - 1)
                    XCTAssertEqual(field.maximumNumberOfLines, 1)
                    let layout = try XCTUnwrap(compactWarningLayout)
                    XCTAssertEqual(layout.0.width, 16, accuracy: 0.5)
                    XCTAssertEqual(layout.0.height, 16, accuracy: 0.5)
                }
                if scenario == "compact-empty-source" {
                    let field = try XCTUnwrap(findField(store.compactUnavailableMessage, in: host))
                    XCTAssertEqual(field.maximumNumberOfLines, 1)
                    let layout = try XCTUnwrap(compactWarningLayout)
                    XCTAssertEqual(layout.0.width, 16, accuracy: 0.5)
                    XCTAssertEqual(layout.0.height, 16, accuracy: 0.5)
                    XCTAssertTrue(store.compactDots.isEmpty)
                }
                if scenario == "full-loop" || scenario == "full-loop-source" {
                    let message = LoopWarning(threshold: 5, windowMinutes: 10).description
                    let field = try XCTUnwrap(findField(message, in: host))
                    XCTAssertEqual(field.maximumNumberOfLines, 1)
                    XCTAssertNil(findField(task.displayedActivity, in: host),
                                 "The full-view warning must replace the current task action")
                    if scenario == "full-loop-source" {
                        XCTAssertFalse(store.unavailableMessage.isEmpty)
                    }
                }
                if scenario == "full-agent-loop-collapsed" {
                    let message = LoopWarning(threshold: 5, windowMinutes: 10).description
                    XCTAssertNotNil(findField(message, in: host))
                    XCTAssertNil(findField(agents[0].title, in: host))
                    XCTAssertNil(findField(task.displayedActivity, in: host),
                                 "A collapsed assistant warning must replace the task action")
                    XCTAssertEqual(descendants(host).compactMap { $0 as? TruncatingTextField }
                        .filter { $0.stringValue == message }.count, 1)
                }
                if scenario == "full-agent-loop" {
                    let message = LoopWarning(threshold: 5, windowMinutes: 10).description
                    let warning = try XCTUnwrap(findField(message, in: host))
                    let name = try XCTUnwrap(findField(agents[0].title, in: host))
                    XCTAssertEqual(warning.maximumNumberOfLines, 1)
                    XCTAssertNil(findField(agents[0].displayedActivity, in: host),
                                 "The assistant warning must replace that assistant's action")
                    XCTAssertNotNil(findField(agents[1].displayedActivity, in: host),
                                    "Other assistants must retain their actions")
                    XCTAssertNotNil(findField(task.displayedActivity, in: host))
                    XCTAssertEqual(descendants(host).compactMap { $0 as? TruncatingTextField }
                        .filter { $0.stringValue == message }.count, 1,
                        "The opened assistant warning must not be duplicated on the task")
                    let warningFrame = host.convert(warning.bounds, from: warning)
                    let nameFrame = host.convert(name.bounds, from: name)
                    XCTAssertGreaterThanOrEqual(warningFrame.minX, nameFrame.maxX,
                                                "The warning belongs beside its assistant")
                    XCTAssertEqual(warningFrame.midY, nameFrame.midY, accuracy: 1.5)
                }
                if scenario.hasPrefix("full-overflow-") {
                    let active = try XCTUnwrap(findField("Check data processing", in: host))
                    let scroll = try XCTUnwrap(active.enclosingScrollView)
                    let document = try XCTUnwrap(scroll.documentView)
                    let bottom = document.bounds.height - scroll.contentView.bounds.height
                    XCTAssertGreaterThan(bottom, 1, "The native capture fixture must overflow")
                    let wantsBottom = scenario.hasSuffix("-bottom")
                    let y: CGFloat = document.isFlipped == wantsBottom ? bottom : 0
                    scroll.contentView.scroll(to: NSPoint(x: scroll.contentView.bounds.origin.x, y: y))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    let scroller = try XCTUnwrap(scroll.verticalScroller as? OverlayScrollerProbe.PlanScroller)
                    XCTAssertFalse(scroller.isHidden)
                    XCTAssertTrue(scroller.isEnabled)
                    XCTAssertLessThan(scroller.knobProportion, 1)
                    XCTAssertEqual(scroller.doubleValue, wantsBottom ? 1 : 0, accuracy: 0.01)
                }
                try await capture("\(scenario)-\(label).png")
            }
        }
    }

    @available(macOS 14.0, *)
    @MainActor
    func testCapturePausedSharedScrollerWhenScreenAccessIsAvailable() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["GITHUB_ACTIONS"] == "true", environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS", environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              environment["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw XCTSkip("Native capture is restricted to the isolated hosted Mac runner")
        }
        let output = try claudeSyntheticDirectory(prefix: "aitm-paused-native-")
        guard CGPreflightScreenCaptureAccess() else {
            throw XCTSkip("Screen Recording permission is unavailable; no permission was requested")
        }
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.prohibited)
        AppLanguage.previewOverride = .ru
        defer { AppLanguage.previewOverride = nil }
        let names = ["Curie", "Averroes", "Noether", "Atlas", "Boreal", "Cedar",
                     "Dirac", "Lovelace", "Turing", "Keller", "Sartre", "Mendel"]
        let actions = ["Проверка источника событий", "Проверка загрузки данных", "Сравнение результатов",
                       "Анализ обработки ошибок", "Проверка повторных запросов", "Проверка настроек",
                       "Анализ журнала событий", "Проверка отображения", "Сверка состояний",
                       "Проверка уведомлений", "Анализ доступности", "Подготовка итогов"]
        let agents = names.enumerated().map { index, name in
            CodexAgentDetail(id: "agent-\(index)", title: name, activity: actions[index],
                             isActive: true, isUnconfirmed: false)
        }
        let stages = ["Изучить источник событий", "Проверить загрузку данных", "Проверить обработку событий",
                      "Сравнить результаты", "Проверить обработку ошибок", "Проверить повторные запросы",
                      "Проверить уведомления", "Подготовить отчёт", "Сохранить результаты"]
        let task = MonitoredTask(id: "task-1", provider: .codex, title: "Проверка загрузки событий",
            activity: "Проверяю обработку событий", isActive: true, progress: 33, progressKind: .exact,
            steps: stages.enumerated().map { index, name in
                TaskStep(id: "stage-\(index)", title: name, status: index < 3 ? .done : .pending)
            }, updatedAt: .distantPast, codexAgentCount: agents.count, codexAgents: agents)
        let second = MonitoredTask(id: "task-2", provider: .claude, title: "Обновить настройки уведомлений",
            activity: "Проверяю работу уведомлений", isActive: true, progress: nil, progressKind: .none,
            steps: [], updatedAt: .distantPast)
        let store = TaskStore(codexReader: CodexTaskReader(codexHome: output.appendingPathComponent("missing-codex")),
                              claudeReader: ClaudeTaskReader(eventFile: output.appendingPathComponent("missing-claude")),
                              previewTasks: [task, second])
        store.toggleCodexGroup(task.id)
        let host = NSHostingView(rootView: RootView().environmentObject(store))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 560, height: 700),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }
        func findPlanScroll(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView, scroll.verticalScroller is OverlayScrollerProbe.PlanScroller {
                return scroll
            }
            return view.subviews.lazy.compactMap { findPlanScroll(in: $0) }.first
        }
        func findField(_ text: String, in view: NSView) -> TruncatingTextField? {
            if let field = view as? TruncatingTextField, field.stringValue == text { return field }
            return view.subviews.lazy.compactMap { findField(text, in: $0) }.first
        }
        func capture(_ name: String) async throws {
            let available = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard window.windowNumber > 0, let ownWindow = available.windows.first(where: {
                $0.windowID == CGWindowID(window.windowNumber) &&
                    $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
            }) else { throw XCTSkip("The isolated runner did not expose this test process's own window") }
            let filter = SCContentFilter(desktopIndependentWindow: ownWindow)
            let configuration = SCStreamConfiguration()
            let scale = window.screen?.backingScaleFactor ?? 1
            configuration.width = max(1, Int(window.frame.width * scale))
            configuration.height = max(1, Int(window.frame.height * scale))
            configuration.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
            let bitmap = NSBitmapImageRep(cgImage: image)
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            try codexAtomicFixtureWrite(png, to: output.appendingPathComponent(name))
        }
        for (label, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            window.appearance = NSAppearance(named: appearance)
            try await Task.sleep(nanoseconds: 900_000_000)
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let scroll = try XCTUnwrap(findPlanScroll(in: host))
            let document = try XCTUnwrap(scroll.documentView)
            let bottom = document.bounds.height - scroll.contentView.bounds.height
            XCTAssertGreaterThan(bottom, 1)
            let scroller = try XCTUnwrap(scroll.verticalScroller as? OverlayScrollerProbe.PlanScroller)
            for wantsBottom in [false, true] {
                let y: CGFloat = document.isFlipped == wantsBottom ? bottom : 0
                scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
                scroll.reflectScrolledClipView(scroll.contentView)
                try await Task.sleep(nanoseconds: 400_000_000)
                host.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                if wantsBottom {
                    let settledBottom = max(0, document.bounds.height - scroll.contentView.bounds.height)
                    scroll.contentView.scroll(to: NSPoint(x: 0, y: document.isFlipped ? settledBottom : 0))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    try await Task.sleep(nanoseconds: 400_000_000)
                    host.layoutSubtreeIfNeeded()
                    window.displayIfNeeded()
                    let last = try XCTUnwrap(findField(stages[stages.count - 1], in: host))
                    let viewport = scroll.contentView.convert(scroll.contentView.bounds, to: host)
                    let visible = viewport.intersection(last.convert(last.bounds, to: host)).height
                    XCTAssertGreaterThanOrEqual(visible, last.bounds.height - 1)
                }
                XCTAssertTrue(scroller.isEnabled)
                XCTAssertLessThan(scroller.knobProportion, 1)
                XCTAssertEqual(scroller.doubleValue, wantsBottom ? 1 : 0, accuracy: 0.01)
                try await capture("paused-\(wantsBottom ? "bottom" : "top")-\(label).png")
            }
        }
    }
}
