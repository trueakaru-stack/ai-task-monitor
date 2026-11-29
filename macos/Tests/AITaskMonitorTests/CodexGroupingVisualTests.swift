import AppKit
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
        XCTAssertEqual(task.compactProgressLabel, "50%")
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
        XCTAssertEqual(CodexAgentList.expandedHeight(for: [withWarning]), 192)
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
        let task = MonitoredTask(id: "synthetic", provider: .codex, title: "Task", activity: "",
            isActive: true, progress: nil, progressKind: .none,
            steps: [TaskStep(title: title, status: .active)], updatedAt: .distantPast,
            codexAgentCount: 1, codexAgents: [agent])
        let store = TaskStore(codexReader: CodexTaskReader(codexHome: root.appendingPathComponent("missing-codex")),
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("missing-claude")),
                              previewTasks: [task])
        NSApplication.shared.setActivationPolicy(.prohibited)
        let size = NSSize(width: 360, height: 400)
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
        func findField(_ view: NSView) -> TruncatingTextField? {
            if let field = view as? TruncatingTextField, field.stringValue == title { return field }
            return view.subviews.lazy.compactMap { findField($0) }.first
        }
        var elements: [any NSAccessibilityProtocol] = []
        var visited: Set<ObjectIdentifier> = []
        func collect(_ value: Any, depth: Int = 0) {
            guard depth < 40, let item = value as? any NSAccessibilityProtocol,
                  visited.insert(ObjectIdentifier(item as AnyObject)).inserted else { return }
            elements.append(item)
            for child in item.accessibilityChildren() ?? [] { collect(child, depth: depth + 1) }
        }
        collect(hosting)
        guard elements.count > 1 else { throw XCTSkip("The runner does not expose the synthetic accessibility tree") }
        let button = try XCTUnwrap(elements.first { $0.accessibilityLabel() == "Show task assistants: Task" })
        let field = try XCTUnwrap(findField(hosting))
        let buttonFrame = hosting.convert(window.convertFromScreen(button.accessibilityFrame()), from: nil)
        let fieldFrame = field.convert(field.bounds, to: hosting)
        XCTAssertEqual(fieldFrame.midY, buttonFrame.midY, accuracy: 2)
        XCTAssertGreaterThanOrEqual(buttonFrame.minX, fieldFrame.maxX - 1)
        XCTAssertLessThanOrEqual(buttonFrame.maxX, hosting.bounds.maxX + 1)
        XCTAssertLessThan(fieldFrame.width, measuredTaskLabelWidth(title, font: try XCTUnwrap(field.font)))
        XCTAssertEqual(field.accessibilityHelp(), title)
    }

    @MainActor
    func testExpandedAgentsSharePlanScrollerAndCanReachTheEnd() throws {
        guard ProcessInfo.processInfo.environment["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw XCTSkip("Requires the isolated hosted runner")
        }
        let root = try claudeSyntheticDirectory(prefix: "aitm-agent-scroll-")
        let longAction = "Last action 9 " + String(repeating: "very long observed detail ", count: 12)
        let agents = (1...9).map { number in
            CodexAgentDetail(id: "agent-\(number)", title: "Assistant \(number)", activity: number == 9 ? longAction : "Last action \(number)",
                             isActive: false, isUnconfirmed: true)
        }
        let task = MonitoredTask(id: "synthetic", provider: .codex, title: "Task", activity: "",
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
            guard let document = scroll.documentView, let label = findField("Assistant 9", in: document) else { return false }
            let visible = scroll.contentView.convert(scroll.contentView.bounds, to: hosting)
            let bounds = label.convert(label.bounds, to: hosting)
            return !bounds.isEmpty && visible.intersection(bounds).height >= bounds.height - 1
        }
        let views = scrollViews(in: hosting)
        XCTAssertEqual(views.count, 1, "The agent rows must share the plan's scroll view")
        let scroll = try XCTUnwrap(views.first)
        let document = try XCTUnwrap(scroll.documentView)
        let clip = scroll.contentView
        let bottom = max(0, document.bounds.height - clip.bounds.height)
        XCTAssertGreaterThan(bottom, 1, "The fixture must exceed the visible plan area")
        let topY: CGFloat = document.isFlipped ? 0 : bottom
        let bottomY: CGFloat = document.isFlipped ? bottom : 0
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: topY))
        scroll.reflectScrolledClipView(clip)
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: bottomY))
        scroll.reflectScrolledClipView(clip)
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(clip.bounds.origin.y, bottomY, accuracy: 1)
        XCTAssertTrue(lastAgentIsVisible(in: scroll), "The last assistant must be visible at the end of the plan")
        let name = try XCTUnwrap(findField("Assistant 9", in: document))
        let observed = try XCTUnwrap(findField(tr("Последнее: ", "Last: ") + longAction, in: document))
        let nameRect = name.convert(name.bounds, to: hosting)
        let observedRect = observed.convert(observed.bounds, to: hosting)
        XCTAssertEqual(nameRect.midY, observedRect.midY, accuracy: 2, "The last record stays on the agent's line")
        XCTAssertGreaterThanOrEqual(observedRect.minX, nameRect.maxX)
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
                            [TaskStep(title: tr("Первый этап", "First step"), status: .done),
                             TaskStep(title: scenario == "long"
                                ? tr("Очень длинное название активного этапа для проверки подсказки и счётчика помощников",
                                     "A very long active step title for checking its tooltip and assistant count")
                                : tr("Второй этап", "Second step"), status: scenario == "no-active" ? .pending : .active)],
                        updatedAt: Date(), isUnconfirmed: scenario == "task-unconfirmed",
                        planConfirmed: scenario != "plan-unconfirmed", progressBasis: scenario == "percent" ? .task : .steps)
                    let agentNames = ["Curie", "Averroes", "Noether"]
                    let exampleActions = [tr("Проверка обработки ошибок", "Checking error handling"),
                                          tr("Проверка загрузки данных", "Checking data loading"),
                                          tr("Сравнение результатов проверок", "Comparing check results")]
                    let children = ids.enumerated().map { offset, id in
                        MonitoredTask(id: id, provider: .codex,
                            title: demo ? agentNames[offset] : tr("Помощник \(offset + 1)", "Assistant \(offset + 1)"),
                            activity: tr("Статус не подтверждён", "Status unconfirmed"), isActive: false, progress: nil,
                            progressKind: .none, steps: [], updatedAt: Date(), isUnconfirmed: true,
                            lastKnownActivity: demo ? exampleActions[offset] :
                                tr("Последнее проверенное действие \(offset + 1)", "Last observed action \(offset + 1)"),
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
                        let more = (4...9).map { number in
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
                        XCTAssertEqual(item.codexAgentCount, scenario == "many-agents" ? 9 : 3)
                        XCTAssertEqual(item.title, title)
                        XCTAssertEqual(item.progress, parentTask.progress)
                        XCTAssertEqual(item.codexAgents?.count, scenario == "many-agents" ? 9 : 3)
                        XCTAssertEqual(item.codexAgentCountAtTitle,
                                       ["no-active", "plan-unconfirmed", "task-unconfirmed"].contains(scenario))
                        if scenario == "percent" {
                            XCTAssertEqual(item.compactProgressLabel, "50%")
                            XCTAssertNotNil(item.compactExtraAgentStepLabel)
                        }
                        XCTAssertEqual(item.codexAgents?.first?.activity,
                                       demo ? exampleActions[0] : tr("Последнее проверенное действие 1", "Last observed action 1"))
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
                    window.close()
                    }
                   }
                  }
                }
            }
        }
    }
}
