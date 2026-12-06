import AppKit
import SwiftUI

private struct SettingsIconSizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

private struct SettingsIconSizeObserverKey: EnvironmentKey {
    static var defaultValue: ((CGSize) -> Void)? = nil
}

private struct CompactDotsFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

private struct CompactDotsFrameObserverKey: EnvironmentKey {
    static var defaultValue: ((CGRect) -> Void)? = nil
}

private struct CompactContentFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

private struct CompactContentFrameObserverKey: EnvironmentKey {
    static var defaultValue: ((CGRect) -> Void)? = nil
}

struct CompactDetailFrames: Equatable {
    var action: CGRect?
    var note: CGRect?
    var progress: CGRect?
}

private struct CompactDetailFramesKey: PreferenceKey {
    static var defaultValue = CompactDetailFrames()
    static func reduce(value: inout CompactDetailFrames, nextValue: () -> CompactDetailFrames) {
        let next = nextValue()
        if let action = next.action { value.action = action }
        if let note = next.note { value.note = note }
        if let progress = next.progress { value.progress = progress }
    }
}

private struct CompactDetailFramesObserverKey: EnvironmentKey {
    static var defaultValue: ((CompactDetailFrames) -> Void)? = nil
}

#if DEBUG
private struct CompactFixtureScreenHeightKey: EnvironmentKey {
    static var defaultValue: CGFloat? = nil
}
private struct CompactCountTestHighContrastKey: EnvironmentKey {
    static var defaultValue: Bool? = nil
}
#endif

private struct CompactEmptyMessageObserverKey: EnvironmentKey {
    static var defaultValue: ((String) -> Void)? = nil
}

private enum CompactScrollTarget: Hashable {
    case top
}

extension EnvironmentValues {
    var settingsIconSizeObserver: ((CGSize) -> Void)? {
        get { self[SettingsIconSizeObserverKey.self] }
        set { self[SettingsIconSizeObserverKey.self] = newValue }
    }
    var compactDotsFrameObserver: ((CGRect) -> Void)? {
        get { self[CompactDotsFrameObserverKey.self] }
        set { self[CompactDotsFrameObserverKey.self] = newValue }
    }

    var compactContentFrameObserver: ((CGRect) -> Void)? {
        get { self[CompactContentFrameObserverKey.self] }
        set { self[CompactContentFrameObserverKey.self] = newValue }
    }

    var compactEmptyMessageObserver: ((String) -> Void)? {
        get { self[CompactEmptyMessageObserverKey.self] }
        set { self[CompactEmptyMessageObserverKey.self] = newValue }
    }

    var compactDetailFramesObserver: ((CompactDetailFrames) -> Void)? {
        get { self[CompactDetailFramesObserverKey.self] }
        set { self[CompactDetailFramesObserverKey.self] = newValue }
    }

    #if DEBUG
    var compactFixtureScreenHeight: CGFloat? {
        get { self[CompactFixtureScreenHeightKey.self] }
        set { self[CompactFixtureScreenHeightKey.self] = newValue }
    }
    var compactCountTestHighContrast: Bool? {
        get { self[CompactCountTestHighContrastKey.self] }
        set { self[CompactCountTestHighContrastKey.self] = newValue }
    }
    #endif
}

private struct CompactHiddenCountLabel: View {
    @Environment(\.colorSchemeContrast) private var systemContrast
    #if DEBUG
    @Environment(\.compactCountTestHighContrast) private var testHighContrast
    #endif
    let count: Int
    let dotsWidth: CGFloat

    init(count: Int, dotsWidth: CGFloat) {
        self.count = count
        self.dotsWidth = dotsWidth
    }

    private var useHighContrast: Bool {
        #if DEBUG
        if let testHighContrast { return testHighContrast }
        #endif
        return systemContrast == .increased
    }

    var body: some View {
        let text = compactHiddenTaskCountLabel(count)
        TruncatingText(text: text, font: .systemFont(ofSize: 11.5),
                       color: useHighContrast ? .labelColor : MonitorTheme.compactHiddenCountText)
            .frame(width: max(0, (372 - dotsWidth) / 2 - 26), height: 14, alignment: .leading)
            .padding(.leading, 18)
    }
}

struct RootView: View {
    @EnvironmentObject private var store: TaskStore
    @AppStorage("appearanceMode") private var appearanceRaw = AppearanceMode.system.rawValue
    @AppStorage("languageMode") private var languageRaw = AppLanguage.system.rawValue
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.settingsIconSizeObserver) private var settingsIconSizeObserver
    @Environment(\.compactDotsFrameObserver) private var compactDotsFrameObserver
    @Environment(\.compactEmptyMessageObserver) private var compactEmptyMessageObserver
    @Environment(\.compactContentFrameObserver) private var compactContentFrameObserver
    @Environment(\.compactDetailFramesObserver) private var compactDetailFramesObserver
    #if DEBUG
    @Environment(\.compactFixtureScreenHeight) private var compactFixtureScreenHeight
    #endif
    @State private var compactScreenHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            if store.isCompact {
                ScrollViewReader { proxy in
                    ZStack(alignment: .bottom) {
                        GeometryReader { viewport in
                            ScrollView(.vertical) {
                                compactContent(availableHeight: viewport.size.height)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .id(CompactScrollTarget.top)
                            }
                            .scrollIndicators(.hidden)
                        }
                        .padding(.bottom, 22)
                        compactDots { target in
                            let previous = store.compactSelectedIndex
                            store.selectCompactTask(dot: target)
                            if store.compactSelectedIndex != previous {
                                proxy.scrollTo(CompactScrollTarget.top, anchor: .top)
                            }
                        }
                        .padding(.bottom, 10)
                    }
                }

            }
            else if store.showsJournal { JournalView() }
            else if store.showsAbout { AboutView() }
            else if store.showsSettings { SettingsView() }
            else { tasksContent }
        }
        .frame(width: store.isCompact ? 372 : 560, height: store.isCompact ? compactHeight : 700, alignment: .top)
        .background(MonitorTheme.surface)
        .overlay {
            if let update = store.visibleUpdate { UpdateDialog(update: update) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(MonitorTheme.border, lineWidth: 1))
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.42 : 0.18), radius: 22, y: 8)
        .background(WindowConfigurator(isCompact: store.isCompact, compactHeight: compactHeight) { height in
            if height > 0 && abs(compactScreenHeight - height) > 0.5 { compactScreenHeight = height }
        })
        .preferredColorScheme(preferredScheme)
        .environment(\.locale, Locale(identifier: AppLanguage.resolve(AppLanguage(rawValue: languageRaw) ?? .system, preferredLanguages: Locale.preferredLanguages).rawValue))
    }

    private var titleBar: some View {
        HStack(spacing: 8) {
            Text("AI task monitor")
                .font(.system(size: 13, weight: .medium))
            Spacer()
            TitleAction(symbol: "minus", label: tr("Свернуть", "Minimize")) { NSApp.keyWindow?.miniaturize(nil) }
            TitleAction(symbol: store.isCompact ? "chevron.up" : "chevron.down", label: store.isCompact ? tr("Развернуть", "Expand") : tr("Компактный вид", "Compact view")) {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { store.isCompact.toggle(); store.showsSettings = false; store.showsJournal = false; store.showsAbout = false }
            }
            TitleAction(symbol: "xmark", label: tr("Закрыть", "Close")) { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 18)
        .frame(height: 58)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { store.isCompact.toggle() }
    }

    private var tasksContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("Ход выполнения", "Progress"))
                .font(.system(size: 22, weight: .semibold))
                .padding(.horizontal, 20)
                .padding(.top, 8)
            if store.providers.count > 1 { providerTabs.padding(.top, 16) }
            if !store.unavailableMessage.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    WarningStatusIcon()
                        .padding(.top, 1)
                    Text(store.unavailableMessage)
                        .font(.system(size: 12.5))
                        .foregroundStyle(MonitorTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
            }
            if store.filteredTasks.isEmpty {
                Spacer()
                if store.unavailableMessage.isEmpty {
                    VStack(spacing: 8) {
                        Text(store.expandedEmptyMessage).font(.system(size: 15, weight: .medium))
                        Text(tr("Окно обновится автоматически", "Updates automatically")).font(.system(size: 12)).foregroundStyle(MonitorTheme.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                Spacer()
            } else {
                GeometryReader { geometry in
                    let scrollerWidth = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(store.filteredTasks) { task in TaskCardView(task: task, showProvider: store.providers.count > 1) }
                        }
                        .padding(.leading, 20)
                        .padding(.trailing, max(0, 20 - scrollerWidth))
                        .padding(.top, 16)
                        .frame(width: max(0, geometry.size.width - scrollerWidth), alignment: .leading)
                        .background(OverlayScrollerProbe(alwaysVisible: true, identifiesTaskList: true).frame(width: 0, height: 0))
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                }
            }
            Button {
                store.showsSettings = true
            } label: {
                Label {
                    Text(tr("Настройки", "Settings"))
                } icon: {
                    Image(systemName: "gearshape")
                        .frame(width: 16, height: 16)
                        .background {
                            if settingsIconSizeObserver != nil {
                                GeometryReader { geometry in
                                    Color.clear.preference(key: SettingsIconSizeKey.self, value: geometry.size)
                                }
                            }
                        }
                        .onPreferenceChange(SettingsIconSizeKey.self) { size in
                            if size != .zero { settingsIconSizeObserver?(size) }
                        }
                }
                .font(.system(size: 12.5))
            }
            .buttonStyle(.plain)
            .foregroundStyle(MonitorTheme.secondary)
            .padding(.horizontal, 20)
            .padding(.top, store.filteredTasks.isEmpty ? 0 : 20)
            .padding(.bottom, 16)
            .accessibilityHint(tr("Открыть настройки приложения", "Open app settings"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var providerTabs: some View {
        Group {
            if store.providers.count <= 2 {
                HStack(spacing: 4) {
                    ForEach(store.visibleProviderFilters) { filter in providerTab(filter, fillsWidth: true) }
                }
                .padding(4)
                .background(Squircle(radius: 14).fill(MonitorTheme.track.opacity(0.5)))
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(spacing: 4) {
                            ForEach(store.visibleProviderFilters) { filter in
                                providerTab(filter, fillsWidth: false).id(filter)
                            }
                        }
                        .padding(4)
                        .background(OverlayScrollerProbe().frame(width: 0, height: 0))
                    }
                    .background(Squircle(radius: 14).fill(MonitorTheme.track.opacity(0.5)))
                    .clipShape(Squircle(radius: 14))
                    .onChange(of: store.selectedProvider) { selection in proxy.scrollTo(selection) }
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func providerTab(_ filter: ProviderFilter, fillsWidth: Bool) -> some View {
        Button {
            store.selectedProvider = filter
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(filter.title).font(.system(size: 13, weight: .semibold))
                Text("\(store.count(for: filter))").font(.system(size: 11.5, weight: .semibold)).baselineOffset(4)
            }
            .padding(.horizontal, fillsWidth ? 0 : 13)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 34)
            .background(store.selectedProvider == filter ? Squircle(radius: 10).fill(MonitorTheme.raised) : nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(store.selectedProvider == filter ? .isSelected : [])
    }

    private func compactContent(availableHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if store.compactTasks.isEmpty {
                if let sourceWarning = visibleCompactSourceWarning {
                    CompactWarningRow(text: sourceWarning)
                } else {
                    let message = store.compactUnavailableMessage.isEmpty
                        ? store.compactEmptyMessage : tr("Нет отображаемых задач", "No tasks to display")
                    Text(message)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(MonitorTheme.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .onAppear { compactEmptyMessageObserver?(message) }
                        .onChange(of: message) { value in compactEmptyMessageObserver?(value) }
                }
            } else {
                let compactTasks = store.compactTasks
                let index = min(store.compactSelectedIndex, compactTasks.count - 1)
                compactTaskDetails(compactTasks[index], availableHeight: availableHeight)
                    .frame(maxWidth: .infinity, alignment: .leading)

            }
        }
        .padding(.horizontal, 18)
        .background {
            if compactContentFrameObserver != nil {
                GeometryReader { geometry in
                    Color.clear
                        .allowsHitTesting(false)
                        .preference(key: CompactContentFrameKey.self, value: geometry.frame(in: .global))
                }
            }
        }
        .onPreferenceChange(CompactContentFrameKey.self) { frame in
            if frame != .zero { compactContentFrameObserver?(frame) }
        }
    }

    private func compactDots(onSelection: @escaping (CompactTaskDot) -> Void) -> some View {
        Group {
            if store.compactTasks.count > 1 {
                compactDotRow(onSelection: onSelection)
            } else {
                Color.clear
                    .frame(height: 18)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private func compactDotRow(onSelection: @escaping (CompactTaskDot) -> Void) -> some View {
        let index = min(store.compactSelectedIndex, store.compactTasks.count - 1)
        let targets = store.compactDots
        let hiddenCount = max(0, store.compactTasks.count - targets.count)
        let dotsWidth = CGFloat(targets.count * 18)
        return HStack(spacing: 0) {
            ForEach(Array(targets.enumerated()), id: \.element.id) { item, target in
                compactDotButton(target, item: item, isSelected: item == index, onSelection: onSelection)
            }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .leading) {
            compactHiddenCountLabel(hiddenCount, dotsWidth: dotsWidth)
        }
        .background {
            if compactDotsFrameObserver != nil {
                GeometryReader { geometry in
                    Color.clear.preference(key: CompactDotsFrameKey.self,
                        value: geometry.frame(in: .global))
                }
            }
        }
        .onPreferenceChange(CompactDotsFrameKey.self) { frame in
            if frame != .zero { compactDotsFrameObserver?(frame) }
        }
    }

    private func compactDotButton(_ target: CompactTaskDot, item: Int, isSelected: Bool,
                                  onSelection: @escaping (CompactTaskDot) -> Void) -> some View {
        Button { onSelection(target) } label: {
            Circle().fill(isSelected ? Color.accentColor : MonitorTheme.muted)
                .frame(width: 6, height: 6)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(PointingHandCursor())
        .accessibilityLabel(tr("Задача \(item + 1)", "Task \(item + 1)"))
    }

    @ViewBuilder
    func compactHiddenCountLabel(_ count: Int, dotsWidth: CGFloat) -> some View {
        if count > 0 {
            CompactHiddenCountLabel(count: count, dotsWidth: dotsWidth)
        }
    }

    private func compactTaskDetails(_ task: MonitoredTask, availableHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 0) {
                    if store.compactProviders.count > 1 {
                        Text(task.provider.displayName).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color.accentColor)
                            .padding(.bottom, 6)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if task.codexAgentCountAtTitle, let count = task.codexAgentCountLabel {
                            HStack(alignment: .firstTextBaseline, spacing: 0) {
                                TruncatingText(text: task.title, font: .systemFont(ofSize: 13.5, weight: .semibold), color: .labelColor)
                                    .frame(maxWidth: measuredTaskLabelWidth(task.title, font: .systemFont(ofSize: 13.5, weight: .semibold)), minHeight: 18, alignment: .leading)
                                Text(" " + count).font(.system(size: 13.5, weight: .semibold)).lineLimit(1).fixedSize()
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            TruncatingText(text: task.title, font: .systemFont(ofSize: 13.5, weight: .semibold), color: .labelColor)
                                .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
                        }
                        if let label = task.compactProgressLabel {
                            TruncatingText(text: label, font: .systemFont(ofSize: 13.5, weight: .semibold),
                                           color: .labelColor, alignment: .right,
                                           additionalHint: task.compactExtraAgentStepLabel)
                                .frame(width: compactProgressWidth(label, font: .systemFont(ofSize: 13.5, weight: .semibold)), height: 18, alignment: .trailing)
                        }
                    }
                }
                Group {
                    if let sourceWarning = visibleCompactSourceWarning {
                        CompactWarningRow(text: sourceWarning)
                    } else if task.compactLoopWarning != nil {
                        LoopWarningView(task: task, compact: true)
                    } else if !task.displayedActivity.isEmpty {
                        ActivityStatusRow(text: task.displayedActivity, isActive: task.isActive && !task.isUnconfirmed, fontSize: 11.5)
                    } else {
                        Color.clear.accessibilityHidden(true)
                    }
                }
                .frame(height: 17)
                .background {
                    if compactDetailFramesObserver != nil {
                        GeometryReader { geometry in
                            Color.clear.allowsHitTesting(false).preference(key: CompactDetailFramesKey.self,
                                value: CompactDetailFrames(action: geometry.frame(in: .global)))
                        }
                    }
                }
                .padding(.top, 2)
                ZStack(alignment: .topLeading) {
                    if let planNote = task.planStatusNote {
                        TruncatingText(text: planNote, font: .systemFont(ofSize: 11.5),
                                       color: colorScheme == .light ? .labelColor : .secondaryLabelColor)
                            .frame(maxWidth: .infinity, minHeight: 14, maxHeight: 14, alignment: .leading)
                            .background {
                                if compactDetailFramesObserver != nil {
                                    GeometryReader { geometry in
                                        Color.clear.allowsHitTesting(false).preference(key: CompactDetailFramesKey.self,
                                            value: CompactDetailFrames(note: geometry.frame(in: .global)))
                                    }
                                }
                            }
                    }
                    if let progress = compactProgressValue(task) {
                        TaskProgressBar(progress: progress)
                            .background {
                                if compactDetailFramesObserver != nil {
                                    GeometryReader { geometry in
                                        Color.clear.allowsHitTesting(false).preference(key: CompactDetailFramesKey.self,
                                            value: CompactDetailFrames(progress: geometry.frame(in: .global)))
                                    }
                                }
                            }
                            .padding(.top, task.planStatusNote == nil ? 4 : 17)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 20, maxHeight: 20, alignment: .topLeading)
                .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, minHeight: availableHeight, alignment: .topLeading)
        .onPreferenceChange(CompactDetailFramesKey.self) { frames in
            compactDetailFramesObserver?(frames)
        }
    }

    private var visibleCompactSourceWarning: String? {
        let message = store.compactUnavailableMessage
        return message.isEmpty ? nil : message
    }

    private func compactProgressValue(_ task: MonitoredTask) -> Int? {
        guard !task.isUnconfirmed, task.progressKind != .none, let progress = task.progress else { return nil }
        if (task.provider == .codex || task.provider == .claude) && !task.planConfirmed { return nil }
        return progress
    }

    private var preferredScheme: ColorScheme? {
        switch AppearanceMode(rawValue: appearanceRaw) ?? .system {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func compactProgressWidth(_ text: String, font: NSFont) -> CGFloat {
        // The compact window and its horizontal insets are fixed above; leave
        // part of the same row for the task title when the label is very long.
        let available: CGFloat = 372 - 2 * 18 - 10
        return min(measuredTaskLabelWidth(text, font: font), available * 0.60)
    }

    private var compactHeight: CGFloat {
        // Fit the two-line step and the full aligned warning button in every compact state.
        let screen = compactScreenHeight > 0 ? compactScreenHeight : NSScreen.main?.visibleFrame.height
        #if DEBUG
        return compactWindowHeight(desired: 165, visibleHeight: compactFixtureScreenHeight ?? screen)
        #else
        return compactWindowHeight(desired: 165, visibleHeight: screen)
        #endif
    }
}

private struct TitleAction: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .help(label)
        .accessibilityLabel(label)
    }
}

func compactWindowHeight(desired: CGFloat, visibleHeight: CGFloat?) -> CGFloat {
    guard let visibleHeight, visibleHeight > 0 else { return desired }
    return min(desired, max(58, visibleHeight))
}

func compactWindowFrame(size: NSSize, anchoredAt anchor: NSPoint, visibleFrame: NSRect?) -> NSRect {
    var frame = NSRect(x: anchor.x - size.width, y: anchor.y - size.height,
                       width: size.width, height: size.height)
    guard let visibleFrame, !visibleFrame.isEmpty else { return frame }
    if size.width <= visibleFrame.width {
        frame.origin.x = min(max(frame.minX, visibleFrame.minX), visibleFrame.maxX - size.width)
    } else {
        frame.origin.x = visibleFrame.minX
    }
    if size.height <= visibleFrame.height {
        frame.origin.y = min(max(frame.minY, visibleFrame.minY), visibleFrame.maxY - size.height)
    } else {
        // The title bar remains reachable when the content exceeds the screen.
        frame.origin.y = visibleFrame.maxY - size.height
    }
    return frame
}

private struct WindowConfigurator: NSViewRepresentable {
    let isCompact: Bool
    let compactHeight: CGFloat
    let reportScreenHeight: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> HoverActivationView {
        let view = HoverActivationView()
        let coordinator = context.coordinator
        DispatchQueue.main.async { configure(view.window, coordinator: coordinator) }
        return view
    }

    func updateNSView(_ view: HoverActivationView, context: Context) {
        let coordinator = context.coordinator
        DispatchQueue.main.async { configure(view.window, coordinator: coordinator) }
    }

    private func configure(_ window: NSWindow?, coordinator: Coordinator) {
        guard let window else { return }
        if let content = window.contentView {
            var insets = content.additionalSafeAreaInsets
            let systemTopInset = content.safeAreaInsets.top - insets.top
            let desiredTopInset = -systemTopInset
            if abs(insets.top - desiredTopInset) > 0.5 {
                insets.top = desiredTopInset
                content.additionalSafeAreaInsets = insets
            }
        }
        coordinator.reportScreenHeight = reportScreenHeight
        coordinator.observe(window)
        if let height = (window.screen ?? NSScreen.main)?.visibleFrame.height, height > 0 {
            reportScreenHeight(height)
        }
        coordinator.isApplying = true
        defer { coordinator.isApplying = false }
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.formUnion([.fullSizeContentView, .resizable])
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isMovableByWindowBackground = true
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        let size = isCompact ? NSSize(width: 372, height: compactHeight) : NSSize(width: 560, height: 700)
        let anchor = isCompact && coordinator.wasCompact && coordinator.expectedSize != size ? coordinator.anchor : nil
        if window.frame.size != size {
            window.minSize = .zero
            window.maxSize = NSSize(width: 10_000, height: 10_000)
            let oldFrame = window.frame
            let targetAnchor = anchor ?? NSPoint(x: oldFrame.maxX, y: oldFrame.maxY)
            var frame: NSRect
            if isCompact {
                frame = compactWindowFrame(size: size, anchoredAt: targetAnchor,
                                           visibleFrame: (window.screen ?? NSScreen.main)?.visibleFrame)
            } else {
                frame = oldFrame
                frame.origin.y = frame.maxY - size.height
                frame.size = size
            }
            window.setFrame(frame, display: true)
        }
        window.minSize = isCompact ? size : NSSize(width: 500, height: 500)
        window.maxSize = isCompact ? size : NSSize(width: 900, height: 1_000)
        coordinator.wasCompact = isCompact
        coordinator.expectedSize = isCompact ? size : nil
        coordinator.anchor = isCompact ? NSPoint(x: window.frame.maxX, y: window.frame.maxY) : nil
    }

    final class HoverActivationView: NSView {
        private var trackingArea: NSTrackingArea?
        private var enabledMouseMovedEvents = false
        private var lastPointerPosition: NSPoint?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window, !window.acceptsMouseMovedEvents {
                window.acceptsMouseMovedEvents = true
                enabledMouseMovedEvents = true
            }
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow !== window {
                if enabledMouseMovedEvents { window?.acceptsMouseMovedEvents = false }
                enabledMouseMovedEvents = false
                lastPointerPosition = nil
            }
            super.viewWillMove(toWindow: newWindow)
        }

        override func updateTrackingAreas() {
            if let trackingArea { removeTrackingArea(trackingArea) }
            let rect = bounds.intersection(visibleRect)
            if rect.isEmpty {
                trackingArea = nil
            } else {
                let area = NSTrackingArea(rect: rect, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways],
                                          owner: self, userInfo: nil)
                addTrackingArea(area)
                trackingArea = area
            }
            super.updateTrackingAreas()
        }

        override func mouseEntered(with event: NSEvent) { activateForPointer() }

        override func mouseMoved(with event: NSEvent) { activateForPointer() }

        override func mouseExited(with event: NSEvent) {
            if NSEvent.mouseLocation != lastPointerPosition { lastPointerPosition = nil }
        }

        private func activateForPointer() {
            guard let window, window.isVisible, !window.isMiniaturized, !NSApp.isHidden else { return }
            let pointer = NSEvent.mouseLocation
            // Focus changes can repeat hover events without moving the pointer.
            guard pointer != lastPointerPosition else { return }
            lastPointerPosition = pointer
            guard NSWindow.windowNumber(at: pointer, belowWindowWithWindowNumber: 0) == window.windowNumber else { return }
            let localPoint = convert(window.convertPoint(fromScreen: pointer), from: nil)
            guard visibleRect.intersection(bounds).contains(localPoint),
                  RoundedRectangle(cornerRadius: 20, style: .continuous).path(in: bounds).contains(localPoint) else { return }
            if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
            if !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
        }
    }

    final class Coordinator {
        var wasCompact = false
        var expectedSize: NSSize?
        var anchor: NSPoint?
        var isApplying = false
        private weak var window: NSWindow?
        private var moveObserver: NSObjectProtocol?
        private var screenObserver: NSObjectProtocol?
        var reportScreenHeight: ((CGFloat) -> Void)?

        func observe(_ window: NSWindow) {
            guard self.window !== window else { return }
            if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
            if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
            self.window = window
            wasCompact = false
            expectedSize = nil
            anchor = nil
            moveObserver = NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: window, queue: .main) { [weak self, weak window] _ in
                guard let self, let window else { return }
                if let height = (window.screen ?? NSScreen.main)?.visibleFrame.height, height > 0 {
                    self.reportScreenHeight?(height)
                }
                guard !self.isApplying, self.wasCompact,
                      let size = self.expectedSize, abs(window.frame.width - size.width) < 0.5,
                      abs(window.frame.height - size.height) < 0.5 else { return }
                self.anchor = NSPoint(x: window.frame.maxX, y: window.frame.maxY)
            }
            screenObserver = NotificationCenter.default.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { [weak self, weak window] _ in
                guard let self, let window, let height = (window.screen ?? NSScreen.main)?.visibleFrame.height,
                      height > 0 else { return }
                self.reportScreenHeight?(height)
            }
        }

        deinit {
            if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
            if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        }
    }
}
