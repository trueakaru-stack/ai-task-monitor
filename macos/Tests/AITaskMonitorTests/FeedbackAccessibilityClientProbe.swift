import AppKit
import ApplicationServices
import SwiftUI
import XCTest
@testable import AITaskMonitor

// Queries only the synthetic XCTest process by PID. Never operates the
// clipboard or queries other applications.
final class FeedbackAccessibilityClientProbe: XCTestCase {
    @MainActor
    func testRealAccessibilityClientSeesSyntheticControls() throws {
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

        func inspect(_ view: NSView, target: String, control: String) {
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

            let done = expectation(description: "AX client inspected \(control)")
            let lock = NSLock()
            var matches = 0
            DispatchQueue.global(qos: .userInitiated).async {
                let app = AXUIElementCreateApplication(getpid())
                AXUIElementSetMessagingTimeout(app, 1.0)
                var visited = 0
                var found = 0
                func stringValue(_ element: AXUIElement, _ attribute: CFString) -> String? {
                    var value: CFTypeRef?
                    guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else { return nil }
                    return value as? String
                }
                func collect(_ element: AXUIElement, depth: Int) {
                    guard depth < 24, visited < 200 else { return }
                    visited += 1
                    AXUIElementSetMessagingTimeout(element, 1.0)
                    let role = stringValue(element, kAXRoleAttribute as CFString) ?? "<none>"
                    let title = stringValue(element, kAXTitleAttribute as CFString)
                    let description = stringValue(element, kAXDescriptionAttribute as CFString)
                    let isTarget = title == target || description == target
                    if isTarget && role == "AXButton" { found += 1 }
                    var childrenValue: CFTypeRef?
                    let status = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenValue)
                    let children = childrenValue as? [AXUIElement] ?? []
                    print("Synthetic \(control) AX client depth=\(depth) role=\(role) target=\(isTarget) children=\(children.count) status=\(status.rawValue)")
                    for child in children { collect(child, depth: depth + 1) }
                }
                collect(app, depth: 0)
                lock.lock()
                matches = found
                lock.unlock()
                done.fulfill()
            }
            wait(for: [done], timeout: 20)
            lock.lock()
            let count = matches
            lock.unlock()
            XCTAssertEqual(count, 1, "The public AX client must see one synthetic \(control) button.")
        }

        let swiftUI = NSHostingView(rootView: Button("Synthetic SwiftUI control") {}
            .accessibilityLabel(Text("Synthetic SwiftUI control"))
            .frame(width: 200, height: 50))
        inspect(swiftUI, target: "Synthetic SwiftUI control", control: "SwiftUI")

        let store = TaskStore.preview()
        store.showsSettings = true
        let root = RootView().environmentObject(store).environment(\.settingsPreviewEnd, true)
            .frame(width: 560, height: 700)
        inspect(NSHostingView(rootView: root), target: "Copy email address", control: "feedback")
    }
}
