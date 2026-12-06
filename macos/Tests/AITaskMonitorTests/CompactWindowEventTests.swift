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
            updatedAt: .distantPast)
        let short = MonitoredTask(id: "overflow-second", provider: .codex,
            title: "Review the second task", activity: "Checking the second task", isActive: true,
            progress: nil, progressKind: .none, steps: [], updatedAt: .distantPast)
        let store = TaskStore(previewTasks: [long, short])
        store.testSetExternalAvailability(previous: [long, short], unavailable: [.kimi])
        XCTAssertNotNil(long.planStatusNote)
        XCTAssertFalse(store.compactUnavailableMessage.isEmpty)

        store.isCompact = true
        NSApplication.shared.setActivationPolicy(.prohibited)
        let hosting = NSHostingView(rootView: RootView().environmentObject(store))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 372, height: 165),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        defer { window.close() }
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        hosting.layoutSubtreeIfNeeded()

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
        let store = TaskStore(previewTasks: [first, second])
        let now = Date()
        if provider == .claude {
            var tracker = ClaudeLoopTracker()
            for index in 0..<5 {
                let tool = "synthetic-tool-\(index)"
                tracker.consume(ClaudeLoopEvent(sessionID: "warning-session", toolID: tool, kind: .start,
                    fingerprint: String(repeating: "a", count: 64), exitCode: nil, time: now), now: now)
                tracker.consume(ClaudeLoopEvent(sessionID: "warning-session", toolID: tool, kind: .failed,
                    fingerprint: String(repeating: "a", count: 64), exitCode: 1, time: now), now: now)
            }
            XCTAssertNotNil(tracker.warning)
            store.testSeedClaudeLoopTracker(tracker, sessionID: "warning-session")
        } else {
            var detector = LoopDetector()
            for index in 0..<5 {
                _ = detector.consume(CodexToolEvent(id: "synthetic-failure-\(index)", kind: .commandFinished,
                    time: now, command: ["synthetic"], workingDirectory: "/synthetic",
                    status: "failed", exitCode: 1), now: now)
            }
            XCTAssertNotNil(detector.warning)
            store.testSeedLoopDetector(detector, taskID: taskID)
        }
        store.testSetExternalAvailability(previous: [first, second], unavailable: [.kimi, .deepseek],
                                          partiallyUnavailable: [.deepseek])
        let originalSourceWarning = store.compactUnavailableMessage
        XCTAssertFalse(originalSourceWarning.isEmpty)
        store.isCompact = true
        NSApplication.shared.setActivationPolicy(.prohibited)
        var hideFrame: CGRect?
        var dotsFrame: CGRect?
        var contentFrame: CGRect?
        var warningLayout: (CGRect, CGRect)?
        var actionLayout: (CGRect, CGRect)?
        var emptyMessage: String?
        let hideObserver: (CGRect) -> Void = { hideFrame = $0 }
        let dotsObserver: (CGRect) -> Void = { dotsFrame = $0 }
        let contentObserver: (CGRect) -> Void = { contentFrame = $0 }
        let warningObserver: (CGRect, CGRect) -> Void = { warningLayout = ($0, $1) }
        let actionObserver: (CGRect, CGRect) -> Void = { actionLayout = ($0, $1) }
        let emptyObserver: (String) -> Void = { emptyMessage = $0 }
        let hosting = NSHostingView(rootView: RootView().environmentObject(store)
            .environment(\.compactWarningHideFrameObserver, hideObserver)
            .environment(\.compactDotsFrameObserver, dotsObserver)
            .environment(\.compactContentFrameObserver, contentObserver)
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
        func hostingRect(_ rect: CGRect) -> CGRect {
            if hosting.isFlipped { return rect }
            return CGRect(x: rect.minX, y: hosting.bounds.maxY - rect.maxY,
                          width: rect.width, height: rect.height)
        }
        func clickHide(horizontalFraction: CGFloat = 0.5, verticalFraction: CGFloat) throws {
            let rect = try XCTUnwrap(hideFrame)
            let dots = try XCTUnwrap(dotsFrame)
            XCTAssertGreaterThan(rect.height, 0)
            XCTAssertLessThanOrEqual(rect.maxY, dots.minY + 0.5, "Hide must remain above the task dots")
            let globalY = rect.minY + rect.height * verticalFraction
            let y = hosting.isFlipped ? globalY : hosting.bounds.maxY - globalY
            let x = rect.minX + rect.width * horizontalFraction
            let point = hosting.convert(NSPoint(x: x, y: y), to: nil)
            let receiver = hosting.hitTest(point)
            var hierarchy: [String] = []
            var candidate = receiver
            while let view = candidate {
                hierarchy.append("\(String(describing: type(of: view))):\(hosting.convert(view.bounds, from: view))")
                candidate = view.superview
            }
            let clipFrame = descendants(hosting).compactMap { $0 as? NSScrollView }.first.map {
                hosting.convert($0.contentView.bounds, from: $0.contentView)
            }
            print("COMPACT_HIT provider=\(provider) xFraction=\(horizontalFraction) yFraction=\(verticalFraction) button=\(rect) content=\(String(describing: contentFrame)) dots=\(dots) windowPoint=\(point) flipped=\(hosting.isFlipped) clip=\(String(describing: clipFrame)) hierarchy=\(hierarchy)")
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
        }

        let initialDots = try XCTUnwrap(dotsFrame)
        let loopText = try XCTUnwrap(first.loopWarning).description
        let loopField = try XCTUnwrap(field(loopText))
        XCTAssertEqual(loopField.fullText, loopText)
        let loopRect = hosting.convert(loopField.bounds, from: loopField)
        XCTAssertNil(hideFrame, "The compact loop warning must not show a hide button")
        XCTAssertEqual(loopField.maximumNumberOfLines, 1)
        XCTAssertEqual(loopField.lineBreakMode, .byTruncatingTail)
        XCTAssertEqual(loopField.accessibilityHelp(), loopText)
        let loopLayout = try XCTUnwrap(warningLayout)
        XCTAssertEqual(loopLayout.0.width, 16, accuracy: 0.5)
        XCTAssertEqual(loopLayout.0.height, 16, accuracy: 0.5)
        XCTAssertEqual(loopLayout.0.midY, loopLayout.1.midY, accuracy: 1,
                       "The warning icon must be centered on the warning text")
        let title = try XCTUnwrap(field(first.title))
        let titleRect = hosting.convert(title.bounds, from: title)
        XCTAssertNil(field(first.displayedActivity))
        XCTAssertNil(field(originalSourceWarning), "Loop warning has priority over source warning")

        let loopPoint = loopField.convert(NSPoint(x: loopField.bounds.midX, y: loopField.bounds.midY), to: nil)
        func loopHover(_ type: NSEvent.EventType) throws -> NSEvent {
            try XCTUnwrap(NSEvent.enterExitEvent(with: type, location: loopPoint, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        }
        let childrenBeforeLoopHint = window.childWindows?.count ?? 0
        loopField.mouseEntered(with: try loopHover(.mouseEntered))
        XCTAssertEqual(window.childWindows?.count ?? 0, childrenBeforeLoopHint + 1,
                       "The full loop warning must appear on hover")
        loopField.mouseExited(with: try loopHover(.mouseExited))

        store.isCompact = false
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        let fullLoopField = try XCTUnwrap(field(loopText))
        XCTAssertEqual(fullLoopField.maximumNumberOfLines, 1)
        XCTAssertNil(field(first.displayedActivity), "The full-view loop warning must replace the action")
        store.dismissLoop(for: taskID)
        XCTAssertNil(store.tasks.first { $0.id == taskID }?.loopWarning)
        XCTAssertNil(store.testLoopWarning(taskID: taskID), "The detector's warning must be dismissed")
        store.isCompact = true
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        hosting.layoutSubtreeIfNeeded()
        let sourceField = try XCTUnwrap(field(originalSourceWarning))
        XCTAssertEqual(sourceField.fullText, originalSourceWarning)
        let sourceRect = hosting.convert(sourceField.bounds, from: sourceField)
        let restoredTitle = try XCTUnwrap(field(first.title))
        let sourceTitle = hosting.convert(restoredTitle.bounds, from: restoredTitle)
        XCTAssertEqual(sourceTitle.minX, titleRect.minX, accuracy: 0.5)
        XCTAssertEqual(sourceTitle.minY, titleRect.minY, accuracy: 0.5)
        XCTAssertEqual(sourceTitle.width, titleRect.width, accuracy: 0.5)
        let sourceButton = hostingRect(try XCTUnwrap(hideFrame))
        XCTAssertEqual(sourceRect.midY, sourceButton.midY, accuracy: 1)
        XCTAssertEqual(sourceRect.midY, loopRect.midY, accuracy: 1,
                       "Source and loop warning text must stay at the same vertical position")
        XCTAssertFalse(hosting.convert(restoredTitle.bounds, from: restoredTitle).intersects(sourceButton), "Source button overlaps title hit area: button=\(sourceButton)")
        XCTAssertNil(field(first.displayedActivity))
        XCTAssertEqual(try XCTUnwrap(dotsFrame).minY, initialDots.minY, accuracy: 0.5)
        try clickHide(verticalFraction: 0.98)
        let sourceLowerEdgeWorked = field(originalSourceWarning) == nil
        print("COMPACT_HIT provider=\(provider) lowerSourceDismissed=\(sourceLowerEdgeWorked)")
        if !sourceLowerEdgeWorked { try clickHide(verticalFraction: 0.5) }
        XCTAssertTrue(sourceLowerEdgeWorked, "The lower edge must dismiss a source warning")
        XCTAssertNil(field(originalSourceWarning))
        let action = try XCTUnwrap(field(first.displayedActivity))
        let actionTitle = hosting.convert(restoredTitle.bounds, from: restoredTitle)
        XCTAssertEqual(actionTitle.minX, titleRect.minX, accuracy: 0.5)
        XCTAssertEqual(actionTitle.minY, titleRect.minY, accuracy: 0.5)
        XCTAssertEqual(actionTitle.width, titleRect.width, accuracy: 0.5)
        XCTAssertEqual(hosting.convert(action.bounds, from: action).midY, loopRect.midY, accuracy: 1,
                       "The restored action must stay at the warning text's vertical position")
        let activity = try XCTUnwrap(actionLayout)
        XCTAssertEqual(activity.0.midY, activity.1.midY, accuracy: 1,
                       "The indicator must be centered on the action text")
        XCTAssertEqual(store.unavailableMessage, originalSourceWarning, "Hiding in compact view must not dismiss the full-view warning")
        store.testReplacePreviewTasks(store.tasks)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertNil(field(originalSourceWarning), "Refreshing the same warning must not restore it")
        XCTAssertNotNil(field(first.displayedActivity))
        let hiddenRevision = store.compactSourceWarningRevision
        AppLanguage.previewOverride = .ru
        store.testReplacePreviewTasks(store.tasks)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let translatedWarning = store.compactUnavailableMessage
        XCTAssertNotEqual(translatedWarning, originalSourceWarning)
        XCTAssertEqual(store.compactSourceWarningRevision, hiddenRevision)
        XCTAssertNil(field(translatedWarning), "Changing language must not restore the same warning")
        AppLanguage.previewOverride = .en
        store.testSetExternalAvailability(previous: store.tasks, unavailable: [.deepseek, .kimi],
                                          partiallyUnavailable: [.deepseek])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertEqual(store.compactSourceWarningRevision, hiddenRevision, "Source ordering must not change the warning identity")
        XCTAssertNil(field(originalSourceWarning))

        store.isCompact = false
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        XCTAssertEqual(store.unavailableMessage, originalSourceWarning, "The full view retains the source warning")
        store.isCompact = true
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        XCTAssertNil(field(originalSourceWarning), "Returning to compact view must preserve the dismissal")

        let beforeRecovery = store.compactSourceWarningRevision
        store.testSetExternalAvailability(previous: store.tasks, unavailable: [], partiallyUnavailable: [])
        store.testSetExternalAvailability(previous: store.tasks, unavailable: [.kimi, .deepseek],
                                          partiallyUnavailable: [.deepseek])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertGreaterThan(store.compactSourceWarningRevision, beforeRecovery)
        XCTAssertNotNil(field(originalSourceWarning),
                        "A dismissed warning must return even after a rapid disappearance and reappearance")
        try clickHide(verticalFraction: 0.5)
        XCTAssertNil(field(originalSourceWarning))

        store.testSetExternalAvailability(previous: store.tasks, unavailable: [.kimi, .hermes],
                                          partiallyUnavailable: [])
        let changedWarning = store.compactUnavailableMessage
        XCTAssertNotEqual(changedWarning, originalSourceWarning)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertNotNil(field(changedWarning), "A changed source warning must be shown")
        store.testSetExternalAvailability(previous: store.tasks, unavailable: [.kimi, .deepseek],
                                          partiallyUnavailable: [.deepseek])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertNotNil(field(originalSourceWarning), "A warning returning after a change must be shown again")

        let hitEdges: [(CGFloat, CGFloat)] = [(0.02, 0.5), (0.98, 0.5), (0.5, 0.02), (0.5, 0.98)]
        for (horizontal, vertical) in hitEdges {
            try clickHide(horizontalFraction: horizontal, verticalFraction: vertical)
            XCTAssertNil(field(originalSourceWarning),
                         "Every edge of the visible hide button must dismiss the warning")
            store.testSetExternalAvailability(previous: store.tasks, unavailable: [], partiallyUnavailable: [])
            store.testSetExternalAvailability(previous: store.tasks, unavailable: [.kimi, .deepseek],
                                              partiallyUnavailable: [.deepseek])
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            XCTAssertNotNil(field(originalSourceWarning))
        }

        var longTasks = store.tasks
        let firstIndex = try XCTUnwrap(longTasks.firstIndex { $0.id == taskID })
        let longTitle = "A long synthetic task title for verifying that truncation still shows its complete hint while a source warning is visible"
        longTasks[firstIndex].title = longTitle
        store.testReplacePreviewTasks(longTasks)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        let longField = try XCTUnwrap(field(longTitle))
        XCTAssertEqual(longField.accessibilityHelp(), longTitle)
        let localPoint = NSPoint(x: min(12, longField.bounds.width / 2), y: longField.bounds.midY)
        let point = longField.convert(localPoint, to: nil)
        let receiver = hosting.hitTest(point)
        XCTAssertTrue(receiver === longField || (receiver?.isDescendant(of: longField) ?? false),
                      "The uncovered title area must still receive hover events")
        func hover(_ type: NSEvent.EventType) throws -> NSEvent {
            try XCTUnwrap(NSEvent.enterExitEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        }
        let childrenBefore = window.childWindows?.count ?? 0
        longField.mouseEntered(with: try hover(.mouseEntered))
        XCTAssertEqual(window.childWindows?.count ?? 0, childrenBefore + 1,
                       "The truncated title must show its complete hint")
        longField.mouseExited(with: try hover(.mouseExited))

        store.testSetExternalAvailability(previous: [], unavailable: [.kimi, .deepseek],
                                          partiallyUnavailable: [.deepseek])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertEqual(store.compactEmptyMessage, originalSourceWarning)
        XCTAssertEqual(store.compactEmptyMessage, store.compactUnavailableMessage)
        XCTAssertNotNil(field(originalSourceWarning), "The source warning must also appear with no tasks")
        XCTAssertTrue(store.compactDots.isEmpty)
        try clickHide(verticalFraction: 0.5)
        XCTAssertNil(field(originalSourceWarning))
        XCTAssertEqual(emptyMessage, "No tasks to display",
                       "A dismissed unavailable source must not imply that no task is running")
        XCTAssertEqual(store.unavailableMessage, originalSourceWarning,
                       "The full view must retain the warning when the compact empty state dismisses it")
    }

    @MainActor
    func testCodexLoopThenSourceWarningAndDismissal() throws {
        try exerciseWarningPriority(for: .codex)
    }

    @MainActor
    func testClaudeLoopThenSourceWarningAndDismissal() throws {
        try exerciseWarningPriority(for: .claude)
    }

    @MainActor
    func testWindowDotWhileCodexReaderIsBlocked() throws { try exercise(blockClaude: false) }

    @MainActor
    func testWindowDotWhileClaudeReaderIsBlocked() throws { try exercise(blockClaude: true) }
}
#endif
