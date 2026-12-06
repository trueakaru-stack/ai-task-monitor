import AppKit
import SwiftUI
import XCTest
@testable import AITaskMonitor

final class CompactWindowLayoutTests: XCTestCase {
    func testCompactGrowthStaysWithinVisibleScreenAtBottomEdge() {
        let visible = NSRect(x: -1440, y: 25, width: 1440, height: 875)
        let size = NSSize(width: 372, height: 260)
        let fitted = compactWindowFrame(size: size, anchoredAt: NSPoint(x: -50, y: 175), visibleFrame: visible)
        XCTAssertEqual(fitted.minY, visible.minY, accuracy: 0.01)
        XCTAssertEqual(fitted.maxX, -50, accuracy: 0.01)
        XCTAssertTrue(visible.contains(fitted))

        let compact = compactWindowFrame(size: NSSize(width: 372, height: 165),
                                         anchoredAt: NSPoint(x: -50, y: 175), visibleFrame: visible)
        XCTAssertEqual(compact.minY, visible.minY, accuracy: 0.01)
        XCTAssertEqual(compact.height, 165, accuracy: 0.01)
        XCTAssertTrue(visible.contains(compact))

        let clear = compactWindowFrame(size: size, anchoredAt: NSPoint(x: -50, y: 600), visibleFrame: visible)
        XCTAssertEqual(clear.maxY, 600, accuracy: 0.01)
        XCTAssertEqual(clear.maxX, -50, accuracy: 0.01)
        XCTAssertTrue(visible.contains(clear))
    }

    func testCompactFrameClampsSideAndKeepsTitleReachableForOversizedContent() {
        let visible = NSRect(x: 0, y: 25, width: 500, height: 400)
        let fitted = compactWindowFrame(size: NSSize(width: 372, height: 200),
                                        anchoredAt: NSPoint(x: 600, y: 600), visibleFrame: visible)
        XCTAssertEqual(fitted.maxX, visible.maxX, accuracy: 0.01)
        XCTAssertEqual(fitted.maxY, visible.maxY, accuracy: 0.01)
        XCTAssertTrue(visible.contains(fitted))

        let oversized = compactWindowFrame(size: NSSize(width: 372, height: 500),
                                           anchoredAt: NSPoint(x: 400, y: 200), visibleFrame: visible)
        XCTAssertEqual(oversized.maxY, visible.maxY, accuracy: 0.01)
        XCTAssertLessThan(oversized.minY, visible.minY)
        XCTAssertEqual(compactWindowHeight(desired: 500, visibleHeight: visible.height), visible.height)
        XCTAssertEqual(compactWindowHeight(desired: 200, visibleHeight: visible.height), 200)
        XCTAssertEqual(compactWindowHeight(desired: 200, visibleHeight: nil), 200)
    }

    func testCompactLoopWarningUsesStableAgentAndPrefersTaskWarning() {
        let firstWarning = LoopWarning(threshold: 3, windowMinutes: 10)
        let secondWarning = LoopWarning(threshold: 5, windowMinutes: 20)
        let taskWarning = LoopWarning(threshold: 7, windowMinutes: 30)
        var firstAgent = CodexAgentDetail(id: "agent-a", title: "First", activity: "",
                                          isActive: true, isUnconfirmed: false)
        var secondAgent = CodexAgentDetail(id: "agent-b", title: "Second", activity: "",
                                           isActive: true, isUnconfirmed: false)
        firstAgent.loopWarning = firstWarning
        secondAgent.loopWarning = secondWarning
        var task = MonitoredTask(id: "parent", provider: .codex, title: "Task", activity: "Working",
                                 isActive: true, progress: nil, progressKind: .none, steps: [],
                                 updatedAt: .distantPast, codexAgents: [secondAgent, firstAgent])
        XCTAssertEqual(task.compactLoopWarning, firstWarning)
        task.codexAgents = [firstAgent, secondAgent]
        XCTAssertEqual(task.compactLoopWarning, firstWarning, "Agent ordering must not change the warning")
        task.loopWarning = taskWarning
        XCTAssertEqual(task.compactLoopWarning, taskWarning, "The task's own warning takes priority")
        task.loopWarning = nil
        task.codexAgents = [secondAgent]
        XCTAssertEqual(task.compactLoopWarning, secondWarning)
        task.codexAgents = []
        XCTAssertNil(task.compactLoopWarning)
    }

    #if DEBUG
    @MainActor
    func testCompactHeightAndOrdinaryContentStayVisibleAsTasksChange() throws {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        guard screen.visibleFrame.width >= 372, screen.visibleFrame.height >= 165 else {
            throw XCTSkip("The hosted display is too small for this window check")
        }
        let first = MonitoredTask(id: "fixed-height-codex", provider: .codex,
            title: "Review event loading", activity: "Checking the event source", isActive: true,
            progress: 50, progressKind: .exact,
            steps: [TaskStep(title: "Inspect the event source", status: .done),
                    TaskStep(title: "Check data processing", status: .active),
                    TaskStep(title: "Compare results", status: .pending)],
            updatedAt: .distantPast, codexAgentCount: 2)
        XCTAssertNotNil(first.compactProgressLabel)
        XCTAssertNil(first.compactExtraAgentStepLabel)
        var withExtraStep = first
        withExtraStep.progressBasis = .task
        XCTAssertNotNil(withExtraStep.compactExtraAgentStepLabel)
        var withWarning = first
        withWarning.loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
        var withExtraStepWarning = withExtraStep
        withExtraStepWarning.loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
        var warningAgent = CodexAgentDetail(id: "agent-a", title: "Synthetic assistant",
                                             activity: "Checking details", isActive: true, isUnconfirmed: false)
        warningAgent.loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
        var withAgentWarning = first
        withAgentWarning.codexAgents = [warningAgent]
        let second = MonitoredTask(id: "fixed-height-claude", provider: .claude,
            title: "Review access settings", activity: "Checking permissions", isActive: true,
            progress: nil, progressKind: .none, steps: [], updatedAt: .distantPast)
        let third = MonitoredTask(id: "fixed-height-codex-2", provider: .codex,
            title: "Review application layout", activity: "Checking alignment", isActive: true,
            progress: nil, progressKind: .none, steps: [], updatedAt: .distantPast)
        let store = TaskStore(previewTasks: [])
        store.isCompact = true
        var dotsFrame: CGRect?
        var warningLayout: (CGRect, CGRect)?
        let observer: (CGRect) -> Void = { dotsFrame = $0 }
        let warningObserver: (CGRect, CGRect) -> Void = { warningLayout = ($0, $1) }
        let host = NSHostingView(rootView: RootView().environmentObject(store)
            .environment(\.compactDotsFrameObserver, observer)
            .environment(\.compactWarningLayoutObserver, warningObserver))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 372, height: 165),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        let originalFrame = window.frame

        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        var baselineDots: CGRect?
        for tasks in [[], [first], [first, second], [withExtraStep, second], [withWarning, second],
                      [withAgentWarning, second], [withExtraStepWarning, second], [first, second, third], [first], []] {
            store.testReplacePreviewTasks(tasks)
            RunLoop.current.run(until: Date().addingTimeInterval(0.7))
            XCTAssertEqual(window.frame.height, 165, accuracy: 0.5)
            XCTAssertEqual(window.frame.origin.x, originalFrame.origin.x, accuracy: 0.5)
            XCTAssertEqual(window.frame.origin.y, originalFrame.origin.y, accuracy: 0.5)
            let scroll = try XCTUnwrap(descendants(host).compactMap { $0 as? NSScrollView }.first)
            let document = try XCTUnwrap(scroll.documentView)
            XCTAssertLessThanOrEqual(document.bounds.height, scroll.contentView.bounds.height + 1,
                                     "Ordinary compact content must fit without vertical scrolling")
            if tasks.count > 1 {
                let dots = try XCTUnwrap(dotsFrame)
                XCTAssertGreaterThanOrEqual(dots.minY, 0)
                XCTAssertLessThanOrEqual(dots.maxY, host.bounds.height + 1)
                if let baselineDots {
                    XCTAssertEqual(dots.minY, baselineDots.minY, accuracy: 0.5,
                                   "The task dots must not move when content or task count changes")
                } else {
                    baselineDots = dots
                }
                XCTAssertEqual(store.compactDots.count, tasks.count)
            }
            if !tasks.isEmpty {
                let selected = store.compactTasks[store.compactSelectedIndex]
                let detail = selected.compactLoopWarning?.description ?? selected.displayedActivity
                let fields = descendants(host).compactMap { $0 as? TruncatingTextField }
                let title = try XCTUnwrap(fields.first { $0.stringValue == selected.title })
                let detailField = try XCTUnwrap(fields.first { $0.stringValue == detail })
                XCTAssertGreaterThanOrEqual(title.visibleRect.height, title.bounds.height - 1,
                                            "The task title must remain fully visible")
                XCTAssertGreaterThanOrEqual(detailField.visibleRect.height, detailField.bounds.height - 1,
                                            "The action or warning must remain fully visible")
                if selected.compactLoopWarning == nil {
                    let titleFont = try XCTUnwrap(title.font)
                    let actionFont = try XCTUnwrap(detailField.font)
                    XCTAssertEqual(titleFont.pointSize - actionFont.pointSize,
                                   2, accuracy: 0.01, "The title must be two points larger than the action")
                }
                if selected.id == first.id && selected.compactExtraAgentStepLabel == nil {
                    let progressLabel = try XCTUnwrap(selected.compactProgressLabel)
                    let progress = try XCTUnwrap(fields.first { $0.stringValue == progressLabel })
                    XCTAssertEqual(try XCTUnwrap(progress.font).pointSize, try XCTUnwrap(title.font).pointSize,
                                   accuracy: 0.01, "Task and step labels must retain equal font sizes")
                }
                if let warning = selected.compactLoopWarning {
                    XCTAssertFalse(fields.contains { $0.stringValue == selected.displayedActivity },
                                   "A loop warning must replace the action")
                    XCTAssertEqual(detailField.fullText, warning.description,
                                   "The complete warning must remain available for the hover hint")
                    host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(detailField.accessibilityHelp(), warning.description,
                                   "The truncated warning must expose its complete text")
                    XCTAssertEqual(detailField.maximumNumberOfLines, 1)
                    XCTAssertEqual(detailField.lineBreakMode, .byTruncatingTail)
                    XCTAssertFalse(descendants(host).compactMap { $0 as? NSButton }.contains { $0.title == "Hide" },
                                   "The compact loop warning must not show a hide button")
                    let indicator = try XCTUnwrap(warningLayout).0
                    XCTAssertEqual(indicator.width, 16, accuracy: 0.5)
                    XCTAssertEqual(indicator.height, 16, accuracy: 0.5)
                    var afterWarning = store.tasks
                    let changed = try XCTUnwrap(afterWarning.firstIndex { $0.id == selected.id })
                    afterWarning[changed].loopWarning = nil
                    if let agents = afterWarning[changed].codexAgents {
                        for index in agents.indices { afterWarning[changed].codexAgents?[index].loopWarning = nil }
                    }
                    store.testReplacePreviewTasks(afterWarning)
                    RunLoop.current.run(until: Date().addingTimeInterval(0.7))
                    XCTAssertTrue(descendants(host).compactMap { $0 as? TruncatingTextField }
                        .contains { $0.stringValue == selected.displayedActivity },
                        "The action must return after the loop warning clears")
                    let restoredDots = try XCTUnwrap(dotsFrame)
                    XCTAssertEqual(restoredDots.minY, baselineDots?.minY ?? restoredDots.minY, accuracy: 0.5)
                }
            }
        }

        store.testSetExternalAvailability(previous: [withExtraStep, second], unavailable: [.kimi])
        RunLoop.current.run(until: Date().addingTimeInterval(0.7))
        host.layoutSubtreeIfNeeded()
        let source = store.compactUnavailableMessage
        XCTAssertFalse(source.isEmpty)
        let sourceField = try XCTUnwrap(descendants(host).compactMap { $0 as? TruncatingTextField }
            .first { $0.stringValue == source })
        XCTAssertEqual(sourceField.maximumNumberOfLines, 1)
        XCTAssertFalse(descendants(host).compactMap { $0 as? NSButton }.contains { $0.title == "Hide" })
        let sourceIndicator = try XCTUnwrap(warningLayout).0
        XCTAssertEqual(sourceIndicator.width, 16, accuracy: 0.5)
        XCTAssertEqual(sourceIndicator.height, 16, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(dotsFrame).minY, try XCTUnwrap(baselineDots).minY, accuracy: 0.5)
        let sourceScroll = try XCTUnwrap(descendants(host).compactMap { $0 as? NSScrollView }.first)
        let sourceDocument = try XCTUnwrap(sourceScroll.documentView)
        XCTAssertLessThanOrEqual(sourceDocument.bounds.height, sourceScroll.contentView.bounds.height + 1,
                                 "A source warning with a two-line step must fit without scrolling")
    }
    #endif

    @MainActor
    func testNativeCompactGrowthNearBottomRemainsVisible() throws {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let visible = screen.visibleFrame
        guard visible.width >= 372, visible.height >= 400 else {
            throw XCTSkip("The hosted display is too small for this window check")
        }
        let store = TaskStore.loopPreview(unavailableSources: [.claude])
        store.isCompact = true
        store.compactIndex = 1
        let host = NSHostingView(rootView: RootView().environmentObject(store))
        let origin = NSPoint(x: visible.minX + 20, y: visible.minY + 10)
        let window = NSWindow(contentRect: NSRect(origin: origin, size: NSSize(width: 372, height: 200)),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        window.setFrameOrigin(NSPoint(x: visible.minX + 20, y: visible.minY + 4))
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        let stableHeight = window.frame.height
        XCTAssertEqual(stableHeight, 165, accuracy: 1)
        store.compactIndex = 0
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        XCTAssertEqual(window.frame.height, stableHeight, accuracy: 1,
                       "Switching tasks must not resize the compact window")
        XCTAssertGreaterThanOrEqual(window.frame.minY, visible.minY - 1)
        XCTAssertLessThanOrEqual(window.frame.maxY, visible.maxY + 1)
    }

    @MainActor
    func testTitledWindowHasNoExtraTitleBarArea() {
        _ = NSApplication.shared
        let store = TaskStore.loopPreview(unavailableSources: [.claude])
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
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))

        XCTAssertEqual(window.frame.width, 560, accuracy: 1)
        XCTAssertEqual(window.frame.height, 700, accuracy: 1)

        store.isCompact = true
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        XCTAssertEqual(window.frame.width, 372, accuracy: 1)
        XCTAssertEqual(window.frame.height, host.fittingSize.height, accuracy: 1,
                       "The native window must fit the visible compact content")
    }

    @MainActor
    func testCompactDotsStayPutWhenSwitchingPlanAndNoPlan() throws {
        _ = NSApplication.shared
        let withPlan = MonitoredTask(id: "compact-plan", provider: .codex, title: "Review event loading",
            activity: "Checking the event source", isActive: true, progress: 50, progressKind: .exact,
            steps: [TaskStep(title: "Inspect the source", status: .active),
                    TaskStep(title: "Review the results", status: .pending)], updatedAt: .distantPast,
            progressBasis: .task, codexAgentCount: 3)
        let withoutPlan = MonitoredTask(id: "compact-no-plan", provider: .claude, title: "Review access settings",
            activity: "Checking permissions", isActive: true, progress: nil, progressKind: .none,
            steps: [], updatedAt: .distantPast)
        XCTAssertNotNil(withPlan.compactExtraAgentStepLabel, "The complete step must remain available in a hint")

        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let store = TaskStore(previewTasks: [withPlan, withoutPlan])
            store.isCompact = true
            var dotsFrame: CGRect?
            let observer: (CGRect) -> Void = { dotsFrame = $0 }
            let host = NSHostingView(rootView: RootView().environmentObject(store)
                .environment(\.compactDotsFrameObserver, observer))
            let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 372, height: 260),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.close() }
            RunLoop.current.run(until: Date().addingTimeInterval(1.2))
            let originalWindow = window.frame
            let originalDots = try XCTUnwrap(dotsFrame)
            XCTAssertEqual(store.compactDots.count, 2)

            for selection in [1, 0] {
                store.selectCompactTask(dot: store.compactDots[selection])
                RunLoop.current.run(until: Date().addingTimeInterval(0.75))
                XCTAssertEqual(store.compactSelectedIndex, selection)
                XCTAssertEqual(window.frame.height, originalWindow.height, accuracy: 0.5)
                XCTAssertEqual(window.frame.maxY, originalWindow.maxY, accuracy: 0.5)
                let currentDots = try XCTUnwrap(dotsFrame)
                XCTAssertEqual(currentDots.minY, originalDots.minY, accuracy: 0.5,
                               "The dots must remain at the same height across tasks")
                XCTAssertEqual(currentDots.height, originalDots.height, accuracy: 0.5)
            }
        }
    }

    @MainActor
    func testCompactWindowKeepsSizeAndTopEdgeWhenSwitchingTasks() throws {
        _ = NSApplication.shared
        let store = TaskStore.loopPreview(unavailableSources: [.claude])
        store.isCompact = true
        let host = NSHostingView(rootView: RootView().environmentObject(store))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 372, height: 260),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))

        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let title = try XCTUnwrap(descendants(host).compactMap { $0 as? TruncatingTextField }
            .first { $0.stringValue == store.tasks[0].title })
        let titleFont = try XCTUnwrap(title.font)
        XCTAssertEqual(titleFont.pointSize, 13.5, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(title.bounds.height, title.intrinsicContentSize.height - 1)
        let warningHeight = window.frame.height
        let top = window.frame.maxY
        let right = window.frame.maxX
        XCTAssertEqual(warningHeight, 165, accuracy: 1)

        store.compactIndex = 1
        RunLoop.current.run(until: Date().addingTimeInterval(0.75))
        XCTAssertEqual(window.frame.height, warningHeight, accuracy: 1,
                       "Switching to a shorter task must not resize the window")
        XCTAssertEqual(window.frame.maxY, top, accuracy: 1)
        XCTAssertEqual(window.frame.maxX, right, accuracy: 1)
        let nextTitle = try XCTUnwrap(descendants(host).compactMap { $0 as? TruncatingTextField }
            .first { $0.stringValue == store.tasks[1].title })
        XCTAssertEqual(try XCTUnwrap(nextTitle.font).pointSize, titleFont.pointSize, accuracy: 0.01)
        let titleRect = host.convert(nextTitle.bounds, from: nextTitle)
        XCTAssertTrue(host.bounds.insetBy(dx: 0, dy: -1).contains(titleRect), "The task title must remain visible after resizing")

        window.setFrameOrigin(NSPoint(x: 120, y: 200))
        let movedTop = window.frame.maxY
        let movedRight = window.frame.maxX
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        store.compactIndex = 0
        RunLoop.current.run(until: Date().addingTimeInterval(0.75))
        XCTAssertEqual(window.frame.height, warningHeight, accuracy: 1)
        XCTAssertEqual(window.frame.maxY, movedTop, accuracy: 1, "Resizing must preserve the top edge after a manual move")
        XCTAssertEqual(window.frame.maxX, movedRight, accuracy: 1)

        #if DEBUG
        var refreshed = store.tasks
        refreshed[0].loopWarning = nil
        store.testReplacePreviewTasks(refreshed)
        RunLoop.current.run(until: Date().addingTimeInterval(0.75))
        XCTAssertEqual(window.frame.height, warningHeight, accuracy: 1,
                       "Updates to the same visible tasks must not shrink the window")
        #endif
        XCTAssertFalse(descendants(host).compactMap { $0 as? NSScrollView }.isEmpty,
                       "The content remains scrollable when it exceeds the visible screen")
    }
}
