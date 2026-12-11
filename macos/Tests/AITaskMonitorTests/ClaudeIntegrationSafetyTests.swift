import CryptoKit
import Darwin
import Foundation
import XCTest
@testable import AITaskMonitor

final class ClaudeIntegrationSafetyTests: XCTestCase {
    private let executable = "/tmp/AI user's $(sample)/AI Task Monitor"

    override func setUpWithError() throws {
        try super.setUpWithError()
        let env = ProcessInfo.processInfo.environment
        if env["AITM_SYNTHETIC_REQUIRED"] == "1" && env["AITM_MACOS_TEST_SANDBOX"] != "1" {
            throw CocoaError(.fileWriteNoPermission)
        }
        guard env["AITM_MACOS_TEST_SANDBOX"] == "1" else { return }
        guard env["GITHUB_ACTIONS"] == "true", env["RUNNER_ENVIRONMENT"] == "github-hosted",
              env["RUNNER_OS"] == "macOS", env["HOME"] == nil, env["CODEX_HOME"] == nil,
              let temp = env["AITM_SYNTHETIC_TEST_ROOT"], env["TMPDIR"] == temp,
              env["AITM_CLAUDE_SOCKET_TEST_ROOT"] == temp,
              let suffix = env["DIRHELPER_USER_DIR_SUFFIX"],
              suffix.range(of: #"^aitm-ci-[A-Fa-f0-9-]{36}$"#, options: .regularExpression) != nil,
              let denied = env["AITM_CI_DENIED_FILE"] else { throw CocoaError(.fileWriteNoPermission) }
        let root = URL(fileURLWithPath: temp, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
        let actual = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        let nsTemp = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .resolvingSymlinksInPath().standardizedFileURL
        guard root.path == temp, actual == root, nsTemp == root else { throw CocoaError(.fileWriteNoPermission) }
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
        for mode in [O_RDONLY, O_WRONLY] {
            let fd = denied.withCString { open($0, mode | O_NOFOLLOW | O_CLOEXEC) }
            if fd >= 0 { close(fd); throw CocoaError(.fileWriteNoPermission) }
            guard errno == EACCES || errno == EPERM else { throw CocoaError(.fileWriteNoPermission) }
        }
    }

    func testProfileAloneDoesNotProveClaudeInstallation() throws {
        let home = try codexSyntheticDirectory(prefix: "aitm-install-")
        XCTAssertEqual(ClaudeIntegration.installationState(home: home, searchPath: "", includeStandardPaths: false, desktopAppDetected: false), .notFound)
        XCTAssertEqual(ClaudeIntegration.installationState(home: home, searchPath: "", includeStandardPaths: false, desktopAppDetected: true), .unconfirmed)
        try FileManager.default.createDirectory(at: home.appendingPathComponent(".claude"), withIntermediateDirectories: true)
        XCTAssertEqual(ClaudeIntegration.installationState(home: home, searchPath: "", includeStandardPaths: false, desktopAppDetected: false), .unconfirmed)
        let bin = home.appendingPathComponent("custom-bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let command = bin.appendingPathComponent("claude")
        try Data("synthetic".utf8).write(to: command)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: command.path)
        XCTAssertEqual(ClaudeIntegration.installationState(home: home, searchPath: bin.path, includeStandardPaths: false, desktopAppDetected: false), .available)
    }

    func testConnectionControlsAllowUnconfirmedProfileWithoutClaimingInstallation() {
        XCTAssertTrue(ClaudeIntegration.canChangeConnection(installation: .unconfirmed, connection: .disconnected, sourceUnavailable: false))
        XCTAssertFalse(ClaudeIntegration.canChangeConnection(installation: .notFound, connection: .disconnected, sourceUnavailable: false))
        XCTAssertFalse(ClaudeIntegration.canChangeConnection(installation: .unconfirmed, connection: .disconnected, sourceUnavailable: true))
        XCTAssertFalse(ClaudeIntegration.canChangeConnection(installation: .unconfirmed, connection: nil, sourceUnavailable: false))
        XCTAssertTrue(ClaudeIntegration.canChangeConnection(installation: .notFound, connection: .connected, sourceUnavailable: true))
        XCTAssertTrue(ClaudeIntegration.canChangeConnection(installation: .notFound, connection: .partial, sourceUnavailable: true))
    }

    func testGeneratedHookCommandRunsExecutableAndUpdatesReader() throws {
        guard let binary = ProcessInfo.processInfo.environment["AITM_CLAUDE_TEST_EXECUTABLE"], !binary.isEmpty else {
            throw XCTSkip("Set AITM_CLAUDE_TEST_EXECUTABLE to the built monitor executable for the end-to-end fixture")
        }
        let directory = try temporaryDirectory()
        let binaryDirectory = directory.appendingPathComponent("AI user's $(synthetic)", isDirectory: true)
        try FileManager.default.createDirectory(at: binaryDirectory, withIntermediateDirectories: true)
        let copiedBinary = binaryDirectory.appendingPathComponent("AI Task Monitor")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: binary), to: copiedBinary)
        let settings = directory.appendingPathComponent("profile/.claude/settings.json")
        let support = directory.appendingPathComponent("monitor data", isDirectory: true)
        try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: copiedBinary.path)
        let hooks = try XCTUnwrap(try readObject(settings)["hooks"] as? [String: Any])

        var childEnvironment = ["CFFIXED_USER_HOME": directory.path, "PATH": "/usr/bin:/bin",
                                "AI_TASK_MONITOR_SUPPORT_DIR": support.path, "AI_TASK_MONITOR_AUDIT": "1"]
        let parentEnvironment = ProcessInfo.processInfo.environment
        if parentEnvironment["AITM_MACOS_TEST_SANDBOX"] == "1" {
            let temp = try XCTUnwrap(parentEnvironment["AITM_SYNTHETIC_TEST_ROOT"])
            let suffix = try XCTUnwrap(parentEnvironment["DIRHELPER_USER_DIR_SUFFIX"])
            let root = URL(fileURLWithPath: temp, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
            guard parentEnvironment["TMPDIR"] == temp,
                  parentEnvironment["AITM_CLAUDE_SOCKET_TEST_ROOT"] == temp,
                  parentEnvironment["GITHUB_ACTIONS"] == "true",
                  parentEnvironment["RUNNER_ENVIRONMENT"] == "github-hosted",
                  parentEnvironment["RUNNER_OS"] == "macOS",
                  directory.resolvingSymlinksInPath().standardizedFileURL.deletingLastPathComponent() == root,
                  suffix.range(of: #"^aitm-ci-[A-Fa-f0-9-]{36}$"#, options: .regularExpression) != nil else {
                throw CocoaError(.fileWriteNoPermission)
            }
            childEnvironment["TMPDIR"] = temp
            childEnvironment["DIRHELPER_USER_DIR_SUFFIX"] = suffix
            for key in ["AITM_MACOS_TEST_SANDBOX", "AITM_SYNTHETIC_TEST_ROOT", "AITM_CLAUDE_SOCKET_TEST_ROOT",
                        "AITM_CI_DENIED_FILE", "GITHUB_ACTIONS", "RUNNER_ENVIRONMENT", "RUNNER_OS"] {
                childEnvironment[key] = try XCTUnwrap(parentEnvironment[key])
            }

            // Verify a separate executable with precisely the hook environment
            // before launching any generated command.
            let sentinelPath = try XCTUnwrap(parentEnvironment["AITM_CLAUDE_CHILD_TEMP_SENTINEL"])
            let expectedDigest = try XCTUnwrap(parentEnvironment["AITM_CLAUDE_CHILD_TEMP_SENTINEL_SHA256"])
            let sentinel = URL(fileURLWithPath: sentinelPath).standardizedFileURL
            var before = stat(), after = stat()
            guard sentinel.path == sentinelPath, sentinel.deletingLastPathComponent() == root,
                  sentinel.resolvingSymlinksInPath().standardizedFileURL == sentinel,
                  sentinel.path.withCString({ lstat($0, &before) }) == 0,
                  (before.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
                  before.st_uid == geteuid(), before.st_nlink == 1,
                  (before.st_mode & mode_t(0o022)) == 0,
                  expectedDigest.range(of: #"^[a-f0-9]{64}$"#, options: .regularExpression) != nil else {
                throw CocoaError(.fileWriteNoPermission)
            }
            let digest = SHA256.hash(data: try Data(contentsOf: sentinel)).map { String(format: "%02x", $0) }.joined()
            guard digest == expectedDigest, sentinel.path.withCString({ lstat($0, &after) }) == 0,
                  before.st_dev == after.st_dev, before.st_ino == after.st_ino else {
                throw CocoaError(.fileWriteNoPermission)
            }
            let probe = Process()
            probe.executableURL = sentinel
            probe.environment = childEnvironment
            probe.standardOutput = FileHandle.nullDevice
            probe.standardError = FileHandle.nullDevice
            let ended = DispatchSemaphore(value: 0)
            probe.terminationHandler = { _ in ended.signal() }
            try probe.run()
            guard ended.wait(timeout: .now() + 20) == .success else {
                if probe.isRunning { probe.terminate() }
                throw CocoaError(.fileWriteNoPermission)
            }
            guard probe.terminationStatus == 0 else { throw CocoaError(.fileWriteNoPermission) }
            var completed = stat()
            let finalDigest = SHA256.hash(data: try Data(contentsOf: sentinel)).map { String(format: "%02x", $0) }.joined()
            guard sentinel.path.withCString({ lstat($0, &completed) }) == 0,
                  (completed.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
                  completed.st_dev == before.st_dev, completed.st_ino == before.st_ino,
                  completed.st_nlink == 1, completed.st_uid == geteuid(),
                  (completed.st_mode & mode_t(0o022)) == 0,
                  finalDigest == expectedDigest else { throw CocoaError(.fileWriteNoPermission) }
        }

        func invoke(_ event: String, clearBackground: Bool = false) throws {
            let groups = try XCTUnwrap(hooks[event] as? [[String: Any]])
            let commands = try XCTUnwrap(groups.first?["hooks"] as? [[String: Any]])
            let command = try XCTUnwrap(commands.first?["command"] as? String)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", command]
            process.environment = childEnvironment
            let input = Pipe(), output = Pipe(), errors = Pipe()
            process.standardInput = input
            process.standardOutput = output
            process.standardError = errors
            try process.run()
            var payload: [String: Any] = ["hook_event_name": event, "session_id": "synthetic-session",
                                          "prompt": "SYNTHETIC_PROMPT_SECRET", "cwd": "/synthetic/private/path"]
            if clearBackground { payload["background_tasks"] = [Any](); payload["session_crons"] = [Any]() }
            if event == "SessionStart" { payload["source"] = "startup" }
            try input.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: payload))
            try input.fileHandleForWriting.close()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
            XCTAssertTrue(output.fileHandleForReading.readDataToEndOfFile().isEmpty)
            let diagnostics = errors.fileHandleForReading.readDataToEndOfFile()
            let excerpt = String(decoding: diagnostics.prefix(1024), as: UTF8.self)
                .replacingOccurrences(of: directory.path, with: "<synthetic-fixture>")
            XCTAssertTrue(diagnostics.isEmpty, "Synthetic hook stderr: \(excerpt)")
        }

        let since = Date().addingTimeInterval(-1)
        try invoke("SessionStart")
        try invoke("UserPromptSubmit")
        let eventFile = support.appendingPathComponent("claude-events-v2.jsonl")
        let reader = ClaudeTaskReader(eventFile: eventFile)
        let active = try reader.readSnapshot(observedSince: since)
        XCTAssertEqual(active.tasks.map(\.id), ["claude:synthetic-session"])
        XCTAssertEqual(active.tasks.first?.isActive, true)
        try invoke("StopFailure")
        let failure = try reader.readSnapshot(now: Date().addingTimeInterval(1), observedSince: since)
        XCTAssertTrue(failure.tasks.first?.isUnconfirmed == true)
        XCTAssertTrue(failure.terminalIDs.isEmpty)
        XCTAssertTrue(failure.interruptedIDs.isEmpty)
        try invoke("Stop")
        let unknown = try reader.readSnapshot(now: Date().addingTimeInterval(1), observedSince: since)
        XCTAssertTrue(unknown.tasks.first?.isUnconfirmed == true)
        XCTAssertTrue(unknown.terminalIDs.isEmpty)
        XCTAssertTrue(unknown.neutralEndedIDs.isEmpty)
        try invoke("Stop", clearBackground: true)
        let stopped = try reader.readSnapshot(now: Date().addingTimeInterval(1), observedSince: since)
        XCTAssertTrue(stopped.tasks.isEmpty)
        XCTAssertTrue(stopped.terminalIDs.isEmpty)
        XCTAssertTrue(stopped.neutralEndedIDs.contains("claude:synthetic-session"))
        let saved = try String(contentsOf: eventFile, encoding: .utf8)
        XCTAssertFalse(saved.contains("SYNTHETIC_PROMPT_SECRET"))
        XCTAssertFalse(saved.contains("/synthetic/private/path"))
    }

    func testOldTenEventsArePartialUntilStopFailureAndSessionStartAreAdded() throws {
        let directory = try temporaryDirectory()
        let settings = directory.appendingPathComponent("settings.json")
        let executable = Bundle.main.executablePath ?? CommandLine.arguments[0]
        try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable)
        var root = try readObject(settings)
        var hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
        XCTAssertEqual(ClaudeIntegration.events.count, 12)
        let unrelated: [[String: Any]] = [["matcher": "synthetic", "hooks": [["type": "command", "command": "/synthetic/other-hook"]]]]
        hooks["StopFailure"] = unrelated
        hooks["SessionStart"] = unrelated
        root["hooks"] = hooks
        try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]).write(to: settings)
        XCTAssertEqual(try ClaudeIntegration.connectionState(settingsURL: settings), .partial)
        try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable)
        XCTAssertEqual(try ClaudeIntegration.connectionState(settingsURL: settings), .connected)
        let updated = try XCTUnwrap(try readObject(settings)["hooks"] as? [String: Any])
        let failureGroups = try XCTUnwrap(updated["StopFailure"] as? [[String: Any]])
        XCTAssertEqual(failureGroups.count, 2)
        XCTAssertEqual(failureGroups.first?["matcher"] as? String, "synthetic")
        let firstCommands = try XCTUnwrap(failureGroups.first?["hooks"] as? [[String: Any]])
        XCTAssertEqual(firstCommands.first?["command"] as? String, "/synthetic/other-hook")
        let startGroups = try XCTUnwrap(updated["SessionStart"] as? [[String: Any]])
        XCTAssertEqual(startGroups.count, 2)
        XCTAssertEqual((startGroups.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String, "/synthetic/other-hook")
        for event in ClaudeIntegration.events where event != "StopFailure" && event != "SessionStart" {
            let expected = try JSONSerialization.data(withJSONObject: XCTUnwrap(hooks[event] as? [[String: Any]]), options: [.sortedKeys])
            let actual = try JSONSerialization.data(withJSONObject: XCTUnwrap(updated[event] as? [[String: Any]]), options: [.sortedKeys])
            XCTAssertEqual(actual, expected, event)
        }
        try ClaudeIntegration.setConnected(false, settingsURL: settings, executable: executable)
        let remaining = try XCTUnwrap(try readObject(settings)["hooks"] as? [String: Any])
        let left = try XCTUnwrap(remaining["StopFailure"] as? [[String: Any]])
        XCTAssertEqual(left.count, 1)
        XCTAssertEqual((left.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String, "/synthetic/other-hook")
        let startLeft = try XCTUnwrap(remaining["SessionStart"] as? [[String: Any]])
        XCTAssertEqual(startLeft.count, 1)
        XCTAssertEqual((startLeft.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String, "/synthetic/other-hook")
    }

    func testExistingElevenEventsBecomeCompleteAfterSessionStartIsAdded() throws {
        let directory = try temporaryDirectory()
        let settings = directory.appendingPathComponent("settings.json")
        let executable = Bundle.main.executablePath ?? CommandLine.arguments[0]
        try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable)
        var root = try readObject(settings)
        var old = try XCTUnwrap(root["hooks"] as? [String: Any])
        old.removeValue(forKey: "SessionStart")
        root["hooks"] = old
        try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]).write(to: settings)
        XCTAssertEqual(try ClaudeIntegration.connectionState(settingsURL: settings), .partial)
        try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable)
        XCTAssertEqual(try ClaudeIntegration.connectionState(settingsURL: settings), .connected)
        let updated = try XCTUnwrap(try readObject(settings)["hooks"] as? [String: Any])
        XCTAssertEqual((updated["SessionStart"] as? [[String: Any]])?.count, 1)
        for event in ClaudeIntegration.events where event != "SessionStart" {
            let expected = try JSONSerialization.data(withJSONObject: XCTUnwrap(old[event] as? [[String: Any]]), options: [.sortedKeys])
            let actual = try JSONSerialization.data(withJSONObject: XCTUnwrap(updated[event] as? [[String: Any]]), options: [.sortedKeys])
            XCTAssertEqual(actual, expected, event)
        }
    }

    func testConnectAndDisconnectPreserveUnrelatedSettingsAndPermissions() throws {
        let directory = try temporaryDirectory()
        let settings = directory.appendingPathComponent("settings.json")
        let other: [String: Any] = ["type": "command", "command": "/usr/bin/other-tool"]
        let root: [String: Any] = [
            "environment": ["custom": "preserve"],
            "hooks": [
                "PreToolUse": [["matcher": "Bash", "hooks": [other]]],
                "Notification": [["matcher": "notice", "hooks": [other]]]
            ]
        ]
        let original = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        try original.write(to: settings)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: settings.path)

        try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable)
        let connected = try readObject(settings)
        XCTAssertEqual((connected["environment"] as? [String: String])?["custom"], "preserve")
        let hooks = try XCTUnwrap(connected["hooks"] as? [String: Any])
        let preGroups = try XCTUnwrap(hooks["PreToolUse"] as? [[String: Any]])
        XCTAssertEqual(preGroups.first?["matcher"] as? String, "Bash")
        XCTAssertEqual(((preGroups.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String), "/usr/bin/other-tool")
        XCTAssertEqual((hooks["Notification"] as? [[String: Any]])?.first?["matcher"] as? String, "notice")
        XCTAssertTrue(preGroups.contains { group in
            (group["hooks"] as? [[String: Any]])?.contains {
                ClaudeIntegration.isOwnedHook($0, executable: executable)
            } == true
        })
        XCTAssertEqual(try mode(settings), 0o600)
        let firstBackups = try backups(in: directory)
        XCTAssertEqual(firstBackups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(firstBackups.first)), original)
        XCTAssertEqual(try mode(XCTUnwrap(firstBackups.first)), 0o600)

        let unchanged = try Data(contentsOf: settings)
        try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable)
        XCTAssertEqual(try Data(contentsOf: settings), unchanged)
        XCTAssertEqual(try backups(in: directory).count, 1)

        try ClaudeIntegration.setConnected(false, settingsURL: settings, executable: executable)
        let disconnected = try readObject(settings)
        let remaining = try XCTUnwrap(disconnected["hooks"] as? [String: Any])
        let remainingPre = try XCTUnwrap(remaining["PreToolUse"] as? [[String: Any]])
        XCTAssertEqual(remainingPre.count, 1)
        XCTAssertEqual(remainingPre.first?["matcher"] as? String, "Bash")
        XCTAssertEqual((remaining["Notification"] as? [[String: Any]])?.first?["matcher"] as? String, "notice")
        XCTAssertEqual((disconnected["environment"] as? [String: String])?["custom"], "preserve")
        XCTAssertEqual(try mode(settings), 0o600)
        XCTAssertEqual(try backups(in: directory).count, 2)
    }

    func testUnsupportedHooksAreNotOverwritten() throws {
        let directory = try temporaryDirectory()
        let settings = directory.appendingPathComponent("settings.json")
        let cases: [[String: Any]] = [
            ["hooks": "unexpected"],
            ["hooks": ["PreToolUse": "unexpected"]],
            ["hooks": ["PreToolUse": [["hooks": "unexpected"]]]]
        ]
        for root in cases {
            let original = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
            try original.write(to: settings)
            XCTAssertThrowsError(try ClaudeIntegration.connectionState(settingsURL: settings))
            XCTAssertThrowsError(try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable))
            XCTAssertThrowsError(try ClaudeIntegration.setConnected(false, settingsURL: settings, executable: executable))
            XCTAssertEqual(try Data(contentsOf: settings), original)
        }
        XCTAssertTrue(try backups(in: directory).isEmpty)
    }

    func testRemovingLastOwnedCommandNeverDiscardsGroupMetadata() throws {
        let directory = try temporaryDirectory()
        let settings = directory.appendingPathComponent("settings.json")
        let executable = "/synthetic/AI Task Monitor"
        let owned: [String: Any] = ["type": "command", "command": "\"\(executable)\" --claude-hook", "timeout": 10]
        let variants: [[String: Any]] = [["matcher": "Bash"], ["matcher": "Bash", "custom": "keep"]]
        for metadata in variants {
            var group = metadata
            group["hooks"] = [owned]
            let original = try JSONSerialization.data(withJSONObject: ["hooks": ["PreToolUse": [group]]], options: [.sortedKeys])
            try original.write(to: settings)
            for connect in [false, true] {
                XCTAssertThrowsError(try ClaudeIntegration.setConnected(connect, settingsURL: settings, executable: executable))
                XCTAssertEqual(try Data(contentsOf: settings), original)
            }
            XCTAssertTrue(try backups(in: directory).isEmpty)
        }
    }

    func testRemovingOwnedCommandFromSharedGroupPreservesOtherFieldsAndHooks() throws {
        let directory = try temporaryDirectory()
        let settings = directory.appendingPathComponent("settings.json")
        let executable = "/synthetic/AI Task Monitor"
        let owned: [String: Any] = ["type": "command", "command": "\"\(executable)\" --claude-hook", "timeout": 10]
        let foreign: [String: Any] = ["type": "command", "command": "/synthetic/other"]
        let root: [String: Any] = ["hooks": ["PreToolUse": [["matcher": "Bash", "custom": "keep", "hooks": [owned, foreign]]]]]
        try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]).write(to: settings)
        try ClaudeIntegration.setConnected(false, settingsURL: settings, executable: executable)
        let hooks = try XCTUnwrap(try readObject(settings)["hooks"] as? [String: Any])
        let groups = try XCTUnwrap(hooks["PreToolUse"] as? [[String: Any]])
        let group = try XCTUnwrap(groups.first)
        XCTAssertEqual(group["matcher"] as? String, "Bash")
        XCTAssertEqual(group["custom"] as? String, "keep")
        let commands = try XCTUnwrap(group["hooks"] as? [[String: Any]])
        XCTAssertEqual(commands.count, 1)
        XCTAssertEqual(commands.first?["command"] as? String, "/synthetic/other")
    }

    func testPrecisionOutsideHooksAndEscapedHooksKeyArePreservedExactly() throws {
        let directory = try temporaryDirectory()
        let settings = directory.appendingPathComponent("settings.json")
        let number = "0.12345678901234567890123456789"
        let original = Data("{\"unrelated\":{\"threshold\":\(number)},\"\\u0068ooks\":{}}".utf8)
        try original.write(to: settings)
        try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable)
        let connected = try XCTUnwrap(String(data: Data(contentsOf: settings), encoding: .utf8))
        XCTAssertTrue(connected.contains(number))
        XCTAssertTrue(connected.contains("\\u0068ooks"))
        let object = try readObject(settings)
        XCTAssertNotNil(object["hooks"])
        try ClaudeIntegration.setConnected(false, settingsURL: settings, executable: executable)
        XCTAssertTrue(try XCTUnwrap(String(data: Data(contentsOf: settings), encoding: .utf8)).contains(number))
    }

    func testUncertainNumberInsideForeignHooksIsRejectedWithoutWrite() throws {
        let directory = try temporaryDirectory()
        let settings = directory.appendingPathComponent("settings.json")
        let original = Data("{\"hooks\":{\"Notification\":[{\"precision\":0.12345678901234567890123456789,\"hooks\":[{\"type\":\"command\",\"command\":\"/synthetic/v1.2\"}]}]}}".utf8)
        try original.write(to: settings)
        XCTAssertThrowsError(try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable))
        XCTAssertEqual(try Data(contentsOf: settings), original)
        XCTAssertTrue(try backups(in: directory).isEmpty)
    }

    func testConcurrentSettingsChangeIsNotOverwritten() throws {
        let directory = try temporaryDirectory()
        let settings = directory.appendingPathComponent("settings.json")
        let original = Data("{\"example\":\"before\"}".utf8)
        let concurrent = Data("{\"example\":\"changed elsewhere\"}".utf8)
        try original.write(to: settings)
        XCTAssertThrowsError(try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable) {
            try concurrent.write(to: settings)
        })
        XCTAssertEqual(try Data(contentsOf: settings), concurrent)
        XCTAssertTrue(try backups(in: directory).isEmpty)
    }

    func testSettingsSymbolicLinksAndBackupContentsArePreserved() throws {
        let directory = try temporaryDirectory()
        for kind in ["absolute", "relative", "chain"] {
            let profile = directory.appendingPathComponent(kind, isDirectory: true)
            try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
            let target = directory.appendingPathComponent("\(kind)-target.json")
            let settings = profile.appendingPathComponent("settings.json")
            let original = Data("{\"unrelated\":\"keep\"}".utf8)
            try original.write(to: target)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
            let relativeTarget = "../\(kind)-target.json"
            var intermediate: URL?
            let destination: String
            if kind == "chain" {
                let link = profile.appendingPathComponent("intermediate.json")
                try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: relativeTarget)
                intermediate = link
                destination = "intermediate.json"
            } else {
                destination = kind == "absolute" ? target.path : relativeTarget
            }
            try FileManager.default.createSymbolicLink(atPath: settings.path, withDestinationPath: destination)

            try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable)
            XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: settings.path), destination)
            if let intermediate {
                XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: intermediate.path), relativeTarget)
            }
            let connected = try readObject(target)
            XCTAssertEqual(connected["unrelated"] as? String, "keep")
            XCTAssertNotNil(connected["hooks"])
            let backup = try XCTUnwrap(backups(in: profile).first)
            XCTAssertEqual(try Data(contentsOf: backup), original)
            XCTAssertEqual(try mode(backup), 0o600)
            XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: backup.path)[.type] as? FileAttributeType, .typeRegular)

            try ClaudeIntegration.setConnected(false, settingsURL: settings, executable: executable)
            XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: settings.path), destination)
            XCTAssertEqual(try readObject(target)["unrelated"] as? String, "keep")
            XCTAssertEqual(try backups(in: profile).count, 2)
        }
    }

    func testRetargetedSettingsLinkIsNotOverwrittenEvenWhenBytesMatch() throws {
        let directory = try temporaryDirectory()
        let first = directory.appendingPathComponent("first.json")
        let second = directory.appendingPathComponent("second.json")
        let settings = directory.appendingPathComponent("settings.json")
        let original = Data("{\"unrelated\":\"keep\"}".utf8)
        try original.write(to: first)
        try original.write(to: second)
        try FileManager.default.createSymbolicLink(atPath: settings.path, withDestinationPath: first.path)
        XCTAssertThrowsError(try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable) {
            try FileManager.default.removeItem(at: settings)
            try FileManager.default.createSymbolicLink(atPath: settings.path, withDestinationPath: second.path)
        })
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: settings.path), second.path)
        XCTAssertEqual(try Data(contentsOf: first), original)
        XCTAssertEqual(try Data(contentsOf: second), original)
        XCTAssertTrue(try backups(in: directory).isEmpty)
    }

    func testBrokenAndCyclicSettingsLinksAreLeftUnchanged() throws {
        let directory = try temporaryDirectory()
        for kind in ["dangling", "cycle"] {
            let profile = directory.appendingPathComponent(kind, isDirectory: true)
            try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
            let settings = profile.appendingPathComponent("settings.json")
            let other = profile.appendingPathComponent("other.json")
            if kind == "cycle" {
                try FileManager.default.createSymbolicLink(atPath: other.path, withDestinationPath: "settings.json")
            }
            try FileManager.default.createSymbolicLink(atPath: settings.path, withDestinationPath: "other.json")
            XCTAssertThrowsError(try ClaudeIntegration.setConnected(true, settingsURL: settings, executable: executable))
            XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: settings.path), "other.json")
            if kind == "cycle" {
                XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: other.path), "settings.json")
            }
            XCTAssertTrue(try backups(in: profile).isEmpty)
        }
    }

    func testDisconnectMissingSettingsDoesNotCreateDirectory() throws {
        let directory = try temporaryDirectory()
        let missing = directory.appendingPathComponent("not-created", isDirectory: true)
        try ClaudeIntegration.setConnected(false, settingsURL: missing.appendingPathComponent("settings.json"), executable: executable)
        XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
    }

    private func temporaryDirectory() throws -> URL {
        // The disposable runner owns cleanup; fixture paths can be replaced.
        try codexSyntheticDirectory(prefix: "aitm-claude-safety-")
    }

    private func readObject(_ url: URL) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    private func backups(in directory: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("settings.json.ai-task-monitor-backup-") }
    }

    private func mode(_ url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return try XCTUnwrap((attributes[.posixPermissions] as? NSNumber)?.intValue) & 0o777
    }
}
