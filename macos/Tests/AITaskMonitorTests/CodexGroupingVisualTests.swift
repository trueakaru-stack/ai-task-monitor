import AppKit
import CoreGraphics
import Darwin
import SwiftUI
import XCTest
@testable import AITaskMonitor

private struct SyntheticAgentTaskCard: View {
    @EnvironmentObject private var store: TaskStore

    var body: some View {
        if let task = store.tasks.first {
            TaskCardView(task: task, showProvider: false)
        }
    }
}

final class CodexGroupingVisualTests: XCTestCase {
    @MainActor
    func testAgentCountFollowsConfirmedStepAndPause() {
        defer { AppLanguage.previewOverride = nil }
        AppLanguage.previewOverride = .ru
        var task = MonitoredTask(id: "synthetic", provider: .codex, title: "Задача", activity: "",
            isActive: true, progress: 50, progressKind: .exact,
            steps: [TaskStep(title: "Первый", status: .done), TaskStep(title: "Второй", status: .active),
                    TaskStep(title: "Третий", status: .pending)], updatedAt: .distantPast,
            progressBasis: .steps, codexAgentCount: 3, codexAgentsUnconfirmed: true)
        XCTAssertEqual(task.activeAgentPlanStepIndex, 1)
        XCTAssertFalse(task.codexAgentCountAtTitle)
        XCTAssertEqual(task.compactProgressLabel, "Этап 2 из 3 (3 агента)")
        XCTAssertNil(task.compactExtraAgentStepLabel)
        XCTAssertEqual(task.codexAgentCountLabel, "(3 агента)")
        XCTAssertEqual(task.codexAgentWorkingLabel, "Работают 3 агента")
        task.codexAgentCountUnconfirmed = true
        XCTAssertEqual(task.codexAgentCountLabel, "(3 агента)")
        task.codexAgentsUnconfirmed = false
        XCTAssertEqual(task.codexAgentCountLabel, "(3 агента)")
        task.codexAgentCountUnconfirmed = false
        task.codexAgentsUnconfirmed = true

        task.progressBasis = .task
        XCTAssertEqual(task.compactProgressLabel, "50% (3 агента)")
        XCTAssertEqual(task.compactExtraAgentStepLabel, "Этап 2 из 3 (3 агента)")
        task.steps[1].status = .done
        XCTAssertTrue(task.codexAgentCountAtTitle)
        XCTAssertNil(task.compactAgentStepLabel)
        task.steps[2].status = .active
        XCTAssertFalse(task.codexAgentCountAtTitle)
        XCTAssertEqual(task.activeAgentPlanStepIndex, 2)
        task.planConfirmed = false
        XCTAssertTrue(task.codexAgentCountAtTitle)
        task.planConfirmed = true
        task.steps[1].status = .active
        XCTAssertTrue(task.codexAgentCountAtTitle)
        task.steps[1].status = .done
        task.isUnconfirmed = true
        XCTAssertTrue(task.codexAgentCountAtTitle)
        task.isUnconfirmed = false
        task.codexAgentCount = 0
        XCTAssertNil(task.codexAgentCountLabel)
        XCTAssertNil(task.compactAgentStepLabel)
        AppLanguage.previewOverride = .en
        task.codexAgentCount = 1
        task.progressBasis = .steps
        XCTAssertEqual(task.compactProgressLabel, "Step 3 of 3 (1 agent)")
        XCTAssertEqual(task.codexAgentWorkingLabel, "1 agent working")
        task.codexAgentCount = 2
        XCTAssertEqual(task.compactProgressLabel, "Step 3 of 3 (2 agents)")
        task.progressBasis = .task
        XCTAssertEqual(task.compactProgressLabel, "50% (2 agents)")
        XCTAssertEqual(task.compactExtraAgentStepLabel, "Step 3 of 3 (2 agents)")
        AppLanguage.previewOverride = .ru
        task.codexAgentCount = 21
        XCTAssertEqual(task.codexAgentWorkingLabel, "Работает 21 агент")
        task.codexAgentCount = 11
        XCTAssertEqual(task.codexAgentWorkingLabel, "Работают 11 агентов")
    }

    #if DEBUG
    @MainActor
    func testExpandedAgentsFollowStepAndReturnToTitleWhenPlanCannotBeConfirmed() throws {
        let root = try claudeSyntheticDirectory(prefix: "aitm-agent-placement-")
        let agent = CodexAgentDetail(id: "agent", title: "Synthetic assistant", activity: "Last action",
                                     isActive: false, isUnconfirmed: true)
        var task = MonitoredTask(id: "synthetic", provider: .codex, title: "Task", activity: "",
            isActive: true, progress: nil, progressKind: .none,
            steps: [TaskStep(id: "first", title: "First", status: .done),
                    TaskStep(id: "second", title: "Second", status: .active),
                    TaskStep(id: "third", title: "Third", status: .pending)],
            updatedAt: .distantPast, codexAgentCount: 1, codexAgentsUnconfirmed: true, codexAgents: [agent])
        let store = TaskStore(codexReader: CodexTaskReader(codexHome: root.appendingPathComponent("missing-codex")),
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("missing-claude")),
                              previewTasks: [task])
        func placement() throws -> CodexAgentListPlacement {
            let current = try XCTUnwrap(store.tasks.first)
            return CodexAgentListPlacement(task: current, expanded: store.isCodexGroupExpanded(current.id))
        }
        XCTAssertEqual(try placement(), .hidden)
        store.toggleCodexGroup(task.id)
        XCTAssertEqual(try placement(), .step("second"))
        task.steps[1].status = .done
        task.steps[2].status = .active
        store.testReplacePreviewTasks([task])
        XCTAssertTrue(store.isCodexGroupExpanded(task.id))
        XCTAssertEqual(try placement(), .step("third"))
        task.steps[2].status = .pending
        store.testReplacePreviewTasks([task])
        XCTAssertEqual(try placement(), .title)
        task.steps[2].status = .active
        task.planConfirmed = false
        store.testReplacePreviewTasks([task])
        XCTAssertEqual(try placement(), .title)
        task.planConfirmed = true
        task.isUnconfirmed = true
        store.testReplacePreviewTasks([task])
        XCTAssertEqual(try placement(), .title)
        XCTAssertEqual(store.tasks.first?.codexAgentCountLabel, task.codexAgentCountLabel)
        task.isUnconfirmed = false
        task.steps[1].status = .active
        store.testReplacePreviewTasks([task])
        XCTAssertEqual(try placement(), .title, "Multiple active steps cannot establish a placement")
        task.steps[1].status = .done
        store.testReplacePreviewTasks([task])
        XCTAssertEqual(try placement(), .step("third"))
        store.toggleCodexGroup(task.id)
        XCTAssertEqual(try placement(), .hidden)
        XCTAssertEqual(CodexAgentList.expandedHeight(for: [agent]), 28)
        XCTAssertEqual(CodexAgentList.expandedHeight(for: Array(repeating: agent, count: 3)), 78)
        XCTAssertEqual(CodexAgentList.expandedHeight(for: Array(repeating: agent, count: 100)), 192)
        var withWarning = agent
        withWarning.loopWarning = LoopWarning(threshold: 5, windowMinutes: 10)
        XCTAssertEqual(CodexAgentList.expandedHeight(for: [withWarning]), 28)
    }

    @MainActor
    func testLongStepAndAgentDisclosureShareOneLine() throws {
        guard ProcessInfo.processInfo.environment["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw XCTSkip("Requires the isolated hosted runner")
        }
        let root = try claudeSyntheticDirectory(prefix: "aitm-agent-step-line-")
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let title = String(repeating: "A long step title for layout inspection ", count: 5)
        let agent = CodexAgentDetail(id: "agent", title: "Assistant", activity: "Observed action",
                                     isActive: false, isUnconfirmed: true)
        let task = MonitoredTask(id: "synthetic", provider: .codex, title: "Task", activity: "Checking the snapshot",
            isActive: true, progress: nil, progressKind: .none,
            steps: [TaskStep(id: "done", title: "Completed step", status: .done),
                    TaskStep(id: "active", title: title, status: .active),
                    TaskStep(id: "pending", title: "Pending step", status: .pending)], updatedAt: .distantPast,
            codexAgentCount: 1, codexAgents: [agent])
        let store = TaskStore(codexReader: CodexTaskReader(codexHome: root.appendingPathComponent("missing-codex")),
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("missing-claude")),
                              previewTasks: [task])
        NSApplication.shared.setActivationPolicy(.prohibited)
        let size = NSSize(width: 360, height: 400)
        var measured: (title: CGRect, disclosure: CGRect)?
        var rows: [String: (title: CGRect, mark: CGRect)] = [:]
        var activityFrames: (indicator: CGRect, title: CGRect)?
        let observe: (CGRect, CGRect) -> Void = { title, disclosure in measured = (title, disclosure) }
        let observeRow: (String, CGRect, CGRect) -> Void = { id, title, mark in rows[id] = (title, mark) }
        let observeActivity: (CGRect, CGRect) -> Void = { indicator, title in activityFrames = (indicator, title) }
        let hosting = NSHostingView(rootView: SyntheticAgentTaskCard().environmentObject(store)
            .environment(\.codexAgentStepLayoutObserver, observe)
            .environment(\.codexStepRowLayoutObserver, observeRow)
            .environment(\.activityStatusLayoutObserver, observeActivity))
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        defer { window.close() }
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        func findField(_ text: String, in view: NSView) -> TruncatingTextField? {
            if let field = view as? TruncatingTextField, field.stringValue == text { return field }
            return view.subviews.lazy.compactMap { findField(text, in: $0) }.first
        }
        let frames = try XCTUnwrap(measured, "The rendered row must report both element bounds")
        let field = try XCTUnwrap(findField(title, in: hosting))
        let font = try XCTUnwrap(field.font)
        XCTAssertEqual(font.pointSize, 14, accuracy: 0.01)
        XCTAssertEqual(font.fontName, NSFont.systemFont(ofSize: 14, weight: .semibold).fontName)
        XCTAssertEqual(frames.title.midY, frames.disclosure.midY, accuracy: 2)
        XCTAssertGreaterThanOrEqual(frames.disclosure.minX, frames.title.maxX)
        XCTAssertLessThan(frames.title.width, measuredTaskLabelWidth(title, font: font))
        XCTAssertEqual(field.accessibilityHelp(), title)
        for appearance: NSAppearance.Name in [.aqua, .darkAqua] {
            window.appearance = NSAppearance(named: appearance)
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            hosting.layoutSubtreeIfNeeded()
            let activity = try XCTUnwrap(activityFrames, "The activity row must report its indicator and text")
            XCTAssertEqual(activity.indicator.width, 16, accuracy: 0.5)
            XCTAssertEqual(activity.indicator.height, 16, accuracy: 0.5)
            XCTAssertEqual(activity.title.minX - activity.indicator.minX, 24, accuracy: 0.5)
            for (id, step) in [("done", "Completed step"), ("active", title), ("pending", "Pending step")] {
                let rendered = try XCTUnwrap(findField(step, in: hosting))
                let renderedFont = try XCTUnwrap(rendered.font)
                XCTAssertEqual(renderedFont.pointSize, 14, accuracy: 0.01)
                XCTAssertEqual(renderedFont.fontName, NSFont.systemFont(ofSize: 14, weight: .semibold).fontName)
                let row = try XCTUnwrap(rows[id], "The hosted row must report the marker and title")
                let fieldInset = max(0, (row.title.height - rendered.bounds.height) / 2)
                let glyphCenter = row.title.minY + fieldInset + rendered.alignmentRectInsets.top +
                    rendered.firstBaselineOffsetFromTop - renderedFont.capHeight / 2
                XCTAssertEqual(row.mark.midY, glyphCenter, accuracy: 2,
                               "The marker must be centered on the visible text")
                XCTAssertEqual(row.mark.width, 16, accuracy: 0.5)
                XCTAssertEqual(row.mark.height, 16, accuracy: 0.5)
                XCTAssertEqual(row.mark.minX, activity.indicator.minX, accuracy: 0.5,
                               "The activity and step marker canvases share the same leading edge")
                XCTAssertEqual(row.title.minX, activity.title.minX, accuracy: 0.5,
                               "The activity and step labels share the same text axis")
            }
            XCTAssertEqual(field.accessibilityHelp(), title)
        }
        var shorter = task
        shorter.steps[1].title = "Short step"
        store.testReplacePreviewTasks([shorter])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        XCTAssertNotNil(findField("Short step", in: hosting))
        let shortFrames = try XCTUnwrap(measured)
        XCTAssertEqual(shortFrames.title.midY, shortFrames.disclosure.midY, accuracy: 2)
        XCTAssertEqual(shortFrames.disclosure.maxX, frames.disclosure.maxX, accuracy: 1,
                       "The disclosure stays at the right edge even for a short step")

        store.toggleCodexGroup(task.id)
        for appearance: NSAppearance.Name in [.aqua, .darkAqua] {
            window.appearance = NSAppearance(named: appearance)
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            hosting.layoutSubtreeIfNeeded()
            let active = try XCTUnwrap(findField("Short step", in: hosting))
            let assistant = try XCTUnwrap(findField("Assistant", in: hosting))
            let next = try XCTUnwrap(findField("Pending step", in: hosting))
            let activeFrame = active.convert(active.bounds, to: hosting)
            let assistantFrame = assistant.convert(assistant.bounds, to: hosting)
            let nextFrame = next.convert(next.bounds, to: hosting)
            let before: CGFloat
            let after: CGFloat
            if hosting.isFlipped {
                before = assistantFrame.minY - activeFrame.maxY
                after = nextFrame.minY - assistantFrame.maxY
            } else {
                before = activeFrame.minY - assistantFrame.maxY
                after = assistantFrame.minY - nextFrame.maxY
            }
            XCTAssertEqual(before, 9, accuracy: 2, "Agents stay close to their active step")
            XCTAssertEqual(after, 12, accuracy: 2, "The next step has the larger separation")
            XCTAssertGreaterThan(after, before)
        }
    }

    @MainActor
    func testExpandedAgentsSharePlanScrollerAndCanReachTheEnd() throws {
        guard ProcessInfo.processInfo.environment["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw XCTSkip("Requires the isolated hosted runner")
        }
        let root = try claudeSyntheticDirectory(prefix: "aitm-agent-scroll-")
        let longName = "Assistant 12 " + String(repeating: "with a long name ", count: 8)
        let longAction = "Last action 12 " + String(repeating: "very long observed detail ", count: 12)
        let agents = (1...12).map { number in
            CodexAgentDetail(id: "agent-\(number)", title: number == 12 ? longName : "Assistant \(number)",
                             activity: number == 12 ? longAction : "Last action \(number)",
                             isActive: false, isUnconfirmed: true)
        }
        let task = MonitoredTask(id: "synthetic", provider: .codex, title: "Task", activity: "Checking the snapshot",
            isActive: true, progress: nil, progressKind: .none,
            steps: [TaskStep(id: "first", title: "First", status: .done),
                    TaskStep(id: "active", title: "Active", status: .active)],
            updatedAt: .distantPast, codexAgentCount: agents.count, codexAgentsUnconfirmed: true, codexAgents: agents)
        let store = TaskStore(codexReader: CodexTaskReader(codexHome: root.appendingPathComponent("missing-codex")),
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("missing-claude")),
                              previewTasks: [task])
        store.toggleCodexGroup(task.id)
        NSApplication.shared.setActivationPolicy(.prohibited)
        let size = NSSize(width: 520, height: 600)
        let hosting = NSHostingView(rootView: SyntheticAgentTaskCard().environmentObject(store))
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        defer { window.close() }
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        func scrollViews(in view: NSView) -> [NSScrollView] {
            ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap { scrollViews(in: $0) }
        }
        func findField(_ text: String, in view: NSView) -> TruncatingTextField? {
            if let field = view as? TruncatingTextField, field.stringValue == text { return field }
            return view.subviews.lazy.compactMap { findField(text, in: $0) }.first
        }
        func lastAgentIsVisible(in scroll: NSScrollView) -> Bool {
            guard let document = scroll.documentView, let label = findField(longName, in: document) else { return false }
            let visible = scroll.contentView.convert(scroll.contentView.bounds, to: hosting)
            let bounds = label.convert(label.bounds, to: hosting)
            return !bounds.isEmpty && visible.intersection(bounds).height >= bounds.height - 1
        }
        let views = scrollViews(in: hosting)
        XCTAssertEqual(views.count, 1, "The agent rows must share the plan's scroll view")
        let scroll = try XCTUnwrap(views.first)
        let document = try XCTUnwrap(scroll.documentView)
        let firstStep = try XCTUnwrap(findField("First", in: document))
        let stepFont = try XCTUnwrap(firstStep.font)
        XCTAssertEqual(stepFont.pointSize, 14, accuracy: 0.01)
        XCTAssertEqual(stepFont.fontName, NSFont.systemFont(ofSize: 14, weight: .semibold).fontName)
        let clip = scroll.contentView
        let bottom = max(0, document.bounds.height - clip.bounds.height)
        XCTAssertGreaterThan(bottom, 1, "The fixture must exceed the visible plan area")
        let scroller = try XCTUnwrap(scroll.verticalScroller as? OverlayScrollerProbe.PlanScroller)
        XCTAssertEqual(scroll.scrollerStyle, .legacy)
        XCTAssertTrue(scroll.hasVerticalScroller)
        XCTAssertTrue(scroll.autohidesScrollers)
        let topY: CGFloat = document.isFlipped ? 0 : bottom
        let bottomY: CGFloat = document.isFlipped ? bottom : 0
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: topY))
        scroll.reflectScrolledClipView(clip)
        XCTAssertFalse(scroller.isHidden)
        XCTAssertTrue(scroller.isEnabled)
        XCTAssertLessThan(scroller.knobProportion, 1)
        XCTAssertEqual(scroller.doubleValue, 0, accuracy: 0.01, "The thumb must be at the top")
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: bottomY))
        scroll.reflectScrolledClipView(clip)
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(clip.bounds.origin.y, bottomY, accuracy: 1)
        XCTAssertFalse(scroller.isHidden)
        XCTAssertTrue(scroller.isEnabled)
        XCTAssertLessThan(scroller.knobProportion, 1)
        XCTAssertEqual(scroller.doubleValue, 1, accuracy: 0.01, "The thumb must be at the bottom")
        let nativeKnob = scroller.rect(for: .knob)
        let paintedKnob = scroller.paintedKnobRect()
        XCTAssertEqual(paintedKnob.width, 5, accuracy: 0.01)
        XCTAssertEqual(paintedKnob.midX, nativeKnob.midX, accuracy: 0.01)
        XCTAssertEqual(paintedKnob.minY - nativeKnob.minY, 2, accuracy: 0.01)
        XCTAssertEqual(nativeKnob.maxY - paintedKnob.maxY, 2, accuracy: 0.01)
        for (appearanceName, hovering, component) in [(NSAppearance.Name.aqua, false, 179), (.aqua, true, 143),
                                                       (.darkAqua, false, 85), (.darkAqua, true, 116)] {
            let appearance = try XCTUnwrap(NSAppearance(named: appearanceName))
            let color = try XCTUnwrap(OverlayScrollerProbe.PlanScroller.knobColor(appearance: appearance, hovering: hovering)
                .usingColorSpace(.sRGB))
            XCTAssertEqual(color.redComponent, CGFloat(component) / 255, accuracy: 0.001)
            XCTAssertEqual(color.greenComponent, CGFloat(component) / 255, accuracy: 0.001)
            XCTAssertEqual(color.blueComponent, CGFloat(component) / 255, accuracy: 0.001)
        }
        scroller.updateTrackingAreas()
        XCTAssertTrue(scroller.trackingAreas.contains { $0.rect == nativeKnob && $0.options.contains(.mouseEnteredAndExited) },
                      "Hover tracking follows the native thumb")
        let trackingPoint = scroller.convert(NSPoint(x: nativeKnob.midX, y: nativeKnob.midY), to: nil)
        func trackingEvent(_ type: NSEvent.EventType) throws -> NSEvent {
            try XCTUnwrap(NSEvent.enterExitEvent(with: type, location: trackingPoint, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        }
        scroller.mouseEntered(with: try trackingEvent(.mouseEntered))
        XCTAssertTrue(scroller.testKnobHovered)
        scroller.mouseExited(with: try trackingEvent(.mouseExited))
        XCTAssertFalse(scroller.testKnobHovered)
        let middleY = bottom / 2
        func wheelPosition(_ delta: Int32) throws -> CGFloat {
            clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: middleY))
            scroll.reflectScrolledClipView(clip)
            let wheel = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                               wheel1: delta, wheel2: 0, wheel3: 0))
            scroll.scrollWheel(with: try XCTUnwrap(NSEvent(cgEvent: wheel)))
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            return clip.bounds.origin.y
        }
        let firstWheel = try wheelPosition(30), secondWheel = try wheelPosition(-30)
        XCTAssertLessThan((firstWheel - middleY) * (secondWheel - middleY), 0,
                          "The wheel must scroll the plan in both directions")

        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: middleY))
        scroll.reflectScrolledClipView(clip)
        let draggable = scroller.rect(for: .knob)
        XCTAssertGreaterThan(draggable.height, 0)
        let downPoint = scroller.convert(NSPoint(x: draggable.midX, y: draggable.midY), to: nil)
        let dragPoint = scroller.convert(NSPoint(x: draggable.midX, y: draggable.midY + 60), to: nil)
        func mouse(_ type: NSEvent.EventType, _ point: NSPoint, _ number: Int) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: number, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
        }
        let beforeDrag = clip.bounds.origin.y
        NSApp.postEvent(try mouse(.leftMouseUp, dragPoint, 3), atStart: true)
        NSApp.postEvent(try mouse(.leftMouseDragged, dragPoint, 2), atStart: true)
        scroller.mouseDown(with: try mouse(.leftMouseDown, downPoint, 1))
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertGreaterThan(abs(clip.bounds.origin.y - beforeDrag), 0.5, "Dragging the thumb must move the plan")
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: bottomY))
        scroll.reflectScrolledClipView(clip)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertTrue(lastAgentIsVisible(in: scroll), "The last assistant must be visible at the end of the plan")
        let name = try XCTUnwrap(findField(longName, in: document))
        let observed = try XCTUnwrap(findField(tr("Последнее: ", "Last: ") + longAction, in: document))
        let nameFont = try XCTUnwrap(name.font)
        XCTAssertEqual(nameFont.pointSize, 12, accuracy: 0.01)
        XCTAssertEqual(nameFont.fontName, NSFont.systemFont(ofSize: 12, weight: .semibold).fontName)
        let active = try XCTUnwrap(findField("Active", in: document))
        let activeLeftInHost = active.convert(active.bounds, to: hosting).minX
        let taskActivity = try XCTUnwrap(findField("Checking the snapshot", in: hosting))
        func resolved(_ color: NSColor, appearance: NSAppearance) throws -> NSColor {
            var result: NSColor?
            appearance.performAsCurrentDrawingAppearance {
                result = NSColor(cgColor: color.cgColor)?.usingColorSpace(.sRGB)
            }
            return try XCTUnwrap(result)
        }
        for appearanceName: NSAppearance.Name in [.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: appearanceName))
            window.appearance = appearance
            let nameColor = try resolved(XCTUnwrap(name.textColor), appearance: appearance)
            let activeColor = try resolved(XCTUnwrap(active.textColor), appearance: appearance)
            let detailColor = try resolved(XCTUnwrap(observed.textColor), appearance: appearance)
            XCTAssertEqual(nameColor.redComponent, activeColor.redComponent, accuracy: 0.001)
            XCTAssertEqual(nameColor.greenComponent, activeColor.greenComponent, accuracy: 0.001)
            XCTAssertEqual(nameColor.blueComponent, activeColor.blueComponent, accuracy: 0.001)
            XCTAssertEqual(nameColor.alphaComponent, activeColor.alphaComponent, accuracy: 0.001)
            XCTAssertTrue(abs(detailColor.redComponent - nameColor.redComponent) +
                          abs(detailColor.greenComponent - nameColor.greenComponent) +
                          abs(detailColor.blueComponent - nameColor.blueComponent) +
                          abs(detailColor.alphaComponent - nameColor.alphaComponent) > 0.01,
                          "The last-action description remains secondary")
            let activeFrame = active.convert(active.bounds, to: hosting)
            let nameFrame = name.convert(name.bounds, to: hosting)
            let activityFrame = taskActivity.convert(taskActivity.bounds, to: hosting)
            XCTAssertEqual(nameFrame.minX, activeFrame.minX, accuracy: 1,
                           "Agent names align with plan step titles")
            XCTAssertEqual(activityFrame.minX, activeFrame.minX, accuracy: 1,
                           "The task activity aligns with plan step titles")
        }
        let detailFont = try XCTUnwrap(observed.font)
        XCTAssertGreaterThan(stepFont.pointSize, detailFont.pointSize)
        let nameRect = name.convert(name.bounds, to: hosting)
        let observedRect = observed.convert(observed.bounds, to: hosting)
        XCTAssertEqual(nameRect.midY, observedRect.midY, accuracy: 2, "The last record stays on the agent's line")
        XCTAssertGreaterThanOrEqual(observedRect.minX, nameRect.maxX)
        XCTAssertGreaterThan(nameRect.width, 0)
        XCTAssertGreaterThan(observedRect.width, 0)
        XCTAssertLessThan(nameRect.width, measuredTaskLabelWidth(longName, font: nameFont))
        XCTAssertEqual(name.accessibilityHelp(), longName, "The truncated name remains available as a hint")
        XCTAssertLessThan(observedRect.width, measuredTaskLabelWidth(observed.stringValue, font: try XCTUnwrap(observed.font)))
        XCTAssertEqual(observed.accessibilityHelp(), observed.stringValue, "The truncated record remains available as a hint")
        var refreshed = task
        refreshed.steps = task.steps.map { TaskStep(title: $0.title, status: $0.status) }
        XCTAssertNotEqual(refreshed.steps.map(\.id), task.steps.map(\.id))
        store.testReplacePreviewTasks([refreshed])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        let refreshedViews = scrollViews(in: hosting)
        XCTAssertEqual(refreshedViews.count, 1)
        let refreshedScroll = try XCTUnwrap(refreshedViews.first)
        let refreshedDocument = try XCTUnwrap(refreshedScroll.documentView)
        let refreshedClip = refreshedScroll.contentView
        let refreshedBottom = max(0, refreshedDocument.bounds.height - refreshedClip.bounds.height)
        XCTAssertGreaterThan(refreshedBottom, 1)
        let refreshedBottomY: CGFloat = refreshedDocument.isFlipped ? refreshedBottom : 0
        XCTAssertTrue(store.isCodexGroupExpanded(task.id))
        XCTAssertEqual(refreshedClip.bounds.origin.y, refreshedBottomY, accuracy: 1,
                       "Refreshing an equivalent plan must not move the open list away from the bottom")
        XCTAssertTrue(lastAgentIsVisible(in: refreshedScroll), "The last assistant must remain visible after refresh")

        var paused = task
        paused.steps[1].status = .pending
        store.testReplacePreviewTasks([paused])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        let pausedViews = scrollViews(in: hosting)
        XCTAssertEqual(pausedViews.count, 1, "The paused plan and agents must share one scroll view")
        let pausedScroll = try XCTUnwrap(pausedViews.first)
        let pausedDocument = try XCTUnwrap(pausedScroll.documentView)
        let pausedBottom = max(0, pausedDocument.bounds.height - pausedScroll.contentView.bounds.height)
        XCTAssertGreaterThan(pausedBottom, 1, "The expanded paused task must overflow its shared viewport")
        let pausedTopY: CGFloat = pausedDocument.isFlipped ? 0 : pausedBottom
        let pausedBottomY: CGFloat = pausedDocument.isFlipped ? pausedBottom : 0
        pausedScroll.contentView.scroll(to: NSPoint(x: 0, y: pausedTopY))
        pausedScroll.reflectScrolledClipView(pausedScroll.contentView)
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        hosting.layoutSubtreeIfNeeded()
        let titleAgent = try XCTUnwrap(findField("Assistant 1", in: hosting))
        XCTAssertTrue(titleAgent.enclosingScrollView === pausedScroll)
        let titleAgentX = titleAgent.convert(titleAgent.bounds, to: hosting).minX
        let titleActivity = try XCTUnwrap(findField("Checking the snapshot", in: hosting))
        pausedScroll.contentView.scroll(to: NSPoint(x: 0, y: pausedBottomY))
        pausedScroll.reflectScrolledClipView(pausedScroll.contentView)
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        hosting.layoutSubtreeIfNeeded()
        let pausedStep = try XCTUnwrap(findField("First", in: hosting))
        XCTAssertEqual(pausedStep.convert(pausedStep.bounds, to: hosting).minX,
                       activeLeftInHost, accuracy: 1,
                        "The plan's left edge stays fixed during the pause")
        XCTAssertEqual(titleAgentX,
                       pausedStep.convert(pausedStep.bounds, to: hosting).minX, accuracy: 1,
                       "Without an active step, agent names keep the same grid")
        XCTAssertEqual(titleActivity.convert(titleActivity.bounds, to: hosting).minX,
                       pausedStep.convert(pausedStep.bounds, to: hosting).minX, accuracy: 1)
        XCTAssertTrue(pausedStep.enclosingScrollView === pausedScroll)
        let pausedScroller = try XCTUnwrap(pausedScroll.verticalScroller as? OverlayScrollerProbe.PlanScroller)
        XCTAssertTrue(pausedScroller.isEnabled)
        XCTAssertLessThan(pausedScroller.knobProportion, 1)

        let pausedBeforeRefresh = pausedScroll.contentView.bounds.origin.y
        let settledBottom = max(0, pausedDocument.bounds.height - pausedScroll.contentView.bounds.height)
        let settledBottomY: CGFloat = pausedDocument.isFlipped ? settledBottom : 0
        XCTAssertEqual(pausedBeforeRefresh, settledBottomY, accuracy: 1, "The paused viewport reaches its settled bottom")
        XCTAssertEqual(pausedScroller.doubleValue, 1, accuracy: 0.01)
        store.testReplacePreviewTasks([paused])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        let pausedRefreshed = try XCTUnwrap(scrollViews(in: hosting).first)
        XCTAssertEqual(pausedRefreshed.contentView.bounds.origin.y, pausedBeforeRefresh, accuracy: 1,
                       "Refreshing a paused plan must preserve its observed scroll position")
        store.testReplacePreviewTasks([task])
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(scrollViews(in: hosting).count, 1, "Resuming the active step must keep a shared viewport")

        let longScroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 160, height: 120))
        longScroll.scrollerStyle = .legacy
        let minimumScroller = OverlayScrollerProbe.PlanScroller(frame: .zero)
        longScroll.verticalScroller = minimumScroller
        longScroll.hasVerticalScroller = true
        longScroll.autohidesScrollers = true
        longScroll.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 140, height: 10_000))
        let longWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 160, height: 120),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
        longWindow.isReleasedWhenClosed = false
        longWindow.contentView = longScroll
        longWindow.orderFrontRegardless()
        defer { longWindow.close() }
        longScroll.layoutSubtreeIfNeeded()
        longScroll.reflectScrolledClipView(longScroll.contentView)
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        longScroll.layoutSubtreeIfNeeded()
        let minimumKnob = minimumScroller.rect(for: .knob)
        XCTAssertGreaterThanOrEqual(minimumKnob.height, 31.5, "The thumb's interactive height is at least 32 points")
        XCTAssertGreaterThanOrEqual(minimumScroller.paintedKnobRect().height, 27.5,
                                    "The two-point end margins preserve the 32-point minimum")

        let otherTasks = (1...8).map { number in
            MonitoredTask(id: "other-\(number)", provider: .codex, title: "Other task \(number)",
                          activity: "", isActive: true, progress: nil, progressKind: .none,
                          steps: [], updatedAt: .distantPast)
        }
        let listStore = TaskStore(codexReader: CodexTaskReader(codexHome: root.appendingPathComponent("missing-codex")),
                                  claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("missing-claude")),
                                  previewTasks: [task] + otherTasks)
        listStore.toggleCodexGroup(task.id)
        let listSize = NSSize(width: 560, height: 700)
        let listHost = NSHostingView(rootView: RootView().environmentObject(listStore))
        listHost.frame = NSRect(origin: .zero, size: listSize)
        let listWindow = NSWindow(contentRect: NSRect(origin: .zero, size: listSize), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
        listWindow.isReleasedWhenClosed = false
        listWindow.contentView = listHost
        listWindow.orderFrontRegardless()
        defer { listWindow.close() }
        listHost.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        listHost.layoutSubtreeIfNeeded()
        let taskList = try XCTUnwrap(SnapshotRenderer.taskListScroller(in: listHost))
        let nestedStep = try XCTUnwrap(findField("Active", in: listHost))
        let nestedPlan = try XCTUnwrap(nestedStep.enclosingScrollView)
        XCTAssertFalse(taskList === nestedPlan, "The screenshot must not select the plan scrollbar")
        XCTAssertTrue(nestedPlan.isDescendant(of: taskList), "The plan must be inside the selected task list")
        let taskDocument = try XCTUnwrap(taskList.documentView)
        let taskBottom = taskDocument.bounds.height - taskList.contentView.bounds.height
        XCTAssertGreaterThan(taskBottom, 1, "The task list fixture must overflow")
        let originalPlanPosition = nestedPlan.contentView.bounds.origin.y
        let targetY: CGFloat = taskDocument.isFlipped ? taskBottom : 0
        taskList.contentView.scroll(to: NSPoint(x: taskList.contentView.bounds.origin.x, y: targetY))
        taskList.reflectScrolledClipView(taskList.contentView)
        XCTAssertEqual(taskList.contentView.bounds.origin.y, targetY, accuracy: 1)
        XCTAssertEqual(nestedPlan.contentView.bounds.origin.y, originalPlanPosition, accuracy: 1,
                       "Scrolling the task list must not move the nested plan")
    }
    @MainActor
    func testPausedPlanAndAgentsShareOneScrollableViewport() throws {
        guard ProcessInfo.processInfo.environment["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw XCTSkip("Requires the isolated hosted runner")
        }
        let root = try claudeSyntheticDirectory(prefix: "aitm-paused-plan-scroll-")
        let agents = (1...12).map { number in
            CodexAgentDetail(id: "agent-\(number)", title: "Assistant \(number)",
                             activity: "Checking item \(number)", isActive: true, isUnconfirmed: false)
        }
        var paused = MonitoredTask(id: "paused", provider: .codex, title: "Review events", activity: "Checking data",
            isActive: true, progress: 33, progressKind: .exact,
            steps: (1...9).map { number in
                TaskStep(id: "step-\(number)", title: "Step \(number)", status: number < 4 ? .done : .pending)
            }, updatedAt: .distantPast, codexAgentCount: agents.count, codexAgents: agents)
        let store = TaskStore(codexReader: CodexTaskReader(codexHome: root.appendingPathComponent("missing-codex")),
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("missing-claude")),
                              previewTasks: [paused])
        store.toggleCodexGroup(paused.id)
        NSApplication.shared.setActivationPolicy(.prohibited)
        let size = NSSize(width: 520, height: 600)
        let hosting = NSHostingView(rootView: SyntheticAgentTaskCard().environmentObject(store))
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        defer { window.close() }
        window.orderFrontRegardless()
        func settle() {
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            hosting.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
        }
        func scrollViews(in view: NSView) -> [NSScrollView] {
            ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap { scrollViews(in: $0) }
        }
        func findField(_ text: String, in view: NSView) -> TruncatingTextField? {
            if let field = view as? TruncatingTextField, field.stringValue == text { return field }
            return view.subviews.lazy.compactMap { findField(text, in: $0) }.first
        }
        func visibleHeight(_ field: NSView, in scroll: NSScrollView) -> CGFloat {
            let viewport = scroll.contentView.convert(scroll.contentView.bounds, to: hosting)
            return viewport.intersection(field.convert(field.bounds, to: hosting)).height
        }
        func dragToEnd(_ target: NSScrollView, fieldName: String, label: String) throws {
            let targetDocument = try XCTUnwrap(target.documentView)
            let targetClip = target.contentView
            let scroller = try XCTUnwrap(target.verticalScroller)
            let extent = max(0, targetDocument.bounds.height - targetClip.bounds.height)
            targetClip.scroll(to: NSPoint(x: 0, y: targetDocument.isFlipped ? 0 : extent))
            target.reflectScrolledClipView(targetClip)
            settle()
            let knob = scroller.rect(for: .knob)
            let slot = scroller.rect(for: .knobSlot)
            XCTAssertGreaterThan(knob.height, 0)
            let towardMaximum = abs(knob.midY - slot.minY) < abs(knob.midY - slot.maxY)
            let targetY = towardMaximum ? slot.maxY - knob.height / 2 : slot.minY + knob.height / 2
            let downPoint = scroller.convert(NSPoint(x: knob.midX, y: knob.midY), to: nil)
            let dragPoint = scroller.convert(NSPoint(x: knob.midX, y: targetY), to: nil)
            func mouse(_ type: NSEvent.EventType, _ point: NSPoint, _ number: Int) throws -> NSEvent {
                try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: number, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            }
            NSApp.postEvent(try mouse(.leftMouseUp, dragPoint, 3), atStart: true)
            NSApp.postEvent(try mouse(.leftMouseDragged, dragPoint, 2), atStart: true)
            scroller.mouseDown(with: try mouse(.leftMouseDown, downPoint, 1))
            settle()
            let actualEnd = max(0, targetDocument.bounds.height - targetClip.bounds.height)
            guard let last = findField(fieldName, in: hosting) else {
                XCTFail("The final item was not realized after dragging")
                print("AITM \(label) drag: knob=\(scroller.doubleValue) offset=\(targetClip.bounds.origin.y) end=\(actualEnd) last=missing")
                return
            }
            let shown = visibleHeight(last, in: target)
            print("AITM \(label) drag: knob=\(scroller.doubleValue) offset=\(targetClip.bounds.origin.y) end=\(actualEnd) lastVisible=\(shown)/\(last.bounds.height)")
            XCTAssertEqual(scroller.doubleValue, 1, accuracy: 0.01, "Dragging must reach the end")
            XCTAssertGreaterThanOrEqual(shown, last.bounds.height - 1, "The final item must be fully visible")
        }
        settle()
        XCTAssertTrue(paused.codexAgentCountAtTitle)
        XCTAssertGreaterThan(CGFloat(agents.count * 16 + (agents.count - 1) * 9), 180)
        XCTAssertGreaterThan(CGFloat(paused.steps.count * 16 + (paused.steps.count - 1) * 9), 116)
        XCTAssertEqual(scrollViews(in: hosting).count, 1)
        let scroll = try XCTUnwrap(scrollViews(in: hosting).first)
        let document = try XCTUnwrap(scroll.documentView)
        let clip = scroll.contentView
        let estimatedBottom = max(0, document.bounds.height - clip.bounds.height)
        XCTAssertGreaterThan(estimatedBottom, 1)
        XCTAssertNotNil(scroll.verticalScroller as? OverlayScrollerProbe.PlanScroller)
        let topY: CGFloat = document.isFlipped ? 0 : estimatedBottom
        clip.scroll(to: NSPoint(x: 0, y: topY))
        scroll.reflectScrolledClipView(clip)
        settle()
        let firstAgent = try XCTUnwrap(findField("Assistant 1", in: hosting))
        XCTAssertTrue(firstAgent.enclosingScrollView === scroll)
        let agentX = firstAgent.convert(firstAgent.bounds, to: hosting).minX
        let agentInDocument = firstAgent.convert(firstAgent.bounds, to: document)
        let titleGap = document.isFlipped ? agentInDocument.minY - document.bounds.minY
            : document.bounds.maxY - agentInDocument.maxY
        XCTAssertEqual(titleGap, 12, accuracy: 2, "The title-level list keeps its 12-point top spacing")
        try dragToEnd(scroll, fieldName: "Step 9", label: "paused")
        let postDragExtent = max(0, document.bounds.height - clip.bounds.height)
        print("AITM post-drag before explicit scroll: initialEstimate=\(estimatedBottom) currentExtent=\(postDragExtent) offset=\(clip.bounds.origin.y) knob=\(scroll.verticalScroller?.doubleValue ?? -1)")
        clip.scroll(to: NSPoint(x: 0, y: document.isFlipped ? postDragExtent : 0))
        scroll.reflectScrolledClipView(clip)
        settle()
        print("AITM post-drag after explicit scroll: currentExtent=\(max(0, document.bounds.height - clip.bounds.height)) offset=\(clip.bounds.origin.y) knob=\(scroll.verticalScroller?.doubleValue ?? -1) lastPresent=\(findField("Step 9", in: hosting) != nil)")
        let lastStep = try XCTUnwrap(findField("Step 9", in: hosting))
        XCTAssertTrue(lastStep.enclosingScrollView === scroll)
        XCTAssertEqual(lastStep.convert(lastStep.bounds, to: hosting).minX, agentX, accuracy: 1)
        let bottom = max(0, document.bounds.height - clip.bounds.height)
        let settledBottomY: CGFloat = document.isFlipped ? bottom : 0
        let scrollKnob = try XCTUnwrap(scroll.verticalScroller as? OverlayScrollerProbe.PlanScroller)
        print("AITM paused first motion: estimated=\(estimatedBottom) content=\(document.bounds.height) viewport=\(clip.bounds.height) offset=\(clip.bounds.origin.y) end=\(bottom) knob=\(scrollKnob.doubleValue) lastVisible=\(visibleHeight(lastStep, in: scroll))/\(lastStep.bounds.height)")
        XCTAssertEqual(clip.bounds.origin.y, settledBottomY, accuracy: 1)
        clip.scroll(to: NSPoint(x: 0, y: settledBottomY))
        scroll.reflectScrolledClipView(clip)
        settle()
        let finalBottom = max(0, document.bounds.height - clip.bounds.height)
        let finalBottomY: CGFloat = document.isFlipped ? finalBottom : 0
        let visibleLastStep = try XCTUnwrap(findField("Step 9", in: hosting))
        print("AITM paused second motion: content=\(document.bounds.height) viewport=\(clip.bounds.height) offset=\(clip.bounds.origin.y) end=\(finalBottom) knob=\(scrollKnob.doubleValue) lastVisible=\(visibleHeight(visibleLastStep, in: scroll))/\(visibleLastStep.bounds.height)")
        XCTAssertEqual(clip.bounds.origin.y, finalBottomY, accuracy: 1, "The updated bottom must be reachable")
        XCTAssertGreaterThanOrEqual(visibleHeight(visibleLastStep, in: scroll), visibleLastStep.bounds.height - 1,
                                    "The final step must be fully visible at the bottom")
        XCTAssertEqual(scrollKnob.doubleValue, 1, accuracy: 0.01)
        func reachEndWithWheel(_ target: NSScrollView, label: String) throws {
            let targetDocument = try XCTUnwrap(target.documentView)
            let targetClip = target.contentView
            let targetKnob = try XCTUnwrap(target.verticalScroller as? OverlayScrollerProbe.PlanScroller)
            func move(_ delta: Int32) throws {
                let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                                  wheel1: delta, wheel2: 0, wheel3: 0))
                target.scrollWheel(with: try XCTUnwrap(NSEvent(cgEvent: event)))
                RunLoop.current.run(until: Date().addingTimeInterval(0.15))
                hosting.layoutSubtreeIfNeeded()
            }
            func resetTop() {
                let extent = max(0, targetDocument.bounds.height - targetClip.bounds.height)
                targetClip.scroll(to: NSPoint(x: 0, y: targetDocument.isFlipped ? 0 : extent))
                target.reflectScrolledClipView(targetClip)
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
                hosting.layoutSubtreeIfNeeded()
            }
            resetTop()
            let negativeStart = targetClip.bounds.origin.y
            try move(-60)
            let negative = abs(targetClip.bounds.origin.y - negativeStart)
            resetTop()
            let positiveStart = targetClip.bounds.origin.y
            try move(60)
            let positive = abs(targetClip.bounds.origin.y - positiveStart)
            let delta: Int32 = negative > positive ? -90 : 90
            XCTAssertGreaterThan(max(negative, positive), 0, "A wheel direction must move toward the end")
            resetTop()
            var count = 0
            for _ in 0..<30 {
                try move(delta)
                count += 1
                if targetKnob.doubleValue >= 0.999 { break }
            }
            guard let field = findField("Step 9", in: hosting) else {
                XCTFail("The final step was not realized after wheel scrolling")
                print("AITM \(label) wheel failed: count=\(count) knob=\(targetKnob.doubleValue) negative=\(negative) positive=\(positive)")
                return
            }
            let shown = visibleHeight(field, in: target)
            print("AITM \(label) wheel: count=\(count) knob=\(targetKnob.doubleValue) lastVisible=\(shown)/\(field.bounds.height)")
            XCTAssertEqual(targetKnob.doubleValue, 1, accuracy: 0.01, "The wheel must reach the end")
            XCTAssertGreaterThanOrEqual(shown, field.bounds.height - 1, "The wheel must expose the complete final step")
        }
        try reachEndWithWheel(scroll, label: "paused")
        let middleY = finalBottom / 2
        func wheelPosition(_ delta: Int32) throws -> CGFloat {
            clip.scroll(to: NSPoint(x: 0, y: middleY))
            scroll.reflectScrolledClipView(clip)
            let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                              wheel1: delta, wheel2: 0, wheel3: 0))
            scroll.scrollWheel(with: try XCTUnwrap(NSEvent(cgEvent: event)))
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            return clip.bounds.origin.y
        }
        XCTAssertLessThan((try wheelPosition(30) - middleY) * (try wheelPosition(-30) - middleY), 0)
        clip.scroll(to: NSPoint(x: 0, y: middleY))
        scroll.reflectScrolledClipView(clip)
        paused.activity = "Checking the next item"
        store.testReplacePreviewTasks([paused])
        settle()
        XCTAssertEqual(try XCTUnwrap(scrollViews(in: hosting).first).contentView.bounds.origin.y, middleY, accuracy: 1)
        var active = paused
        active.steps[3].status = .active
        store.testReplacePreviewTasks([active])
        settle()
        XCTAssertFalse(active.codexAgentCountAtTitle)
        XCTAssertEqual(scrollViews(in: hosting).count, 1)
        let activeScroll = try XCTUnwrap(scrollViews(in: hosting).first)
        let activeDocument = try XCTUnwrap(activeScroll.documentView)
        let activeExtent = max(0, activeDocument.bounds.height - activeScroll.contentView.bounds.height)
        activeScroll.contentView.scroll(to: NSPoint(x: 0, y: activeDocument.isFlipped ? activeExtent : 0))
        activeScroll.reflectScrolledClipView(activeScroll.contentView)
        settle()
        let activeKnob = try XCTUnwrap(activeScroll.verticalScroller as? OverlayScrollerProbe.PlanScroller)
        let activeFinal = max(0, activeDocument.bounds.height - activeScroll.contentView.bounds.height)
        let activeLast = try XCTUnwrap(findField("Step 9", in: hosting))
        print("AITM active first motion: estimated=\(activeExtent) content=\(activeDocument.bounds.height) viewport=\(activeScroll.contentView.bounds.height) offset=\(activeScroll.contentView.bounds.origin.y) end=\(activeFinal) knob=\(activeKnob.doubleValue) lastVisible=\(visibleHeight(activeLast, in: activeScroll))/\(activeLast.bounds.height)")
        try dragToEnd(activeScroll, fieldName: "Step 9", label: "active")
        try reachEndWithWheel(activeScroll, label: "active")
        store.testReplacePreviewTasks([paused])
        settle()
        XCTAssertTrue(paused.codexAgentCountAtTitle)
        XCTAssertEqual(scrollViews(in: hosting).count, 1)
        var withoutPlan = paused
        withoutPlan.steps = []
        withoutPlan.progress = nil
        withoutPlan.progressKind = .none
        store.testReplacePreviewTasks([withoutPlan])
        settle()
        XCTAssertEqual(scrollViews(in: hosting).count, 1)
        XCTAssertFalse(scrollViews(in: hosting).first?.verticalScroller is OverlayScrollerProbe.PlanScroller,
                       "Without a plan the existing agent scrollbar must remain")
        try dragToEnd(try XCTUnwrap(scrollViews(in: hosting).first), fieldName: "Assistant 12", label: "no-plan")
    }
    @MainActor
    func testLargePausedPlanKeepsRowsLazy() throws {
        guard ProcessInfo.processInfo.environment["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw XCTSkip("Requires the isolated hosted runner")
        }
        let root = try claudeSyntheticDirectory(prefix: "aitm-large-paused-plan-")
        let agents = (1...1_000).map { number in
            CodexAgentDetail(id: "agent-\(number)", title: "Agent \(number)", activity: "Checking data",
                             isActive: true, isUnconfirmed: false)
        }
        let task = MonitoredTask(id: "large", provider: .codex, title: "Review events", activity: "Checking data",
            isActive: true, progress: nil, progressKind: .none,
            steps: (1...1_000).map { number in
                TaskStep(id: "step-\(number)", title: "Stage \(number)", status: .pending)
            }, updatedAt: .distantPast, codexAgentCount: agents.count, codexAgents: agents)
        let store = TaskStore(codexReader: CodexTaskReader(codexHome: root.appendingPathComponent("missing-codex")),
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("missing-claude")),
                              previewTasks: [task])
        store.toggleCodexGroup(task.id)
        NSApplication.shared.setActivationPolicy(.prohibited)
        let start = CFAbsoluteTimeGetCurrent()
        let size = NSSize(width: 520, height: 600)
        let hosting = NSHostingView(rootView: SyntheticAgentTaskCard().environmentObject(store))
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        defer { window.close() }
        window.orderFrontRegardless()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        func fields(in view: NSView) -> [TruncatingTextField] {
            ((view as? TruncatingTextField).map { [$0] } ?? []) + view.subviews.flatMap { fields(in: $0) }
        }
        let realized = fields(in: hosting).filter {
            $0.stringValue.hasPrefix("Agent ") || $0.stringValue.hasPrefix("Stage ")
        }.count
        print("AITM large paused layout: agents=1000 stages=1000 realized=\(realized) elapsed=\(elapsed)")
        XCTAssertGreaterThan(realized, 0)
        XCTAssertLessThan(realized, 250, "Offscreen agents and stages must not all be constructed")
        XCTAssertLessThan(elapsed, 3, "The first layout of a large paused task must remain responsive")
    }
    #endif

    @MainActor
    func testRenderSyntheticGroupedParent() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["GITHUB_ACTIONS"] == "true", env["RUNNER_ENVIRONMENT"] == "github-hosted",
              env["RUNNER_OS"] == "macOS", env["AITM_MACOS_TEST_SANDBOX"] == "1",
              let rootPath = env["AITM_SYNTHETIC_TEST_ROOT"], let denied = env["AITM_CI_DENIED_FILE"],
              env["HOME"] == nil, env["CODEX_HOME"] == nil else {
            if env["AITM_SYNTHETIC_REQUIRED"] == "1" { throw CocoaError(.fileWriteNoPermission) }
            throw XCTSkip("Synthetic renders require the isolated hosted runner")
        }
        let probe = denied.withCString { open($0, O_RDONLY | O_NOFOLLOW | O_CLOEXEC) }
        if probe >= 0 { Darwin.close(probe); throw CocoaError(.fileReadNoPermission) }
        guard errno == EACCES || errno == EPERM else { throw CocoaError(.fileReadNoPermission) }
        let root = URL(fileURLWithPath: rootPath, isDirectory: true).standardizedFileURL
        let resolved = root.resolvingSymlinksInPath().standardizedFileURL
        let runnerTemp = URL(fileURLWithPath: "/Users/runner/work/_temp", isDirectory: true)
            .resolvingSymlinksInPath().standardizedFileURL
        let parent = resolved.deletingLastPathComponent()
        guard root == resolved, resolved.lastPathComponent == "temp",
              parent.lastPathComponent.hasPrefix("aitm-card-tests."),
              parent.deletingLastPathComponent() == runnerTemp else { throw CocoaError(.fileWriteNoPermission) }
        let output = resolved.appendingPathComponent("grouping-renders", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
        NSApplication.shared.setActivationPolicy(.prohibited)
        defer { AppLanguage.previewOverride = nil }
        let rootID = "019127f4-35ae-7c73-9e72-a10123456789"
        let ids = ["019127f4-35ae-7c73-9e72-a10123456780", "019127f4-35ae-7c73-9e72-a10123456781",
                   "019127f4-35ae-7c73-9e72-a10123456782"]
        for language in [AppLanguage.ru, .en] {
            AppLanguage.previewOverride = language
            for dark in [false, true] {
                for compact in [false, true] {
                  for disclosureOpen in [false, true] {
                   let scenarios = ["normal", "long", "demo", "unavailable", "no-active", "percent", "count-unknown", "both-unknown"] +
                    (compact ? [] : ["plan-unconfirmed", "task-unconfirmed", "many-agents"])
                   for scenario in scenarios {
                    for selected in (compact && scenario == "demo" ? [0, 1] : [0]) {
                    if selected == 1 && disclosureOpen { continue }
                    if scenario == "unavailable" && disclosureOpen { continue }
                    let demo = scenario == "demo"
                    let title = scenario == "long"
                        ? tr("Очень длинное название родительской задачи для проверки обрезки и подсказки",
                             "A very long parent task title for checking truncation and its tooltip")
                        : tr("Проверка загрузки событий", "Checking event loading")
                    let parentTask = MonitoredTask(id: rootID, provider: .codex, title: title,
                        activity: demo ? tr("Проверяю обработку событий", "Checking event processing") :
                            tr("Проверяю сохранение основного действия", "Checking that the parent activity stays visible"),
                        isActive: true, progress: 50, progressKind: .exact,
                        steps: demo ? [TaskStep(title: tr("Изучить обработку событий", "Review event processing"), status: .done),
                                       TaskStep(title: tr("Проверить загрузку данных", "Check data loading"), status: .done),
                                       TaskStep(title: tr("Проверить обработку ошибок", "Check error handling"), status: .active),
                                       TaskStep(title: tr("Сравнить результаты", "Compare results"), status: .pending)] :
                            ([TaskStep(title: tr("Первый этап", "First step"), status: .done),
                             TaskStep(title: scenario == "long"
                                ? tr("Очень длинное название активного этапа для проверки подсказки и счётчика помощников",
                                     "A very long active step title for checking its tooltip and assistant count")
                                : tr("Второй этап", "Second step"), status: scenario == "no-active" ? .pending : .active)] +
                             (scenario == "many-agents" ? [TaskStep(title: tr("Третий этап", "Third step"), status: .pending)] : [])),
                        updatedAt: Date(), isUnconfirmed: scenario == "task-unconfirmed",
                        planConfirmed: scenario != "plan-unconfirmed", progressBasis: scenario == "percent" ? .task : .steps)
                    let agentNames = ["Curie", "Averroes", "Noether"]
                    let exampleActions = [tr("Проверка обработки ошибок", "Checking error handling"),
                                          tr("Проверка загрузки данных", "Checking data loading"),
                                          tr("Сравнение результатов проверок", "Comparing check results")]
                    let longAgentName = tr("Помощник с очень длинным именем для проверки усечения",
                                           "Assistant with a very long name for checking truncation")
                    let longAgentAction = tr("Подробное последнее действие для проверки подсказки и усечения",
                                             "A detailed last action for checking its tooltip and truncation")
                    let children = ids.enumerated().map { offset, id in
                        MonitoredTask(id: id, provider: .codex,
                            title: demo ? agentNames[offset] :
                                (scenario == "long" && offset == 0 ? longAgentName : tr("Помощник \(offset + 1)", "Assistant \(offset + 1)")),
                            activity: tr("Статус не подтверждён", "Status unconfirmed"), isActive: false, progress: nil,
                            progressKind: .none, steps: [], updatedAt: Date(), isUnconfirmed: true,
                            lastKnownActivity: demo ? exampleActions[offset] :
                                (scenario == "long" && offset == 0 ? longAgentAction :
                                    tr("Последнее проверенное действие \(offset + 1)", "Last observed action \(offset + 1)")),
                            lastActivityIdentityConfirmed: true)
                    }
                    let unavailable = MonitoredTask(id: rootID, provider: .codex, title: tr("Проверка загрузки событий", "Checking event loading"),
                        activity: tr("Статус не подтверждён", "Status unconfirmed"), isActive: false, progress: nil,
                        progressKind: .none, steps: [], updatedAt: Date(), isUnconfirmed: true,
                        lastKnownActivity: tr("Проверка обработки ошибок", "Checking error handling"),
                        lastActivityIdentityConfirmed: true)
                    var grouped = scenario == "unavailable" ? [unavailable] : CodexTaskGrouping.project([parentTask] + children,
                        parents: [ids[0]: rootID, ids[1]: rootID, ids[2]: ids[0]], titles: [rootID: title], confirmedRoots: [rootID])
                    if scenario == "many-agents" {
                        let more = (4...12).map { number in
                            CodexAgentDetail(id: "extra-\(number)", title: tr("Помощник \(number)", "Assistant \(number)"),
                                             activity: tr("Последнее проверенное действие \(number)", "Last observed action \(number)"),
                                             isActive: false, isUnconfirmed: true)
                        }
                        grouped[0].codexAgents = (grouped[0].codexAgents ?? []) + more
                        grouped[0].codexAgentCount = grouped[0].codexAgents?.count
                    }
                    if scenario == "count-unknown" || scenario == "both-unknown" {
                        grouped[0].codexAgentCountUnconfirmed = true
                        if scenario == "count-unknown" { grouped[0].codexAgentsUnconfirmed = false }
                    }
                    let item = try XCTUnwrap(grouped.first)
                    XCTAssertEqual(grouped.count, 1)
                    if scenario == "unavailable" {
                        XCTAssertEqual(item.displayedActivity, tr("Последнее: Проверка обработки ошибок", "Last: Checking error handling"))
                    } else {
                        XCTAssertEqual(item.codexAgentCount, scenario == "many-agents" ? 12 : 3)
                        XCTAssertEqual(item.title, title)
                        XCTAssertEqual(item.progress, parentTask.progress)
                        XCTAssertEqual(item.codexAgents?.count, scenario == "many-agents" ? 12 : 3)
                        XCTAssertEqual(item.codexAgentCountAtTitle,
                                       ["no-active", "plan-unconfirmed", "task-unconfirmed"].contains(scenario))
                        if scenario == "percent" {
                            XCTAssertEqual(item.compactProgressLabel, tr("50% (3 агента)", "50% (3 agents)"))
                            XCTAssertNotNil(item.compactExtraAgentStepLabel)
                        }
                        XCTAssertEqual(item.codexAgents?.first?.activity,
                                       demo ? exampleActions[0] : (scenario == "long" ? longAgentAction :
                                           tr("Последнее проверенное действие 1", "Last observed action 1")))
                    }
                    let claude = MonitoredTask(id: "claude:synthetic", provider: .claude,
                        title: tr("Обновить настройки уведомлений", "Update notification settings"),
                        activity: tr("Проверяю работу уведомлений", "Checking notifications"),
                        isActive: true, progress: nil, progressKind: .none, steps: [], updatedAt: Date())
                    let store = TaskStore(codexReader: CodexTaskReader(codexHome: resolved.appendingPathComponent("missing-codex")),
                                          claudeReader: ClaudeTaskReader(eventFile: resolved.appendingPathComponent("missing-claude")),
                                          previewTasks: demo ? grouped + [claude] : grouped)
                    store.isCompact = compact
                    store.compactIndex = selected
                    if disclosureOpen { store.toggleCodexGroup(rootID) }
                    XCTAssertEqual(store.isCodexGroupExpanded(rootID), disclosureOpen)
                    XCTAssertEqual(store.count(for: .all), demo ? 2 : 1)
                    XCTAssertEqual(store.tasks[selected].provider, selected == 1 ? .claude : .codex)
                    let size = compact ? NSSize(width: 372, height: 182) : NSSize(width: 560, height: 700)
                    let view = RootView().environmentObject(store).environment(\.colorScheme, dark ? .dark : .light)
                    let hosting = NSHostingView(rootView: view)
                    hosting.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    hosting.frame = NSRect(origin: .zero, size: size)
                    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                                          styleMask: [.borderless], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false
                    window.contentView = hosting
                    window.orderFrontRegardless()
                    hosting.layoutSubtreeIfNeeded()
                    window.displayIfNeeded()
                    RunLoop.current.run(until: Date().addingTimeInterval(0.4))
                    hosting.layoutSubtreeIfNeeded()
                    let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
                    hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
                    let bytes = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    let name = "grouped-\(language.rawValue)-\(dark ? "dark" : "light")-\(compact ? "compact" : "expanded")-\(disclosureOpen ? "open" : "closed")-\(scenario)-\(selected == 1 ? "claude" : "codex").png"
                    let destination = output.appendingPathComponent(name).path
                    guard destination.hasPrefix(output.path + "/") else { throw CocoaError(.fileWriteNoPermission) }
                    let descriptor = destination.withCString { open($0, O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600)) }
                    guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
                    let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
                    try handle.write(contentsOf: bytes)
                    try handle.close()
                    if scenario == "many-agents" && !compact && disclosureOpen {
                        func findField(_ text: String, in view: NSView) -> TruncatingTextField? {
                            if let field = view as? TruncatingTextField, field.stringValue == text { return field }
                            return view.subviews.lazy.compactMap { findField(text, in: $0) }.first
                        }
                        let active = try XCTUnwrap(findField(tr("Второй этап", "Second step"), in: hosting))
                        let scroll = try XCTUnwrap(active.enclosingScrollView)
                        let document = try XCTUnwrap(scroll.documentView)
                        let bottom = document.bounds.height - scroll.contentView.bounds.height
                        XCTAssertGreaterThan(bottom, 1, "The preview must actually overflow")
                        let y: CGFloat = document.isFlipped ? bottom : 0
                        scroll.contentView.scroll(to: NSPoint(x: scroll.contentView.bounds.origin.x, y: y))
                        scroll.reflectScrolledClipView(scroll.contentView)
                        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
                        hosting.layoutSubtreeIfNeeded()
                        let scroller = try XCTUnwrap(scroll.verticalScroller as? OverlayScrollerProbe.PlanScroller)
                        XCTAssertFalse(scroller.isHidden)
                        XCTAssertTrue(scroller.isEnabled)
                        XCTAssertLessThan(scroller.knobProportion, 1)
                        XCTAssertEqual(scroller.doubleValue, 1, accuracy: 0.01)
                        let bottomBitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
                        hosting.cacheDisplay(in: hosting.bounds, to: bottomBitmap)
                        let bottomBytes = try XCTUnwrap(bottomBitmap.representation(using: .png, properties: [:]))
                        let bottomName = name.replacingOccurrences(of: ".png", with: "-bottom.png")
                        try codexAtomicFixtureWrite(bottomBytes, to: output.appendingPathComponent(bottomName))
                    }
                    window.close()
                    }
                   }
                  }
                }
            }
        }
    }
}
