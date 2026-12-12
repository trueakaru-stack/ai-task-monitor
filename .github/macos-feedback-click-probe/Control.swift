import AppKit
import Darwin
import Foundation
import SwiftUI

@MainActor
final class EventReceiver: NSObject {
    var appKitClicks = 0
    var swiftUIClicks = 0
    @objc func appKitClick(_ sender: Any?) {
        appKitClicks += 1
        NSPasteboard.general.clearContents()
        _ = NSPasteboard.general.setString("synthetic-appkit-click", forType: .string)
    }
    func swiftUIClick() {
        swiftUIClicks += 1
        NSPasteboard.general.clearContents()
        _ = NSPasteboard.general.setString("synthetic-swiftui-click", forType: .string)
    }
}

@main
struct Control {
    @MainActor
    static func main() throws {
        setbuf(stdout, nil)
        alarm(25)
        defer { alarm(0) }
        let env = ProcessInfo.processInfo.environment
        guard env["GITHUB_ACTIONS"] == "true", env["RUNNER_ENVIRONMENT"] == "github-hosted",
              env["RUNNER_OS"] == "macOS", env["AITM_MACOS_TEST_SANDBOX"] == "1",
              env["AITM_SYNTHETIC_TEST_ROOT"] != nil else {
            fatalError("Control is restricted to the hosted synthetic sandbox")
        }
        let app = NSApplication.shared
        let pasteboard = NSPasteboard.general
        defer { pasteboard.clearContents() }
        pasteboard.clearContents()
        guard pasteboard.setString("synthetic-sentinel", forType: .string),
              pasteboard.string(forType: .string) == "synthetic-sentinel" else {
            fatalError("General pasteboard sentinel round trip failed")
        }
        print("Synthetic NSPasteboard.general round trip passed.")
        let receiver = EventReceiver()
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 560, height: 700))
        let button = NSButton(frame: NSRect(x: 174, y: 18.5, width: 28, height: 28))
        button.title = "A"
        button.target = receiver
        button.action = #selector(EventReceiver.appKitClick(_:))
        content.addSubview(button)
        let swiftUI = NSHostingView(rootView: Button("S") { receiver.swiftUIClick() }
            .buttonStyle(.plain).frame(width: 28, height: 28))
        swiftUI.frame = NSRect(x: 236, y: 18.5, width: 28, height: 28)
        content.addSubview(swiftUI)
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 560, height: 700),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = content
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        defer { window.close() }
        content.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        content.layoutSubtreeIfNeeded()
        print("Synthetic control window: visible=\(window.isVisible), key=\(window.isKeyWindow), appActive=\(app.isActive)")
        func click(_ point: NSPoint, number: Int, postMouseUp: Bool = false) throws {
            let now = ProcessInfo.processInfo.systemUptime
            guard let down = NSEvent.mouseEvent(with: .leftMouseDown, location: point,
                modifierFlags: [], timestamp: now, windowNumber: window.windowNumber,
                context: nil, eventNumber: number, clickCount: 1, pressure: 1),
                  let up = NSEvent.mouseEvent(with: .leftMouseUp, location: point,
                modifierFlags: [], timestamp: now + 0.01, windowNumber: window.windowNumber,
                context: nil, eventNumber: number + 1, clickCount: 1, pressure: 0) else {
                fatalError("Cannot construct synthetic mouse events")
            }
            if postMouseUp {
                // AppKit mouse tracking waits for mouseUp while handling mouseDown.
                app.postEvent(up, atStart: false)
                window.sendEvent(down)
            } else {
                window.sendEvent(down)
                window.sendEvent(up)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        try click(NSPoint(x: 250, y: 32.5), number: 1)
        guard receiver.swiftUIClicks == 1,
              pasteboard.string(forType: .string) == "synthetic-swiftui-click" else {
            fatalError("Synthetic NSEvent did not reach the SwiftUI control")
        }
        print("Synchronous NSEvent reached SwiftUI button and wrote general pasteboard.")
        try click(NSPoint(x: 188, y: 32.5), number: 3, postMouseUp: true)
        guard receiver.appKitClicks == 1,
              pasteboard.string(forType: .string) == "synthetic-appkit-click" else {
            fatalError("Synthetic NSEvent did not reach the AppKit control")
        }
        print("NSEvent with posted mouseUp reached AppKit button and wrote general pasteboard.")
    }
}
