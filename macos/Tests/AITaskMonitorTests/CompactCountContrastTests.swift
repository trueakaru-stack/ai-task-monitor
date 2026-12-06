import AppKit
import CoreGraphics
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import AITaskMonitor

#if DEBUG
private final class CompactCountContrastState: ObservableObject {
    @Published var simulatedHighContrast: Bool?
}

private struct CompactCountContrastFixture<Content: View>: View {
    @ObservedObject var state: CompactCountContrastState
    let content: Content

    var body: some View {
        content.environment(\.compactCountTestHighContrast, state.simulatedHighContrast)
    }
}

// Captures only synthetic windows on an isolated hosted runner.
final class CompactCountContrastTests: XCTestCase {
    @available(macOS 14.0, *)
    @MainActor
    func testCompactCountContrastAndNativeEvidence() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["GITHUB_ACTIONS"] == "true", environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS", environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              environment["AITM_SYNTHETIC_REQUIRED"] == "1", environment["AITM_MACOS_UI_EVENT_TEST"] == "1" else {
            throw CocoaError(.fileWriteNoPermission)
        }
        guard CGPreflightScreenCaptureAccess() else {
            throw XCTSkip("Native screen capture is unavailable on the hosted runner")
        }
        let output = try claudeSyntheticDirectory(prefix: "aitm-compact-count-contrast-")
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.prohibited)
        XCTAssertFalse(NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast,
                       "The runner must use the real standard system contrast for this fixture")
        defer { AppLanguage.previewOverride = nil }

        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        func task(_ index: Int) -> MonitoredTask {
            MonitoredTask(id: "synthetic-\(index)", provider: .codex, title: "Review event loading",
                activity: "Checking event processing", isActive: true, progress: nil, progressKind: .none,
                steps: [], updatedAt: .distantPast)
        }
        func luminance(_ components: (CGFloat, CGFloat, CGFloat)) -> Double {
            func channel(_ value: CGFloat) -> Double {
                let v = Double(value)
                return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(components.0) + 0.7152 * channel(components.1) + 0.0722 * channel(components.2)
        }
        func ratio(foreground: NSColor, background: NSColor) throws -> Double {
            let fg = try XCTUnwrap(foreground.usingColorSpace(.sRGB))
            let bg = try XCTUnwrap(background.usingColorSpace(.sRGB))
            let alpha = fg.alphaComponent
            let rendered = (fg.redComponent * alpha + bg.redComponent * (1 - alpha),
                            fg.greenComponent * alpha + bg.greenComponent * (1 - alpha),
                            fg.blueComponent * alpha + bg.blueComponent * (1 - alpha))
            let a = luminance(rendered)
            let b = luminance((bg.redComponent, bg.greenComponent, bg.blueComponent))
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
        func capture(_ window: NSWindow, name: String?) async throws -> NSBitmapImageRep {
            let available = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let ownWindow = try XCTUnwrap(available.windows.first {
                $0.windowID == CGWindowID(window.windowNumber) &&
                    $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
            })
            let config = SCStreamConfiguration()
            let scale = window.screen?.backingScaleFactor ?? 1
            config.width = max(1, Int(window.frame.width * scale))
            config.height = max(1, Int(window.frame.height * scale))
            config.showsCursor = false
            let cgImage = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: ownWindow), configuration: config)
            let bitmap = NSBitmapImageRep(cgImage: cgImage)
            if let name {
                let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try codexAtomicFixtureWrite(png, to: output.appendingPathComponent(name + ".png"))
            }
            return bitmap
        }
        func checkContrast(_ field: TruncatingTextField, bitmap: NSBitmapImageRep,
                           appearance: NSAppearance.Name, label: String, shouldLog: Bool = true) throws {
            let resolvedAppearance = field.effectiveAppearance
            let isHigh = appearance == .accessibilityHighContrastAqua || appearance == .accessibilityHighContrastDarkAqua
            let isDark = appearance == .darkAqua || appearance == .accessibilityHighContrastDarkAqua
            let match = resolvedAppearance.bestMatch(from: [.darkAqua, .aqua])
            XCTAssertEqual(match, isDark ? .darkAqua : .aqua, "The requested light or dark appearance must reach the label")
            var resolvedForeground: NSColor?
            var resolvedSystemLabel: NSColor?
            resolvedAppearance.performAsCurrentDrawingAppearance {
                resolvedForeground = field.textColor?.usingColorSpace(.sRGB)
                resolvedSystemLabel = NSColor.labelColor.usingColorSpace(.sRGB)
            }
            let foreground = try XCTUnwrap(resolvedForeground)
            let x = min(bitmap.pixelsWide - 1, Int(CGFloat(bitmap.pixelsWide) * 300 / 372))
            let y = min(bitmap.pixelsHigh - 1, Int(CGFloat(bitmap.pixelsHigh) * 146 / 165))
            let background = try XCTUnwrap(bitmap.colorAt(x: x, y: y))
            let value = try ratio(foreground: foreground, background: background)
            if shouldLog {
                print("COMPACT_COUNT_CONTRAST \(label) mode=\(isHigh ? "simulated-high" : "system-standard") appearance=\(appearance.rawValue) ratio=\(value)")
            }
            XCTAssertGreaterThanOrEqual(value, 4.5, "The label must remain readable against the rendered background")
            if isHigh {
                let actualSRGB = try XCTUnwrap(foreground.usingColorSpace(.sRGB))
                let expectedSRGB = try XCTUnwrap(resolvedSystemLabel)
                XCTAssertEqual(actualSRGB.redComponent, expectedSRGB.redComponent, accuracy: 0.01)
                XCTAssertEqual(actualSRGB.greenComponent, expectedSRGB.greenComponent, accuracy: 0.01)
                XCTAssertEqual(actualSRGB.blueComponent, expectedSRGB.blueComponent, accuracy: 0.01)
                XCTAssertEqual(actualSRGB.alphaComponent, expectedSRGB.alphaComponent, accuracy: 0.01)
            } else {
                let actual = try XCTUnwrap(foreground.usingColorSpace(.sRGB))
                let expected: CGFloat = appearance == .darkAqua ? 172.0 / 255.0 : 87.0 / 255.0
                XCTAssertEqual(actual.redComponent, expected, accuracy: 0.005)
                XCTAssertEqual(actual.greenComponent, expected, accuracy: 0.005)
                XCTAssertEqual(actual.blueComponent, expected, accuracy: 0.005)
                XCTAssertEqual(actual.alphaComponent, 1, accuracy: 0.005)
            }
        }

        let appearances: [(String, NSAppearance.Name)] = [
            ("light", .aqua), ("dark", .darkAqua),
            ("simulated-high-light", .accessibilityHighContrastAqua),
            ("simulated-high-dark", .accessibilityHighContrastDarkAqua)
        ]
        for (_, name) in appearances {
            let requested = try XCTUnwrap(NSAppearance(named: name))
            var actual: NSColor?
            var expected: NSColor?
            requested.performAsCurrentDrawingAppearance {
                actual = MonitorTheme.compactHiddenCountText.usingColorSpace(.sRGB)
                if name == .accessibilityHighContrastAqua || name == .accessibilityHighContrastDarkAqua {
                    expected = NSColor.labelColor.usingColorSpace(.sRGB)
                } else {
                    let component: CGFloat = name == .darkAqua ? 172.0 / 255.0 : 87.0 / 255.0
                    expected = NSColor(srgbRed: component, green: component, blue: component, alpha: 1)
                }
            }
            let actualSRGB = try XCTUnwrap(actual)
            let expectedSRGB = try XCTUnwrap(expected)
            XCTAssertEqual(actualSRGB.redComponent, expectedSRGB.redComponent, accuracy: 0.005)
            XCTAssertEqual(actualSRGB.greenComponent, expectedSRGB.greenComponent, accuracy: 0.005)
            XCTAssertEqual(actualSRGB.blueComponent, expectedSRGB.blueComponent, accuracy: 0.005)
            XCTAssertEqual(actualSRGB.alphaComponent, expectedSRGB.alphaComponent, accuracy: 0.005)
            print("COMPACT_COUNT_DYNAMIC_COLOR requested=\(name.rawValue) verified")
        }
        for (language, languageName) in [(AppLanguage.ru, "ru"), (AppLanguage.en, "en")] {
            AppLanguage.previewOverride = language
            for (appearanceName, appearance) in appearances {
                let isHigh = appearance == .accessibilityHighContrastAqua || appearance == .accessibilityHighContrastDarkAqua
                let contrastState = CompactCountContrastState()
                contrastState.simulatedHighContrast = isHigh ? true : nil
                let store = TaskStore(previewTasks: [])
                store.isCompact = true
                var dots: CGRect?
                let view = RootView().environmentObject(store)
                    .environment(\.compactDotsFrameObserver, { dots = $0 })
                let host = NSHostingView(rootView: CompactCountContrastFixture(state: contrastState, content: view))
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
                var dotCenter: CGFloat?

                for count in [1, 2, 5] {
                    let tasks = (0..<(count + 3)).map(task)
                    store.testSetExternalAvailability(previous: tasks, unavailable: [], partiallyUnavailable: [])
                    try await Task.sleep(nanoseconds: 400_000_000)
                    host.layoutSubtreeIfNeeded()
                    window.displayIfNeeded()
                    XCTAssertEqual(window.frame.height, 165, accuracy: 0.5)
                    let dotsFrame = try XCTUnwrap(dots)
                    XCTAssertEqual(dotsFrame.height, 18, accuracy: 0.5)
                    if let dotCenter { XCTAssertEqual(dotsFrame.midY, dotCenter, accuracy: 0.5) }
                    else { dotCenter = dotsFrame.midY }
                    let text = compactHiddenTaskCountLabel(count)
                    let field = try XCTUnwrap(descendants(host).compactMap { $0 as? TruncatingTextField }
                        .first { $0.stringValue == text })
                    let labelFrame = host.convert(field.bounds, from: field)
                    XCTAssertLessThanOrEqual(labelFrame.maxX, host.bounds.midX - 27,
                                             "The label must not cover the first 18-point button")
                    let bitmap = try await capture(window, name: "count-\(count)-\(languageName)-\(appearanceName)")
                    try checkContrast(field, bitmap: bitmap, appearance: appearance,
                                      label: "count=\(count) language=\(languageName)")

                    let targets = store.compactDots
                    XCTAssertEqual(targets.count, 3)
                    store.selectCompactTask(dot: targets[2])
                    try await Task.sleep(nanoseconds: 100_000_000)
                    let y = host.isFlipped ? host.bounds.maxY - 19 : host.bounds.minY + 19
                    let point = host.convert(NSPoint(x: host.bounds.midX - 18 - 8.5, y: y), to: nil)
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
                    try await Task.sleep(nanoseconds: 150_000_000)
                    XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, targets[0].task.id,
                                   "The edge of the task button must remain clickable beside the label")
                }
                if appearanceName == "light" {
                    let selected = store.compactTasks[store.compactSelectedIndex]
                    let fields = descendants(host).compactMap { $0 as? TruncatingTextField }
                    let title = try XCTUnwrap(fields.first { $0.stringValue == selected.title })
                    let action = try XCTUnwrap(fields.first { $0.stringValue == selected.displayedActivity })
                    let countLabel = try XCTUnwrap(fields.first { $0.stringValue == compactHiddenTaskCountLabel(5) })
                    let originalTitle = host.convert(title.bounds, from: title)
                    let originalAction = host.convert(action.bounds, from: action)
                    let originalLabel = host.convert(countLabel.bounds, from: countLabel)
                    let originalDots = try XCTUnwrap(dots)
                    for (_, nextAppearance) in appearances + [("light", NSAppearance.Name.aqua)] {
                        let nextHigh = nextAppearance == .accessibilityHighContrastAqua ||
                            nextAppearance == .accessibilityHighContrastDarkAqua
                        contrastState.simulatedHighContrast = nextHigh ? true : nil
                        window.appearance = NSAppearance(named: nextAppearance)
                        try await Task.sleep(nanoseconds: 300_000_000)
                        host.layoutSubtreeIfNeeded()
                        window.displayIfNeeded()
                        let currentFields = descendants(host).compactMap { $0 as? TruncatingTextField }
                        let currentTitle = try XCTUnwrap(currentFields.first { $0.stringValue == selected.title })
                        let currentAction = try XCTUnwrap(currentFields.first { $0.stringValue == selected.displayedActivity })
                        let currentLabel = try XCTUnwrap(currentFields.first { $0.stringValue == compactHiddenTaskCountLabel(5) })
                        XCTAssertEqual(host.convert(currentTitle.bounds, from: currentTitle).minY, originalTitle.minY, accuracy: 0.5)
                        XCTAssertEqual(host.convert(currentAction.bounds, from: currentAction).minY, originalAction.minY, accuracy: 0.5)
                        XCTAssertEqual(host.convert(currentLabel.bounds, from: currentLabel).minX, originalLabel.minX, accuracy: 0.5)
                        XCTAssertEqual(host.convert(currentLabel.bounds, from: currentLabel).minY, originalLabel.minY, accuracy: 0.5)
                        XCTAssertEqual(try XCTUnwrap(dots).midY, originalDots.midY, accuracy: 0.5)
                        let bitmap = try await capture(window, name: nil)
                        try checkContrast(currentLabel, bitmap: bitmap, appearance: nextAppearance,
                                          label: "transition language=\(languageName)", shouldLog: false)
                    }
                }
                window.close()

                let longCount = 1_234_567_890_123_456_789
                let longText = compactHiddenTaskCountLabel(longCount)
                let longHost = NSHostingView(rootView: RootView().compactHiddenCountLabel(longCount, dotsWidth: 54)
                    .frame(width: 372, height: 165, alignment: .bottomLeading)
                    .background(MonitorTheme.surface)
                    .environment(\.compactCountTestHighContrast, isHigh ? true : nil))
                let longWindow = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 372, height: 165),
                    styleMask: [.borderless], backing: .buffered, defer: false)
                longWindow.isReleasedWhenClosed = false
                longWindow.appearance = NSAppearance(named: appearance)
                longWindow.contentView = longHost
                longWindow.orderFrontRegardless()
                defer { longWindow.close() }
                try await Task.sleep(nanoseconds: 300_000_000)
                longHost.layoutSubtreeIfNeeded()
                longWindow.displayIfNeeded()
                let field = try XCTUnwrap(descendants(longHost).compactMap { $0 as? TruncatingTextField }
                    .first { $0.stringValue == longText })
                XCTAssertEqual(field.maximumNumberOfLines, 1)
                XCTAssertEqual(field.lineBreakMode, .byTruncatingTail)
                XCTAssertGreaterThan(measuredTaskLabelWidth(longText, font: try XCTUnwrap(field.font)), field.bounds.width)
                XCTAssertEqual(field.accessibilityHelp(), longText)
                let bitmap = try await capture(longWindow, name: "count-long-\(languageName)-\(appearanceName)")
                try checkContrast(field, bitmap: bitmap, appearance: appearance,
                                  label: "count=long language=\(languageName)")
                let point = field.convert(NSPoint(x: field.bounds.midX, y: field.bounds.midY), to: nil)
                let hover = try XCTUnwrap(NSEvent.enterExitEvent(with: .mouseEntered, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: longWindow.windowNumber,
                    context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
                let before = longWindow.childWindows?.count ?? 0
                field.mouseEntered(with: hover)
                XCTAssertEqual(longWindow.childWindows?.count ?? 0, before + 1,
                               "The full truncated label must appear on hover")
                let hint = try XCTUnwrap(longWindow.childWindows?.last?.contentView)
                XCTAssertTrue(descendants(hint).compactMap { $0 as? NSTextField }.contains { $0.stringValue == longText })
                longWindow.close()
            }
        }
    }
}
#endif
