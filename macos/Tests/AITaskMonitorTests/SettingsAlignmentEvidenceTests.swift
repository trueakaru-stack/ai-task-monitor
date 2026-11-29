import AppKit
import CoreGraphics
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import AITaskMonitor

// Isolated hosted-runner evidence for the actual settings screen.
final class SettingsAlignmentEvidenceTests: XCTestCase {
    private final class TallFixtureWindow: NSWindow {
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    }

    @available(macOS 14.0, *)
    @MainActor
    func testCaptureCurrentSettingsAlignment() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["GITHUB_ACTIONS"] == "true", env["RUNNER_ENVIRONMENT"] == "github-hosted",
              env["RUNNER_OS"] == "macOS", env["AITM_MACOS_TEST_SANDBOX"] == "1",
              env["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw XCTSkip("Settings evidence requires the isolated hosted runner")
        }
        let output = try claudeSyntheticDirectory(prefix: "aitm-settings-insets-")
        AppLanguage.previewOverride = .ru
        defer { AppLanguage.previewOverride = nil }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let nativeAccess = CGPreflightScreenCaptureAccess()
        if !nativeAccess { print("Native settings capture unavailable; visual acceptance remains unverified") }

        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        for tall in [false, true] {
            for dark in [false, true] {
                let store = TaskStore(codexReader: CodexTaskReader(codexHome: output.appendingPathComponent("missing-codex")),
                    claudeReader: ClaudeTaskReader(eventFile: output.appendingPathComponent("missing-claude")),
                    previewTasks: [], openCodeConnection: { .disconnected })
                store.setPreviewDeepSeekProfiles()
                store.setPreviewHermesProfile("absent")
                store.showsSettings = true
                let content: AnyView = tall
                    ? AnyView(SettingsView().frame(width: 560, height: 5000, alignment: .top))
                    : AnyView(RootView())
                let view = content.environmentObject(store)
                    .environment(\.settingsPreviewClaude, .connected)
                    .environment(\.settingsPreviewCloud, .disconnected)
                    .environment(\.settingsPreviewKimi, .disconnected)
                    .environment(\.settingsPreviewHermes, .absent)
                    .environment(\.settingsPreviewOpenCode, SettingsPreviewOpenCode(state: { .disconnected }, present: { false }))
                    .environment(\.colorScheme, dark ? .dark : .light)
                let host = NSHostingView(rootView: view)
                let size = NSSize(width: 560, height: tall ? 5000 : 700)
                host.frame = NSRect(origin: .zero, size: size)
                let window: NSWindow = tall
                    ? TallFixtureWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                                        backing: .buffered, defer: false)
                    : NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                               backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                window.contentView = host
                window.orderFrontRegardless()
                defer { window.close() }
                try await Task.sleep(nanoseconds: 900_000_000)
                host.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                let probe = try XCTUnwrap(descendants(host).compactMap { $0 as? OverlayScrollerProbe.Probe }
                    .first { !$0.alwaysVisible && $0.enclosingScrollView != nil })
                let scroll = try XCTUnwrap(probe.enclosingScrollView)
                let document = try XCTUnwrap(scroll.documentView)
                let popups = descendants(host).compactMap { $0 as? NSPopUpButton }
                let deep = try XCTUnwrap(popups.first { $0.itemTitles.contains("Profile One") })
                let hermes = try XCTUnwrap(popups.first { $0.itemTitles.contains("По умолчанию") })
                let journal = try XCTUnwrap(popups.first { $0.numberOfItems == 100 })
                let clip = scroll.contentView
                let overflow = max(0, document.bounds.height - clip.bounds.height)
                let nativeScroller = scroll.verticalScroller
                print("AITM_SETTINGS mode=\(tall ? "short" : "long") theme=\(dark ? "dark" : "light") " +
                      "hostWidth=\(host.bounds.width) clipWidth=\(clip.bounds.width) " +
                      "documentHeight=\(document.bounds.height) clipHeight=\(clip.bounds.height) overflow=\(overflow) " +
                      "style=\(scroll.scrollerStyle == .overlay ? "overlay" : "legacy") " +
                      "scrollerHidden=\(nativeScroller?.isHidden ?? true) scrollerEnabled=\(nativeScroller?.isEnabled ?? false)")
                XCTAssertEqual(overflow > 1, !tall, "The two fixtures must exercise both scrolling states")
                for (name, target) in [("top", nil), ("deepseek", deep), ("hermes", hermes), ("journal", journal)] as [(String, NSPopUpButton?)] {
                    if let target {
                        let targetFrame = target.convert(target.bounds, to: document)
                        let y = min(overflow, max(0, targetFrame.midY - clip.bounds.height / 2))
                        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: y))
                    } else {
                        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: document.isFlipped ? 0 : overflow))
                    }
                    scroll.reflectScrolledClipView(clip)
                    if overflow > 1 { scroll.flashScrollers() }
                    try await Task.sleep(nanoseconds: 250_000_000)
                    host.layoutSubtreeIfNeeded()
                    window.displayIfNeeded()
                    let screenshotName = "settings-\(tall ? "short" : "long")-\(dark ? "dark" : "light")-\(name)"
                    for popup in popups {
                        guard let parent = popup.superview else { continue }
                        let frame = popup.convert(popup.bounds, to: host)
                        let alignment = parent.convert(popup.alignmentRect(forFrame: popup.frame), to: host)
                        let first = popup.itemTitles.first ?? ""
                        print("AITM_SETTINGS_MENU capture=\(screenshotName) items=\(popup.numberOfItems) first=\(first) " +
                              "frame=\(frame) alignment=\(alignment) rightGap=\(host.bounds.maxX - alignment.maxX)")
                    }
                    for segmented in descendants(host).compactMap({ $0 as? NSSegmentedControl }) {
                        guard let parent = segmented.superview else { continue }
                        let frame = segmented.convert(segmented.bounds, to: host)
                        let alignment = parent.convert(segmented.alignmentRect(forFrame: segmented.frame), to: host)
                        print("AITM_SETTINGS_SEGMENT capture=\(screenshotName) segments=\(segmented.segmentCount) " +
                              "frame=\(frame) alignment=\(alignment) rightGap=\(host.bounds.maxX - alignment.maxX)")
                    }
                    if !tall {
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                        host.cacheDisplay(in: host.bounds, to: bitmap)
                        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                        try codexAtomicFixtureWrite(png, to: output.appendingPathComponent("\(screenshotName)-preview.png"))
                        if nativeAccess {
                            do {
                                let available = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                                guard let own = available.windows.first(where: {
                                    $0.windowID == CGWindowID(window.windowNumber) &&
                                        $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
                                }) else {
                                    print("Native settings capture unavailable: test window was not exposed")
                                    continue
                                }
                                let filter = SCContentFilter(desktopIndependentWindow: own)
                                let config = SCStreamConfiguration()
                                let scale = window.screen?.backingScaleFactor ?? 1
                                config.width = max(1, Int(window.frame.width * scale))
                                config.height = max(1, Int(window.frame.height * scale))
                                config.showsCursor = false
                                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                                let native = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                                try codexAtomicFixtureWrite(native, to: output.appendingPathComponent("\(screenshotName)-native.png"))
                            } catch {
                                print("Native settings capture unavailable: \(error)")
                            }
                        }
                    }
                }
                window.close()
            }
        }
    }
}
