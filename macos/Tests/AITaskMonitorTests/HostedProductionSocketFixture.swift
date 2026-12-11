import Darwin
import Foundation
@testable import AITaskMonitor

// Only the CI-only external-socket probe supplies this extra synthetic root.
// The host creates it atomically, holds an open descriptor and checks it again
// after the sandboxed test. A missing or unverified guard is a hard failure.
enum HostedProductionSocketFixture {
    static func verifiedDirectory(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> String {
        guard environment["AITM_SYNTHETIC_REQUIRED"] == "1",
              let directory = environment["AITM_TEST_PROVIDER_ROOT"],
              let token = environment["AITM_TEST_PROVIDER_TOKEN"],
              directory.range(of: #"^/private/tmp/aitm-provider-[A-Za-z0-9]{6,32}$"#,
                              options: .regularExpression) != nil,
              token.range(of: #"^[a-f0-9]{64}$"#, options: .regularExpression) != nil else {
            throw CocoaError(.fileWriteNoPermission)
        }
        #if DEBUG
        guard try ClaudeLoopSocket.syntheticSocketBase(environment: environment) != nil else {
            throw CocoaError(.fileWriteNoPermission)
        }
        #else
        throw CocoaError(.fileWriteNoPermission)
        #endif
        let address = sockaddr_un()
        guard (directory + "/events-v2.sock").utf8CString.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        // Foundation may represent the real /private/tmp directory as /tmp.
        // Resolve each literal component through directory descriptors instead
        // of interpreting that display normalization as an identity change.
        let flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
        let rootFD = open("/", flags)
        guard rootFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(rootFD) }
        let privateFD = "private".withCString { openat(rootFD, $0, flags) }
        guard privateFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(privateFD) }
        let tmpFD = "tmp".withCString { openat(privateFD, $0, flags) }
        guard tmpFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(tmpFD) }
        let name = String(directory.dropFirst("/private/tmp/".count))
        let fd = name.withCString { openat(tmpFD, $0, flags) }
        guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(fd) }
        func matchesParent(_ child: Int32, _ parent: Int32, _ component: String) -> Bool {
            var opened = stat(), named = stat()
            return fstat(child, &opened) == 0 &&
                component.withCString { fstatat(parent, $0, &named, AT_SYMLINK_NOFOLLOW) } == 0 &&
                (opened.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) &&
                (named.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) &&
                opened.st_dev == named.st_dev && opened.st_ino == named.st_ino
        }
        func chainIsUnchanged() -> Bool {
            matchesParent(privateFD, rootFD, "private") &&
                matchesParent(tmpFD, privateFD, "tmp") && matchesParent(fd, tmpFD, name)
        }
        var opened = stat(), named = stat()
        guard chainIsUnchanged(), fstat(fd, &opened) == 0,
              directory.withCString({ lstat($0, &named) }) == 0,
              (opened.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              opened.st_uid == geteuid(), (opened.st_mode & mode_t(0o777)) == mode_t(0o700),
              opened.st_dev == named.st_dev, opened.st_ino == named.st_ino,
              (named.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let markerName = ".aitm-synthetic-owner"
        let marker = markerName.withCString { openat(fd, $0, O_RDONLY | O_NOFOLLOW | O_CLOEXEC) }
        guard marker >= 0 else { throw CocoaError(.fileReadNoPermission) }
        defer { Darwin.close(marker) }
        var markerInfo = stat(), markerPathInfo = stat()
        guard fstat(marker, &markerInfo) == 0,
              markerName.withCString({ fstatat(fd, $0, &markerPathInfo, AT_SYMLINK_NOFOLLOW) }) == 0,
              (markerInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG), markerInfo.st_uid == geteuid(),
              (markerInfo.st_mode & mode_t(0o777)) == mode_t(0o600), markerInfo.st_nlink == 1,
              markerInfo.st_dev == markerPathInfo.st_dev, markerInfo.st_ino == markerPathInfo.st_ino,
              markerInfo.st_size == 64 else { throw CocoaError(.fileReadNoPermission) }
        var contents = [UInt8](repeating: 0, count: 64)
        let count = contents.withUnsafeMutableBytes { bytes in Darwin.read(marker, bytes.baseAddress, bytes.count) }
        guard count == 64, contents == Array(token.utf8),
              try FileManager.default.contentsOfDirectory(atPath: directory) == [markerName],
              chainIsUnchanged() else {
            throw CocoaError(.fileReadNoPermission)
        }
        var markerAfter = stat(), markerPathAfter = stat()
        guard fstat(marker, &markerAfter) == 0,
              markerName.withCString({ fstatat(fd, $0, &markerPathAfter, AT_SYMLINK_NOFOLLOW) }) == 0,
              (markerAfter.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              (markerPathAfter.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              markerAfter.st_dev == markerInfo.st_dev, markerAfter.st_ino == markerInfo.st_ino,
              markerPathAfter.st_dev == markerInfo.st_dev, markerPathAfter.st_ino == markerInfo.st_ino,
              markerAfter.st_uid == geteuid(), (markerAfter.st_mode & mode_t(0o777)) == mode_t(0o600),
              markerAfter.st_nlink == 1, markerAfter.st_size == 64 else {
            throw CocoaError(.fileReadNoPermission)
        }
        var finalContents = [UInt8](repeating: 0, count: 64)
        let finalCount = finalContents.withUnsafeMutableBytes {
            Darwin.pread(marker, $0.baseAddress, $0.count, 0)
        }
        guard finalCount == 64, finalContents == Array(token.utf8), chainIsUnchanged() else {
            throw CocoaError(.fileReadNoPermission)
        }
        return directory
    }
}
