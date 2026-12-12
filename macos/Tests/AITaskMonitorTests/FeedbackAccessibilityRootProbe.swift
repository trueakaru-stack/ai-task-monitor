import AppKit
import ApplicationServices
import SwiftUI
import XCTest
@testable import AITaskMonitor

// Diagnostic only: inspect real accessibility objects in the disposable
// native window. This never reads or writes the clipboard.
final class FeedbackAccessibilityRootProbe: XCTestCase {
    @MainActor
    func testNativeAndSwiftUIAccessibilityControls() throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["AITM_FEEDBACK_SYNTHETIC_CI"] == "1",
              environment["GITHUB_ACTIONS"] == "true", environment["CI"] == "true",
              environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS",
              let temporary = environment["RUNNER_TEMP"],
              let fixture = environment["AITM_FEEDBACK_SYNTHETIC_ROOT"],
              fixture.hasPrefix(temporary + "/aitm-feedback-") else {
            XCTFail("The diagnostic requires its disposable hosted fixture.")
            return
        }
        _ = NSApplication.shared

        func inspect(_ view: NSView, label: String, control: String) {
            let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 560, height: 700),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            defer { window.close() }
            view.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(1.2))
            view.layoutSubtreeIfNeeded()

            var visited: Set<ObjectIdentifier> = []
            var found: [any NSAccessibilityProtocol] = []
            func collect(_ value: Any, depth: Int = 0) {
                guard depth < 40, let item = value as? any NSAccessibilityProtocol,
                      visited.insert(ObjectIdentifier(item as AnyObject)).inserted else { return }
                let children = item.accessibilityChildren() ?? []
                let role = item.accessibilityRole()?.rawValue ?? "<none>"
                let itemLabel = item.accessibilityLabel() ?? item.accessibilityTitle() ?? "<none>"
                print("Synthetic \(control) AX depth=\(depth) role=\(role) control=\(itemLabel == label) children=\(children.count)")
                // This isolated AppKit window has exactly one button; the
                // window exposes its AX proxy rather than the raw NSButton.
                if control == "AppKit" ? role == "AXButton" : itemLabel == label { found.append(item) }
                for child in children { collect(child, depth: depth + 1) }
            }
            collect(NSApp as Any)
            collect(window)
            collect(view)
            XCTAssertEqual(found.count, 1, "The synthetic \(control) control must be accessible.")
            XCTAssertEqual(found.first?.accessibilityRole(), .button)
        }

        let native = NSButton(title: "Synthetic AppKit control", target: nil, action: nil)
        native.setAccessibilityLabel("Synthetic AppKit control")
        inspect(native, label: "Synthetic AppKit control", control: "AppKit")
        let swiftUI = NSHostingView(rootView: Button("Synthetic SwiftUI control") {}
            .accessibilityLabel(Text("Synthetic SwiftUI control"))
            .frame(width: 200, height: 50))
        inspect(swiftUI, label: "Synthetic SwiftUI control", control: "SwiftUI")
    }

    @MainActor
    func testWindowAndApplicationAccessibilityRoots() throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["AITM_FEEDBACK_SYNTHETIC_CI"] == "1",
              environment["GITHUB_ACTIONS"] == "true", environment["CI"] == "true",
              environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS",
              let temporary = environment["RUNNER_TEMP"],
              let fixture = environment["AITM_FEEDBACK_SYNTHETIC_ROOT"],
              fixture.hasPrefix(temporary + "/aitm-feedback-") else {
            XCTFail("The diagnostic requires its disposable hosted fixture.")
            return
        }
        _ = NSApplication.shared
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let store = TaskStore.preview()
        store.showsSettings = true
        let root = RootView().environmentObject(store).environment(\.settingsPreviewEnd, true)
            .frame(width: 560, height: 700)
        let host = NSHostingView(rootView: root)
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 560, height: 700),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        host.layoutSubtreeIfNeeded()

        print("Synthetic process accessibility trusted: \(AXIsProcessTrusted())")
        var visited: Set<ObjectIdentifier> = []
        var found: [any NSAccessibilityProtocol] = []
        func collect(_ value: Any, depth: Int = 0) {
            guard depth < 40, let item = value as? any NSAccessibilityProtocol,
                  visited.insert(ObjectIdentifier(item as AnyObject)).inserted else { return }
            let children = item.accessibilityChildren() ?? []
            let role = item.accessibilityRole()?.rawValue ?? "<none>"
            let label = item.accessibilityLabel() ?? item.accessibilityTitle() ?? "<none>"
            print("Synthetic AX depth=\(depth) role=\(role) copyButton=\(label == "Copy email address") children=\(children.count)")
            if label == "Copy email address" { found.append(item) }
            for child in children { collect(child, depth: depth + 1) }
        }
        collect(NSApp as Any)
        collect(window)
        collect(host)
        XCTAssertEqual(found.count, 1, "The native window must expose exactly one accessible copy button.")
        XCTAssertEqual(found.first?.accessibilityRole(), .button)
    }
}
