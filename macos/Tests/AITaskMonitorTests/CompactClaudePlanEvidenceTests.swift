import AppKit
import CoreGraphics
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import AITaskMonitor

// Captures only this test process's synthetic window on an isolated hosted runner.
final class CompactClaudePlanEvidenceTests: XCTestCase {
    @available(macOS 14.0, *)
    @MainActor
    func testClaudePlanAndNoteFitWithMultipleProviders() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["GITHUB_ACTIONS"] == "true", environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS", environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              environment["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw CocoaError(.fileWriteNoPermission)
        }
        guard CGPreflightScreenCaptureAccess() else {
            throw XCTSkip("Native screen capture is unavailable on the hosted runner")
        }
        let output = try claudeSyntheticDirectory(prefix: "aitm-claude-compact-")
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.prohibited)
        defer { AppLanguage.previewOverride = nil }

        func descendants(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap(descendants)
        }

        for (language, languageName) in [(AppLanguage.ru, "ru"), (AppLanguage.en, "en")] {
            AppLanguage.previewOverride = language
            for confirmed in [true, false] {
                for (appearanceName, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    let codex = MonitoredTask(id: "synthetic-codex", provider: .codex,
                        title: "Review another task", activity: "Checking results", isActive: true,
                        progress: nil, progressKind: .none, steps: [], updatedAt: .distantPast)
                    let claude = MonitoredTask(id: "synthetic-claude", provider: .claude,
                        title: "Review event loading", activity: "", isActive: true,
                        progress: confirmed ? 33 : nil, progressKind: confirmed ? .approximate : .none,
                        steps: [TaskStep(title: "Inspect the source", status: .done),
                                TaskStep(title: "Check processing", status: .active),
                                TaskStep(title: "Review results", status: .pending)],
                        updatedAt: .distantPast, planConfirmed: confirmed,
                        lastKnownActivity: "Checking the event source", lastActivityIdentityConfirmed: true)
                    XCTAssertNotNil(claude.planStatusNote)
                    XCTAssertEqual(claude.compactProgressLabel != nil, confirmed)
                    let store = TaskStore(previewTasks: [codex, claude])
                    store.isCompact = true
                    XCTAssertEqual(store.compactProviders.count, 2)
                    let dot = try XCTUnwrap(store.compactDots.first { $0.task.id == claude.id })
                    store.selectCompactTask(dot: dot)
                    XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, claude.id)

                    let host = NSHostingView(rootView: RootView().environmentObject(store))
                    let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 372, height: 165),
                        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                        backing: .buffered, defer: false)
                    window.titleVisibility = .hidden
                    window.titlebarAppearsTransparent = true
                    window.isReleasedWhenClosed = false
                    window.appearance = NSAppearance(named: appearance)
                    window.contentView = host
                    window.orderFrontRegardless()
                    defer { window.close() }
                    try await Task.sleep(nanoseconds: 1_200_000_000)
                    host.layoutSubtreeIfNeeded()
                    window.displayIfNeeded()
                    let scroll = try XCTUnwrap(descendants(host).compactMap { $0 as? NSScrollView }.first)
                    let document = try XCTUnwrap(scroll.documentView)
                    let overflow = document.bounds.height - scroll.contentView.bounds.height
                    let state = confirmed ? "confirmed" : "unconfirmed"
                    print("CLAUDE_COMPACT_LAYOUT language=\(languageName) state=\(state) appearance=\(appearanceName) window=\(window.frame.height) document=\(document.bounds.height) viewport=\(scroll.contentView.bounds.height) overflow=\(overflow)")
                    XCTAssertEqual(window.frame.height, 165, accuracy: 0.5)
                    XCTAssertLessThanOrEqual(overflow, 1, "The selected Claude task and note must fit without scrolling")
                    let fields = descendants(host).compactMap { $0 as? TruncatingTextField }
                    for text in [claude.title, claude.displayedActivity] {
                        let field = try XCTUnwrap(fields.first { $0.stringValue == text })
                        XCTAssertGreaterThanOrEqual(field.visibleRect.height, field.bounds.height - 1)
                    }

                    let available = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                    let ownWindow = try XCTUnwrap(available.windows.first {
                        $0.windowID == CGWindowID(window.windowNumber) &&
                        $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
                    })
                    let configuration = SCStreamConfiguration()
                    let scale = window.screen?.backingScaleFactor ?? 1
                    configuration.width = max(1, Int(window.frame.width * scale))
                    configuration.height = max(1, Int(window.frame.height * scale))
                    configuration.showsCursor = false
                    let capture = try await SCScreenshotManager.captureImage(
                        contentFilter: SCContentFilter(desktopIndependentWindow: ownWindow), configuration: configuration)
                    let bitmap = NSBitmapImageRep(cgImage: capture)
                    let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    let file = output.appendingPathComponent("claude-plan-\(state)-\(languageName)-\(appearanceName).png")
                    try codexAtomicFixtureWrite(png, to: file)
                    window.close()
                }
            }
        }
    }
}
