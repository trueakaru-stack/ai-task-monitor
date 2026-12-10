import Darwin
import Foundation
@testable import AITaskMonitor

// These fixtures are only valid inside the disposable hosted test sandbox.
// Directories remain there until the runner is disposed; no recursive cleanup
// follows a path which a test or asynchronous channel might have replaced.
enum SyntheticSocketFixture {
    private static let prefix = "s-"
    private static let allowedHex = Set("0123456789abcdef".utf8)

    static func verifiedRoot(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> String {
        guard environment["AITM_SYNTHETIC_REQUIRED"] == "1" else {
            throw CocoaError(.fileWriteNoPermission)
        }
        #if DEBUG
        guard let root = try ClaudeLoopSocket.syntheticSocketBase(environment: environment) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        return root
        #else
        throw CocoaError(.fileWriteNoPermission)
        #endif
    }

    static func uniqueName() -> String {
        prefix + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(24))
    }

    static func makeDirectory(name: String = uniqueName()) throws -> String {
        let nameBytes = Array(name.utf8)
        guard nameBytes.count == 26, name.hasPrefix(prefix),
              nameBytes.dropFirst(2).allSatisfy({ allowedHex.contains($0) }) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let root = try verifiedRoot()
        let directory = root + "/" + name
        let address = sockaddr_un()
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        for filename in ["events.sock", "events-v2.sock"] {
            guard (directory + "/" + filename).utf8CString.count <= capacity else {
                throw CocoaError(.fileWriteInvalidFileName)
            }
        }

        let rootFD = root.withCString { open($0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) }
        guard rootFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(rootFD) }
        var rootInfo = stat(), rootPathInfo = stat()
        guard fstat(rootFD, &rootInfo) == 0,
              root.withCString({ lstat($0, &rootPathInfo) }) == 0,
              rootInfo.st_uid == geteuid(), (rootInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              rootInfo.st_dev == rootPathInfo.st_dev, rootInfo.st_ino == rootPathInfo.st_ino,
              (rootPathInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) else {
            throw CocoaError(.fileWriteNoPermission)
        }

        // Never accept EEXIST: a pre-existing directory or link is not ours.
        guard name.withCString({ mkdirat(rootFD, $0, mode_t(0o700)) }) == 0 else {
            throw CocoaError(.fileWriteFileExists)
        }
        let childFD = name.withCString { openat(rootFD, $0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) }
        guard childFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(childFD) }
        var childInfo = stat(), childPathInfo = stat(), checkedRoot = stat()
        guard fstat(childFD, &childInfo) == 0,
              name.withCString({ fstatat(rootFD, $0, &childPathInfo, AT_SYMLINK_NOFOLLOW) }) == 0,
              root.withCString({ lstat($0, &checkedRoot) }) == 0,
              checkedRoot.st_dev == rootInfo.st_dev, checkedRoot.st_ino == rootInfo.st_ino,
              (checkedRoot.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              childInfo.st_uid == geteuid(), (childInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              (childInfo.st_mode & mode_t(0o077)) == 0,
              childInfo.st_dev == childPathInfo.st_dev, childInfo.st_ino == childPathInfo.st_ino,
              (childPathInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        return directory
    }
}
