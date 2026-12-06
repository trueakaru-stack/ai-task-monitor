import AppKit
import SwiftUI

enum MonitorTheme {
    static let surface = Color(nsColor: .windowBackgroundColor)
    static let raised = Color(nsColor: .controlBackgroundColor)
    static let border = Color(nsColor: .separatorColor)
    static let primary = Color(nsColor: .labelColor)
    static let secondary = Color(nsColor: .secondaryLabelColor)
    static let muted = Color(nsColor: .tertiaryLabelColor)
    static let compactHiddenCountText = NSColor(name: nil) { appearance in
        let match = appearance.bestMatch(from: [.accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
                                                .darkAqua, .aqua])
        if match == .accessibilityHighContrastAqua || match == .accessibilityHighContrastDarkAqua {
            return .labelColor
        }
        let component: CGFloat = match == .darkAqua ? 172.0 / 255.0 : 87.0 / 255.0
        return NSColor(srgbRed: component, green: component, blue: component, alpha: 1)
    }
    static let track = Color(nsColor: .separatorColor).opacity(0.72)
    static let tooltip = Color(nsColor: .underPageBackgroundColor)
}

struct Squircle: Shape {
    var radius: CGFloat = 14

    func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
    }
}
