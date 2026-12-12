import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import ScreenCaptureKit

// Captures only the explicitly identified application process on a disposable
// hosted runner. The invoking shell verifies and controls the sandboxed child.
@available(macOS 14.0, *)
@main
struct CaptureWindow {
    static func attribute(_ node: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, name as CFString, &result) == .success else { return nil }
        return result
    }

    static func text(_ node: AXUIElement, _ name: String) -> String {
        attribute(node, name) as? String ?? ""
    }

    static func tree(_ root: AXUIElement, pid: pid_t) -> [(AXUIElement, Int)] {
        var result: [(AXUIElement, Int)] = []
        var pending: [(AXUIElement, Int)] = [(root, 0)]
        while let (node, depth) = pending.popLast(), result.count < 2_000 {
            var owner: pid_t = 0
            guard AXUIElementGetPid(node, &owner) == .success, owner == pid else { continue }
            result.append((node, depth))
            guard depth < 20, let children = attribute(node, kAXChildrenAttribute) as? [AXUIElement] else { continue }
            pending.append(contentsOf: children.map { ($0, depth + 1) })
        }
        return result
    }

    static func hasText(_ node: AXUIElement, _ expected: String) -> Bool {
        [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].contains { text(node, $0) == expected }
    }

    @MainActor
    static func main() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["GITHUB_ACTIONS"] == "true", env["RUNNER_ENVIRONMENT"] == "github-hosted",
              env["RUNNER_OS"] == "macOS", env["AITM_MACOS_TEST_SANDBOX"] == "1",
              env["AITM_SYNTHETIC_REQUIRED"] == "1", let tempPath = env["AITM_SYNTHETIC_TEST_ROOT"],
              let deniedPath = env["AITM_CI_DENIED_FILE"], CommandLine.arguments.count == 7,
              let pid = Int32(CommandLine.arguments[1]), pid > 1 else {
            throw CocoaError(.fileReadNoPermission)
        }
        let language = CommandLine.arguments[4]
        let theme = CommandLine.arguments[5]
        let version = CommandLine.arguments[6]
        let components = version.split(separator: ".")
        guard ["ru", "en"].contains(language), ["light", "dark"].contains(theme),
              components.count == 3, components.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else {
            throw CocoaError(.fileReadNoPermission)
        }
        let denied = deniedPath.withCString { open($0, O_RDONLY | O_NOFOLLOW | O_CLOEXEC) }
        if denied >= 0 { close(denied); throw CocoaError(.fileReadNoPermission) }
        guard errno == EACCES || errno == EPERM else { throw CocoaError(.fileReadNoPermission) }
        let temp = URL(fileURLWithPath: tempPath, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
        let root = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true).standardizedFileURL
        let expected = URL(fileURLWithPath: CommandLine.arguments[3]).standardizedFileURL.resolvingSymlinksInPath()
        func mark(_ step: String) {
            FileHandle.standardError.write(Data("capture-helper: \(step)\n".utf8))
        }
        mark("before AppKit initialization")
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.prohibited)
        mark("after AppKit initialization")
        guard root == root.resolvingSymlinksInPath(), root.deletingLastPathComponent() == temp,
              root.lastPathComponent.hasPrefix("aitm-live-app."),
              expected.path.hasPrefix(root.path + "/") else {
            throw CocoaError(.fileReadNoPermission)
        }
        mark("before CGPreflightScreenCaptureAccess")
        guard CGPreflightScreenCaptureAccess() else { throw CocoaError(.fileReadNoPermission) }
        mark("after CGPreflightScreenCaptureAccess")
        mark("before NSRunningApplication lookup")
        guard let application = NSRunningApplication(processIdentifier: pid),
              let executable = application.executableURL?.standardizedFileURL.resolvingSymlinksInPath(),
              executable == expected, !application.isTerminated else {
            throw CocoaError(.fileReadNoPermission)
        }
        mark("after NSRunningApplication lookup")
        guard language == "ru", theme == "light", version == "0.3.20" else {
            mark("BLOCKER: unexpected diagnostic parameters")
            throw CocoaError(.fileReadNoPermission)
        }
        guard AXIsProcessTrusted() else {
            mark("BLOCKER: Accessibility access is not granted to the probe")
            exit(61)
        }
        mark("Accessibility access granted; inspecting only the validated application PID")
        let appElement = AXUIElementCreateApplication(pid)
        let showLabel = "Показать помощников задачи: Проверка загрузки событий"
        let hideLabel = "Скрыть помощников задачи: Проверка загрузки событий"
        var button: AXUIElement?
        for _ in 0..<90 {
            guard !application.isTerminated else { throw CocoaError(.fileReadUnknown) }
            button = tree(appElement, pid: pid).map(\.0).first { node in
                text(node, kAXRoleAttribute) == kAXButtonRole && hasText(node, showLabel) && text(node, kAXValueAttribute).contains("12")
            }
            if button != nil { break }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        guard let button else {
            mark("BLOCKER: disclosure button for 12 synthetic assistants was not found")
            throw CocoaError(.fileReadUnknown)
        }
        let pressed = AXUIElementPerformAction(button, kAXPressAction as CFString)
        guard pressed == .success else {
            mark("BLOCKER: AXPress failed with code \(pressed.rawValue)")
            throw CocoaError(.fileReadUnknown)
        }
        var expanded = false
        for _ in 0..<30 {
            if tree(appElement, pid: pid).contains(where: { hasText($0.0, hideLabel) }) { expanded = true; break }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        guard expanded else {
            mark("BLOCKER: disclosure did not confirm expanded state")
            throw CocoaError(.fileReadUnknown)
        }
        mark("Synthetic assistant disclosure expanded on the validated PID")
        try await capture(pid: pid, application: application, root: root, name: "agents-expanded-0.3.20-ru-light.png")
        let areas = tree(appElement, pid: pid).filter { pair in
            text(pair.0, kAXRoleAttribute) == kAXScrollAreaRole &&
            tree(pair.0, pid: pid).contains(where: { hasText($0.0, "Atlas") })
        }.sorted { $0.1 > $1.1 }
        guard let area = areas.first?.0,
              let raw = attribute(area, kAXVerticalScrollBarAttribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else {
            mark("BLOCKER: assistant plan scrollbar was not exposed by Accessibility")
            throw CocoaError(.fileReadUnknown)
        }
        let scrollBar = unsafeBitCast(raw, to: AXUIElement.self)
        var owner: pid_t = 0
        guard AXUIElementGetPid(scrollBar, &owner) == .success, owner == pid else {
            mark("BLOCKER: scrollbar owner did not match PID")
            throw CocoaError(.fileReadUnknown)
        }
        var settable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(scrollBar, kAXValueAttribute as CFString, &settable) == .success,
              settable.boolValue else {
            mark("BLOCKER: assistant plan scroll position is not settable")
            throw CocoaError(.fileReadUnknown)
        }
        let moved = AXUIElementSetAttributeValue(scrollBar, kAXValueAttribute as CFString, NSNumber(value: 1.0))
        guard moved == .success else {
            mark("BLOCKER: setting plan scroll position failed with code \(moved.rawValue)")
            throw CocoaError(.fileReadUnknown)
        }
        try await Task.sleep(nanoseconds: 750_000_000)
        guard let position = attribute(scrollBar, kAXValueAttribute) as? NSNumber, position.doubleValue >= 0.99 else {
            mark("BLOCKER: scrollbar did not reach the end")
            throw CocoaError(.fileReadUnknown)
        }
        mark("Plan scrollbar reported its end; the final stage still requires visual review")
        try await capture(pid: pid, application: application, root: root, name: "agents-bottom-0.3.20-ru-light.png")
    }

    @MainActor
    static func capture(pid: pid_t, application: NSRunningApplication, root: URL, name: String) async throws {
        guard !application.isTerminated else { throw CocoaError(.fileReadUnknown) }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let windows = content.windows.filter { $0.owningApplication?.processID == pid && $0.frame.width >= 300 && $0.frame.height >= 150 }
        guard windows.count == 1, let window = windows.first else { throw CocoaError(.fileReadUnknown) }
        let configuration = SCStreamConfiguration()
        configuration.width = max(1, Int(window.frame.width))
        configuration.height = max(1, Int(window.frame.height))
        configuration.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: configuration)
        let bitmap = NSBitmapImageRep(cgImage: image)
        guard image.width >= 300, image.height >= 150,
              let background = bitmap.colorAt(x: 8, y: image.height / 2)?.usingColorSpace(.sRGB),
              (background.redComponent + background.greenComponent + background.blueComponent) / 3 > 0.65,
              let bytes = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        let output = root.appendingPathComponent(name)
        let descriptor = output.path.withCString { open($0, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600)) }
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        try handle.write(contentsOf: bytes)
        try handle.close()
        FileHandle.standardError.write(Data("capture-helper: captured \(name), \(image.width)x\(image.height)\n".utf8))
    }
}
