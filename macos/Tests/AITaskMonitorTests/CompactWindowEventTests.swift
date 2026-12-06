import AppKit
import Foundation
import SwiftUI
import XCTest
@testable import AITaskMonitor

#if DEBUG
final class CompactWindowEventTests: XCTestCase {
    private final class Gate {
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        private let lock = NSLock()
        private var first = true
        func waitOnce() {
            lock.lock(); let wait = first; first = false; lock.unlock()
            guard wait else { return }
            entered.signal()
            _ = release.wait(timeout: .now() + 10)
        }
    }

    private func task(_ id: String, provider: TaskProvider) -> MonitoredTask {
        MonitoredTask(id: id, provider: provider, title: "Synthetic task", activity: "Synthetic activity",
                      isActive: true, progress: nil, progressKind: .none, steps: [], updatedAt: Date(),
                      startKey: "synthetic-turn")
    }

    @MainActor
    private func exercise(blockClaude: Bool) throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["AITM_MACOS_UI_EVENT_TEST"] == "1", environment["AITM_SYNTHETIC_REQUIRED"] == "1",
              environment["AITM_MACOS_TEST_SANDBOX"] == "1", environment["GITHUB_ACTIONS"] == "true",
              environment["RUNNER_ENVIRONMENT"] == "github-hosted", environment["RUNNER_OS"] == "macOS" else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let root = try codexSyntheticDirectory(prefix: "aitm-dot-window-")
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = Gate()
        defer { gate.release.signal() }
        let home = root.appendingPathComponent("codex", isDirectory: true)
        let journal = root.appendingPathComponent("claude-events-v2.jsonl")
        if blockClaude {
            let row: [String: Any] = ["session_id": "first", "hook_event_name": "UserPromptSubmit"]
            var record = ClaudeHook.makeRecord(from: row)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            record["timestamp"] = formatter.string(from: Date().addingTimeInterval(1))
            var bytes = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]); bytes.append(10)
            try bytes.write(to: journal)
        } else {
            try FileManager.default.createDirectory(at: home.appendingPathComponent("sessions"), withIntermediateDirectories: true)
            try Data().write(to: home.appendingPathComponent("session_index.jsonl"))
        }
        let codex = CodexTaskReader(codexHome: home, afterDiscoveryForTests: blockClaude ? nil : { gate.waitOnce() })
        let claude = ClaudeTaskReader(eventFile: journal, afterJournalLockForTests: blockClaude ? { gate.waitOnce() } : nil)
        let first = task(blockClaude ? "claude:first" : "10000000-0000-0000-0000-000000000001",
                         provider: blockClaude ? .claude : .codex)
        let second = task(blockClaude ? "claude:second" : "10000000-0000-0000-0000-000000000002",
                          provider: blockClaude ? .claude : .codex)
        let store = TaskStore(codexReader: codex, claudeReader: claude, previewTasks: [first, second])
        if blockClaude { store.testSeedClaudeTasks([first, second]) }
        else { store.testSeedCodexTasks([first, second]) }
        defer {
            gate.release.signal()
            let deadline = Date().addingTimeInterval(5)
            while (blockClaude ? store.testClaudeReadInFlight : store.testCodexReadInFlight) && Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
        }
        store.isCompact = true
        NSApplication.shared.setActivationPolicy(.prohibited)
        let hosting = NSHostingView(rootView: RootView().environmentObject(store).environment(\.colorScheme, .light))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 372, height: 182),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        defer { window.close() }
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        store.refresh()
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 3), .success)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        hosting.layoutSubtreeIfNeeded()
        let targets = store.compactDots
        XCTAssertEqual(targets.count, 2)
        guard targets.count == 2 else { return }
        let targetIndex = store.compactSelectedIndex == 0 ? 1 : 0
        let target = targets[targetIndex].task.id
        // RootView places two 6-point dots 7 points apart, centered above its
        // 16-point bottom inset. This sends AppKit events to the real window.
        let dotY = hosting.isFlipped ? hosting.bounds.maxY - 19 : hosting.bounds.minY + 19
        let dotX = hosting.bounds.midX + (targetIndex == 0 ? -6.5 : 6.5)
        let point = hosting.convert(NSPoint(x: dotX, y: dotY), to: nil)
        func mouse(_ type: NSEvent.EventType) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
        }
        let started = ProcessInfo.processInfo.systemUptime
        let mouseDown = try mouse(.leftMouseDown)
        let mouseUp = try mouse(.leftMouseUp)
        NSApplication.shared.postEvent(mouseUp, atStart: true)
        window.sendEvent(mouseDown)
        if let pending = NSApplication.shared.nextEvent(matching: .leftMouseUp, until: Date(),
                                                        inMode: .default, dequeue: true) {
            if pending.windowNumber == window.windowNumber { window.sendEvent(pending) }
            else { NSApplication.shared.postEvent(pending, atStart: true) }
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - started, 1)
        XCTAssertTrue(blockClaude ? store.testClaudeReadInFlight : store.testCodexReadInFlight)
        XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, target,
                       "The window click must switch before the blocked reader is released")
        gate.release.signal()
        if blockClaude { waitForClaudeRead(store, timeout: 8) }
        else { waitForCodexRead(store, timeout: 8) }
    }

    @MainActor
    func testDotSelectionResetsOverflowWithoutResettingBackgroundRefresh() throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["AITM_MACOS_UI_EVENT_TEST"] == "1", environment["AITM_SYNTHETIC_REQUIRED"] == "1",
              environment["AITM_MACOS_TEST_SANDBOX"] == "1", environment["GITHUB_ACTIONS"] == "true",
              environment["RUNNER_ENVIRONMENT"] == "github-hosted", environment["RUNNER_OS"] == "macOS" else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let long = MonitoredTask(id: "overflow-first", provider: .claude,
            title: "Review the first task", activity: "Checking the source", isActive: true,
            progress: 50, progressKind: .exact,
            steps: [TaskStep(title: "Check source", status: .active)],
            updatedAt: .distantPast, progressBasis: .task, codexAgentCount: 2)
        XCTAssertNotNil(long.compactExtraAgentStepLabel)
        let short = MonitoredTask(id: "overflow-second", provider: .codex,
            title: "Review the second task", activity: "Checking the second task", isActive: true,
            progress: nil, progressKind: .none, steps: [], updatedAt: .distantPast)
        let store = TaskStore(previewTasks: [long, short])
        store.testSetExternalAvailability(previous: [long, short], unavailable: [.kimi])
        XCTAssertNotNil(long.planStatusNote)
        XCTAssertFalse(store.compactUnavailableMessage.isEmpty)

        store.isCompact = true
        NSApplication.shared.setActivationPolicy(.prohibited)
        // A genuinely short visible screen exercises overflow after the ordinary
        // two-line case was made to fit in the standard 165 pt window.
        let hosting = NSHostingView(rootView: RootView().environmentObject(store)
            .environment(\.compactFixtureScreenHeight, 145))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 372, height: 165),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        defer { window.close() }
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(window.frame.height, 145, accuracy: 0.5)

        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let scroll = try XCTUnwrap(descendants(hosting).compactMap { $0 as? NSScrollView }.first)
        let document = try XCTUnwrap(scroll.documentView)
        let maximum = document.bounds.height - scroll.contentView.bounds.height
        XCTAssertGreaterThan(maximum, 1, "The initial task must really overflow")
        let bottom: CGFloat = document.isFlipped ? maximum : 0
        scroll.contentView.scroll(to: NSPoint(x: scroll.contentView.bounds.origin.x, y: bottom))
        scroll.reflectScrolledClipView(scroll.contentView)
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertEqual(scroll.contentView.bounds.origin.y, bottom, accuracy: 0.5)

        var updatedShort = short
        updatedShort.activity = "Checking the updated second task"
        store.testReplacePreviewTasks([long, updatedShort])
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        XCTAssertEqual(store.compactSelectedIndex, 0)
        XCTAssertEqual(scroll.contentView.bounds.origin.y, bottom, accuracy: 0.5,
                       "A background refresh must not reset the user's scroll")

        let dotY = hosting.isFlipped ? hosting.bounds.maxY - 19 : hosting.bounds.minY + 19
        let point = hosting.convert(NSPoint(x: hosting.bounds.midX + 6.5, y: dotY), to: nil)
        func mouse(_ type: NSEvent.EventType) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
        }
        let mouseDown = try mouse(.leftMouseDown)
        let mouseUp = try mouse(.leftMouseUp)
        NSApplication.shared.postEvent(mouseUp, atStart: true)
        window.sendEvent(mouseDown)
        if let pending = NSApplication.shared.nextEvent(matching: .leftMouseUp, until: Date(),
                                                        inMode: .default, dequeue: true) {
            if pending.windowNumber == window.windowNumber { window.sendEvent(pending) }
            else { NSApplication.shared.postEvent(pending, atStart: true) }
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, updatedShort.id)
        let selectedDocument = try XCTUnwrap(scroll.documentView)
        let selectedMaximum = max(0, selectedDocument.bounds.height - scroll.contentView.bounds.height)
        let selectedTop: CGFloat = selectedDocument.isFlipped ? 0 : selectedMaximum
        XCTAssertEqual(scroll.contentView.bounds.origin.y, selectedTop, accuracy: 0.5,
                       "Selecting a different task must restore the top of its card")
        let fields = descendants(hosting).compactMap { $0 as? TruncatingTextField }
        for value in [updatedShort.title, store.compactUnavailableMessage] {
            let field = try XCTUnwrap(fields.first { $0.stringValue == value })
            XCTAssertGreaterThanOrEqual(field.visibleRect.height, field.bounds.height - 1,
                                         "The newly selected task title and warning must be visible")
        }
    }

    @MainActor
    private func exerciseWarningPriority(for provider: TaskProvider) throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["AITM_MACOS_UI_EVENT_TEST"] == "1", environment["AITM_SYNTHETIC_REQUIRED"] == "1",
              environment["AITM_MACOS_TEST_SANDBOX"] == "1", environment["GITHUB_ACTIONS"] == "true",
              environment["RUNNER_ENVIRONMENT"] == "github-hosted", environment["RUNNER_OS"] == "macOS" else {
            throw CocoaError(.fileWriteNoPermission)
        }
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let taskID = provider == .claude ? "claude:warning-session" : "warning-codex"
        var first = MonitoredTask(id: taskID, provider: provider,
            title: "Review the first task", activity: "Checking the first task", isActive: true,
            progress: nil, progressKind: .none, steps: [], updatedAt: .distantPast)
        first.loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
        let second = MonitoredTask(id: "warning-neighbor", provider: provider == .claude ? .codex : .claude,
            title: "Review the second task", activity: "Checking the second task", isActive: true,
            progress: nil, progressKind: .none, steps: [], updatedAt: .distantPast)
        let sourceIDs: [TaskProvider] = [.kimi, .deepseek, .hermes, .opencode, .codex]
        let partial: Set<TaskProvider> = [.deepseek]
        let store = TaskStore(previewTasks: [first, second])
        store.testSetExternalAvailability(previous: [first, second], unavailable: sourceIDs,
                                          partiallyUnavailable: partial)
        let sourceText = store.compactUnavailableMessage
        let loopText = try XCTUnwrap(first.loopWarning).description
        XCTAssertFalse(sourceText.isEmpty)
        store.isCompact = true
        NSApplication.shared.setActivationPolicy(.prohibited)
        var dotsFrame: CGRect?
        var warningLayout: (CGRect, CGRect)?
        var actionLayout: (CGRect, CGRect)?
        var emptyMessage: String?
        let dotsObserver: (CGRect) -> Void = { dotsFrame = $0 }
        let warningObserver: (CGRect, CGRect) -> Void = { warningLayout = ($0, $1) }
        let actionObserver: (CGRect, CGRect) -> Void = { actionLayout = ($0, $1) }
        let emptyObserver: (String) -> Void = { emptyMessage = $0 }
        let hosting = NSHostingView(rootView: RootView().environmentObject(store)
            .environment(\.compactDotsFrameObserver, dotsObserver)
            .environment(\.compactWarningLayoutObserver, warningObserver)
            .environment(\.activityStatusLayoutObserver, actionObserver)
            .environment(\.compactEmptyMessageObserver, emptyObserver))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 372, height: 165),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        defer { window.close() }
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        hosting.layoutSubtreeIfNeeded()

        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        func field(_ text: String) -> TruncatingTextField? {
            descendants(hosting).compactMap { $0 as? TruncatingTextField }.first { $0.stringValue == text }
        }
        func noHideButton() {
            XCTAssertFalse(descendants(hosting).compactMap { $0 as? NSButton }.contains { $0.title == "Hide" })
        }
        func verifyHint(_ field: TruncatingTextField, fullText: String) throws {
            hosting.layoutSubtreeIfNeeded()
            XCTAssertEqual(field.fullText, fullText)
            XCTAssertEqual(field.maximumNumberOfLines, 1)
            XCTAssertEqual(field.lineBreakMode, .byTruncatingTail)
            XCTAssertEqual(field.accessibilityHelp(), fullText)
            let point = field.convert(NSPoint(x: field.bounds.midX, y: field.bounds.midY), to: nil)
            func hover(_ type: NSEvent.EventType) throws -> NSEvent {
                try XCTUnwrap(NSEvent.enterExitEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
            }
            let before = window.childWindows?.count ?? 0
            field.mouseEntered(with: try hover(.mouseEntered))
            XCTAssertEqual(window.childWindows?.count ?? 0, before + 1,
                           "The complete truncated warning must appear on hover")
            field.mouseExited(with: try hover(.mouseExited))
        }

        let initialDots = try XCTUnwrap(dotsFrame)
        let initialWindow = window.frame
        let sourceField = try XCTUnwrap(field(sourceText))
        try verifyHint(sourceField, fullText: sourceText)
        let sourceRect = hosting.convert(sourceField.bounds, from: sourceField)
        let sourceLayout = try XCTUnwrap(warningLayout)
        XCTAssertEqual(sourceLayout.0.width, 16, accuracy: 0.5)
        XCTAssertEqual(sourceLayout.0.height, 16, accuracy: 0.5)
        XCTAssertEqual(sourceLayout.0.midY, sourceLayout.1.midY, accuracy: 1)
        XCTAssertNil(field(loopText), "Source warning has priority while the source is unavailable")
        XCTAssertNil(field(first.displayedActivity))
        noHideButton()

        for _ in 0..<3 {
            store.testReplacePreviewTasks(store.tasks)
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            XCTAssertNotNil(field(sourceText), "The same source warning must remain visible on refresh")
            XCTAssertNil(field(loopText))
            XCTAssertNil(field(first.displayedActivity))
            XCTAssertEqual(try XCTUnwrap(dotsFrame).minY, initialDots.minY, accuracy: 0.5)
            XCTAssertEqual(window.frame.height, initialWindow.height, accuracy: 0.5)
        }
        store.selectCompactTask(dot: store.compactDots[1])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertEqual(store.compactSelectedIndex, 1)
        XCTAssertNotNil(field(second.title))
        XCTAssertNotNil(field(sourceText), "Changing tasks must retain the source warning")
        XCTAssertEqual(try XCTUnwrap(dotsFrame).minY, initialDots.minY, accuracy: 0.5)
        store.selectCompactTask(dot: store.compactDots[0])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertEqual(store.compactSelectedIndex, 0)
        XCTAssertNotNil(field(sourceText))

        store.isCompact = false
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        XCTAssertNotNil(field(loopText), "The expanded task must retain its loop warning")
        XCTAssertEqual(store.unavailableMessage, sourceText, "The full view must retain the source warning too")
        XCTAssertNil(field(first.displayedActivity))
        noHideButton()
        store.isCompact = true
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))

        store.testSetExternalAvailability(previous: store.tasks, unavailable: [])
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        let loopField = try XCTUnwrap(field(loopText))
        try verifyHint(loopField, fullText: loopText)
        XCTAssertNil(field(sourceText))
        XCTAssertEqual(hosting.convert(loopField.bounds, from: loopField).midY, sourceRect.midY, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(dotsFrame).minY, initialDots.minY, accuracy: 0.5)
        XCTAssertEqual(window.frame.height, initialWindow.height, accuracy: 0.5)
        noHideButton()

        store.testSetExternalAvailability(previous: store.tasks, unavailable: sourceIDs,
                                          partiallyUnavailable: partial)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertNotNil(field(sourceText), "A returning source problem must take priority again")
        XCTAssertNil(field(loopText))
        XCTAssertNotNil(store.tasks.first { $0.id == taskID }?.loopWarning)
        store.testSetExternalAvailability(previous: store.tasks, unavailable: [])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertNotNil(field(loopText), "The loop warning must return when the source recovers")

        var cleared = store.tasks
        let index = try XCTUnwrap(cleared.firstIndex { $0.id == taskID })
        cleared[index].loopWarning = nil
        store.testReplacePreviewTasks(cleared)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let action = try XCTUnwrap(field(first.displayedActivity))
        XCTAssertEqual(hosting.convert(action.bounds, from: action).midY, sourceRect.midY, accuracy: 1)
        let activity = try XCTUnwrap(actionLayout)
        XCTAssertEqual(activity.0.midY, activity.1.midY, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(dotsFrame).minY, initialDots.minY, accuracy: 0.5)

        if provider == .codex {
            var agent = CodexAgentDetail(id: "synthetic-agent", title: "Synthetic assistant",
                                         activity: "Checking details", isActive: true, isUnconfirmed: false)
            agent.loopWarning = first.loopWarning
            var withAgent = first
            withAgent.loopWarning = nil
            withAgent.codexAgentCount = 1
            withAgent.codexAgents = [agent]
            store.testSetExternalAvailability(previous: [withAgent, second], unavailable: [.kimi])
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            XCTAssertNotNil(field(store.compactUnavailableMessage))
            XCTAssertNil(field(loopText))
            store.testSetExternalAvailability(previous: [withAgent, second], unavailable: [])
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            XCTAssertNotNil(field(loopText), "An assistant warning must appear after source recovery")
            XCTAssertNil(field(agent.title), "The compact warning must not show the assistant name")
            XCTAssertNil(field(withAgent.displayedActivity))

            store.isCompact = false
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            XCTAssertNotNil(field(loopText), "A collapsed assistant warning must appear on the task")
            XCTAssertNil(field(agent.title))
            XCTAssertNil(field(withAgent.displayedActivity))
            store.toggleCodexGroup(withAgent.id)
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            XCTAssertNotNil(field(agent.title))
            XCTAssertNotNil(field(withAgent.displayedActivity))
            XCTAssertEqual(descendants(hosting).compactMap { $0 as? TruncatingTextField }
                .filter { $0.stringValue == loopText }.count, 1,
                "The expanded assistant warning must not be duplicated on the task")
            store.toggleCodexGroup(withAgent.id)
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            XCTAssertNotNil(field(loopText))
            XCTAssertNil(field(agent.title))

            var bothWarnings = store.tasks
            let rootIndex = try XCTUnwrap(bothWarnings.firstIndex { $0.id == withAgent.id })
            let ownWarning = LoopWarning(threshold: 7, windowMinutes: 20)
            bothWarnings[rootIndex].loopWarning = ownWarning
            store.testReplacePreviewTasks(bothWarnings)
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            XCTAssertNotNil(field(ownWarning.description), "The task warning takes priority on its row")
            XCTAssertNil(field(loopText), "The collapsed child warning must not replace the task warning")
            store.toggleCodexGroup(withAgent.id)
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            XCTAssertNotNil(field(ownWarning.description))
            XCTAssertNotNil(field(loopText), "The expanded child keeps its own warning")
            store.isCompact = true
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }

        store.testSetExternalAvailability(previous: [], unavailable: [.kimi])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let emptyWarning = store.compactUnavailableMessage
        XCTAssertNotNil(field(emptyWarning), "The source warning must remain visible with no tasks")
        XCTAssertNil(emptyMessage, "The empty state must not claim that no task is active while a source is unavailable")
        noHideButton()
        store.testSetExternalAvailability(previous: [], unavailable: [])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertEqual(emptyMessage, "No active tasks")
    }

    @MainActor
    func testCodexSourceBeforeLoopAndRecovery() throws {
        try exerciseWarningPriority(for: .codex)
    }

    @MainActor
    func testClaudeSourceBeforeLoopAndRecovery() throws {
        try exerciseWarningPriority(for: .claude)
    }

    @MainActor
    func testWindowDotWhileCodexReaderIsBlocked() throws { try exercise(blockClaude: false) }

    @MainActor
    func testWindowDotWhileClaudeReaderIsBlocked() throws { try exercise(blockClaude: true) }
}
#endif
