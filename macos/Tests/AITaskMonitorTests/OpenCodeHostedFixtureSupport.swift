import Darwin
import Foundation

/// Use only a pre-created, sandbox-confined fixture under Foundation's real
/// temporary directory. The disposable runner owns cleanup.
enum OpenCodeHostedFixture {
    static func makeDirectory(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> URL {
        guard environment["GITHUB_ACTIONS"] == "true",
              environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS",
              environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              environment["HOME"] == nil, environment["CODEX_HOME"] == nil,
              let path = environment["AITM_OPENCODE_FIXTURE_ROOT"],
              let token = environment["AITM_OPENCODE_FIXTURE_TOKEN"],
              !token.isEmpty, token.utf8.count <= 128,
              let denied = environment["AITM_CI_DENIED_FILE"] else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let deniedURL = URL(fileURLWithPath: denied).standardizedFileURL
        let runnerTemp = URL(fileURLWithPath: "/Users/runner/work/_temp", isDirectory: true)
            .resolvingSymlinksInPath().standardizedFileURL
        var deniedInfo = stat()
        guard deniedURL.path == denied, deniedURL.deletingLastPathComponent() == runnerTemp,
              deniedURL.lastPathComponent.range(of: #"^aitm-profile-deny\.[A-Za-z0-9]{8}$"#,
                                                options: .regularExpression) != nil,
              denied.withCString({ lstat($0, &deniedInfo) }) == 0,
              (deniedInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              deniedInfo.st_uid == geteuid(), deniedInfo.st_nlink == 1,
              (deniedInfo.st_mode & mode_t(0o777)) == mode_t(0o600) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let deniedRead = denied.withCString { open($0, O_RDONLY | O_CLOEXEC | O_NOFOLLOW) }
        if deniedRead >= 0 { Darwin.close(deniedRead); throw CocoaError(.fileWriteNoPermission) }
        guard errno == EACCES || errno == EPERM else { throw CocoaError(.fileWriteNoPermission) }
        let deniedWrite = denied.withCString { open($0, O_WRONLY | O_CLOEXEC | O_NOFOLLOW) }
        if deniedWrite >= 0 { Darwin.close(deniedWrite); throw CocoaError(.fileWriteNoPermission) }
        guard errno == EACCES || errno == EPERM else { throw CocoaError(.fileWriteNoPermission) }

        let temp = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        let supplied = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
        let resolved = supplied.resolvingSymlinksInPath().standardizedFileURL
        guard supplied.path == path, supplied == resolved, supplied.deletingLastPathComponent() == temp,
              supplied.lastPathComponent.range(of: #"^aitm-opencode-ci\.[A-Za-z0-9]{8}$"#,
                                               options: .regularExpression) != nil,
              temp.path == "/private/tmp" || (temp.path.hasPrefix("/private/var/folders/") && temp.lastPathComponent == "T") else {
            throw CocoaError(.fileWriteNoPermission)
        }

        let rootFD = path.withCString { open($0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) }
        guard rootFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(rootFD) }
        var info = stat(), pathInfo = stat()
        guard fstat(rootFD, &info) == 0, path.withCString({ lstat($0, &pathInfo) }) == 0,
              (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              (pathInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              info.st_uid == geteuid(), (info.st_mode & mode_t(0o777)) == mode_t(0o700),
              info.st_dev == pathInfo.st_dev, info.st_ino == pathInfo.st_ino else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let tokenFD = ".aitm-test-owner".withCString { openat(rootFD, $0, O_RDONLY | O_NOFOLLOW | O_CLOEXEC) }
        guard tokenFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(tokenFD) }
        var tokenInfo = stat(), tokenPathInfo = stat(), tokenRootInfo = stat()
        guard fstat(tokenFD, &tokenInfo) == 0, (tokenInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              tokenInfo.st_uid == geteuid(), tokenInfo.st_nlink == 1,
              (tokenInfo.st_mode & mode_t(0o777)) == mode_t(0o600) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        var bytes = [UInt8](repeating: 0, count: 129)
        let count = Darwin.read(tokenFD, &bytes, bytes.count)
        guard count == token.utf8.count, Array(bytes.prefix(max(count, 0))) == Array(token.utf8),
              ".aitm-test-owner".withCString({ fstatat(rootFD, $0, &tokenPathInfo, AT_SYMLINK_NOFOLLOW) }) == 0,
              (tokenPathInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              tokenPathInfo.st_dev == tokenInfo.st_dev, tokenPathInfo.st_ino == tokenInfo.st_ino,
              path.withCString({ lstat($0, &tokenRootInfo) }) == 0,
              (tokenRootInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              tokenRootInfo.st_dev == info.st_dev, tokenRootInfo.st_ino == info.st_ino else {
            throw CocoaError(.fileWriteNoPermission)
        }

        let name = "fixture-" + UUID().uuidString.lowercased()
        guard name.withCString({ mkdirat(rootFD, $0, mode_t(0o700)) }) == 0 else {
            throw CocoaError(.fileWriteFileExists)
        }
        let childFD = name.withCString { openat(rootFD, $0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) }
        guard childFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(childFD) }
        var childInfo = stat(), childPathInfo = stat(), checkedRoot = stat()
        guard fstat(childFD, &childInfo) == 0,
              name.withCString({ fstatat(rootFD, $0, &childPathInfo, AT_SYMLINK_NOFOLLOW) }) == 0,
              path.withCString({ lstat($0, &checkedRoot) }) == 0,
              checkedRoot.st_dev == info.st_dev, checkedRoot.st_ino == info.st_ino,
              (checkedRoot.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              childInfo.st_uid == geteuid(), (childInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              (childInfo.st_mode & mode_t(0o077)) == 0,
              childInfo.st_dev == childPathInfo.st_dev, childInfo.st_ino == childPathInfo.st_ino,
              (childPathInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        return supplied.appendingPathComponent(name, isDirectory: true)
    }
}
