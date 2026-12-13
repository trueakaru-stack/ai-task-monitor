import AppKit
import CoreGraphics
import Darwin
import Foundation
import ScreenCaptureKit

// Captures only the explicitly identified application process on a disposable
// hosted runner. The invoking shell verifies and controls the sandboxed child.
@available(macOS 14.0, *)
@main
struct CaptureWindow {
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
        for _ in 0..<40 {
            guard !application.isTerminated else { throw CocoaError(.fileReadUnknown) }
            mark("before SCShareableContent lookup")
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            mark("after SCShareableContent lookup")
            let windows = content.windows.filter {
                $0.owningApplication?.processID == pid && $0.frame.width >= 300 && $0.frame.height >= 150
            }
            if windows.count == 1 {
                let window = windows[0]
                let filter = SCContentFilter(desktopIndependentWindow: window)
                let configuration = SCStreamConfiguration()
                configuration.width = max(1, Int(window.frame.width))
                configuration.height = max(1, Int(window.frame.height))
                configuration.showsCursor = false
                mark("before SCScreenshotManager capture")
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
                mark("after SCScreenshotManager capture")
                guard image.width >= 300, image.height >= 150 else { throw CocoaError(.fileWriteUnknown) }
                let bitmap = NSBitmapImageRep(cgImage: image)
                guard let background = bitmap.colorAt(x: 8, y: image.height / 2)?.usingColorSpace(.sRGB) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                let brightness = (background.redComponent + background.greenComponent + background.blueComponent) / 3
                guard (theme == "light" ? brightness > 0.65 : brightness < 0.35),
                      let bytes = bitmap.representation(using: .png, properties: [:]) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                let output = root.appendingPathComponent("running-app-window-\(version)-\(language)-\(theme).png")
                let descriptor = output.path.withCString {
                    open($0, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
                }
                guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
                let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
                try handle.write(contentsOf: bytes)
                try handle.close()
                print("Captured the specified application window: \(image.width)x\(image.height); requested language=\(language), theme=\(theme). Theme pixel checked; text requires visual review.")
                return
            }
            guard windows.isEmpty else { throw CocoaError(.fileReadUnknown) }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        throw CocoaError(.fileReadUnknown)
    }
}
