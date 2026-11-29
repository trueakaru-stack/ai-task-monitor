import AppKit
import SwiftUI

/// Keeps native scrolling while choosing the requested trackless indicator style.
struct OverlayScrollerProbe: NSViewRepresentable {
    var alwaysVisible = false
    var identifiesTaskList = false
    var usesPlanStyle = false

    func makeNSView(context: Context) -> Probe {
        Probe(frame: .zero, alwaysVisible: alwaysVisible, identifiesTaskList: identifiesTaskList,
              usesPlanStyle: usesPlanStyle)
    }

    func updateNSView(_ view: Probe, context: Context) {
        view.alwaysVisible = alwaysVisible
        view.identifiesTaskList = identifiesTaskList
        view.usesPlanStyle = usesPlanStyle
        view.configure()
    }

    class TracklessScroller: NSScroller {
        override var isOpaque: Bool { false }

        override func draw(_ dirtyRect: NSRect) {
            if isEnabled && knobProportion < 1 { drawKnob() }
        }
    }

    // The plan uses the same thumb geometry and theme colors as the
    // established Windows task-card scrollbar. Native tracking stays intact.
    final class PlanScroller: TracklessScroller {
        static let thumbWidth: CGFloat = 5
        static let verticalInset: CGFloat = 2
        static let minimumThumbHeight: CGFloat = 32
        private var knobTracking: NSTrackingArea?
        private var trackedKnob = NSRect.zero
        private var hoveringKnob = false
        private var sourceKnobProportion: CGFloat = 1
        private var measuredSlotHeight: CGFloat = 0
        private var minimumProportionCorrection: CGFloat = 0
        #if DEBUG
        var testKnobHovered: Bool { hoveringKnob }
        #endif

        override var knobProportion: CGFloat {
            get { super.knobProportion }
            set {
                sourceKnobProportion = newValue
                applyMinimumThumbHeight()
            }
        }

        override func layout() {
            super.layout()
            applyMinimumThumbHeight()
        }

        private func applyMinimumThumbHeight() {
            let slot = super.rect(for: .knobSlot)
            guard slot.height > 0 else {
                super.knobProportion = sourceKnobProportion
                return
            }
            if slot.height != measuredSlotHeight {
                measuredSlotHeight = slot.height
                minimumProportionCorrection = 0
            }
            let minimum = min(1, Self.minimumThumbHeight / slot.height + minimumProportionCorrection)
            let proportion = max(sourceKnobProportion, minimum)
            if abs(super.knobProportion - proportion) > 0.000_001 {
                super.knobProportion = proportion
            }
            let actualHeight = super.rect(for: .knob).height
            if sourceKnobProportion < 1, proportion < 1, actualHeight > 0, actualHeight < Self.minimumThumbHeight {
                minimumProportionCorrection += (Self.minimumThumbHeight - actualHeight + 0.5) / slot.height
                super.knobProportion = min(1, max(sourceKnobProportion,
                    Self.minimumThumbHeight / slot.height + minimumProportionCorrection))
            }
        }

        func paintedKnobRect() -> NSRect {
            let knob = rect(for: .knob)
            let width = min(Self.thumbWidth, knob.width)
            let inset = min(Self.verticalInset, knob.height / 2)
            return NSRect(x: knob.midX - width / 2, y: knob.minY + inset,
                          width: width, height: max(0, knob.height - inset * 2))
        }

        static func knobColor(appearance: NSAppearance, hovering: Bool) -> NSColor {
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let component: CGFloat = dark ? (hovering ? 116 : 85) : (hovering ? 143 : 179)
            return NSColor(srgbRed: component / 255, green: component / 255,
                           blue: component / 255, alpha: 1)
        }

        override func drawKnob() {
            updateKnobTracking()
            let painted = paintedKnobRect()
            guard painted.width > 0, painted.height > 0 else { return }
            Self.knobColor(appearance: effectiveAppearance, hovering: hoveringKnob).setFill()
            NSBezierPath(roundedRect: painted, xRadius: painted.width / 2, yRadius: painted.width / 2).fill()
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            updateKnobTracking()
        }

        private func updateKnobTracking() {
            let knob = rect(for: .knob)
            guard knob != trackedKnob || knobTracking == nil else { return }
            if let knobTracking { removeTrackingArea(knobTracking) }
            trackedKnob = knob
            guard !knob.isEmpty, let window else {
                knobTracking = nil
                hoveringKnob = false
                return
            }
            hoveringKnob = knob.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
            var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways]
            if hoveringKnob { options.insert(.assumeInside) }
            let area = NSTrackingArea(rect: knob, options: options, owner: self, userInfo: nil)
            addTrackingArea(area)
            knobTracking = area
        }

        override func mouseEntered(with event: NSEvent) {
            hoveringKnob = true
            needsDisplay = true
        }

        override func mouseExited(with event: NSEvent) {
            hoveringKnob = false
            needsDisplay = true
        }
    }

    final class Probe: NSView {
        var alwaysVisible: Bool
        var identifiesTaskList: Bool
        var usesPlanStyle: Bool
        private weak var observedScrollView: NSScrollView?
        private var scrollerStyleObservation: NSKeyValueObservation?

        init(frame: NSRect, alwaysVisible: Bool = false, identifiesTaskList: Bool = false,
             usesPlanStyle: Bool = false) {
            self.alwaysVisible = alwaysVisible
            self.identifiesTaskList = identifiesTaskList
            self.usesPlanStyle = usesPlanStyle
            super.init(frame: frame)
        }

        required init?(coder: NSCoder) { return nil }

        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            configure()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            configure()
        }

        override func layout() {
            super.layout()
            configure()
        }

        func configure() {
            guard let scrollView = enclosingScrollView else {
                scrollerStyleObservation = nil
                observedScrollView = nil
                return
            }
            if observedScrollView !== scrollView {
                observedScrollView = scrollView
                scrollerStyleObservation = scrollView.observe(\.scrollerStyle, options: [.new]) { [weak self] _, _ in
                    DispatchQueue.main.async { [weak self] in self?.configure() }
                }
            }
            if alwaysVisible {
                if scrollView.scrollerStyle != .legacy { scrollView.scrollerStyle = .legacy }
                if usesPlanStyle && !(scrollView.verticalScroller is PlanScroller) {
                    scrollView.verticalScroller = PlanScroller(frame: .zero)
                } else if !usesPlanStyle && (scrollView.verticalScroller is PlanScroller ||
                                             !(scrollView.verticalScroller is TracklessScroller)) {
                    scrollView.verticalScroller = TracklessScroller(frame: .zero)
                }
                scrollView.hasVerticalScroller = true
                scrollView.autohidesScrollers = true
            } else if scrollView.scrollerStyle != .overlay {
                scrollView.scrollerStyle = .overlay
            }
        }
    }
}
