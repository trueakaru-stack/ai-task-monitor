import Foundation
import SwiftUI

struct ActivityIndicatorGeometry {
    let width: CGFloat
    let offsetX: CGFloat

    static func at(_ elapsed: TimeInterval) -> ActivityIndicatorGeometry {
        let period = 1.8
        let remainder = elapsed.truncatingRemainder(dividingBy: period)
        let position = remainder < 0 ? remainder + period : remainder
        let half = min(position, period - position)
        let expanding = half <= 0.45
        let progress = expanding ? half / 0.45 : (half - 0.45) / 0.45
        let eased = (1 - cos(.pi * progress)) / 2
        return ActivityIndicatorGeometry(
            width: CGFloat(expanding ? 4 + 12 * eased : 16 - 12 * eased),
            offsetX: CGFloat(expanding ? 0 : 12 * eased)
        )
    }
}

struct ActivityIndicator: View {
    static let layoutWidth: CGFloat = 16
    let isActive: Bool

    var body: some View {
        Group {
            if isActive {
                TimelineView(.periodic(from: Date(), by: 1.0 / 30.0)) { context in
                    let geometry = ActivityIndicatorGeometry.at(context.date.timeIntervalSinceReferenceDate)
                    Canvas { context, _ in
                        let rect = CGRect(x: geometry.offsetX, y: 0, width: geometry.width, height: 4)
                        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(.accentColor))
                    }
                    .frame(width: Self.layoutWidth, height: 4)
                }
            } else {
                Circle().fill(isActive ? Color.accentColor : MonitorTheme.muted).frame(width: 4, height: 4)
            }
        }
        .frame(width: Self.layoutWidth, height: Self.layoutWidth, alignment: .leading)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ActivityStatusRow: View {
    @Environment(\.activityStatusLayoutObserver) private var layoutObserver
    let text: String
    let isActive: Bool
    let fontSize: CGFloat
    var leadingSpacing: CGFloat = 6

    var body: some View {
        HStack(alignment: .top, spacing: leadingSpacing) {
            ActivityIndicator(isActive: isActive)
                .background {
                    if layoutObserver != nil {
                        GeometryReader { geometry in
                            Color.clear.preference(key: ActivityStatusFramesKey.self,
                                value: ActivityStatusFrames(indicator: geometry.frame(in: .named("activity-status-row"))))
                        }
                    }
                }
                .padding(.top, 1)
            TruncatingText(text: text, font: .systemFont(ofSize: fontSize), color: .secondaryLabelColor)
                .frame(maxWidth: .infinity, minHeight: 17, alignment: .leading)
                .background {
                    if layoutObserver != nil {
                        GeometryReader { geometry in
                            Color.clear.preference(key: ActivityStatusFramesKey.self,
                                value: ActivityStatusFrames(title: geometry.frame(in: .named("activity-status-row"))))
                        }
                    }
                }
        }
        .coordinateSpace(name: "activity-status-row")
        .onPreferenceChange(ActivityStatusFramesKey.self) { frames in
            if let indicator = frames.indicator, let title = frames.title {
                layoutObserver?(indicator, title)
            }
        }
    }
}

private struct ActivityStatusFrames: Equatable {
    var indicator: CGRect?
    var title: CGRect?
}

private struct ActivityStatusFramesKey: PreferenceKey {
    static var defaultValue = ActivityStatusFrames()
    static func reduce(value: inout ActivityStatusFrames, nextValue: () -> ActivityStatusFrames) {
        let next = nextValue()
        if let indicator = next.indicator { value.indicator = indicator }
        if let title = next.title { value.title = title }
    }
}

private struct ActivityStatusLayoutObserverKey: EnvironmentKey {
    static var defaultValue: ((CGRect, CGRect) -> Void)? = nil
}

extension EnvironmentValues {
    var activityStatusLayoutObserver: ((CGRect, CGRect) -> Void)? {
        get { self[ActivityStatusLayoutObserverKey.self] }
        set { self[ActivityStatusLayoutObserverKey.self] = newValue }
    }
}
