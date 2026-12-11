import AppKit
import CoreGraphics
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import AITaskMonitor

// Hosted-only measurements of the real settings controls; no production styling is changed.
final class SettingsMenuWidthEvidenceTests: XCTestCase {
    @available(macOS 14.0, *)
    @MainActor
    func testCaptureAndMeasureSixMenus() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["GITHUB_ACTIONS"] == "true", env["RUNNER_ENVIRONMENT"] == "github-hosted",
              env["RUNNER_OS"] == "macOS", env["AITM_MACOS_TEST_SANDBOX"] == "1",
              env["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw XCTSkip("Settings evidence requires the isolated hosted runner")
        }
        let output = try claudeSyntheticDirectory(prefix: "aitm-settings-menu-width-")
        guard CGPreflightScreenCaptureAccess() else {
            throw NSError(domain: "SyntheticSettingsEvidence", code: 1)
        }
        NSApplication.shared.setActivationPolicy(.prohibited)
        defer { AppLanguage.previewOverride = nil }
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        var records: [[String: Any]] = []
        for language in [AppLanguage.ru, .en] {
            AppLanguage.previewOverride = language
            for dark in [false, true] {
                let suite = "AITaskMonitor.synthetic-menu-width." + UUID().uuidString
                let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
                defer { defaults.removePersistentDomain(forName: suite) }
                let store = TaskStore.preview()
                store.showsSettings = true
                let view = RootView().environmentObject(store)
                    .environment(\.colorScheme, dark ? .dark : .light)
                    .environment(\.settingsPreviewClaude, .unconfirmed)
                    .environment(\.settingsPreviewCloud, .disconnected)
                    .environment(\.settingsPreviewKimi, .disconnected)
                    .environment(\.settingsPreviewHermes, .absent)
                    .defaultAppStorage(defaults)
                let host = NSHostingView(rootView: view)
                host.frame = NSRect(x: 0, y: 0, width: 560, height: 700)
                let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 560, height: 700),
                                      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                      backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.titleVisibility = .hidden
                window.titlebarAppearsTransparent = true
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                window.contentView = host
                window.orderFrontRegardless()
                defer { window.close() }
                try await Task.sleep(nanoseconds: 1_200_000_000)
                host.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                let probe = try XCTUnwrap(descendants(host).compactMap { $0 as? OverlayScrollerProbe.Probe }.first)
                let scroll = try XCTUnwrap(probe.enclosingScrollView)
                let document = try XCTUnwrap(scroll.documentView)
                let menus = descendants(host).compactMap { $0 as? NSPopUpButton }
                    .filter { [7, 8, 10, 30, 100].contains($0.numberOfItems) }
                    .sorted {
                        let a = $0.convert($0.bounds, to: document)
                        let b = $1.convert($1.bounds, to: document)
                        return document.isFlipped ? a.minY < b.minY : a.maxY > b.maxY
                    }
                XCTAssertEqual(menus.map(\.numberOfItems), [7, 10, 30, 100, 8, 30])
                guard menus.count == 6 else { throw NSError(domain: "SyntheticSettingsEvidence", code: 2) }
                let firstWidth = menus[0].bounds.width
                var rowData: [[String: Any]] = []
                for (index, menu) in menus.enumerated() {
                    XCTAssertEqual(menu.bounds.width, firstWidth, accuracy: 0.5,
                                   "All six visible control frames must have the same width")
                    let parent = try XCTUnwrap(menu.superview)
                    let alignment = parent.convert(menu.alignmentRect(forFrame: menu.frame), to: host)
                    let popup = NSPopUpButton(frame: .zero, pullsDown: false)
                    popup.controlSize = .large
                    popup.addItems(withTitles: menu.itemTitles)
                    let wholeFitting = popup.fittingSize.width
                    var widestSelected: CGFloat = 0
                    var widestActual: CGFloat = 0
                    let originalSelection = menu.indexOfSelectedItem
                    guard originalSelection >= 0 else { throw NSError(domain: "SyntheticSettingsEvidence", code: 3) }
                    for option in menu.itemTitles.indices {
                        popup.selectItem(at: option)
                        widestSelected = max(widestSelected, popup.fittingSize.width)
                        menu.selectItem(at: option)
                        widestActual = max(widestActual, menu.fittingSize.width)
                    }
                    menu.selectItem(at: originalSelection)
                    rowData.append(["row": index + 1, "itemCount": menu.numberOfItems,
                        "boundsWidth": Double(menu.bounds.width), "frameWidth": Double(menu.frame.width),
                        "alignmentWidth": Double(alignment.width), "alignmentRight": Double(alignment.maxX),
                        "currentFittingWidth": Double(menu.fittingSize.width),
                        "allItemsFittingWidth": Double(wholeFitting), "widestSelectedFittingWidth": Double(widestSelected),
                        "widestActualFittingWidth": Double(widestActual)])
                }
                let clip = scroll.contentView
                let overflow = max(0, document.bounds.height - clip.bounds.height)
                let scale = window.screen?.backingScaleFactor ?? 1
                var seenRows = Set<Int>()
                var captures: [[String: Any]] = []
                for (position, anchor) in [("journal", menus[0]), ("loop", menus[4])] {
                    let target = anchor.convert(anchor.bounds, to: document)
                    let proposed = document.isFlipped ? target.minY - 100 : target.maxY - clip.bounds.height + 100
                    let y = min(overflow, max(0, proposed))
                    clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: y))
                    scroll.reflectScrolledClipView(clip)
                    try await Task.sleep(nanoseconds: 300_000_000)
                    host.layoutSubtreeIfNeeded()
                    window.displayIfNeeded()
                    let visibleClip = clip.convert(clip.bounds, to: host)
                    let visible = menus.enumerated().compactMap { index, menu -> Int? in
                        visibleClip.contains(menu.convert(menu.bounds, to: host)) ? index + 1 : nil
                    }
                    seenRows.formUnion(visible)
                    let available = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                    let own = try XCTUnwrap(available.windows.first(where: {
                        $0.windowID == CGWindowID(window.windowNumber) &&
                        $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
                    }))
                    let config = SCStreamConfiguration()
                    config.width = max(1, Int(window.frame.width * scale))
                    config.height = max(1, Int(window.frame.height * scale))
                    config.showsCursor = false
                    let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: own), configuration: config)
                    let png = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                    let name = "settings-\(language.rawValue)-\(dark ? "dark" : "light")-\(position)-native.png"
                    try codexAtomicFixtureWrite(png, to: output.appendingPathComponent(name))
                    captures.append(["screen": name, "visibleRows": visible])
                }
                XCTAssertEqual(seenRows, Set(1...6), "Every menu must appear fully in a native screenshot")
                records.append(["language": language.rawValue, "theme": dark ? "dark" : "light", "scale": Double(scale),
                                "captures": captures, "menus": rowData])
                print("AITM_MENU_WIDTH \(language.rawValue) \(dark ? "dark" : "light") \(rowData)")
                window.close()
            }
        }
        let json = try JSONSerialization.data(withJSONObject: records, options: [.prettyPrinted, .sortedKeys])
        try codexAtomicFixtureWrite(json, to: output.appendingPathComponent("measurements.json"))
    }
}
