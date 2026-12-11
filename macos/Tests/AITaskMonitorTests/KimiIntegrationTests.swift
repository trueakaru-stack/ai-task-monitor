import Foundation
import Darwin
import XCTest
@testable import AITaskMonitor

// The runner supplies and owns the outer directory. Tests never remove it.
private enum KimiHostedFixture {
    private static func denied(_ marker: String) throws {
        var info = stat()
        guard marker.range(of: #"^/Users/runner/work/_temp/aitm-profile-deny\.[A-Za-z0-9]{8}$"#,
                           options: .regularExpression) != nil,
              marker.withCString({ lstat($0, &info) }) == 0,
              (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG), info.st_uid == getuid(),
              info.st_nlink == 1, (info.st_mode & mode_t(0o777)) == mode_t(0o600) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        for mode in [O_RDONLY, O_WRONLY] {
            let fd = marker.withCString { Darwin.open($0, mode | O_CLOEXEC | O_NOFOLLOW) }
            if fd >= 0 { Darwin.close(fd); throw CocoaError(.fileWriteNoPermission) }
            guard errno == EACCES || errno == EPERM else { throw CocoaError(.fileWriteNoPermission) }
        }
    }

    private static func openDirectory(at parent: Int32, name: String) throws -> Int32 {
        let fd = name.withCString { openat(parent, $0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) }
        guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        var opened = stat(), named = stat()
        guard fstat(fd, &opened) == 0,
              name.withCString({ fstatat(parent, $0, &named, AT_SYMLINK_NOFOLLOW) }) == 0,
              (opened.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              (named.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              opened.st_dev == named.st_dev, opened.st_ino == named.st_ino else {
            Darwin.close(fd)
            throw CocoaError(.fileWriteNoPermission)
        }
        return fd
    }

    static func openVerifiedRoot(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> (Int32, String) {
        guard environment["CI"] == "true", environment["GITHUB_ACTIONS"] == "true",
              environment["RUNNER_ENVIRONMENT"] == "github-hosted", environment["RUNNER_OS"] == "macOS",
              environment["AITM_MACOS_TEST_SANDBOX"] == "1", environment["HOME"] == nil,
              environment["CODEX_HOME"] == nil, let deniedPath = environment["AITM_CI_DENIED_FILE"],
              let tempPath = environment["AITM_SYNTHETIC_TEST_ROOT"],
              environment["AITM_MACOS_TEST_ROOT"] == tempPath,
              tempPath.range(of: #"^/Users/runner/work/_temp/aitm-card-tests\.[A-Za-z0-9]{8}/temp$"#,
                             options: .regularExpression) != nil,
              let rootPath = environment["AITM_KIMI_TEST_ROOT"],
              rootPath.range(of: #"^/private/tmp/aitm-kimi-tests-[a-f0-9]{24}$"#, options: .regularExpression) != nil,
              let token = environment["AITM_KIMI_TEST_TOKEN"],
              token.range(of: #"^[a-f0-9]{64}$"#, options: .regularExpression) != nil else {
            throw CocoaError(.fileWriteNoPermission)
        }
        try denied(deniedPath)
        let temp = URL(fileURLWithPath: tempPath, isDirectory: true).standardizedFileURL
        guard temp.path == tempPath, temp.resolvingSymlinksInPath().standardizedFileURL.path == tempPath else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let rootName = String(rootPath.dropFirst("/private/tmp/".count))
        let slashFD = Darwin.open("/", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard slashFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(slashFD) }
        let privateFD = try openDirectory(at: slashFD, name: "private")
        defer { Darwin.close(privateFD) }
        let tempFD = try openDirectory(at: privateFD, name: "tmp")
        defer { Darwin.close(tempFD) }
        var privateInfo = stat(), tempInfo = stat()
        guard fstat(privateFD, &privateInfo) == 0, fstat(tempFD, &tempInfo) == 0,
              privateInfo.st_uid == 0, tempInfo.st_uid == 0,
              (tempInfo.st_mode & mode_t(S_ISVTX)) != 0 else { throw CocoaError(.fileWriteNoPermission) }
        let fd = try openDirectory(at: tempFD, name: rootName)
        do {
            var opened = stat(), named = stat()
            guard fstat(fd, &opened) == 0,
                  rootName.withCString({ fstatat(tempFD, $0, &named, AT_SYMLINK_NOFOLLOW) }) == 0,
                  (opened.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
                  (named.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR), opened.st_uid == getuid(),
                  (opened.st_mode & mode_t(0o777)) == mode_t(0o700),
                  opened.st_dev == named.st_dev, opened.st_ino == named.st_ino else {
                throw CocoaError(.fileWriteNoPermission)
            }
            let markerFD = ".aitm-synthetic-owner".withCString {
                openat(fd, $0, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
            }
            guard markerFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
            defer { Darwin.close(markerFD) }
            var marker = stat(), markerByName = stat(), rechecked = stat()
            guard fstat(markerFD, &marker) == 0,
                  ".aitm-synthetic-owner".withCString({ fstatat(fd, $0, &markerByName, AT_SYMLINK_NOFOLLOW) }) == 0,
                  rootName.withCString({ fstatat(tempFD, $0, &rechecked, AT_SYMLINK_NOFOLLOW) }) == 0,
                  (marker.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG), marker.st_uid == getuid(),
                  marker.st_nlink == 1, marker.st_size == 64, (marker.st_mode & mode_t(0o777)) == mode_t(0o600),
                  marker.st_dev == markerByName.st_dev, marker.st_ino == markerByName.st_ino,
                  (markerByName.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
                  rechecked.st_dev == opened.st_dev, rechecked.st_ino == opened.st_ino,
                  (rechecked.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) else {
                throw CocoaError(.fileWriteNoPermission)
            }
            var bytes = [UInt8](repeating: 0, count: 64)
            let count = bytes.withUnsafeMutableBytes { Darwin.pread(markerFD, $0.baseAddress, $0.count, 0) }
            guard count == bytes.count, String(bytes: bytes, encoding: .utf8) == token else {
                throw CocoaError(.fileWriteNoPermission)
            }
            var afterMarker = stat(), afterName = stat(), afterRoot = stat()
            guard fstat(markerFD, &afterMarker) == 0,
                  ".aitm-synthetic-owner".withCString({ fstatat(fd, $0, &afterName, AT_SYMLINK_NOFOLLOW) }) == 0,
                  rootName.withCString({ fstatat(tempFD, $0, &afterRoot, AT_SYMLINK_NOFOLLOW) }) == 0,
                  (afterName.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
                  afterMarker.st_dev == marker.st_dev, afterMarker.st_ino == marker.st_ino,
                  afterName.st_dev == marker.st_dev, afterName.st_ino == marker.st_ino,
                  afterMarker.st_size == 64, afterMarker.st_nlink == 1,
                  (afterRoot.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
                  afterRoot.st_dev == opened.st_dev, afterRoot.st_ino == opened.st_ino else {
                throw CocoaError(.fileWriteNoPermission)
            }
            return (fd, rootPath)
        } catch {
            Darwin.close(fd)
            throw error
        }
    }

    static func makeDirectory(name: String? = nil,
                              environment: [String: String] = ProcessInfo.processInfo.environment) throws -> String {
        let candidate = name ?? "k-" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(24))
        guard candidate.range(of: #"^k-[a-f0-9]{24}$"#, options: .regularExpression) != nil else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let (rootFD, rootPath) = try openVerifiedRoot(environment: environment)
        defer { Darwin.close(rootFD) }
        var rootInfo = stat()
        guard fstat(rootFD, &rootInfo) == 0,
              candidate.withCString({ mkdirat(rootFD, $0, mode_t(0o700)) }) == 0 else {
            throw CocoaError(.fileWriteFileExists)
        }
        let childFD = candidate.withCString { openat(rootFD, $0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) }
        guard childFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(childFD) }
        var child = stat(), named = stat(), checkedRoot = stat()
        guard fstat(childFD, &child) == 0,
              candidate.withCString({ fstatat(rootFD, $0, &named, AT_SYMLINK_NOFOLLOW) }) == 0,
              rootPath.withCString({ lstat($0, &checkedRoot) }) == 0,
              (child.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR), child.st_uid == getuid(),
              (child.st_mode & mode_t(0o777)) == mode_t(0o700),
              (named.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              child.st_dev == named.st_dev, child.st_ino == named.st_ino,
              (checkedRoot.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              rootInfo.st_dev == checkedRoot.st_dev, rootInfo.st_ino == checkedRoot.st_ino else {
            throw CocoaError(.fileWriteNoPermission)
        }
        return rootPath + "/" + candidate
    }

    static func verifiedNode(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> String {
        guard let nodePath = environment["AITM_NODE"], let rootPath = environment["AITM_KIMI_NODE_ROOT"],
              rootPath.hasPrefix("/Users/runner/hostedtoolcache/node/") else {
            throw CocoaError(.fileReadNoPermission)
        }
        let root = URL(fileURLWithPath: rootPath, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
        let node = URL(fileURLWithPath: nodePath).standardizedFileURL.resolvingSymlinksInPath()
        guard root.path == rootPath, node.path == root.appendingPathComponent("bin/node").path,
              FileManager.default.isExecutableFile(atPath: node.path) else { throw CocoaError(.fileReadNoPermission) }
        return node.path
    }

    static func physicalPath(_ path: String) throws -> String {
        guard let resolved = path.withCString({ Darwin.realpath($0, nil) }) else { throw CocoaError(.fileReadNoSuchFile) }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    static func verifySystemTmpLink() throws {
        var link = stat(), viaLink = stat(), physical = stat()
        guard "/tmp".withCString({ lstat($0, &link) }) == 0,
              (link.st_mode & mode_t(S_IFMT)) == mode_t(S_IFLNK),
              "/tmp".withCString({ fstatat(AT_FDCWD, $0, &viaLink, 0) }) == 0,
              "/private/tmp".withCString({ fstatat(AT_FDCWD, $0, &physical, 0) }) == 0,
              (physical.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              viaLink.st_dev == physical.st_dev, viaLink.st_ino == physical.st_ino,
              try physicalPath("/tmp") == "/private/tmp" else {
            throw CocoaError(.fileReadCorruptFile)
        }
        print("AITM_KIMI_SYSTEM_TMP_LINK_VERIFIED")
    }
}

final class KimiIntegrationTests: XCTestCase {
    func testHostedFixtureRejectsInvalidIdentityAndExistingDirectory() throws {
        let environment = ProcessInfo.processInfo.environment
        var invalid = environment
        let original = try XCTUnwrap(environment["AITM_KIMI_TEST_TOKEN"])
        invalid["AITM_KIMI_TEST_TOKEN"] = original == String(repeating: "0", count: 64)
            ? String(repeating: "1", count: 64) : String(repeating: "0", count: 64)
        XCTAssertThrowsError(try KimiHostedFixture.makeDirectory(environment: invalid))
        invalid = environment
        invalid["AITM_KIMI_TEST_ROOT"] = "/tmp/aitm-kimi-tests-" + String(repeating: "0", count: 24)
        XCTAssertThrowsError(try KimiHostedFixture.makeDirectory(environment: invalid))
        XCTAssertThrowsError(try KimiHostedFixture.makeDirectory(name: "../outside"))
        let name = "k-" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(24))
        let created = try KimiHostedFixture.makeDirectory(name: name)
        var before = stat(), after = stat()
        XCTAssertEqual(created.withCString { lstat($0, &before) }, 0)
        XCTAssertThrowsError(try KimiHostedFixture.makeDirectory(name: name))
        XCTAssertEqual(created.withCString { lstat($0, &after) }, 0)
        XCTAssertEqual(before.st_dev, after.st_dev)
        XCTAssertEqual(before.st_ino, after.st_ino)
    }

    func testNvmDiscoveryWithoutCurrentSymlinkUsesOnlyUnambiguousInstallation() throws {
        let manager = FileManager.default
        let root = URL(fileURLWithPath: try KimiHostedFixture.makeDirectory(), isDirectory: true)
        let home = root.appendingPathComponent("home", isDirectory: true)
        let resources = root.appendingPathComponent("resources", isDirectory: true)
        let integrations = resources.appendingPathComponent("integrations", isDirectory: true)
        try manager.createDirectory(at: home, withIntermediateDirectories: true)
        try manager.createDirectory(at: integrations.appendingPathComponent("kimi-plugin"), withIntermediateDirectories: true)
        try Data().write(to: integrations.appendingPathComponent("kimi-setup.mjs"))

        func makeInstallation(root: URL, version: String) throws -> (bin: URL, anchor: URL) {
            let versionRoot = root.appendingPathComponent("versions/node/\(version)", isDirectory: true)
            let bin = versionRoot.appendingPathComponent("bin", isDirectory: true)
            let package = versionRoot.appendingPathComponent("lib/node_modules/@moonshot-ai/kimi-code", isDirectory: true)
            let dist = package.appendingPathComponent("dist", isDirectory: true)
            try manager.createDirectory(at: bin, withIntermediateDirectories: true)
            try manager.createDirectory(at: dist, withIntermediateDirectories: true)
            let anchor = package.appendingPathComponent("package.json")
            try Data(#"{"name":"@moonshot-ai/kimi-code","version":"2.5.0"}"#.utf8).write(to: anchor)
            let main = dist.appendingPathComponent("main.mjs"), node = bin.appendingPathComponent("node")
            try Data("#!/usr/bin/env node\n".utf8).write(to: main)
            try Data("fixture".utf8).write(to: node)
            try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: main.path)
            try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: node.path)
            try manager.createSymbolicLink(at: bin.appendingPathComponent("kimi"), withDestinationURL: main)
            return (bin, anchor)
        }

        let nvm = home.appendingPathComponent(".nvm", isDirectory: true)
        let first = try makeInstallation(root: nvm, version: "v22.19.0")
        let discovered = try XCTUnwrap(KimiIntegration.discover(home: home, environment: ["PATH": ""],
                                                                 resources: resources, systemPaths: []))
        XCTAssertEqual(discovered.node.path, first.bin.appendingPathComponent("node").path)
        XCTAssertEqual(discovered.installAnchor.path, first.anchor.path)
        XCTAssertFalse(manager.fileExists(atPath: nvm.appendingPathComponent("current").path))

        let second = try makeInstallation(root: nvm, version: "v24.0.0")
        XCTAssertNil(KimiIntegration.discover(home: home, environment: ["PATH": ""], resources: resources, systemPaths: []))
        let fromPath = try XCTUnwrap(KimiIntegration.discover(home: home, environment: ["PATH": second.bin.path],
                                                              resources: resources, systemPaths: []))
        XCTAssertEqual(fromPath.installAnchor.path, second.anchor.path)

        let custom = root.appendingPathComponent("custom-nvm", isDirectory: true)
        let customInstall = try makeInstallation(root: custom, version: "v22.20.0")
        let fromCustom = try XCTUnwrap(KimiIntegration.discover(home: home,
            environment: ["PATH": "", "NVM_DIR": custom.path], resources: resources, systemPaths: []))
        XCTAssertEqual(fromCustom.installAnchor.path, customInstall.anchor.path)
        XCTAssertNil(KimiIntegration.discover(home: home, environment: ["PATH": "", "NVM_DIR": "relative"],
                                              resources: resources, systemPaths: []))
    }

    func testReadOnlyConnectionDetectionAndBoundedBridge() throws {
        let rootPath = try KimiHostedFixture.makeDirectory()
        let root = URL(fileURLWithPath: rootPath, isDirectory: true)
        try KimiHostedFixture.verifySystemTmpLink()
        let node = try KimiHostedFixture.verifiedNode()
        let manager = FileManager.default
        let home = root.appendingPathComponent("home", isDirectory: true)
        let resources = root.appendingPathComponent("resources", isDirectory: true)
        let integrations = resources.appendingPathComponent("integrations", isDirectory: true)
        let package = root.appendingPathComponent("node_modules/@moonshot-ai/kimi-code", isDirectory: true)
        try manager.createDirectory(at: home, withIntermediateDirectories: true)
        try manager.createDirectory(at: integrations, withIntermediateDirectories: true)
        try manager.createDirectory(at: package, withIntermediateDirectories: true)
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("integrations", isDirectory: true)
        let temp = try XCTUnwrap(ProcessInfo.processInfo.environment["AITM_SYNTHETIC_TEST_ROOT"])
        let expectedSource = URL(fileURLWithPath: temp, isDirectory: true).deletingLastPathComponent()
            .appendingPathComponent("source/macos/integrations", isDirectory: true)
        guard source.resolvingSymlinksInPath().standardizedFileURL == expectedSource.standardizedFileURL else {
            XCTFail("The Kimi fixture source is outside the disposable checkout")
            return
        }
        for name in ["kimi-integration.mjs", "kimi-setup.mjs", "kimi-plugin"] {
            try manager.copyItem(at: source.appendingPathComponent(name), to: integrations.appendingPathComponent(name))
        }
        let anchor = package.appendingPathComponent("package.json")
        try Data(#"{"name":"@moonshot-ai/kimi-code","version":"2.5.0"}"#.utf8).write(to: anchor)
        let assets = try XCTUnwrap(KimiIntegration.pluginDirectory(resources: resources))
        let bin = root.appendingPathComponent("bin", isDirectory: true)
        let dist = package.appendingPathComponent("dist", isDirectory: true)
        try manager.createDirectory(at: bin, withIntermediateDirectories: true)
        try manager.createDirectory(at: dist, withIntermediateDirectories: true)
        let executable = dist.appendingPathComponent("main.mjs")
        try Data("#!/usr/bin/env node\n".utf8).write(to: executable)
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        try manager.createSymbolicLink(at: bin.appendingPathComponent("kimi"), withDestinationURL: executable)
        try manager.createSymbolicLink(at: bin.appendingPathComponent("node"), withDestinationURL: URL(fileURLWithPath: node))
        let physicalHome = rootPath + "/home"
        let linkedHome = "/tmp/" + String(rootPath.dropFirst("/private/tmp/".count)) + "/home"
        guard linkedHome.hasPrefix("/tmp/"), linkedHome != physicalHome,
              try KimiHostedFixture.physicalPath(linkedHome) == physicalHome else {
            XCTFail("The Kimi fixture must resolve through the real system /tmp link")
            return
        }
        let discovered = try XCTUnwrap(KimiIntegration.discover(home: root,
            environment: ["PATH": bin.path, "KIMI_CODE_HOME": linkedHome], resources: resources))
        XCTAssertEqual(discovered.home.path, home.path)
        XCTAssertEqual(try KimiHostedFixture.physicalPath(discovered.home.path), physicalHome)
        XCTAssertEqual(discovered.installAnchor.path, anchor.path)
        XCTAssertEqual(discovered.assets.path, assets.path)
        XCTAssertNil(KimiIntegration.discover(home: root, environment: ["PATH": bin.path, "KIMI_CODE_HOME": "relative"], resources: resources))
        let context = KimiIntegration.Context(node: URL(fileURLWithPath: node), home: home, assets: assets, installAnchor: anchor,
                                              environment: ["PATH": "/usr/bin:/bin", "TMPDIR": root.path])
        XCTAssertEqual(try KimiHostedFixture.physicalPath(assets.path), rootPath + "/resources/integrations/kimi-plugin")
        let marker = try XCTUnwrap(ProcessInfo.processInfo.environment["AITM_CI_DENIED_FILE"])
        let child = Process()
        child.executableURL = URL(fileURLWithPath: node)
        child.arguments = ["-e", #"""
            const fs=require('node:fs'), e=process.env;
            if ('HOME' in e || 'CODEX_HOME' in e) process.exit(2);
            for (const mode of [fs.constants.O_RDONLY,fs.constants.O_WRONLY]) {
              try { const fd=fs.openSync(process.argv[1],mode|fs.constants.O_NOFOLLOW);fs.closeSync(fd);process.exit(3); }
              catch (error) { if (!['EACCES','EPERM'].includes(error.code)) process.exit(4); }
            }
            """#, marker]
        child.environment = context.environment
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        try child.run()
        defer { if child.isRunning { child.terminate() } }
        let childDeadline = Date().addingTimeInterval(5)
        while child.isRunning && Date() < childDeadline { usleep(10_000) }
        guard !child.isRunning else { throw CocoaError(.fileReadUnknown) }
        child.waitUntilExit()
        guard child.terminationStatus == 0 else {
            XCTFail("The Node bridge must inherit profile isolation")
            return
        }
        XCTAssertEqual(try KimiIntegration.inspect(context).state, "disconnected")
        let nvmBin = root.appendingPathComponent(".nvm/versions/node/v22.19.0/bin", isDirectory: true)
        try manager.createDirectory(at: nvmBin, withIntermediateDirectories: true)
        try manager.createSymbolicLink(at: nvmBin.appendingPathComponent("node"), withDestinationURL: URL(fileURLWithPath: node))
        try manager.createSymbolicLink(at: nvmBin.appendingPathComponent("kimi"), withDestinationURL: executable)
        var nvmContext = try XCTUnwrap(KimiIntegration.discover(home: root,
            environment: ["PATH": "", "KIMI_CODE_HOME": linkedHome], resources: resources, systemPaths: []))
        nvmContext.environment = ["PATH": "/usr/bin:/bin", "TMPDIR": root.path]
        XCTAssertEqual(try KimiIntegration.inspect(nvmContext).state, "disconnected")
        let plugins = home.appendingPathComponent("plugins", isDirectory: true)
        let managed = plugins.appendingPathComponent("managed/ai-task-monitor", isDirectory: true)
        try manager.createDirectory(at: managed.deletingLastPathComponent(), withIntermediateDirectories: true)
        try manager.copyItem(at: assets, to: managed)
        let registry = plugins.appendingPathComponent("installed.json")
        func save(enabled: Bool) throws -> Data {
            let value: [String: Any] = ["version": 1, "plugins": [
                ["id": "foreign", "root": "SECRET_PATH", "enabled": true],
                ["id": "ai-task-monitor", "root": managed.path, "enabled": enabled]
            ]]
            let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
            try data.write(to: registry)
            return data
        }
        let original = try save(enabled: true)
        let connected = try KimiIntegration.inspect(context)
        XCTAssertEqual(connected.state, "connected")
        XCTAssertTrue(DeepSeekIntegration.validScope(connected.scope))
        XCTAssertEqual(try KimiIntegration.inspect(nvmContext), connected)
        XCTAssertEqual(try Data(contentsOf: registry), original)
        let foreign = managed.appendingPathComponent("foreign.txt")
        try Data("keep".utf8).write(to: foreign)
        XCTAssertThrowsError(try KimiIntegration.inspect(context)) { error in
            XCTAssertEqual((error as? KimiIntegrationError)?.code, "modified-bundle")
        }
        XCTAssertEqual(try String(contentsOf: foreign, encoding: .utf8), "keep")
        try manager.removeItem(at: foreign)
        _ = try save(enabled: false)
        XCTAssertEqual(try KimiIntegration.inspect(context).state, "disabled")
        try Data("setTimeout(() => {}, 5000)".utf8).write(to: context.bridge)
        let start = Date()
        XCTAssertThrowsError(try KimiIntegration.inspect(context, timeout: 0.3))
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
        try Data("process.stdout.write('x'.repeat(200000))".utf8).write(to: context.bridge)
        XCTAssertThrowsError(try KimiIntegration.inspect(context)) { error in
            XCTAssertEqual((error as? KimiIntegrationError)?.code, "invalid-response")
        }
    }
}
