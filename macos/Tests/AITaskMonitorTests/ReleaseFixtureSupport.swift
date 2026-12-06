import Darwin
import Foundation

/// Create disposable updater fixtures only inside a verified hosted-runner root.
/// Ordinary local runs retain Foundation's temporary-directory behavior.
func makeReleaseFixtureDirectory(prefix: String, environment: [String: String] = ProcessInfo.processInfo.environment) throws -> URL {
    guard !prefix.isEmpty, prefix.utf8.allSatisfy({
        (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
    }) else { throw CocoaError(.fileWriteNoPermission) }
    let base: URL
    if let configured = environment["AITM_SYNTHETIC_TEST_ROOT"] {
        guard environment["CI"] == "true", environment["GITHUB_ACTIONS"] == "true",
              environment["RUNNER_ENVIRONMENT"] == "github-hosted", environment["RUNNER_OS"] == "macOS",
              environment["HOME"] == nil, environment["CODEX_HOME"] == nil,
              let temporary = environment["TMPDIR"] else { throw CocoaError(.fileWriteNoPermission) }
        let supplied = URL(fileURLWithPath: configured, isDirectory: true).standardizedFileURL
        let tempURL = URL(fileURLWithPath: temporary, isDirectory: true).standardizedFileURL
        let runnerTemp = URL(fileURLWithPath: "/Users/runner/work/_temp", isDirectory: true)
            .resolvingSymlinksInPath().standardizedFileURL
        let taskRoot = supplied.deletingLastPathComponent()
        let permittedName = taskRoot.lastPathComponent.range(
            of: #"^aitm-(?:card-tests|updater-audit)\.[A-Za-z0-9]{8}$"#, options: .regularExpression
        ) != nil
        guard configured == supplied.path, tempURL == supplied,
              supplied.lastPathComponent == "temp", permittedName,
              taskRoot.deletingLastPathComponent() == runnerTemp else { throw CocoaError(.fileWriteNoPermission) }
        let resolved = supplied.resolvingSymlinksInPath().standardizedFileURL
        let values = try resolved.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        var information = stat()
        guard supplied == resolved, values.isDirectory == true, values.isSymbolicLink == false,
              resolved.path.withCString({ lstat($0, &information) }) == 0,
              information.st_uid == geteuid() else { throw CocoaError(.fileWriteNoPermission) }
        base = resolved
    } else {
        guard environment["CI"] != "true", environment["GITHUB_ACTIONS"] != "true", environment["AITM_SYNTHETIC_REQUIRED"] != "1",
              environment["AITM_MACOS_TEST_SANDBOX"] != "1" else { throw CocoaError(.fileWriteNoPermission) }
        base = FileManager.default.temporaryDirectory
    }
    let directory = base.appendingPathComponent(prefix + UUID().uuidString, isDirectory: true)
    guard directory.deletingLastPathComponent().standardizedFileURL == base.standardizedFileURL else {
        throw CocoaError(.fileWriteNoPermission)
    }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                            attributes: [.posixPermissions: 0o700])
    return directory
}
