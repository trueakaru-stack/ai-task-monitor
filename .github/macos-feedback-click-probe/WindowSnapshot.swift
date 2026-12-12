import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

@main
struct WindowSnapshot {
    @MainActor
    static func main() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["GITHUB_ACTIONS"] == "true", env["RUNNER_ENVIRONMENT"] == "github-hosted",
              env["RUNNER_OS"] == "macOS", env["AITM_MACOS_TEST_SANDBOX"] == "1",
              let rootPath = env["AITM_SYNTHETIC_TEST_ROOT"], CommandLine.arguments.count == 3,
              let rawPID = Int32(CommandLine.arguments[1]), rawPID > 1 else {
            fatalError("Hosted synthetic sandbox and a specific process are required")
        }
        let root = URL(fileURLWithPath: rootPath, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
        let output = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL
        let directory = output.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        guard directory.deletingLastPathComponent() == root,
              directory.lastPathComponent.hasPrefix("aitm-feedback-"),
              output.deletingLastPathComponent() == directory,
              output.lastPathComponent.hasPrefix("feedback-repeat-"),
              output.pathExtension == "png",
              !FileManager.default.fileExists(atPath: output.path) else {
            fatalError("Capture output must be a new file in the synthetic feedback fixture")
        }
        // Initialize the hosted process's window-server connection before CoreGraphics.
        _ = NSApplication.shared
        guard CGPreflightScreenCaptureAccess() else {
            print("Screen capture unavailable on this hosted runner; no permission was requested.")
            exit(2)
        }
        for _ in 0..<24 {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let matches = content.windows.filter {
                $0.owningApplication?.processID == rawPID &&
                abs($0.frame.width - 560) <= 2 && abs($0.frame.height - 700) <= 2
            }
            if matches.count == 1, let window = matches.first {
                let filter = SCContentFilter(desktopIndependentWindow: window)
                let config = SCStreamConfiguration()
                config.width = Int(window.frame.width * 2)
                config.height = Int(window.frame.height * 2)
                config.showsCursor = false
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                let bitmap = NSBitmapImageRep(cgImage: image)
                guard let data = bitmap.representation(using: .png, properties: [:]) else {
                    fatalError("Cannot encode the isolated window")
                }
                try data.write(to: output, options: .withoutOverwriting)
                print("Captured the synthetic XCTest window for process", rawPID)
                return
            }
            if matches.count > 1 { fatalError("The test process has multiple matching windows") }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        print("The specific synthetic XCTest window was not found.")
        exit(3)
    }
}
