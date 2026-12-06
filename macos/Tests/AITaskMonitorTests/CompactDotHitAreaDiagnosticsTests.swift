import AppKit
import SwiftUI
import XCTest
@testable import AITaskMonitor

// Compares the same synthetic dot hit with and without the more-tasks label.
final class CompactDotHitAreaDiagnosticsTests: XCTestCase {
    @MainActor
    func testDotHitWithAndWithoutMoreLabel() throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["GITHUB_ACTIONS"] == "true", environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS", environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              environment["AITM_SYNTHETIC_REQUIRED"] == "1", environment["AITM_MACOS_UI_EVENT_TEST"] == "1" else {
            throw CocoaError(.fileWriteNoPermission)
        }
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.prohibited)
        let tasks = (0..<4).map { index in
            MonitoredTask(id: "task-\(index)", provider: .codex, title: "Synthetic task \(index)",
                activity: "Checking event processing", isActive: true, progress: nil, progressKind: .none,
                steps: [], updatedAt: .distantPast)
        }
        let store = TaskStore(previewTasks: [])
        store.isCompact = true
        let host = NSHostingView(rootView: RootView().environmentObject(store))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 372, height: 165),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }
        for count in [3, 4] {
            store.testReplacePreviewTasks(Array(tasks.prefix(count)))
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            let targets = store.compactDots
            XCTAssertEqual(targets.count, 3)
            for offset in [-6.0, -5.0, -4.0, -3.0, -2.0, 0.0, 2.0, 4.0, 6.0] as [CGFloat] {
                store.selectCompactTask(dot: targets[2])
                RunLoop.current.run(until: Date().addingTimeInterval(0.1))
                let dotY = host.isFlipped ? host.bounds.maxY - 19 : host.bounds.minY + 19
                let local = NSPoint(x: host.bounds.midX - 13 + offset, y: dotY)
                let point = host.convert(local, to: nil)
                let hit = host.hitTest(local).map { String(describing: type(of: $0)) } ?? "nil"
                func mouse(_ type: NSEvent.EventType) throws -> NSEvent {
                    try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
                }
                let down = try mouse(.leftMouseDown)
                let up = try mouse(.leftMouseUp)
                NSApplication.shared.postEvent(up, atStart: true)
                window.sendEvent(down)
                if let pending = NSApplication.shared.nextEvent(matching: .leftMouseUp, until: Date(),
                                                                inMode: .default, dequeue: true) {
                    if pending.windowNumber == window.windowNumber { window.sendEvent(pending) }
                    else { NSApplication.shared.postEvent(pending, atStart: true) }
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.15))
                let selected = store.compactTasks[store.compactSelectedIndex].id
                print("DOT_HIT count=\(count) offset=\(offset) hit=\(hit) selected=\(selected)")
                if offset == 0 { XCTAssertEqual(selected, targets[0].task.id, "The visible dot center must work") }
            }
        }
    }
}
