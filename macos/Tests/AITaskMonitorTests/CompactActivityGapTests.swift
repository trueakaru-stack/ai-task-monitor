import AppKit
import CoreGraphics
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import AITaskMonitor

// Runs only on a disposable hosted runner and captures only its own test window.
final class CompactActivityGapTests: XCTestCase {
    @available(macOS 14.0, *)
    @MainActor
    func testCompactActivityPositionAndNativeEvidence() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["GITHUB_ACTIONS"] == "true", environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS", environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              environment["AITM_SYNTHETIC_REQUIRED"] == "1", environment["AITM_MACOS_UI_EVENT_TEST"] == "1" else {
            throw CocoaError(.fileWriteNoPermission)
        }
        guard CGPreflightScreenCaptureAccess() else {
            throw XCTSkip("Native screen capture is unavailable on the hosted runner")
        }
        let output = try claudeSyntheticDirectory(prefix: "aitm-compact-gap-")
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.prohibited)
        defer { AppLanguage.previewOverride = nil }
        AppLanguage.previewOverride = .ru
        for (count, expected) in [(1, "Ещё 1 задача"), (2, "Ещё 2 задачи"), (5, "Ещё 5 задач"),
                                  (11, "Ещё 11 задач"), (21, "Ещё 21 задача")] {
            XCTAssertEqual(compactHiddenTaskCountLabel(count), expected)
        }
        AppLanguage.previewOverride = .en
        for count in [1, 2, 5, 11, 21] {
            XCTAssertEqual(compactHiddenTaskCountLabel(count), "\(count) more \(count == 1 ? "task" : "tasks")")
        }

        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }

        struct Scenario {
            let name: String
            let tasks: [MonitoredTask]
            let selectedID: String?
            let unavailable: [TaskProvider]
        }

        let plan = [TaskStep(title: "Inspect the source", status: .done),
                    TaskStep(title: "Check processing", status: .active),
                    TaskStep(title: "Review results", status: .pending)]
        func task(_ id: String, provider: TaskProvider = .codex, steps: [TaskStep] = [],
                  progressBasis: ProgressBasis? = nil, agents: Int? = nil) -> MonitoredTask {
            MonitoredTask(id: id, provider: provider, title: "Review event loading",
                activity: "Checking event processing", isActive: true,
                progress: steps.isEmpty ? nil : 50, progressKind: steps.isEmpty ? .none : .exact,
                steps: steps, updatedAt: .distantPast, progressBasis: progressBasis, codexAgentCount: agents)
        }
        let ordinary = task("ordinary")
        let second = task("second")
        let third = task("third")
        let fourth = task("fourth")
        let planned = task("planned", steps: plan)
        let twoLine = task("two-line", steps: plan, progressBasis: .task, agents: 2)
        XCTAssertNotNil(twoLine.compactExtraAgentStepLabel)
        var twoLineWarning = twoLine
        twoLineWarning.loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
        let claude = task("claude", provider: .claude, steps: plan)
        XCTAssertNotNil(claude.planStatusNote)
        var claudeWarning = claude
        claudeWarning.loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
        var claudeTwoLineWarning = task("claude-two-line", provider: .claude, steps: plan,
                                        progressBasis: .task, agents: 2)
        claudeTwoLineWarning.loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
        XCTAssertNotNil(claudeTwoLineWarning.compactExtraAgentStepLabel)
        XCTAssertNotNil(claudeTwoLineWarning.planStatusNote)
        var claudeUnconfirmed = claude
        claudeUnconfirmed.planConfirmed = false
        var long = ordinary
        long.title = "Review a deliberately long task title that cannot fit in the compact window"
        long.activity = "Checking a deliberately long current action that cannot fit in the compact window"
        let scenarios = [
            Scenario(name: "empty", tasks: [], selectedID: nil, unavailable: []),
            Scenario(name: "one", tasks: [ordinary], selectedID: ordinary.id, unavailable: []),
            Scenario(name: "two", tasks: [ordinary, second], selectedID: ordinary.id, unavailable: []),
            Scenario(name: "three", tasks: [ordinary, second, third], selectedID: ordinary.id, unavailable: []),
            Scenario(name: "four", tasks: [ordinary, second, third, fourth], selectedID: ordinary.id, unavailable: []),
            Scenario(name: "plan", tasks: [planned, ordinary], selectedID: planned.id, unavailable: []),
            Scenario(name: "two-line", tasks: [twoLine, ordinary], selectedID: twoLine.id, unavailable: []),
            Scenario(name: "two-line-warning", tasks: [twoLineWarning, ordinary], selectedID: twoLineWarning.id, unavailable: []),
            Scenario(name: "claude-note", tasks: [claude, ordinary], selectedID: claude.id, unavailable: []),
            Scenario(name: "claude-note-warning", tasks: [claudeWarning, ordinary], selectedID: claudeWarning.id, unavailable: []),
            Scenario(name: "claude-note-two-line-warning", tasks: [claudeTwoLineWarning, ordinary], selectedID: claudeTwoLineWarning.id, unavailable: []),
            Scenario(name: "claude-unconfirmed-note", tasks: [claudeUnconfirmed, ordinary], selectedID: claudeUnconfirmed.id, unavailable: []),
            Scenario(name: "claude-note-source-warning", tasks: [claude, ordinary], selectedID: claude.id, unavailable: [.kimi]),
            Scenario(name: "source-warning", tasks: [planned, ordinary], selectedID: planned.id, unavailable: [.kimi]),
            Scenario(name: "long", tasks: [long, second], selectedID: long.id, unavailable: [])
        ]

        for (language, languageName) in [(AppLanguage.ru, "ru"), (AppLanguage.en, "en")] {
            AppLanguage.previewOverride = language
            for (appearanceName, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let store = TaskStore(previewTasks: [])
                store.isCompact = true
                var details: CompactDetailFrames?
                var dots: CGRect?
                var warningLayout: (CGRect, CGRect)?
                let host = NSHostingView(rootView: RootView().environmentObject(store)
                    .environment(\.compactDetailFramesObserver, { details = $0 })
                    .environment(\.compactDotsFrameObserver, { dots = $0 })
                    .environment(\.compactWarningLayoutObserver, { warningLayout = ($0, $1) }))
                let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 372, height: 165),
                    styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                    backing: .buffered, defer: false)
                window.titleVisibility = .hidden
                window.titlebarAppearsTransparent = true
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: appearance)
                window.contentView = host
                window.orderFrontRegardless()
                defer { window.close() }
                var expectedTitleY: CGFloat?
                var expectedActionY: CGFloat?
                var expectedDotsY: CGFloat?

                for scenario in scenarios {
                    store.testSetExternalAvailability(previous: scenario.tasks, unavailable: scenario.unavailable,
                                                      partiallyUnavailable: [])
                    if let id = scenario.selectedID {
                        let dot = try XCTUnwrap(store.compactDots.first { $0.task.id == id })
                        store.selectCompactTask(dot: dot)
                    }
                    try await Task.sleep(nanoseconds: 500_000_000)
                    host.layoutSubtreeIfNeeded()
                    window.displayIfNeeded()
                    XCTAssertEqual(window.frame.width, 372, accuracy: 0.5)
                    XCTAssertEqual(window.frame.height, 165, accuracy: 0.5)
                    let scroll = try XCTUnwrap(descendants(host).compactMap { $0 as? NSScrollView }.first)
                    let document = try XCTUnwrap(scroll.documentView)
                    XCTAssertLessThanOrEqual(document.bounds.height, scroll.contentView.bounds.height + 0.5,
                                             "\(scenario.name) must fit without vertical scrolling")
                    XCTAssertGreaterThanOrEqual(scroll.contentView.bounds.width, host.bounds.width - 1,
                                                "A vertical scroller must not take width from compact content")
                    if let id = scenario.selectedID {
                        let selected = try XCTUnwrap(store.compactTasks.first { $0.id == id })
                        XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, id)
                        let fields = descendants(host).compactMap { $0 as? TruncatingTextField }
                        let title = try XCTUnwrap(fields.first { $0.stringValue == selected.title })
                        XCTAssertGreaterThanOrEqual(title.visibleRect.height, title.bounds.height - 1)
                        let titleFrame = host.convert(title.bounds, from: title)
                        let current = try XCTUnwrap(details)
                        let action = try XCTUnwrap(current.action)
                        if let expectedTitleY { XCTAssertEqual(titleFrame.midY, expectedTitleY, accuracy: 0.5) }
                        else { expectedTitleY = titleFrame.midY }
                        if let expectedActionY { XCTAssertEqual(action.midY, expectedActionY, accuracy: 0.5) }
                        else { expectedActionY = action.midY }
                        let shownText = store.compactUnavailableMessage.isEmpty
                            ? (selected.compactLoopWarning?.description ?? selected.displayedActivity)
                            : store.compactUnavailableMessage
                        let actionField = try XCTUnwrap(fields.first { $0.stringValue == shownText })
                        XCTAssertGreaterThanOrEqual(actionField.visibleRect.height, actionField.bounds.height - 1)
                        let actionFrame = host.convert(actionField.bounds, from: actionField)
                        XCTAssertFalse(actionFrame.intersects(titleFrame))
                        let headingGap = max(actionFrame.minY - titleFrame.maxY, titleFrame.minY - actionFrame.maxY)
                        print("COMPACT_HEADER_GAP scenario=\(scenario.name) gap=\(headingGap)")
                        XCTAssertLessThanOrEqual(headingGap, 6, "The task title and action must remain a close group")
                        if let label = selected.compactProgressLabel {
                            let progressField = try XCTUnwrap(fields.first { $0.stringValue == label })
                            XCTAssertEqual(progressField.maximumNumberOfLines, 1)
                            XCTAssertGreaterThanOrEqual(progressField.visibleRect.height, progressField.bounds.height - 1)
                            if let extra = selected.compactExtraAgentStepLabel {
                                progressField.layoutSubtreeIfNeeded()
                                XCTAssertTrue((progressField.accessibilityHelp() ?? "").contains(extra),
                                              "The complete active step must be available in the hint")
                                XCTAssertFalse(fields.contains { $0.stringValue == extra },
                                               "The active step must not create a second header row")
                                if scenario.name == "two-line" {
                                    let point = progressField.convert(NSPoint(x: progressField.bounds.midX,
                                                                              y: progressField.bounds.midY), to: nil)
                                    func hover(_ type: NSEvent.EventType) throws -> NSEvent {
                                        try XCTUnwrap(NSEvent.enterExitEvent(with: type, location: point, modifierFlags: [],
                                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                            context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
                                    }
                                    let before = window.childWindows?.count ?? 0
                                    progressField.mouseEntered(with: try hover(.mouseEntered))
                                    XCTAssertEqual(window.childWindows?.count ?? 0, before + 1)
                                    let hint = try XCTUnwrap(window.childWindows?.last?.contentView)
                                    XCTAssertTrue(descendants(hint).compactMap { $0 as? NSTextField }
                                        .contains { $0.stringValue.contains(extra) },
                                        "Hover must reveal the full stage")
                                    progressField.mouseExited(with: try hover(.mouseExited))
                                }
                            }
                        }
                        if scenario.name == "long" {
                            for field in [title, actionField] {
                                field.layoutSubtreeIfNeeded()
                                XCTAssertEqual(field.maximumNumberOfLines, 1)
                                XCTAssertEqual(field.lineBreakMode, .byTruncatingTail)
                                XCTAssertEqual(field.accessibilityHelp(), field.fullText)
                            }
                        }
                        if selected.compactLoopWarning != nil || !store.compactUnavailableMessage.isEmpty {
                            let warning = try XCTUnwrap(warningLayout)
                            XCTAssertEqual(warning.0.midY, warning.1.midY, accuracy: 1)
                        }
                        if let note = selected.planStatusNote {
                            XCTAssertFalse(note.isEmpty)
                            let noteField = try XCTUnwrap(fields.first { $0.stringValue == note })
                            XCTAssertEqual(noteField.maximumNumberOfLines, 1)
                            XCTAssertEqual(noteField.lineBreakMode, .byTruncatingTail)
                            XCTAssertEqual(noteField.fullText, note)
                            let noteFrame = try XCTUnwrap(current.note)
                            XCTAssertGreaterThan(noteFrame.height, 0)
                            XCTAssertLessThanOrEqual(action.maxY, noteFrame.minY + 0.1,
                                                     "The action and plan note must not overlap")
                            if scenario.tasks.count > 1 {
                                XCTAssertLessThanOrEqual(noteFrame.maxY, try XCTUnwrap(dots).minY + 0.1,
                                                         "The plan note and task dots must not overlap")
                            }
                        }
                        let expectsProgress = !selected.isUnconfirmed && selected.progressKind != .none &&
                            selected.progress != nil &&
                            (!([.codex, .claude].contains(selected.provider)) || selected.planConfirmed)
                        if expectsProgress {
                            let bar = try XCTUnwrap(current.progress)
                            XCTAssertEqual(bar.height, 3, accuracy: 0.5)
                            XCTAssertGreaterThan(bar.width, 0)
                            if let note = current.note {
                                XCTAssertLessThanOrEqual(note.maxY, bar.minY + 0.1,
                                                         "The plan note and progress bar must not overlap")
                            }
                            if scenario.tasks.count > 1 {
                                XCTAssertLessThanOrEqual(bar.maxY, try XCTUnwrap(dots).minY + 0.1)
                            }
                        } else {
                            XCTAssertNil(current.progress, "Unavailable progress must not be drawn")
                        }
                        if scenario.tasks.count > 1 {
                            let currentDots = try XCTUnwrap(dots)
                            if let expectedDotsY { XCTAssertEqual(currentDots.midY, expectedDotsY, accuracy: 0.5) }
                            else { expectedDotsY = currentDots.midY }
                            XCTAssertEqual(currentDots.height, 18, accuracy: 0.5)
                            let gap = currentDots.midY - 3 - action.maxY
                            print("COMPACT_GAP scenario=\(scenario.name) language=\(languageName) theme=\(appearanceName) action=\(action) note=\(String(describing: current.note)) dots=\(currentDots) gap=\(gap)")
                            XCTAssertGreaterThanOrEqual(gap, 24)
                            XCTAssertLessThanOrEqual(gap, 31, "The action-to-dots gap must match the approved layout")
                            if scenario.tasks.count > 3 {
                                let more = compactHiddenTaskCountLabel(scenario.tasks.count - 3)
                                let moreField = try XCTUnwrap(fields.first { $0.stringValue == more })
                                let moreFrame = host.convert(moreField.bounds, from: moreField)
                                XCTAssertGreaterThanOrEqual(moreField.visibleRect.height, moreField.bounds.height - 1)
                                let dotsWidth = CGFloat(store.compactDots.count * 18)
                                let firstDotStart = host.bounds.midX - dotsWidth / 2
                                XCTAssertLessThanOrEqual(moreFrame.maxX, firstDotStart,
                                                         "The more-tasks label must not overlap the dot buttons")
                            }
                        }
                    }

                    let available = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                    let ownWindow = try XCTUnwrap(available.windows.first {
                        $0.windowID == CGWindowID(window.windowNumber) &&
                        $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
                    })
                    let config = SCStreamConfiguration()
                    let scale = window.screen?.backingScaleFactor ?? 1
                    config.width = max(1, Int(window.frame.width * scale))
                    config.height = max(1, Int(window.frame.height * scale))
                    config.showsCursor = false
                    let capture = try await SCScreenshotManager.captureImage(
                        contentFilter: SCContentFilter(desktopIndependentWindow: ownWindow), configuration: config)
                    let png = try XCTUnwrap(NSBitmapImageRep(cgImage: capture).representation(using: .png, properties: [:]))
                    try codexAtomicFixtureWrite(png, to: output.appendingPathComponent("\(scenario.name)-\(languageName)-\(appearanceName).png"))
                    if ["two", "three", "four"].contains(scenario.name) {
                        let targets = store.compactDots
                        let offsets: [(CGFloat, CGFloat)] = [
                            (0, 0), (-8.5, 0), (8.5, 0), (0, -8.5), (0, 8.5),
                            (-8.5, -8.5), (-8.5, 8.5), (8.5, -8.5), (8.5, 8.5)
                        ]
                        for (index, target) in targets.enumerated() {
                          for (offsetX, offsetY) in offsets {
                            store.selectCompactTask(dot: targets[(index + 1) % targets.count])
                            try await Task.sleep(nanoseconds: 50_000_000)
                            let dotY = host.isFlipped ? host.bounds.maxY - 19 : host.bounds.minY + 19
                            let x = host.bounds.midX + (CGFloat(index) - CGFloat(targets.count - 1) / 2) * 18 + offsetX
                            let point = host.convert(NSPoint(x: x, y: dotY + offsetY), to: nil)
                            func mouse(_ type: NSEvent.EventType) throws -> NSEvent {
                                try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                    context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
                            }
                            let down = try mouse(.leftMouseDown)
                            let up = try mouse(.leftMouseUp)
                            NSApplication.shared.postEvent(up, atStart: true)
                            window.sendEvent(down)
                            if let pending = NSApplication.shared.nextEvent(matching: .leftMouseUp, until: Date(),
                                                                            inMode: .default, dequeue: true) {
                                if pending.windowNumber == window.windowNumber { window.sendEvent(pending) }
                                else { NSApplication.shared.postEvent(pending, atStart: true) }
                            }
                            try await Task.sleep(nanoseconds: 100_000_000)
                            XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, target.task.id,
                                           "The whole 18-point dot button must respond at offset (\(offsetX), \(offsetY))")
                            XCTAssertEqual(try XCTUnwrap(dots).midY, try XCTUnwrap(expectedDotsY), accuracy: 0.5)
                          }
                        }
                    }
                }
                window.close()
            }
        }
    }
}
