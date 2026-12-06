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
        let scenarios = [
            Scenario(name: "empty", tasks: [], selectedID: nil, unavailable: []),
            Scenario(name: "one", tasks: [ordinary], selectedID: ordinary.id, unavailable: []),
            Scenario(name: "two", tasks: [ordinary, second], selectedID: ordinary.id, unavailable: []),
            Scenario(name: "four", tasks: [ordinary, second, third, fourth], selectedID: ordinary.id, unavailable: []),
            Scenario(name: "plan", tasks: [planned, ordinary], selectedID: planned.id, unavailable: []),
            Scenario(name: "two-line", tasks: [twoLine, ordinary], selectedID: twoLine.id, unavailable: []),
            Scenario(name: "two-line-warning", tasks: [twoLineWarning, ordinary], selectedID: twoLineWarning.id, unavailable: []),
            Scenario(name: "claude-note", tasks: [claude, ordinary], selectedID: claude.id, unavailable: []),
            Scenario(name: "claude-note-warning", tasks: [claudeWarning, ordinary], selectedID: claudeWarning.id, unavailable: []),
            Scenario(name: "claude-note-two-line-warning", tasks: [claudeTwoLineWarning, ordinary], selectedID: claudeTwoLineWarning.id, unavailable: []),
            Scenario(name: "claude-unconfirmed-note", tasks: [claudeUnconfirmed, ordinary], selectedID: claudeUnconfirmed.id, unavailable: []),
            Scenario(name: "claude-note-source-warning", tasks: [claude, ordinary], selectedID: claude.id, unavailable: [.kimi]),
            Scenario(name: "source-warning", tasks: [planned, ordinary], selectedID: planned.id, unavailable: [.kimi])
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
                        if selected.compactExtraAgentStepLabel == nil {
                            if let expectedTitleY { XCTAssertEqual(titleFrame.midY, expectedTitleY, accuracy: 1) }
                            else { expectedTitleY = titleFrame.midY }
                        } else if let expectedTitleY {
                            XCTAssertGreaterThan(abs(titleFrame.midY - expectedTitleY), 1,
                                                 "The extra step may move the heading, but not the action")
                        }
                        if let expectedActionY { XCTAssertEqual(action.midY, expectedActionY, accuracy: 0.5) }
                        else { expectedActionY = action.midY }
                        let shownText = store.compactUnavailableMessage.isEmpty
                            ? (selected.compactLoopWarning?.description ?? selected.displayedActivity)
                            : store.compactUnavailableMessage
                        let actionField = try XCTUnwrap(fields.first { $0.stringValue == shownText })
                        XCTAssertGreaterThanOrEqual(actionField.visibleRect.height, actionField.bounds.height - 1)
                        let actionFrame = host.convert(actionField.bounds, from: actionField)
                        XCTAssertFalse(actionFrame.intersects(titleFrame))
                        if let extra = selected.compactExtraAgentStepLabel {
                            let stepField = try XCTUnwrap(fields.first { $0.stringValue == extra })
                            XCTAssertGreaterThanOrEqual(stepField.visibleRect.height, stepField.bounds.height - 1)
                            XCTAssertFalse(host.convert(stepField.bounds, from: stepField)
                                .intersects(actionFrame))
                        } else {
                            let gap = max(actionFrame.minY - titleFrame.maxY, titleFrame.minY - actionFrame.maxY)
                            print("COMPACT_HEADER_GAP scenario=\(scenario.name) gap=\(gap)")
                            // The original 5 pt SwiftUI padding measures 8 pt between NSTextFields.
                            XCTAssertLessThanOrEqual(gap, 8.5, "The task title and action must remain a close group")
                        }
                        if selected.compactLoopWarning != nil || !store.compactUnavailableMessage.isEmpty {
                            let warning = try XCTUnwrap(warningLayout)
                            XCTAssertEqual(warning.0.midY, warning.1.midY, accuracy: 1)
                        }
                        if let note = selected.planStatusNote {
                            XCTAssertFalse(note.isEmpty)
                            let noteFrame = try XCTUnwrap(current.note)
                            XCTAssertGreaterThan(noteFrame.height, 0)
                            XCTAssertLessThanOrEqual(action.maxY, noteFrame.minY + 0.1,
                                                     "The action and plan note must not overlap")
                            if scenario.tasks.count > 1 {
                                XCTAssertLessThanOrEqual(noteFrame.maxY, try XCTUnwrap(dots).minY + 0.1,
                                                         "The plan note and task dots must not overlap")
                            }
                        }
                        if scenario.tasks.count > 1 {
                            let currentDots = try XCTUnwrap(dots)
                            if let expectedDotsY { XCTAssertEqual(currentDots.midY, expectedDotsY, accuracy: 0.5) }
                            else { expectedDotsY = currentDots.midY }
                            let gap = currentDots.minY - action.maxY
                            print("COMPACT_GAP scenario=\(scenario.name) language=\(languageName) theme=\(appearanceName) action=\(action) note=\(String(describing: current.note)) dots=\(currentDots) gap=\(gap)")
                            XCTAssertGreaterThanOrEqual(gap, 0)
                            XCTAssertLessThanOrEqual(gap, 20, "Unused space beneath the action must stay bounded")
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
                }
                window.close()
            }
        }
    }
}
