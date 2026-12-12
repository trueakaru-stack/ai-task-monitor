import Foundation
import Darwin
import XCTest
@testable import AITaskMonitor

/// Synthetic data only. These tests never read a user's Codex profile.
final class CodexExecDiscoveryTests: XCTestCase {
    private let first = "019127f4-35ae-7c73-9e72-a10123456789"
    private let second = "019127f4-35ae-7c73-9e72-a10123456780"
    private let revision = "019127f4-35ae-7c73-9e72-a10987654321"

    private final class ChildMetadataGate {
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        private let lock = NSLock()
        private var blocked = false
        private var waiting = false
        private var timedOut = false

        var isWaiting: Bool { lock.lock(); defer { lock.unlock() }; return waiting }
        var didTimeOut: Bool { lock.lock(); defer { lock.unlock() }; return timedOut }

        func pause(_ id: String, target: String) {
            lock.lock()
            let shouldWait = !blocked && id == target
            if shouldWait { blocked = true; waiting = true }
            lock.unlock()
            guard shouldWait else { return }
            entered.signal()
            let result = release.wait(timeout: .now() + 20)
            lock.lock(); waiting = false; timedOut = result == .timedOut; lock.unlock()
        }
    }

    private final class ChildProofMutation {
        private let lock = NSLock()
        private var attempted = false
        private var failure: Error?

        func appendOnce(to file: URL) {
            lock.lock()
            guard !attempted else { lock.unlock(); return }
            attempted = true
            lock.unlock()
            do {
                let handle = try FileHandle(forWritingTo: file)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: Data("{\"type\":\"synthetic-tail\"}\n".utf8))
            } catch {
                lock.lock(); failure = error; lock.unlock()
            }
        }

        var result: (Bool, Error?) { lock.lock(); defer { lock.unlock() }; return (attempted, failure) }
    }

    private func makeRoot() throws -> URL {
        let environment = ProcessInfo.processInfo.environment
        guard environment["GITHUB_ACTIONS"] == "true", environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["RUNNER_OS"] == "macOS", environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              let configured = environment["AITM_SYNTHETIC_TEST_ROOT"] else {
            throw XCTSkip("Synthetic Codex files require an isolated hosted-runner fixture")
        }
        let base = URL(fileURLWithPath: configured, isDirectory: true).standardizedFileURL
        let resolved = base.resolvingSymlinksInPath().standardizedFileURL
        let runnerTemp = URL(fileURLWithPath: "/Users/runner/work/_temp", isDirectory: true)
            .resolvingSymlinksInPath().standardizedFileURL
        let container = resolved.deletingLastPathComponent()
        let values = try resolved.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard base == resolved, resolved.lastPathComponent == "temp",
              container.lastPathComponent.hasPrefix("aitm-card-tests."),
              container.deletingLastPathComponent() == runnerTemp,
              values.isDirectory == true, values.isSymbolicLink == false else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let root = resolved.appendingPathComponent("aitm-codex-exec-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("sessions/2026/11/16"), withIntermediateDirectories: true)
        return root
    }

    private func rolloutName(_ id: String, revision: String? = nil) -> String {
        "rollout-2026-11-16T15-31-00-\(id)\(revision.map { "_" + $0 } ?? "").jsonl"
    }

    private func rollout(_ root: URL, fileID: String, metadataID: String? = nil,
                         source: String? = "exec", revision: String? = nil, event: String = "task_started",
                         threadSource: String? = "user") throws -> URL {
        let url = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(fileID, revision: revision))
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = formatter.string(from: Date())
        var metadata: [String: Any] = ["id": metadataID ?? fileID]
        if let source { metadata["source"] = source }
        if let threadSource { metadata["thread_source"] = threadSource }
        let rows: [[String: Any]] = [
            ["timestamp": timestamp, "type": "session_meta", "payload": metadata],
            ["timestamp": timestamp, "type": "event_msg", "payload": ["type": event, "turn_id": "fixture-turn"]]
        ]
        var data = Data()
        for row in rows {
            data.append(try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]))
            data.append(0x0a)
        }
        try writeFixture(data, to: url)
        return url
    }

    private func writeFixture(_ data: Data, to url: URL) throws {
        let descriptor = url.path.withCString {
            open($0, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC | O_NOFOLLOW, mode_t(S_IRUSR | S_IWUSR))
        }
        guard descriptor >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        try handle.write(contentsOf: data)
    }

    private func append(_ event: String, to file: URL, turn: String = "fixture-turn") throws {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let row: [String: Any] = ["timestamp": formatter.string(from: Date()), "type": "event_msg",
                                  "payload": ["type": event, "turn_id": turn,
                                              "text": event == "agent_reasoning" ? "**Synthetic detail**" : ""]]
        var data = try JSONSerialization.data(withJSONObject: row)
        data.append(0x0a)
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    private func index(_ root: URL, id: String) throws {
        let row: [String: Any] = ["id": id, "thread_name": "Indexed synthetic task"]
        var data = try JSONSerialization.data(withJSONObject: row)
        data.append(0x0a)
        try writeFixture(data, to: root.appendingPathComponent("session_index.jsonl"))
    }

    private func indexRows(_ root: URL, _ rows: [(String, String)]) throws {
        var data = Data()
        for (id, title) in rows {
            data.append(try JSONSerialization.data(withJSONObject: ["id": id, "thread_name": title]))
            data.append(0x0a)
        }
        try writeFixture(data, to: root.appendingPathComponent("session_index.jsonl"))
    }

    private func subagentRollout(_ root: URL, id: String, parent: String, metadataID: String? = nil,
                                 nestedParent: String? = nil, outerPath: String = "/root/research",
                                 nestedPath: String = "/root/research", outerName: String? = "Sparrow",
                                 nestedName: String? = "Sparrow", sourceOverride: String? = nil,
                                 threadSource: Any? = nil) throws {
        var spawn: [String: Any] = ["parent_thread_id": nestedParent ?? parent, "agent_path": nestedPath]
        if let nestedName { spawn["agent_nickname"] = nestedName }
        var payload: [String: Any] = ["id": metadataID ?? id, "parent_thread_id": parent,
            "agent_path": outerPath, "source": ["subagent": ["thread_spawn": spawn]]]
        if let outerName { payload["agent_nickname"] = outerName }
        if let sourceOverride { payload["source"] = sourceOverride }
        if let threadSource { payload["thread_source"] = threadSource }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = formatter.string(from: Date())
        let rows: [[String: Any]] = [
            ["timestamp": timestamp, "type": "session_meta", "payload": payload],
            ["timestamp": timestamp, "type": "event_msg", "payload": ["type": "task_started", "turn_id": "fixture-turn"]],
            ["timestamp": timestamp, "type": "event_msg", "payload": ["type": "user_message", "message": "PRIVATE_ASSIGNMENT"]]
        ]
        var data = Data()
        for row in rows {
            data.append(try JSONSerialization.data(withJSONObject: row))
            data.append(0x0a)
        }
        let url = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(id))
        try writeFixture(data, to: url)
    }

    func testUnindexedSubagentUsesIndexedParentAndConfirmedName() throws {
        defer { AppLanguage.previewOverride = nil }
        for language in [AppLanguage.ru, .en] {
            AppLanguage.previewOverride = language
            let root = try makeRoot()
            try indexRows(root, [(first, "Parent task")])
            try subagentRollout(root, id: second, parent: first)
            let reader = CodexTaskReader(codexHome: root)
            var snapshot = try reader.readSnapshot()
            for _ in 0..<4 where snapshot.subagentParents[second] == nil {
                reader.waitForAmbiguousObservationForTests()
                snapshot = try reader.readSnapshot()
            }
            let task = try XCTUnwrap(snapshot.tasks.first { $0.id == second })
            XCTAssertEqual(task.title, language == .ru ? "Parent task (агент Sparrow)" : "Parent task (agent Sparrow)")
            XCTAssertFalse(task.isActive)
            XCTAssertTrue(task.isUnconfirmed)
            XCTAssertNil(task.progress)
            XCTAssertFalse(task.title.contains("PRIVATE_ASSIGNMENT"))
        }
    }

    func testVerifiedAgentNameAppearsInParentDisclosure() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent task"), (second, "Child chat title")])
        _ = try rollout(root, fileID: first, source: "cli")
        try subagentRollout(root, id: second, parent: first, outerName: "Sparrow", nestedName: "Sparrow")
        let reader = CodexTaskReader(codexHome: root)
        var snapshot = try reader.readSnapshot()
        for _ in 0..<20 where snapshot.verifiedAgentIdentities[second] == nil ||
                                  snapshot.verifiedAgentIdentities[first]?.isRoot != true {
            reader.waitForAmbiguousObservationForTests()
            snapshot = try reader.readSnapshot()
        }
        XCTAssertEqual(snapshot.verifiedAgentIdentities[second]?.nickname, "Sparrow")
        XCTAssertEqual(snapshot.verifiedAgentIdentities[second]?.parentID, first)
        XCTAssertEqual(snapshot.verifiedAgentIdentities[first]?.isRoot, true)
        var retention = CodexAgentRetention()
        let groups = retention.observe(tasks: snapshot.tasks, identities: snapshot.verifiedAgentIdentities)
        let projection = CodexTaskGrouping.makeRetainedProjection(snapshot.tasks, groups: groups.groups,
            titles: snapshot.subagentTitles, verifiedChildren: snapshot.verifiedAgentIdentities)
        let parent = try XCTUnwrap(projection.tasks.first { $0.id == first })
        XCTAssertEqual(parent.codexAgentCount, 1)
        XCTAssertEqual(parent.codexAgents?.map(\.id), [second])
        XCTAssertEqual(parent.codexAgents?.first?.title, "Sparrow")
        XCTAssertEqual(projection.tasks.count, 1)
        XCTAssertFalse(projection.tasks.contains { $0.id == second })
        reader.waitForAmbiguousObservationForTests()
    }

    func testIndexedChildNameTakesPriorityAndUnnamedChildUsesParent() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        try subagentRollout(root, id: second, parent: first)
        try indexRows(root, [(first, "Parent task"), (second, "Direct child title")])
        let reader = CodexTaskReader(codexHome: root)
        XCTAssertEqual(try reader.readSnapshot().tasks.first { $0.id == second }?.title, "Direct child title")
        try indexRows(root, [(first, "Parent task"), (second, "")])
        var updated = try reader.readSnapshot()
        for _ in 0..<4 where updated.subagentParents[second] == nil {
            reader.waitForAmbiguousObservationForTests()
            updated = try reader.readSnapshot()
        }
        XCTAssertEqual(updated.tasks.first { $0.id == second }?.title, "Parent task (agent Sparrow)")
    }

    func testVerifiedParentIDReachesSnapshotForIndexedAndUnindexedChild() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        for indexed in [false, true] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let rows = indexed ? [(first, "Parent task"), (second, "Child task")] : [(first, "Parent task")]
            try indexRows(root, rows)
            try subagentRollout(root, id: second, parent: first)
            let reader = CodexTaskReader(codexHome: root)
            var result = try reader.readSnapshot()
            for _ in 0..<4 where result.subagentParents[second] == nil {
                reader.waitForAmbiguousObservationForTests()
                result = try reader.readSnapshot()
            }
            XCTAssertEqual(result.subagentParents[second], first, "indexed=\(indexed)")
            XCTAssertEqual(result.subagentTitles[first], "Parent task", "indexed=\(indexed)")
            XCTAssertTrue(result.tasks.contains { $0.id == second }, "indexed=\(indexed)")
            reader.waitForAmbiguousObservationForTests()
        }
    }

    func testIndexedChildWithConflictingParentMetadataHasNoLink() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent"), (second, "Child")])
        try subagentRollout(root, id: second, parent: first, nestedParent: revision)
        let reader = CodexTaskReader(codexHome: root)
        _ = try reader.readSnapshot()
        reader.waitForAmbiguousObservationForTests()
        let result = try reader.readSnapshot()
        XCTAssertTrue(result.tasks.contains { $0.id == second })
        XCTAssertNil(result.subagentParents[second])
        reader.waitForAmbiguousObservationForTests()
    }

    func testConflictingNicknameKeepsSeparateCard() throws {
        for indexed in [false, true] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            try indexRows(root, indexed ? [(first, "Parent"), (second, "Child")] : [(first, "Parent")])
            _ = try rollout(root, fileID: first)
            try subagentRollout(root, id: second, parent: first, outerName: "One", nestedName: "Two")
            let reader = CodexTaskReader(codexHome: root)
            _ = try reader.readSnapshot()
            reader.waitForAmbiguousObservationForTests()
            let snapshot = try reader.readSnapshot()
            XCTAssertTrue(snapshot.tasks.contains { $0.id == second })
            XCTAssertNil(snapshot.subagentParents[second])
            let projected = CodexTaskGrouping.project(snapshot.tasks, parents: snapshot.subagentParents,
                titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
            XCTAssertTrue(projected.contains { $0.id == first })
            XCTAssertTrue(projected.contains { $0.id == second })
            reader.waitForAmbiguousObservationForTests()
        }
    }

    func testUnknownIntermediateMetadataNeverCreatesRoot() throws {
        for intermediateVisible in [false, true] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            try indexRows(root, [(first, "Parent"), (second, "Intermediate"), (revision, "Child")])
            _ = try rollout(root, fileID: first, source: "vscode", threadSource: "agent_created_thread")
            try subagentRollout(root, id: second, parent: first, threadSource: "unknown")
            if !intermediateVisible {
                let file = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
                try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: file.path)
            }
            try subagentRollout(root, id: revision, parent: second)
            let reader = CodexTaskReader(codexHome: root)
            var snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
            for _ in 0..<5 where snapshot.subagentParents[revision] == nil || !snapshot.confirmedSubagentRoots.contains(first) {
                reader.waitForAmbiguousObservationForTests()
                snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
            }
            XCTAssertEqual(snapshot.subagentParents[revision], second)
            XCTAssertNil(snapshot.subagentParents[second])
            XCTAssertTrue(snapshot.confirmedSubagentRoots.contains(first))
            XCTAssertFalse(snapshot.confirmedSubagentRoots.contains(second))
            let visible = CodexTaskGrouping.project(snapshot.tasks, parents: snapshot.subagentParents,
                titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
            XCTAssertTrue(visible.contains { $0.id == first })
            XCTAssertTrue(visible.contains { $0.id == revision })
            if intermediateVisible { XCTAssertTrue(visible.contains { $0.id == second }) }
            XCTAssertFalse(visible.contains { $0.id.hasPrefix("codex-group:") })
            reader.waitForAmbiguousObservationForTests()
        }
    }

    func testOnlyExplicitCompatibleRootMetadataEnablesGrouping() throws {
        let cases: [(String?, String?, Bool)] = [
            ("cli", "user", true), ("vscode", "agent_created_thread", true),
            ("exec", "user", true), ("mcp", "user", true),
            ("unknown", "user", false), (nil, "user", false), ("vscode", nil, false),
            ("vscode", "subagent", false), ("vscode", "unknown", false)
        ]
        for (source, classification, accepted) in cases {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            try indexRows(root, [(first, "Parent"), (second, "Child")])
            _ = try rollout(root, fileID: first, source: source, threadSource: classification)
            try subagentRollout(root, id: second, parent: first)
            let reader = CodexTaskReader(codexHome: root)
            _ = try reader.readSnapshot()
            reader.waitForAmbiguousObservationForTests()
            let snapshot = try reader.readSnapshot()
            XCTAssertEqual(snapshot.confirmedSubagentRoots.contains(first), accepted)
            let visible = CodexTaskGrouping.project(snapshot.tasks, parents: snapshot.subagentParents,
                titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
            if accepted {
                XCTAssertEqual(visible.first(where: { $0.id == first })?.codexAgentCount, 1)
            } else {
                XCTAssertTrue(visible.contains { $0.id == first })
                XCTAssertTrue(visible.contains { $0.id == second })
            }
            reader.waitForAmbiguousObservationForTests()
        }
    }

    func testTwoRootRolloutsCanConfirmLineageButNeverActivity() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent")])
        _ = try rollout(root, fileID: first, source: "vscode", threadSource: "agent_created_thread")
        let secondRoot = try rollout(root, fileID: first, source: "vscode", revision: revision,
                                     threadSource: "agent_created_thread")
        try subagentRollout(root, id: second, parent: first, threadSource: "subagent")
        let reader = CodexTaskReader(codexHome: root)
        defer { reader.waitForAmbiguousObservationForTests() }
        var snapshot = try reader.readSnapshot()
        var proved = false
        for _ in 0..<8 {
            reader.waitForAmbiguousObservationForTests()
            snapshot = try reader.readSnapshot()
            if snapshot.confirmedSubagentRoots.contains(first) { proved = true; break }
        }
        XCTAssertTrue(proved)
        XCTAssertEqual(snapshot.subagentParents[second], first)
        let grouped = CodexTaskGrouping.project(snapshot.tasks, parents: snapshot.subagentParents,
            titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
        let parent = try XCTUnwrap(grouped.first { $0.id == "codex-group:" + first })
        XCTAssertEqual(parent.title, "Parent")
        XCTAssertEqual(parent.codexAgentCount, 1)
        XCTAssertTrue(parent.isUnconfirmed)
        XCTAssertFalse(parent.isActive)
        XCTAssertNil(parent.progress)
        XCTAssertFalse(snapshot.terminalIDs.contains(first))
        reader.waitForAmbiguousObservationForTests()

        let original = try Data(contentsOf: secondRoot)
        let text = try XCTUnwrap(String(data: original, encoding: .utf8))
        for different in ["subagent", "user"] {
            try writeFixture(Data(text.replacingOccurrences(of: "agent_created_thread", with: different).utf8), to: secondRoot)
            _ = try reader.readSnapshot()
            reader.waitForAmbiguousObservationForTests()
            snapshot = try reader.readSnapshot()
            XCTAssertFalse(snapshot.confirmedSubagentRoots.contains(first), different)
            XCTAssertTrue(CodexTaskGrouping.project(snapshot.tasks, parents: snapshot.subagentParents,
                titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots).contains { $0.id == second })
            try writeFixture(original, to: secondRoot)
            for _ in 0..<8 {
                reader.waitForAmbiguousObservationForTests()
                snapshot = try reader.readSnapshot()
                if snapshot.confirmedSubagentRoots.contains(first) { break }
            }
            XCTAssertTrue(snapshot.confirmedSubagentRoots.contains(first), different)
            reader.waitForAmbiguousObservationForTests()
        }
        let otherDir = root.appendingPathComponent("sessions/2001/01/01", isDirectory: true)
        try FileManager.default.createDirectory(at: otherDir, withIntermediateDirectories: true)
        let thirdRoot = otherDir.appendingPathComponent(rolloutName(first))
        try writeFixture(Data(text.replacingOccurrences(of: "agent_created_thread", with: "subagent").utf8), to: thirdRoot)
        snapshot = try reader.readSnapshot()
        XCTAssertFalse(snapshot.confirmedSubagentRoots.contains(first), "A new version must invalidate the old proof")
        XCTAssertFalse(snapshot.terminalIDs.contains(first))
    }

    func testThreadSourceMustAgreeWithSubagentMetadata() throws {
        let cases: [(Any?, Bool)] = [(nil, true), (NSNull(), true), ("subagent", true),
                                     ("user", false), ("guardian_review", false), ("unknown", false), (42, false)]
        for (classification, accepted) in cases {
          for indexed in [false, true] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            try indexRows(root, indexed ? [(first, "Parent"), (second, "Child")] : [(first, "Parent")])
            _ = try rollout(root, fileID: first)
            try subagentRollout(root, id: second, parent: first, threadSource: classification)
            let reader = CodexTaskReader(codexHome: root)
            _ = try reader.readSnapshot()
            reader.waitForAmbiguousObservationForTests()
            let snapshot = try reader.readSnapshot()
            XCTAssertTrue(snapshot.tasks.contains { $0.id == second })
            XCTAssertEqual(snapshot.subagentParents[second] == first, accepted)
            if !indexed && !accepted {
                let child = try XCTUnwrap(snapshot.tasks.first { $0.id == second })
                XCTAssertTrue(child.isUnconfirmed)
                XCTAssertFalse(child.isActive)
                XCTAssertNil(snapshot.subagentParents[second])
            }
            reader.waitForAmbiguousObservationForTests()
          }
        }
    }

    func testStringSourceWithSubagentClassificationRemainsSeparate() throws {
        for source in ["cli", "vscode"] {
          for indexed in [false, true] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            try indexRows(root, indexed ? [(first, "Parent"), (second, "Child")] : [(first, "Parent")])
            _ = try rollout(root, fileID: first)
            try subagentRollout(root, id: second, parent: first, sourceOverride: source, threadSource: "subagent")
            let reader = CodexTaskReader(codexHome: root)
            _ = try reader.readSnapshot()
            reader.waitForAmbiguousObservationForTests()
            let snapshot = try reader.readSnapshot()
            let child = try XCTUnwrap(snapshot.tasks.first { $0.id == second }, "\(source), indexed=\(indexed)")
            if !indexed { XCTAssertTrue(child.isUnconfirmed) }
            XCTAssertNil(snapshot.subagentParents[second])
            let visible = CodexTaskGrouping.project(snapshot.tasks, parents: snapshot.subagentParents, titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
            XCTAssertTrue(visible.contains { $0.id == first })
            XCTAssertTrue(visible.contains { $0.id == second })
            reader.waitForAmbiguousObservationForTests()
          }
        }
    }

    func testDuplicateMetadataKeysNeverCreateRelationship() throws {
        for duplicate in ["id", "parent", "path", "nested-parent", "nested-path", "escaped-id"] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            try indexRows(root, [(first, "Parent"), (second, "Child")])
            _ = try rollout(root, fileID: first)
            let extraID = duplicate == "id" ? "\"id\":\"\(first)\"," :
                (duplicate == "escaped-id" ? "\"\\u0069d\":\"\(first)\"," : "")
            let extraParent = duplicate == "parent" ? "\"parent_thread_id\":\"\(revision)\"," : ""
            let extraPath = duplicate == "path" ? "\"agent_path\":\"/root/other\"," : ""
            let extraNestedParent = duplicate == "nested-parent" ? "\"parent_thread_id\":\"\(revision)\"," : ""
            let extraNestedPath = duplicate == "nested-path" ? "\"agent_path\":\"/root/other\"," : ""
            let header = """
            {"type":"session_meta","payload":{\(extraID)"id":"\(second)",\(extraParent)"parent_thread_id":"\(first)",\(extraPath)"agent_path":"/root/research","source":{"subagent":{"thread_spawn":{\(extraNestedParent)"parent_thread_id":"\(first)",\(extraNestedPath)"agent_path":"/root/research"}}}}}
            """
            let timestamp = ISO8601DateFormatter().string(from: Date())
            let event = "{\"timestamp\":\"\(timestamp)\",\"type\":\"event_msg\",\"payload\":{\"type\":\"task_started\",\"turn_id\":\"fixture-turn\"}}"
            let file = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
            try writeFixture(Data((header + "\n" + event + "\n").utf8), to: file)
            let reader = CodexTaskReader(codexHome: root)
            _ = try reader.readSnapshot()
            reader.waitForAmbiguousObservationForTests()
            let result = try reader.readSnapshot()
            XCTAssertTrue(result.tasks.contains { $0.id == second }, duplicate)
            XCTAssertNil(result.subagentParents[second], duplicate)
            let visible = CodexTaskGrouping.project(result.tasks, parents: result.subagentParents, titles: result.subagentTitles, confirmedRoots: result.confirmedSubagentRoots)
            XCTAssertTrue(visible.contains { $0.id == first }, duplicate)
            XCTAssertTrue(visible.contains { $0.id == second }, duplicate)
            reader.waitForAmbiguousObservationForTests()
        }
    }

    func testReplacementAtSamePathInvalidatesCachedRelationship() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent"), (second, "Child")])
        _ = try rollout(root, fileID: first)
        try subagentRollout(root, id: second, parent: first)
        let file = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        let reader = CodexTaskReader(codexHome: root)
        _ = try reader.readSnapshot()
        reader.waitForAmbiguousObservationForTests()
        let original = try reader.readSnapshot()
        XCTAssertEqual(original.subagentParents[second], first)
        reader.waitForAmbiguousObservationForTests()
        let before = try FileManager.default.attributesOfItem(atPath: file.path)
        let held = root.appendingPathComponent("old-synthetic-rollout")
        try FileManager.default.moveItem(at: file, to: held)
        try subagentRollout(root, id: second, parent: first, nestedParent: revision)
        if let modified = before[.modificationDate] {
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path)
        }
        let after = try FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertNotEqual(before[.systemFileNumber] as? NSNumber, after[.systemFileNumber] as? NSNumber)
        XCTAssertEqual(before[.size] as? NSNumber, after[.size] as? NSNumber)
        let replaced = try reader.readSnapshot()
        XCTAssertNil(replaced.subagentParents[second])
        let visible = CodexTaskGrouping.project(replaced.tasks, parents: replaced.subagentParents, titles: replaced.subagentTitles, confirmedRoots: replaced.confirmedSubagentRoots)
        XCTAssertTrue(visible.contains { $0.id == first })
        XCTAssertTrue(visible.contains { $0.id == second })
        reader.waitForAmbiguousObservationForTests()
        XCTAssertNil(try reader.readSnapshot().subagentParents[second])
        reader.waitForAmbiguousObservationForTests()
    }

    func testReplacementBetweenIndexedAttributesAndTailCannotMixRelationship() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent"), (second, "Child")])
        _ = try rollout(root, fileID: first)
        try subagentRollout(root, id: second, parent: first)
        let child = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        try append("agent_reasoning", to: child)
        let original = try XCTUnwrap(String(data: Data(contentsOf: child), encoding: .utf8))
        let replacement = root.appendingPathComponent("replacement-fixture")
        try writeFixture(Data(original.replacingOccurrences(of: first, with: revision).utf8), to: replacement)
        let held = root.appendingPathComponent("held-original")
        var armed = false
        var swapError: Error?
        let reader = CodexTaskReader(codexHome: root, afterIndexedAttributesForTests: { id in
            guard armed, id == self.second else { return }
            armed = false
            do {
                try FileManager.default.moveItem(at: child, to: held)
                try FileManager.default.moveItem(at: replacement, to: child)
            } catch { swapError = error }
        })
        _ = try reader.readSnapshot()
        reader.waitForAmbiguousObservationForTests()
        let before = try reader.readSnapshot()
        XCTAssertEqual(before.subagentParents[second], first)
        XCTAssertTrue(before.tasks.first(where: { $0.id == second })?.lastKnownActivity?.contains("Synthetic detail") == true)
        reader.waitForAmbiguousObservationForTests()
        armed = true
        let after = try reader.readSnapshot()
        XCTAssertNil(swapError)
        XCTAssertFalse(armed)
        XCTAssertTrue(after.isPartial)
        XCTAssertNil(after.subagentParents[second])
        XCTAssertFalse(after.tasks.contains { $0.id == second })
        let retained = TaskSnapshotMerger.merge(previous: before.tasks, current: after.tasks, terminalIDs: after.terminalIDs)
        let kept = try XCTUnwrap(retained.first { $0.id == second })
        XCTAssertTrue(kept.isUnconfirmed)
        XCTAssertFalse(kept.displayedActivity.contains("Synthetic detail"))
        reader.waitForAmbiguousObservationForTests()
    }

    func testTruncationBetweenIndexedAttributesAndTailIsRejected() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent"), (second, "Child")])
        _ = try rollout(root, fileID: first)
        try subagentRollout(root, id: second, parent: first)
        let child = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        var armed = false
        var truncationError: Error?
        let reader = CodexTaskReader(codexHome: root, afterIndexedAttributesForTests: { id in
            guard armed, id == self.second else { return }
            armed = false
            do { try self.writeFixture(Data(), to: child) } catch { truncationError = error }
        })
        defer { reader.waitForAmbiguousObservationForTests() }
        _ = try reader.readSnapshot()
        reader.waitForAmbiguousObservationForTests()
        let before = try reader.readSnapshot()
        XCTAssertEqual(before.subagentParents[second], first)
        reader.waitForAmbiguousObservationForTests()
        armed = true
        let after = try reader.readSnapshot()
        XCTAssertNil(truncationError)
        XCTAssertFalse(armed)
        XCTAssertTrue(after.isPartial)
        XCTAssertFalse(after.tasks.contains { $0.id == second })
        XCTAssertNil(after.subagentParents[second])
    }

    func testAppendsKeepVerifiedGroupWithoutPartialWarning() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent"), (second, "Child")])
        _ = try rollout(root, fileID: first)
        try subagentRollout(root, id: second, parent: first)
        let file = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        let reader = CodexTaskReader(codexHome: root)
        _ = try reader.readSnapshot()
        reader.waitForAmbiguousObservationForTests()
        var snapshot = try reader.readSnapshot()
        XCTAssertEqual(snapshot.subagentParents[second], first)
        reader.waitForAmbiguousObservationForTests()
        for _ in 0..<4 {
            try append("agent_reasoning", to: file)
            snapshot = try reader.readSnapshot()
            XCTAssertEqual(snapshot.subagentParents[second], first)
            XCTAssertFalse(snapshot.isPartial)
            let grouped = CodexTaskGrouping.project(snapshot.tasks, parents: snapshot.subagentParents, titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
            XCTAssertEqual(grouped.first(where: { $0.id == first })?.codexAgentCount, 1)
            reader.waitForAmbiguousObservationForTests()
        }
    }

    func testLargeHistoryEventuallyGroupsUnindexedChildAndRejectsConflict() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent")])
        _ = try rollout(root, fileID: first)
        try subagentRollout(root, id: second, parent: first)
        let child = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        let old = root.appendingPathComponent("sessions/2001/01/01", isDirectory: true)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        for _ in 0..<320 {
            let file = old.appendingPathComponent("rollout-2001-01-01T00-00-00-\(UUID().uuidString.lowercased()).jsonl")
            try writeFixture(Data(), to: file)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: file.path)
        }
        let reader = CodexTaskReader(codexHome: root)
        defer { reader.waitForAmbiguousObservationForTests() }
        var previous: Set<String> = []
        var lastTasks: [MonitoredTask] = []
        var found = false
        var trace: [String] = []
        for round in 0..<20 {
            let snapshot = try reader.readSnapshot(previouslyObserved: previous)
            previous.formUnion(snapshot.tasks.map(\.id))
            lastTasks = TaskSnapshotMerger.merge(previous: lastTasks, current: snapshot.tasks, terminalIDs: snapshot.terminalIDs)
            trace.append("\(round):visible=\(snapshot.tasks.contains { $0.id == second }),sweep=\(snapshot.didCompleteUnindexedSweep),file=\(snapshot.verifiedActivityFiles[second] != nil),link=\(snapshot.subagentParents[second] == first),root=\(snapshot.confirmedSubagentRoots.contains(first))")
            reader.waitForAmbiguousObservationForTests()
            if snapshot.subagentParents[second] == first {
                let grouped = CodexTaskGrouping.project(lastTasks, parents: snapshot.subagentParents, titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
                XCTAssertEqual(grouped.first(where: { $0.id == first })?.codexAgentCount, 1)
                found = true
                break
            }
        }
        XCTAssertTrue(found, "A completed sweep should verify the unindexed path: \(trace.joined(separator: "; "))")
        guard found else { return }
        for _ in 0..<3 {
            try append("agent_reasoning", to: child)
            let snapshot = try reader.readSnapshot(previouslyObserved: previous)
            XCTAssertEqual(snapshot.subagentParents[second], first)
            reader.waitForAmbiguousObservationForTests()
        }

        let oldIdentity = root.appendingPathComponent("saved-previous-child")
        try FileManager.default.moveItem(at: child, to: oldIdentity)
        try subagentRollout(root, id: second, parent: first)
        let replaced = try reader.readSnapshot(previouslyObserved: previous)
        XCTAssertNil(replaced.subagentParents[second], "A new inode must not inherit the verified path")
        reader.waitForAmbiguousObservationForTests()
        var reverified = false
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(previouslyObserved: previous)
            lastTasks = TaskSnapshotMerger.merge(previous: lastTasks, current: snapshot.tasks, terminalIDs: snapshot.terminalIDs)
            reader.waitForAmbiguousObservationForTests()
            if snapshot.subagentParents[second] == first { reverified = true; break }
        }
        XCTAssertTrue(reverified, "A stable replacement must be verified by a new sweep")
        guard reverified else { return }
        let named = try XCTUnwrap(lastTasks.first { $0.id == second })
        XCTAssertEqual(named.title, "Parent (agent Sparrow)")
        XCTAssertTrue(named.usesDerivedCodexParentTitle == true)

        let competing = old.appendingPathComponent("rollout-2001-01-01T00-00-00-\(second)_\(revision).jsonl")
        let childText = try XCTUnwrap(String(data: Data(contentsOf: child), encoding: .utf8))
        try writeFixture(Data(childText.replacingOccurrences(of: first, with: revision).utf8), to: competing)
        var rejected = false
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(previouslyObserved: previous)
            lastTasks = TaskSnapshotMerger.merge(previous: lastTasks, current: snapshot.tasks, terminalIDs: snapshot.terminalIDs)
            reader.waitForAmbiguousObservationForTests()
            if snapshot.subagentParents[second] == nil {
                let kept = try XCTUnwrap(lastTasks.first { $0.id == second })
                XCTAssertEqual(kept.title, "Codex task")
                let visible = CodexTaskGrouping.project(lastTasks, parents: snapshot.subagentParents, titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
                XCTAssertTrue(visible.contains { $0.id == second })
                rejected = true
                break
            }
        }
        XCTAssertTrue(rejected, "The next sweep should invalidate a competing rollout")
        reader.waitForAmbiguousObservationForTests()
    }

    func testNewUnindexedAssistantIsNotStarvedBySixteenRetainedSessions() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent")])
        _ = try rollout(root, fileID: first)
        let old = (1...16).map { String(format: "00000000-0000-4000-8000-%012d", $0) }
        let newID = "00000000-0000-4000-8000-000000000099"
        for id in old { try subagentRollout(root, id: id, parent: first) }
        let reader = CodexTaskReader(codexHome: root)
        defer { reader.waitForAmbiguousObservationForTests() }
        let before = try reader.readSnapshot(previouslyObserved: Set(old))
        XCTAssertEqual(Set(before.tasks.filter { old.contains($0.id) }.map(\.id)), Set(old))
        reader.waitForAmbiguousObservationForTests()
        try subagentRollout(root, id: newID, parent: first)
        let next = try reader.readSnapshot(previouslyObserved: Set(old))
        XCTAssertTrue(next.isPartial)
        XCTAssertTrue(next.tasks.contains { $0.id == newID })
        var retained = TaskSnapshotMerger.merge(previous: before.tasks, current: next.tasks, terminalIDs: next.terminalIDs)
        XCTAssertTrue(Set(retained.map(\.id)).isSuperset(of: Set(old + [newID])))
        reader.waitForAmbiguousObservationForTests()
        var visited: Set<String> = []
        for _ in 0..<4 {
            let snapshot = try reader.readSnapshot(previouslyObserved: Set(old + [newID]))
            visited.formUnion(snapshot.tasks.map(\.id))
            reader.waitForAmbiguousObservationForTests()
        }
        XCTAssertTrue(visited.isSuperset(of: Set(old + [newID])))
        var grouped = false
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(previouslyObserved: Set(old + [newID]))
            retained = TaskSnapshotMerger.merge(previous: retained, current: snapshot.tasks, terminalIDs: snapshot.terminalIDs)
            reader.waitForAmbiguousObservationForTests()
            let projection = CodexTaskGrouping.project(retained, parents: snapshot.subagentParents,
                titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
            if projection.first(where: { $0.id == first })?.codexAgentCount == 17 { grouped = true; break }
        }
        XCTAssertTrue(grouped, "Verified links should cover all retained assistants")
        guard grouped else { return }
        for _ in 0..<4 {
            let snapshot = try reader.readSnapshot(previouslyObserved: Set(old + [newID]))
            retained = TaskSnapshotMerger.merge(previous: retained, current: snapshot.tasks, terminalIDs: snapshot.terminalIDs)
            let projection = CodexTaskGrouping.project(retained, parents: snapshot.subagentParents,
                titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
            XCTAssertEqual(projection.first(where: { $0.id == first })?.codexAgentCount, 17)
            reader.waitForAmbiguousObservationForTests()
        }
    }

    func testFairSelectionAdvancesWhenPreviouslySelectedNewIDsLeaveQueue() throws {
        let cache = CodexExecDiscoveryCache()
        var existing = (1...16).map { String(format: "old-%03d", $0) }
        var unseen = (1...40).map { String(format: "new-%03d", $0) }
        let pageCursor = CodexExecDiscoveryCache()
        _ = pageCursor.selectFair(existing: existing, unseen: unseen, limit: 16)
        let newestOnlyOnThisPage = "new-000"
        let nextPage = pageCursor.selectFair(existing: existing, unseen: [newestOnlyOnThisPage] + unseen, limit: 16)
        XCTAssertTrue(nextPage.contains(newestOnlyOnThisPage))
        var discovered: Set<String> = []
        for _ in 0..<10 {
            let selected = cache.selectFair(existing: existing, unseen: unseen, limit: 16)
            XCTAssertLessThanOrEqual(selected.count, 16)
            let newlySeen = Set(unseen).intersection(selected)
            discovered.formUnion(newlySeen)
            existing.append(contentsOf: newlySeen)
            unseen.removeAll { newlySeen.contains($0) }
        }
        XCTAssertEqual(discovered.count, 40)
    }

    func testRewrittenHeaderOnSameInodeInvalidatesRelationship() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent"), (second, "Child")])
        _ = try rollout(root, fileID: first)
        try subagentRollout(root, id: second, parent: first)
        let file = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        let reader = CodexTaskReader(codexHome: root)
        _ = try reader.readSnapshot()
        reader.waitForAmbiguousObservationForTests()
        XCTAssertEqual(try reader.readSnapshot().subagentParents[second], first)
        reader.waitForAmbiguousObservationForTests()
        let before = try FileManager.default.attributesOfItem(atPath: file.path)
        try subagentRollout(root, id: second, parent: first, nestedParent: revision)
        try append("agent_reasoning", to: file)
        let after = try FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertEqual(before[.systemFileNumber] as? NSNumber, after[.systemFileNumber] as? NSNumber)
        _ = try reader.readSnapshot()
        reader.waitForAmbiguousObservationForTests()
        let rechecked = try reader.readSnapshot()
        XCTAssertNil(rechecked.subagentParents[second])
        let visible = CodexTaskGrouping.project(rechecked.tasks, parents: rechecked.subagentParents, titles: rechecked.subagentTitles, confirmedRoots: rechecked.confirmedSubagentRoots)
        XCTAssertTrue(visible.contains { $0.id == first })
        XCTAssertTrue(visible.contains { $0.id == second })
        reader.waitForAmbiguousObservationForTests()
    }

    func testIndexedCompletedIntermediateIsDiscoveredForActiveGrandchild() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent"), (second, "Intermediate"), (revision, "Grandchild")])
        _ = try rollout(root, fileID: first)
        try subagentRollout(root, id: second, parent: first)
        let intermediate = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        try append("task_complete", to: intermediate)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: intermediate.path)
        try subagentRollout(root, id: revision, parent: second)
        let reader = CodexTaskReader(codexHome: root)
        var snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        for _ in 0..<6 where snapshot.subagentParents[second] != first || snapshot.subagentParents[revision] != second {
            reader.waitForAmbiguousObservationForTests()
            snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        }
        XCTAssertFalse(snapshot.tasks.contains { $0.id == second })
        XCTAssertEqual(snapshot.subagentParents[second], first)
        XCTAssertEqual(snapshot.subagentParents[revision], second)
        let visible = CodexTaskGrouping.project(snapshot.tasks, parents: snapshot.subagentParents, titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
        XCTAssertEqual(visible.count, 1)
        XCTAssertEqual(visible.first?.id, first)
        XCTAssertEqual(visible.first?.codexAgentCount, 1)
        XCTAssertEqual(visible.first?.codexAgents?.map(\.id), [revision])
        reader.waitForAmbiguousObservationForTests()
    }

    func testUnavailableOldIntermediateLeavesGrandchildSeparate() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent"), (revision, "Grandchild")])
        _ = try rollout(root, fileID: first)
        try subagentRollout(root, id: second, parent: first)
        let intermediate = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        try append("task_complete", to: intermediate)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: intermediate.path)
        try subagentRollout(root, id: revision, parent: second)
        let reader = CodexTaskReader(codexHome: root)
        var snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        for _ in 0..<4 {
            reader.waitForAmbiguousObservationForTests()
            snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        }
        XCTAssertEqual(snapshot.subagentParents[revision], second)
        XCTAssertNil(snapshot.subagentParents[second])
        let visible = CodexTaskGrouping.project(snapshot.tasks, parents: snapshot.subagentParents, titles: snapshot.subagentTitles, confirmedRoots: snapshot.confirmedSubagentRoots)
        XCTAssertTrue(visible.contains { $0.id == first })
        XCTAssertTrue(visible.contains { $0.id == revision })
        reader.waitForAmbiguousObservationForTests()
    }

    func testFreshRolloutsRespectSubmillisecondMonitorBoundary() throws {
        let second = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) - 10)
        let prefix = String(ISO8601DateFormatter().string(from: second).dropLast())
        let observedSince = second.addingTimeInterval(0.1235)
        let cases: [(String, Bool)] = [
            (prefix + ".123600000Z", true),
            (prefix + ".123400000Z", false),
            (prefix + ".123Z", true),
            (prefix + ".122Z", false)
        ]
        for indexed in [true, false] {
            for (timestamp, expected) in cases {
                let root = try makeRoot()
                defer { try? FileManager.default.removeItem(at: root) }
                if indexed { try indexRows(root, [(first, "Parent")]) }
                let file = try rollout(root, fileID: first)
                let rows: [[String: Any]] = [
                    ["timestamp": timestamp, "type": "session_meta",
                     "payload": ["id": first, "source": "exec", "thread_source": "user"]],
                    ["timestamp": timestamp, "type": "event_msg",
                     "payload": ["type": "task_started", "turn_id": "synthetic-turn"]]
                ]
                var bytes = Data()
                for row in rows {
                    bytes.append(try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]))
                    bytes.append(0x0a)
                }
                try writeFixture(bytes, to: file)
                let reader = CodexTaskReader(codexHome: root)
                var snapshot = try reader.readSnapshot(observedSince: observedSince)
                if !indexed {
                    for _ in 0..<6 {
                        reader.waitForAmbiguousObservationForTests()
                        snapshot = try reader.readSnapshot(observedSince: observedSince)
                        if expected && snapshot.tasks.contains(where: { $0.id == first }) { break }
                    }
                }
                XCTAssertEqual(snapshot.tasks.contains { $0.id == first }, expected,
                               "indexed=\(indexed), timestamp=\(timestamp)")
                reader.waitForAmbiguousObservationForTests()
            }
        }
    }

    func testExistingRolloutWithNewStartAfterMonitorRemainsVisible() throws {
        for digits in [6, 9] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            try indexRows(root, [(first, "Parent")])
            let file = try rollout(root, fileID: first)
            Thread.sleep(forTimeInterval: 0.01)
            let milliseconds = Int64(floor(Date().timeIntervalSince1970 * 1_000))
            let seconds = milliseconds / 1_000
            let fractional = Int(milliseconds % 1_000)
            let observedSince = Date(timeIntervalSince1970: Double(milliseconds) / 1_000 + 0.0003)
            let prefix = String(ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: Double(seconds))).dropLast())
            let timestamp = digits == 6
                ? prefix + String(format: ".%06dZ", fractional * 1_000 + 700)
                : prefix + String(format: ".%09dZ", fractional * 1_000_000 + 700_000)
            while Date() < observedSince.addingTimeInterval(0.002) { Thread.sleep(forTimeInterval: 0.001) }
            let event: [String: Any] = ["timestamp": timestamp, "type": "event_msg",
                                        "payload": ["type": "task_started", "turn_id": "resumed-turn"]]
            var bytes = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys])
            bytes.append(0x0a)
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd()
            try handle.write(contentsOf: bytes)
            try handle.close()
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            let created = try XCTUnwrap(attributes[.creationDate] as? Date)
            let modified = try XCTUnwrap(attributes[.modificationDate] as? Date)
            XCTAssertLessThan(created, observedSince)
            XCTAssertGreaterThanOrEqual(modified, observedSince)
            let reader = CodexTaskReader(codexHome: root)
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            XCTAssertEqual(snapshot.tasks.first { $0.id == first }?.startKey, "turn:resumed-turn",
                           "timestamp has \(digits) fractional digits")
            reader.waitForAmbiguousObservationForTests()
        }
    }

    func testCompletedTurnRemainsTerminalAcrossMonitorBoundary() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "Parent")])
        let file = try rollout(root, fileID: first)
        let second = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) - 10)
        let prefix = String(ISO8601DateFormatter().string(from: second).dropLast())
        let rows: [[String: Any]] = [
            ["timestamp": prefix + ".123200000Z", "type": "session_meta",
             "payload": ["id": first, "source": "exec", "thread_source": "user"]],
            ["timestamp": prefix + ".123200000Z", "type": "event_msg",
             "payload": ["type": "task_started", "turn_id": "completed-turn"]],
            ["timestamp": prefix + ".123400000Z", "type": "event_msg",
             "payload": ["type": "task_complete", "turn_id": "completed-turn"]]
        ]
        var bytes = Data()
        for row in rows {
            bytes.append(try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]))
            bytes.append(0x0a)
        }
        try writeFixture(bytes, to: file)
        let currentReader = CodexTaskReader(codexHome: root)
        let current = try currentReader.readSnapshot(observedSince: second.addingTimeInterval(0.123),
                                                      previouslyObserved: [first])
        XCTAssertTrue(current.terminalIDs.contains(first))
        XCTAssertFalse(current.tasks.contains { $0.id == first })
        currentReader.waitForAmbiguousObservationForTests()
        let olderReader = CodexTaskReader(codexHome: root)
        let older = try olderReader.readSnapshot(observedSince: second.addingTimeInterval(0.1235),
                                                  previouslyObserved: [first])
        XCTAssertFalse(older.terminalIDs.contains(first))
        XCTAssertFalse(older.tasks.contains { $0.id == first })
        olderReader.waitForAmbiguousObservationForTests()
    }

    @MainActor
    func testTaskStoreGroupsVerifiedChildAndKeepsSelectionAndDisclosure() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let neighbor2 = "f19127f4-35ae-7c73-9e72-a10123456789"
        let childID = second
        for selectedID in [first, revision] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let gate = ChildMetadataGate()
            let reader = CodexTaskReader(codexHome: root, beforeSubagentMetadataLoadForTests: { candidate in
                gate.pause(candidate, target: childID)
            })
            defer {
                gate.release.signal()
                reader.waitForAmbiguousObservationForTests()
            }
            let store = TaskStore(codexReader: reader,
                                  claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("unused")),
                                  previewTasks: [])
            try indexRows(root, [(first, "Parent"), (revision, "Neighbor"), (neighbor2, "Neighbor 2")])
            _ = try rollout(root, fileID: first)
            _ = try rollout(root, fileID: revision)
            _ = try rollout(root, fileID: neighbor2)
            store.refresh()
            waitForCodexRead(store)
            XCTAssertEqual(store.tasks.count, 3)
            let dot = try XCTUnwrap(store.compactDots.first { $0.task.id == selectedID })
            store.selectCompactTask(dot: dot)
            XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, selectedID)

            try indexRows(root, [(first, "Parent"), (second, "Child"), (revision, "Neighbor"), (neighbor2, "Neighbor 2")])
            try subagentRollout(root, id: second, parent: first)
            store.refresh()
            waitForCodexRead(store)
            guard gate.entered.wait(timeout: .now() + 5) == .success else {
                XCTFail("The synthetic child metadata worker was not paused")
                return
            }
            XCTAssertTrue(gate.isWaiting)
            XCTAssertFalse(gate.didTimeOut)
            XCTAssertEqual(store.tasks.count, 3)
            XCTAssertFalse(store.tasks.contains { $0.id == second }, "A known child must not appear as a separate chat")
            XCTAssertFalse(store.compactTasks.contains { $0.id == second })
            XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, selectedID)

            gate.release.signal()
            reader.waitForAmbiguousObservationForTests()
            var found = false
            for _ in 0..<12 {
                store.refresh()
                waitForCodexRead(store)
                reader.waitForAmbiguousObservationForTests()
                if store.tasks.first(where: { $0.id == first })?.codexAgentCount == 1 {
                    found = true
                    break
                }
            }
            XCTAssertTrue(found, "The complete child-to-root chain must produce a one-agent group")
            XCTAssertFalse(gate.didTimeOut)
            XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, selectedID)
            XCTAssertEqual(store.count(for: .all), 3)
            XCTAssertEqual(store.count(for: .codex), 3)
            XCTAssertFalse(store.tasks.contains { $0.id == second })
            XCTAssertTrue(store.tasks.contains { $0.id == revision })
            XCTAssertTrue(store.tasks.contains { $0.id == neighbor2 })
            let parent = try XCTUnwrap(store.tasks.first { $0.id == first })
            XCTAssertEqual(parent.codexAgentCount, 1)
            XCTAssertEqual(parent.codexAgents?.map(\.id), [second])

            store.toggleCodexGroup(first)
            XCTAssertTrue(store.isCodexGroupExpanded(first))
            XCTAssertTrue(store.isCodexGroupExpanded("codex-group:" + first))
            let childFile = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
            try append("agent_reasoning", to: childFile)
            for _ in 0..<12 {
                store.refresh()
                waitForCodexRead(store)
                reader.waitForAmbiguousObservationForTests()
                if store.tasks.first(where: { $0.id == first })?.codexAgentCount == 1 { break }
            }
            XCTAssertTrue(store.isCodexGroupExpanded(first))
            XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, selectedID)
            let refreshedParent = try XCTUnwrap(store.tasks.first { $0.id == first })
            XCTAssertEqual(refreshedParent.codexAgentCount, 1)
            XCTAssertEqual(refreshedParent.codexAgents?.map(\.id), [second])
        }
    }

    @MainActor
    func testSelectedUnprovenChildFollowsParentAfterDelayedProof() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let neighbor2 = "f19127f4-35ae-7c73-9e72-a10123456789"
        let neighbor3 = "f29127f4-35ae-7c73-9e72-a10123456789"
        try indexRows(root, [(first, "Parent"), (second, "Child"), (revision, "Neighbor"),
                             (neighbor2, "Neighbor 2"), (neighbor3, "Neighbor 3")])
        _ = try rollout(root, fileID: first)
        _ = try rollout(root, fileID: revision)
        _ = try rollout(root, fileID: neighbor2)
        _ = try rollout(root, fileID: neighbor3)
        try subagentRollout(root, id: second, parent: first)
        let childFile = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        let childID = second
        let gate = ChildMetadataGate()
        let mutation = ChildProofMutation()
        let reader = CodexTaskReader(codexHome: root, beforeSubagentMetadataLoadForTests: { candidate in
            gate.pause(candidate, target: childID)
        }, beforeStandaloneChildProofForTests: { candidate in
            if candidate == childID { mutation.appendOnce(to: childFile) }
        })
        defer {
            gate.release.signal()
            reader.waitForAmbiguousObservationForTests()
        }
        let initial = try reader.readSnapshot()
        guard gate.entered.wait(timeout: .now() + 5) == .success else {
            XCTFail("The synthetic child metadata worker was not paused")
            return
        }
        XCTAssertTrue(gate.isWaiting)
        XCTAssertFalse(gate.didTimeOut)
        XCTAssertTrue(mutation.result.0)
        XCTAssertNil(mutation.result.1)
        XCTAssertNil(initial.verifiedAgentIdentities[second])
        let ids = [second, revision, neighbor2, neighbor3, first]
        let previouslyDisplayed = try ids.map { id in try XCTUnwrap(initial.tasks.first { $0.id == id }) }
        let store = TaskStore(codexReader: reader,
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("unused")),
                              previewTasks: [])
        // Model a card that was already displayed while its identity proof was unavailable.
        store.testSeedCodexTasks(previouslyDisplayed)
        let childDot = try XCTUnwrap(store.compactDots.first { $0.task.id == second })
        store.selectCompactTask(dot: childDot)
        XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, second)

        gate.release.signal()
        reader.waitForAmbiguousObservationForTests()
        var found = false
        for _ in 0..<12 {
            store.refresh()
            waitForCodexRead(store)
            reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == first })?.codexAgentCount == 1 {
                found = true
                break
            }
        }
        XCTAssertTrue(found, "The complete proof must group the previously displayed child")
        XCTAssertFalse(gate.didTimeOut)
        XCTAssertFalse(store.tasks.contains { $0.id == second })
        XCTAssertEqual(store.count(for: .all), 4)
        let parent = try XCTUnwrap(store.tasks.first { $0.id == first })
        XCTAssertEqual(parent.codexAgentCount, 1)
        XCTAssertEqual(parent.codexAgents?.map(\.id), [second])
        XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, first)
        XCTAssertTrue(store.compactDots.contains { $0.task.id == first })
        XCTAssertTrue(store.tasks.contains { $0.id == revision })
        XCTAssertTrue(store.tasks.contains { $0.id == neighbor2 })
        XCTAssertTrue(store.tasks.contains { $0.id == neighbor3 })
    }

    func testMissingParentOrUnconfirmedNicknameKeepsGenericTitle() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let missingParent = try makeRoot()
        try subagentRollout(missingParent, id: second, parent: first)
        XCTAssertEqual(try CodexTaskReader(codexHome: missingParent).readSnapshot().tasks.first?.title, "Codex task")

        let missingName = try makeRoot()
        try indexRows(missingName, [(first, "Parent task")])
        try subagentRollout(missingName, id: second, parent: first, outerName: nil, nestedName: nil)
        XCTAssertEqual(try CodexTaskReader(codexHome: missingName).readSnapshot().tasks.first?.title, "Codex task")

        let conflictingName = try makeRoot()
        try indexRows(conflictingName, [(first, "Parent task")])
        try subagentRollout(conflictingName, id: second, parent: first, outerName: "One", nestedName: "Two")
        XCTAssertEqual(try CodexTaskReader(codexHome: conflictingName).readSnapshot().tasks.first?.title, "Codex task")

        let unpairedName = try makeRoot()
        try indexRows(unpairedName, [(first, "Parent task")])
        try subagentRollout(unpairedName, id: second, parent: first, outerName: nil)
        XCTAssertEqual(try CodexTaskReader(codexHome: unpairedName).readSnapshot().tasks.first?.title, "Codex task")

        let emptyParent = try makeRoot()
        try indexRows(emptyParent, [(first, "  ")])
        try subagentRollout(emptyParent, id: second, parent: first)
        XCTAssertEqual(try CodexTaskReader(codexHome: emptyParent).readSnapshot().tasks.first?.title, "Codex task")

        let guardianParent = try makeRoot()
        try indexRows(guardianParent, [(first, "Guardian review")])
        try subagentRollout(guardianParent, id: second, parent: first)
        XCTAssertEqual(try CodexTaskReader(codexHome: guardianParent).readSnapshot().tasks.first?.title, "Codex task")

        let ordinaryExec = try makeRoot()
        try indexRows(ordinaryExec, [(first, "Parent task")])
        try subagentRollout(ordinaryExec, id: second, parent: first, sourceOverride: "exec")
        XCTAssertEqual(try CodexTaskReader(codexHome: ordinaryExec).readSnapshot().tasks.first?.title, "Codex task")
    }

    func testSubagentDiscoveryRejectsConflictingIdentityAndPaths() throws {
        for kind in ["child-id", "parent-id", "path-mismatch", "path-traversal", "self-parent"] {
            let root = try makeRoot()
            try indexRows(root, [(first, "Parent task")])
            switch kind {
            case "child-id": try subagentRollout(root, id: second, parent: first, metadataID: first)
            case "parent-id": try subagentRollout(root, id: second, parent: first, nestedParent: revision)
            case "path-mismatch": try subagentRollout(root, id: second, parent: first, nestedPath: "/root/other")
            case "path-traversal": try subagentRollout(root, id: second, parent: first, outerPath: "/root/../other", nestedPath: "/root/../other")
            default: try subagentRollout(root, id: second, parent: second)
            }
            let reader = CodexTaskReader(codexHome: root)
            _ = try reader.readSnapshot()
            reader.waitForAmbiguousObservationForTests()
            let snapshot = try reader.readSnapshot()
            if kind == "child-id" {
                XCTAssertFalse(snapshot.tasks.contains { $0.id == second }, "Rejected metadata: \(kind)")
            } else {
                let task = try XCTUnwrap(snapshot.tasks.first { $0.id == second }, kind)
                XCTAssertTrue(task.isUnconfirmed, kind)
                XCTAssertFalse(task.isActive, kind)
                XCTAssertNil(snapshot.subagentParents[second], kind)
            }
            reader.waitForAmbiguousObservationForTests()
        }
    }

    func testExecWithoutIndexIsVisibleWithoutCreatingIndex() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-1)
        _ = try rollout(root, fileID: first)
        let snapshot = try CodexTaskReader(codexHome: root).readSnapshot(observedSince: observedSince)
        XCTAssertEqual(snapshot.tasks.map(\.id), [first])
        let task = try XCTUnwrap(snapshot.tasks.first)
        XCTAssertFalse(task.isActive)
        XCTAssertTrue(task.isUnconfirmed)
        XCTAssertNil(task.progressLabel)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("session_index.jsonl").path))
    }

    func testUnindexedCLIRootIsVisibleOnlyWithValidRootMetadata() throws {
        let observedSince = Date().addingTimeInterval(-1)
        let root = try makeRoot()
        _ = try rollout(root, fileID: first, source: "cli", threadSource: "user")
        let visible = try CodexTaskReader(codexHome: root).readSnapshot(observedSince: observedSince)
        let task = try XCTUnwrap(visible.tasks.first { $0.id == first })
        XCTAssertFalse(task.isActive)
        XCTAssertTrue(task.isUnconfirmed)
        XCTAssertEqual(task.displayedActivity, "")
        XCTAssertEqual(task.titleIsFallback, true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("session_index.jsonl").path))

        let unclassified = try makeRoot()
        _ = try rollout(unclassified, fileID: first, source: "cli", threadSource: "unknown")
        XCTAssertFalse(try CodexTaskReader(codexHome: unclassified)
            .readSnapshot(observedSince: observedSince).tasks.contains { $0.id == first })
        let mismatched = try makeRoot()
        _ = try rollout(mismatched, fileID: first, metadataID: second, source: "cli", threadSource: "user")
        XCTAssertFalse(try CodexTaskReader(codexHome: mismatched)
            .readSnapshot(observedSince: observedSince).tasks.contains { $0.id == first })
    }

    func testVSCodeSourceWithoutIndexIsVisibleOnlyAsUnconfirmed() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-1)
        let file = try rollout(root, fileID: first, source: "vscode")
        let reader = CodexTaskReader(codexHome: root)
        let snapshot = try reader.readSnapshot(observedSince: observedSince)
        let task = try XCTUnwrap(snapshot.tasks.first { $0.id == first })
        XCTAssertEqual(task.title, "Codex task")
        XCTAssertFalse(task.isActive)
        XCTAssertTrue(task.isUnconfirmed)
        XCTAssertNil(task.progress)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("session_index.jsonl").path))

        try append("task_complete", to: file)
        let completed = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
        XCTAssertFalse(completed.tasks.contains { $0.id == first })
        XCTAssertTrue(completed.terminalIDs.contains(first))
    }

    func testUnindexedUncertainEndingsDoNotClaimSuccess() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        for scenario in ["missing-turn", "other-turn", "error", "partial"] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let since = Date().addingTimeInterval(-60)
            let file = try rollout(root, fileID: first)
            _ = try rollout(root, fileID: second)
            let reader = CodexTaskReader(codexHome: root)
            let before = try reader.readSnapshot(observedSince: since)
            XCTAssertTrue(before.tasks.contains { $0.id == first && $0.isUnconfirmed })
            XCTAssertTrue(before.tasks.contains { $0.id == second && $0.isUnconfirmed })
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var payload: [String: Any] = ["type": "task_complete", "turn_id": "fixture-turn"]
            if scenario == "missing-turn" { payload["turn_id"] = "" }
            if scenario == "other-turn" { payload["turn_id"] = "other-turn" }
            if scenario == "error" { payload["error"] = ["message": "Synthetic error"] }
            var bytes = try JSONSerialization.data(withJSONObject: ["timestamp": formatter.string(from: Date()),
                                                                    "type": "event_msg", "payload": payload])
            bytes.append(0x0a)
            if scenario == "partial" { bytes.append(contentsOf: Data("{\"type\":".utf8)) }
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd()
            try handle.write(contentsOf: bytes)
            try handle.close()

            let after = try reader.readSnapshot(observedSince: since, previouslyObserved: [first, second])
            XCTAssertFalse(after.terminalIDs.contains(first), scenario)
            let merged = TaskSnapshotMerger.merge(previous: before.tasks, current: after.tasks, terminalIDs: after.terminalIDs)
            let task = try XCTUnwrap(merged.first { $0.id == first }, scenario)
            XCTAssertTrue(task.isUnconfirmed, scenario)
            XCTAssertFalse(task.isActive, scenario)
            XCTAssertNil(task.progress, scenario)
            XCTAssertTrue(merged.contains { $0.id == second && $0.isUnconfirmed }, scenario)
        }
    }

    func testIndexedAndUnindexedTasksAppearTogether() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-1)
        try index(root, id: first)
        _ = try rollout(root, fileID: first, source: "cli")
        _ = try rollout(root, fileID: second)
        let snapshot = try CodexTaskReader(codexHome: root).readSnapshot(observedSince: observedSince)
        XCTAssertEqual(Set(snapshot.tasks.map(\.id)), Set([first, second]))
        XCTAssertEqual(snapshot.tasks.first { $0.id == first }?.title, "Indexed synthetic task")
        XCTAssertTrue(try XCTUnwrap(snapshot.tasks.first { $0.id == first }).isActive)
        XCTAssertTrue(try XCTUnwrap(snapshot.tasks.first { $0.id == second }).isUnconfirmed)
        XCTAssertFalse(snapshot.isPartial)
    }

    func testIndexedTaskDoesNotShowPendingOrCompletedCallAsCurrent() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-1)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        try append("agent_reasoning", to: file)
        let arguments = String(decoding: try JSONSerialization.data(withJSONObject: [
            "title": "Reading OpenAI Docs", "code": "synthetic"
        ]), as: UTF8.self)
        let pending: [String: Any] = ["type": "response_item", "payload": [
            "type": "function_call", "namespace": "mcp__cua_repl", "name": "js",
            "call_id": "synthetic-call", "arguments": arguments
        ]]
        let completed: [String: Any] = ["type": "response_item", "payload": [
            "type": "function_call_output", "call_id": "synthetic-call", "output": "done"
        ]]
        func add(_ record: [String: Any]) throws {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            var data = try JSONSerialization.data(withJSONObject: record)
            data.append(0x0a)
            try handle.write(contentsOf: data)
        }
        try add(pending)
        let reader = CodexTaskReader(codexHome: root)
        let firstRead = try XCTUnwrap(try reader.readSnapshot(observedSince: observedSince).tasks.first { $0.id == first })
        XCTAssertEqual(firstRead.title, "Indexed synthetic task")
        XCTAssertTrue(firstRead.isActive)
        XCTAssertEqual(firstRead.displayedActivity, "Last: Reading OpenAI Docs", "A pending call is not proof of execution")
        try add(completed)
        let after = try XCTUnwrap(try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first]).tasks.first { $0.id == first })
        XCTAssertEqual(after.displayedActivity, "Last: Tool response: Reading OpenAI Docs", "A completed call is not a current action")
    }

    func testIndexedTitleSurvivesSameVerifiedSessionLosingItsIndexEntry() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-1)
        _ = try rollout(root, fileID: first, source: "cli")
        _ = try rollout(root, fileID: second, source: "cli")
        try indexRows(root, [(first, "Actual parent"), (second, "Neighbor chat")])
        let metadataStarted = DispatchSemaphore(value: 0)
        let releaseMetadata = DispatchSemaphore(value: 0)
        let reader = CodexTaskReader(codexHome: root, beforeSubagentMetadataLoadForTests: { id in
            if id == self.first {
                metadataStarted.signal()
                _ = releaseMetadata.wait(timeout: .now() + 10)
            }
        })
        defer { releaseMetadata.signal(); reader.waitForAmbiguousObservationForTests() }
        let before = try reader.readSnapshot(observedSince: observedSince)
        XCTAssertEqual(metadataStarted.wait(timeout: .now() + 3), .success)
        let old = try XCTUnwrap(before.tasks.first { $0.id == first })
        XCTAssertEqual(old.title, "Actual parent")
        XCTAssertEqual(old.titleIsFallback, false)
        XCTAssertNotNil(old.verifiedTitleHeaderDigest)

        try indexRows(root, [(second, "Neighbor chat")])
        let after = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first, second])
        let fallback = try XCTUnwrap(after.tasks.first { $0.id == first })
        XCTAssertEqual(fallback.titleIsFallback, true)
        XCTAssertEqual(fallback.lastActivityFileIdentity, old.lastActivityFileIdentity)
        XCTAssertEqual(fallback.verifiedTitleHeaderDigest, old.verifiedTitleHeaderDigest)
        let merged = TaskSnapshotMerger.merge(previous: before.tasks, current: after.tasks, terminalIDs: [])
        XCTAssertEqual(merged.first { $0.id == first }?.title, "Actual parent")
        XCTAssertEqual(merged.first { $0.id == second }?.title, "Neighbor chat")
    }

    func testUnindexedCompletionIsReportedForAnObservedTask() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-1)
        let file = try rollout(root, fileID: first)
        try append("task_complete", to: file)
        let snapshot = try CodexTaskReader(codexHome: root)
            .readSnapshot(observedSince: observedSince, previouslyObserved: [first])
        XCTAssertFalse(snapshot.tasks.contains { $0.id == first })
        XCTAssertTrue(snapshot.terminalIDs.contains(first))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("session_index.jsonl").path))
    }

    func testUnindexedNewStartDuringTerminalReadNeverClosesOldCard() throws {
        for point in ["tail", "recheck"] {
            let root = try makeRoot()
            let since = Date().addingTimeInterval(-1)
            let file = try rollout(root, fileID: first)
            var armed = false
            var appended = false
            var appendError: Error?
            let inject: (String) -> Void = { id in
                guard id == self.first, armed, !appended else { return }
                appended = true
                do { try self.append("task_started", to: file, turn: "next-turn") }
                catch { appendError = error }
            }
            let reader = CodexTaskReader(codexHome: root,
                afterUnindexedTailForTests: point == "tail" ? inject : nil,
                beforeUnindexedTerminalRecheckForTests: point == "recheck" ? inject : nil)
            let previous = try reader.readSnapshot(observedSince: since).tasks
            XCTAssertTrue(previous.contains { $0.id == first && $0.isUnconfirmed })
            try append("task_complete", to: file)
            armed = true
            let raced = try reader.readSnapshot(observedSince: since, previouslyObserved: [first])
            XCTAssertTrue(appended, "The fixture must write at the selected race point")
            XCTAssertNil(appendError)
            XCTAssertTrue(raced.isPartial)
            XCTAssertFalse(raced.terminalIDs.contains(first))
            let retained = TaskSnapshotMerger.merge(previous: previous, current: raced.tasks, terminalIDs: raced.terminalIDs)
            XCTAssertTrue(retained.contains { $0.id == first && $0.isUnconfirmed })
            armed = false
            let next = try reader.readSnapshot(observedSince: since, previouslyObserved: [first])
            XCTAssertTrue(next.tasks.contains { $0.id == first && $0.startKey == "turn:next-turn" })
        }
    }

    func testUnindexedCLIRootIsFoundButOtherSourcesAndMismatchedIdentityAreNotClaimed() throws {
        let root = try makeRoot()
        _ = try rollout(root, fileID: first, source: "cli")
        _ = try rollout(root, fileID: second, metadataID: first)
        _ = try rollout(root, fileID: revision, source: "unsupported-source")
        let snapshot = try CodexTaskReader(codexHome: root).readSnapshot()
        XCTAssertEqual(snapshot.tasks.map(\.id), [first])
        XCTAssertEqual(snapshot.tasks.first?.isUnconfirmed, true)
    }

    func testAmbiguousRevertedExecDoesNotProduceConfirmedCard() throws {
        let root = try makeRoot()
        _ = try rollout(root, fileID: first)
        _ = try rollout(root, fileID: first, revision: revision)
        let snapshot = try CodexTaskReader(codexHome: root).readSnapshot()
        XCTAssertTrue(snapshot.tasks.isEmpty)
        XCTAssertTrue(snapshot.isPartial)
    }

    func testUnindexedSymlinkIsNotReadAsARealSession() throws {
        let root = try makeRoot()
        let outside = try makeRoot()
        let target = try rollout(outside, fileID: first)
        let link = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(first))
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let snapshot = try CodexTaskReader(codexHome: root).readSnapshot()
        XCTAssertTrue(snapshot.tasks.isEmpty)
    }

    func testAbandonedUnindexedLogNeverClaimsTheProcessIsRunning() throws {
        let root = try makeRoot()
        let file = try rollout(root, fileID: first)
        try append("agent_reasoning", to: file)
        let task = try XCTUnwrap(CodexTaskReader(codexHome: root).readSnapshot().tasks.first)
        XCTAssertTrue(task.isUnconfirmed)
        XCTAssertFalse(task.isActive)
        XCTAssertNil(task.progressLabel)
        XCTAssertTrue(task.activity.contains("Synthetic detail"))
        XCTAssertTrue(task.activity.contains("Статус не подтверждён") || task.activity.contains("Status unconfirmed"))
    }

    func testUnreadableIndexKeepsPriorCardsAndFindsExecAsPartial() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-1)
        try index(root, id: first)
        _ = try rollout(root, fileID: first, source: "cli")
        _ = try rollout(root, fileID: second)
        let reader = CodexTaskReader(codexHome: root)
        let before = try reader.readSnapshot(observedSince: observedSince)
        XCTAssertEqual(Set(before.tasks.map(\.id)), Set([first, second]))
        try writeFixture(Data(repeating: 0x78, count: 1_048_577), to: root.appendingPathComponent("session_index.jsonl"))
        let after = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: Set(before.tasks.map(\.id)))
        let merged = TaskSnapshotMerger.merge(previous: before.tasks, current: after.tasks, terminalIDs: after.terminalIDs)
        XCTAssertTrue(after.isPartial)
        XCTAssertTrue(try XCTUnwrap(merged.first { $0.id == first }).isUnconfirmed)
        XCTAssertTrue(try XCTUnwrap(merged.first { $0.id == second }).isUnconfirmed)
    }

    func testLargeHistoryWarnsButFindsRecentUnindexedExec() throws {
        let root = try makeRoot()
        let old = root.appendingPathComponent("sessions/2001/01/01", isDirectory: true)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        for _ in 0..<300 {
            let id = UUID().uuidString.lowercased()
            let file = old.appendingPathComponent("rollout-2001-01-01T00-00-00-\(id).jsonl")
            try writeFixture(Data(), to: file)
        }
        let original = try rollout(root, fileID: first)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.dateComponents([.year, .month, .day], from: Date())
        let recent = root.appendingPathComponent(String(format: "sessions/%04d/%02d/%02d",
            try XCTUnwrap(date.year), try XCTUnwrap(date.month), try XCTUnwrap(date.day)), isDirectory: true)
        try FileManager.default.createDirectory(at: recent, withIntermediateDirectories: true)
        let destination = recent.appendingPathComponent(original.lastPathComponent)
        if destination.standardizedFileURL != original.standardizedFileURL {
            try FileManager.default.moveItem(at: original, to: destination)
        }
        let snapshot = try CodexTaskReader(codexHome: root).readSnapshot(observedSince: Date().addingTimeInterval(-60))
        XCTAssertTrue(snapshot.isPartial)
        XCTAssertTrue(try XCTUnwrap(snapshot.tasks.first { $0.id == first }).isUnconfirmed)
    }

    func testOfficialCodexExecFixtureWhenProvided() throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["GITHUB_ACTIONS"] == "true", environment["RUNNER_ENVIRONMENT"] == "github-hosted",
              environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              let input = environment["AITM_REAL_CODEX_ROLLOUT"],
              let allowed = environment["AITM_SYNTHETIC_TEST_ROOT"] else {
            throw XCTSkip("Official CLI fixture is supplied only by the isolated hosted-runner job")
        }
        let base = URL(fileURLWithPath: allowed, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL.path
        let source = URL(fileURLWithPath: input).resolvingSymlinksInPath().standardizedFileURL
        guard source.path.hasPrefix(base + "/") else { throw CocoaError(.fileReadNoPermission) }
        let data = try Data(contentsOf: source)
        guard let newline = data.firstIndex(of: 0x0a),
              let meta = try JSONSerialization.jsonObject(with: Data(data[..<newline])) as? [String: Any],
              let payload = meta["payload"] as? [String: Any],
              let id = payload["id"] as? String, let timestamp = FileHelpers.isoDate(meta["timestamp"]) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        XCTAssertEqual(payload["source"] as? String, "exec")
        let root = try makeRoot()
        let file = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(id))
        try writeFixture(data, to: file)
        let snapshot = try CodexTaskReader(codexHome: root).readSnapshot(now: timestamp.addingTimeInterval(2),
                                                                        observedSince: timestamp.addingTimeInterval(-1))
        let task = try XCTUnwrap(snapshot.tasks.first { $0.id == id })
        XCTAssertTrue(task.isUnconfirmed)
        XCTAssertFalse(task.isActive)
        XCTAssertNil(task.progressLabel)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("session_index.jsonl").path))
    }

    private func appendLongTurnFiller(to file: URL, lines: Int) throws {
        let text = String(repeating: "x", count: 65_536)
        let line = #"{"type":"response_item","payload":{"type":"message","text":"\#(text)"}}"# + "\n"
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        let bytes = Data(line.utf8)
        for _ in 0..<lines { try handle.write(contentsOf: bytes) }
    }

    func testPlanHistoryPreservesTurnsAcrossLargeAndPartialRecords() throws {
        let root = try makeRoot()
        let file = try rollout(root, fileID: first, source: "cli")
        let cache = CodexPlanHistoryCache()
        func appendBytes(_ bytes: Data) throws {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: bytes)
        }
        func plan(_ title: String) throws -> Data {
            let input = try JSONSerialization.data(withJSONObject: ["plan": [
                ["step": title, "status": "in_progress"], ["step": "Next", "status": "pending"]
            ]])
            return try JSONSerialization.data(withJSONObject: ["type": "response_item", "payload": [
                "type": "function_call", "name": "update_plan", "arguments": String(decoding: input, as: UTF8.self)
            ]])
        }
        var firstPlan = try plan("First")
        firstPlan.append(0x0a)
        try appendBytes(firstPlan)
        var snapshot = try cache.read(from: file)
        XCTAssertEqual(snapshot.steps.map(\.title), ["First", "Next"])
        XCTAssertTrue(snapshot.confirmed)
        var large = try JSONSerialization.data(withJSONObject: ["type": "response_item", "payload": [
            "type": "function_call_output", "output": String(repeating: "x", count: 4_980_736)
        ]])
        large.append(0x0a)
        try appendBytes(large)
        try append("task_started", to: file, turn: "new-turn")
        snapshot = try cache.read(from: file)
        XCTAssertEqual(snapshot.steps.map(\.title), ["First", "Next"])
        XCTAssertFalse(snapshot.confirmed)
        let nextPlan = try plan("Second")
        let split = nextPlan.count / 2
        try appendBytes(Data(nextPlan.prefix(split)))
        snapshot = try cache.read(from: file)
        XCTAssertEqual(snapshot.steps.map(\.title), ["First", "Next"])
        XCTAssertFalse(snapshot.confirmed)
        var remainder = Data(nextPlan.dropFirst(split))
        remainder.append(0x0a)
        try appendBytes(remainder)
        snapshot = try cache.read(from: file)
        XCTAssertEqual(snapshot.steps.map(\.title), ["Second", "Next"])
        XCTAssertTrue(snapshot.confirmed)
        let start = #"{"type":"event_msg","payload":{"type":"task_started","turn_id":"replacement"}}"# + "\n"
        try writeFixture(Data(start.utf8), to: file)
        XCTAssertTrue(try cache.read(from: file).steps.isEmpty)
    }

    func testPlanHistoryIgnoresForeignThreadAndKeepsMissingThreadCompatible() throws {
        let root = try makeRoot()
        let file = try rollout(root, fileID: first, source: "cli")
        func plan(_ title: String, turn: String, thread: String?) throws -> [String: Any] {
            let input = try JSONSerialization.data(withJSONObject: ["plan": [["step": title, "status": "in_progress"]]])
            var payload: [String: Any] = ["type": "function_call", "name": "update_plan", "turn_id": turn,
                                          "arguments": String(decoding: input, as: UTF8.self)]
            if let thread { payload["thread_id"] = thread }
            return ["type": "response_item", "payload": payload]
        }
        let foreignStart: [String: Any] = ["type": "event_msg", "payload": [
            "type": "task_started", "turn_id": "foreign-turn", "thread_id": second
        ]]
        let records = [try plan("First", turn: "fixture-turn", thread: nil), foreignStart,
                       try plan("Foreign", turn: "foreign-turn", thread: second),
                       try plan("Newest", turn: "fixture-turn", thread: "")]
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        for record in records {
            var bytes = try JSONSerialization.data(withJSONObject: record)
            bytes.append(0x0a)
            try handle.write(contentsOf: bytes)
        }
        try handle.close()
        let cache = CodexPlanHistoryCache()
        let own = try cache.read(from: file, sessionID: first)
        XCTAssertEqual(own.currentTurn, "fixture-turn")
        XCTAssertEqual(own.steps.map(\.title), ["Newest"])
        XCTAssertTrue(own.confirmed)
        let other = try cache.read(from: file, sessionID: second)
        XCTAssertEqual(other.steps.map(\.title), ["Foreign"])
        XCTAssertEqual(try cache.read(from: file, sessionID: first).steps.map(\.title), ["Newest"])
        let data = try String(contentsOf: file, encoding: .utf8)
        XCTAssertEqual(CodexPlanParser.parse(data, sessionID: first).steps.map(\.title), ["Newest"])
    }

    func testPlanHistoryRejectsOversizedCompleteRecord() throws {
        let root = try makeRoot()
        let file = try rollout(root, fileID: first, source: "cli")
        let cache = CodexPlanHistoryCache()
        _ = try cache.read(from: file)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(repeating: 0x78, count: 16_777_217))
        try handle.close()
        XCTAssertNoThrow(try cache.read(from: file), "An incomplete oversized line remains pending")
        let finish = try FileHandle(forWritingTo: file)
        try finish.seekToEnd()
        try finish.write(contentsOf: Data([0x0a]))
        try finish.close()
        XCTAssertThrowsError(try cache.read(from: file), "A completed oversized line must be rejected")
    }

    func testForeignLifecycleEventsCannotChangeCodexTaskTurn() throws {
        for indexed in [true, false] {
            let root = try makeRoot()
            let observedSince = Date().addingTimeInterval(-5)
            if indexed { try index(root, id: first) }
            let file = try rollout(root, fileID: first, source: indexed ? "cli" : "exec")
            try appendLongTurnFiller(to: file, lines: indexed ? 80 : 6)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let timestamp = formatter.string(from: Date())
            let records: [[String: Any]] = [
                ["timestamp": timestamp, "type": "event_msg", "payload": ["type": "task_started", "thread_id": second, "turn_id": "foreign-turn"]],
                ["timestamp": timestamp, "type": "event_msg", "payload": ["type": "task_complete", "thread_id": second, "turn_id": "fixture-turn"]]
            ]
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd()
            for record in records {
                var bytes = try JSONSerialization.data(withJSONObject: record)
                bytes.append(0x0a)
                try handle.write(contentsOf: bytes)
            }
            try handle.close()
            try append("agent_reasoning", to: file)
            let reader = CodexTaskReader(codexHome: root)
            var found: MonitoredTask?
            for _ in 0..<20 {
                let snapshot = try reader.readSnapshot(observedSince: observedSince)
                XCTAssertFalse(snapshot.terminalIDs.contains(first))
                if let task = snapshot.tasks.first(where: { $0.id == first }) { found = task; break }
            }
            XCTAssertEqual(found?.startKey, "turn:fixture-turn")
            XCTAssertEqual(found?.lastKnownActivity, "Synthetic detail")
        }
    }

    func testForeignStartDoesNotBlockOwnCompletionAndEmptyThreadIsAccepted() throws {
        for indexed in [true, false] {
            for explicitEmpty in [true, false] {
                let root = try makeRoot()
                let observedSince = Date().addingTimeInterval(-5)
                if indexed { try index(root, id: first) }
                let file = try rollout(root, fileID: first, source: indexed ? "cli" : "exec")
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                let timestamp = formatter.string(from: Date())
                var ownStart: [String: Any] = ["type": "task_started", "turn_id": "fixture-turn"]
                var ownEnd: [String: Any] = ["type": "task_complete", "turn_id": "fixture-turn"]
                if explicitEmpty { ownStart["thread_id"] = ""; ownEnd["thread_id"] = "" }
                let foreign: [String: Any] = ["type": "task_started", "thread_id": second, "turn_id": "foreign-turn"]
                let handle = try FileHandle(forWritingTo: file)
                try handle.seekToEnd()
                for payload in [ownStart, foreign, ownEnd] {
                    var bytes = try JSONSerialization.data(withJSONObject: ["timestamp": timestamp, "type": "event_msg", "payload": payload])
                    bytes.append(0x0a)
                    try handle.write(contentsOf: bytes)
                }
                try handle.close()
                let snapshot = try CodexTaskReader(codexHome: root).readSnapshot(observedSince: observedSince,
                                                                                 previouslyObserved: [first])
                XCTAssertTrue(snapshot.terminalIDs.contains(first), "indexed=\(indexed), empty=\(explicitEmpty)")
                XCTAssertFalse(snapshot.tasks.contains { $0.id == first })
            }
        }
    }

    func testUnsafeActivityLabelsAndRawReasoningStayHidden() throws {
        let reader = CodexTaskReader(codexHome: URL(fileURLWithPath: "/tmp/unused"))
        func line(_ type: String, _ payload: [String: Any]) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: ["type": type, "payload": payload]), as: UTF8.self)
        }
        let start = try line("event_msg", ["type": "task_started", "turn_id": "fixture-turn"])
        let secretTitle = String(decoding: try JSONSerialization.data(withJSONObject: ["title": "api_key=fixture_secret"]), as: UTF8.self)
        let examples: [[String: Any]] = [
            ["type": "agent_reasoning", "text": "**api_key=fixture_secret**\nPRIVATE_RAW_REASONING"],
            ["type": "agent_reasoning", "text": "PRIVATE_RAW_REASONING without a heading"],
            ["type": "agent_message", "phase": "commentary", "message": "password: fixture_secret"],
            ["type": "agent_message", "phase": "commentary", "message": "\"api_key\": \"fixture_secret\""],
            ["type": "agent_message", "phase": "commentary", "message": "Bearer syntheticfixturevalue"],
            ["type": "agent_message", "phase": "commentary", "message": "OPENAI_API_KEY=fixture_secret"],
            ["type": "agent_message", "phase": "commentary", "message": "DATABASE_PASSWORD=fixture_secret"],
            ["type": "agent_message", "phase": "commentary", "message": "GITHUB_TOKEN=fixture_secret"]
        ]
        for payload in examples {
            let observed = reader.parseActivity(from: start + "\n" + (try line("event_msg", payload)),
                                                sessionID: first, preferLatestObservation: true)
            XCTAssertTrue(observed.isEmpty)
        }
        let pending = try line("response_item", ["type": "function_call", "namespace": "mcp__cua_repl",
            "name": "js", "call_id": "fixture-call", "arguments": secretTitle])
        XCTAssertTrue(reader.parseActivity(from: start + "\n" + pending, sessionID: first, preferLatestObservation: true).isEmpty)
        let normal = try line("response_item", ["type": "reasoning", "summary": [["type": "summary_text", "text": "Checking the interface"]],
            "content": [["text": "PRIVATE_RAW_REASONING"]]])
        XCTAssertEqual(reader.parseActivity(from: start + "\n" + normal, sessionID: first, preferLatestObservation: true), "Checking the interface")
    }

    func testLongTurnDoesNotExposeUnsafeSummaryBeforeLargeRecord() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        let unsafe: [String: Any] = ["type": "event_msg", "payload": ["type": "agent_reasoning",
            "turn_id": "fixture-turn", "text": "**api_key=fixture_secret**\nPRIVATE_RAW_REASONING"]]
        let large: [String: Any] = ["type": "response_item", "payload": ["type": "function_call_output",
            "call_id": "fixture-call", "output": String(repeating: "x", count: 4_980_736)]]
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        for record in [unsafe, large] {
            var bytes = try JSONSerialization.data(withJSONObject: record)
            bytes.append(0x0a)
            try handle.write(contentsOf: bytes)
        }
        try handle.close()
        let reader = CodexTaskReader(codexHome: root)
        var found: MonitoredTask?
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            if let task = snapshot.tasks.first(where: { $0.id == first }) { found = task; break }
        }
        XCTAssertNotNil(found)
        XCTAssertNil(found?.lastKnownActivity)
        XCTAssertEqual(found?.displayedActivity, "")
    }

    func testLongIndexedTurnEventuallyShowsRecentActivity() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        let reader = CodexTaskReader(codexHome: root)
        XCTAssertNotNil(try reader.readSnapshot(observedSince: observedSince).tasks.first { $0.id == first })
        try appendLongTurnFiller(to: file, lines: 80)
        try append("agent_reasoning", to: file)
        var result: MonitoredTask?
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            if let task = snapshot.tasks.first(where: { $0.id == first }), task.displayedActivity == "Last: Synthetic detail" {
                result = task
                break
            }
        }
        XCTAssertEqual(result?.title, "Indexed synthetic task")
        XCTAssertEqual(result?.startKey, "turn:fixture-turn")
    }

    func testWarmLongTurnShowsFreshSummaryAndClearsItForNewTurn() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")

        func fileSize() throws -> UInt64 {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            return try XCTUnwrap((attributes[.size] as? NSNumber)?.uint64Value)
        }
        func appendRecord(_ record: [String: Any]) throws {
            var data = try JSONSerialization.data(withJSONObject: record)
            data.append(0x0a)
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        }
        func appendSummary(_ text: String, turn: String) throws {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            try appendRecord(["timestamp": formatter.string(from: Date()), "type": "event_msg",
                              "payload": ["type": "agent_reasoning", "turn_id": turn,
                                          "text": "**\(text)**"]])
        }

        let originalStartEnd = try fileSize()
        try appendSummary("Old summary", turn: "fixture-turn")
        var longProofs = 0
        let reader = CodexTaskReader(codexHome: root, afterLongTurnProofForTests: { id in
            if id == self.first { longProofs += 1 }
        })
        defer { reader.waitForAmbiguousObservationForTests() }
        let initial = try reader.readSnapshot(observedSince: observedSince)
        let initialTask = try XCTUnwrap(initial.tasks.first { $0.id == first })
        XCTAssertTrue(initialTask.isActive)
        XCTAssertEqual(initialTask.lastKnownActivity, "Old summary")

        func verifiedTask() throws -> MonitoredTask {
            var found: MonitoredTask?
            for _ in 0..<20 {
                let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
                if let task = snapshot.tasks.first(where: { $0.id == first }) {
                    found = task
                    break
                }
            }
            return try XCTUnwrap(found, "The long-turn proof must eventually retain the task")
        }

        var previousSize = try fileSize()
        for _ in 0..<4 {
            try appendLongTurnFiller(to: file, lines: 52)
            let size = try fileSize()
            XCTAssertLessThan(size - previousSize, UInt64(4_194_304))
            let task = try verifiedTask()
            XCTAssertTrue(task.isActive)
            XCTAssertEqual(task.startKey, "turn:fixture-turn")
            previousSize = size
        }
        XCTAssertGreaterThan(previousSize - originalStartEnd, UInt64(12 * 1_048_576))
        XCTAssertGreaterThan(longProofs, 0)

        let proofsBeforeUpdate = longProofs
        try appendSummary("Fresh summary", turn: "fixture-turn")
        let summaryEnd = try fileSize()
        try appendRecord(["type": "response_item", "payload": ["type": "message",
            "text": String(repeating: "x", count: 99 * 1_024 - 128)]])
        let updatedSize = try fileSize()
        XCTAssertGreaterThan(updatedSize - summaryEnd, UInt64(98 * 1_024))
        XCTAssertLessThan(updatedSize - summaryEnd, UInt64(100 * 1_024))
        XCTAssertLessThan(updatedSize - previousSize, UInt64(4_194_304))
        let updated = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
        let updatedTask = try XCTUnwrap(updated.tasks.first { $0.id == first })
        XCTAssertGreaterThan(longProofs, proofsBeforeUpdate)
        XCTAssertTrue(updatedTask.isActive)
        XCTAssertEqual(updatedTask.startKey, "turn:fixture-turn")
        XCTAssertEqual(updatedTask.lastKnownActivity, "Fresh summary")

        try append("task_complete", to: file)
        try append("task_started", to: file, turn: "new-turn")
        let next = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
        let nextTask = try XCTUnwrap(next.tasks.first { $0.id == first })
        XCTAssertTrue(nextTask.isActive)
        XCTAssertEqual(nextTask.startKey, "turn:new-turn")
        XCTAssertNil(nextTask.lastKnownActivity)

        try appendSummary("New summary", turn: "new-turn")
        let afterNewSummary = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
        XCTAssertEqual(afterNewSummary.tasks.first { $0.id == first }?.lastKnownActivity, "New summary")
    }

    func testLongTurnKeepsLastSummaryBeforeLargeOpaqueRecord() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        try append("agent_reasoning", to: file)
        let large: [String: Any] = ["type": "response_item", "payload": [
            "type": "function_call_output", "call_id": "synthetic-large-output",
            "output": String(repeating: "x", count: 4_980_736)
        ]]
        var bytes = try JSONSerialization.data(withJSONObject: large)
        bytes.append(0x0a)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: bytes)
        try handle.close()
        let reader = CodexTaskReader(codexHome: root)
        var found: MonitoredTask?
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            if let task = snapshot.tasks.first(where: { $0.id == first }) { found = task; break }
        }
        XCTAssertEqual(found?.displayedActivity, "Last: Synthetic detail")
        XCTAssertEqual(found?.startKey, "turn:fixture-turn")
    }

    func testLongTurnKeepsLocalizedFigmaActionBeforeLargeRecord() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        let action: [String: Any] = ["type": "event_msg", "payload": [
            "type": "item_completed", "thread_id": first, "turn_id": "fixture-turn", "item": [
                "id": "synthetic-figma", "type": "McpToolCall", "server": "codex_apps", "tool": "figma.use_figma",
                "status": "completed", "arguments": ["description": "Updated Figma"], "result": ["isError": false]
            ]
        ]]
        let large: [String: Any] = ["type": "response_item", "payload": [
            "type": "function_call_output", "call_id": "synthetic-large-output",
            "output": String(repeating: "x", count: 4_980_736)
        ]]
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        for record in [action, large] {
            var bytes = try JSONSerialization.data(withJSONObject: record)
            bytes.append(0x0a)
            try handle.write(contentsOf: bytes)
        }
        try handle.close()
        let reader = CodexTaskReader(codexHome: root)
        var found: MonitoredTask?
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            if let task = snapshot.tasks.first(where: { $0.id == first }) { found = task; break }
        }
        XCTAssertEqual(found?.displayedActivity, "Last: Figma action: Updated Figma")
        AppLanguage.previewOverride = .ru
        let reread = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
        XCTAssertEqual(reread.tasks.first(where: { $0.id == first })?.displayedActivity,
                       "Последнее: Действие в Figma: Updated Figma")
    }

    func testLargeHistoryFindsRecentTurnFromEndWithBoundedReads() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        try appendLongTurnFiller(to: file, lines: 1_024)
        try append("task_complete", to: file)
        let handle = try FileHandle(forWritingTo: file)
        let turnBoundary = try handle.seekToEnd()
        try handle.close()
        try append("task_started", to: file, turn: "recent-turn")
        try appendLongTurnFiller(to: file, lines: 464)
        try append("agent_reasoning", to: file, turn: "recent-turn")
        let fileSize = try XCTUnwrap((FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.uint64Value)
        var bytesRead = 0
        let started = ProcessInfo.processInfo.systemUptime
        var proofAt: TimeInterval?
        var planStarted: TimeInterval?
        var planFinished: TimeInterval?
        let reader = CodexTaskReader(codexHome: root, afterLongChunkReadForTests: { _, count in bytesRead += count },
            afterLongTurnProofForTests: { _ in if proofAt == nil { proofAt = ProcessInfo.processInfo.systemUptime } },
            beforePlanReadForTests: { _ in planStarted = ProcessInfo.processInfo.systemUptime },
            afterPlanReadForTests: { _ in planFinished = ProcessInfo.processInfo.systemUptime })
        var found: MonitoredTask?
        for _ in 0..<32 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            if let task = snapshot.tasks.first(where: { $0.id == first }) { found = task; break }
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        let proofSeconds = try XCTUnwrap(proofAt) - started
        let planBegin = try XCTUnwrap(planStarted)
        let planEnd = try XCTUnwrap(planFinished)
        let planSeconds = planEnd - planBegin
        print("Synthetic long-turn: file=\(fileSize) bytes, current=\(fileSize - turnBoundary) bytes, scanned=\(bytesRead) bytes, proof=\(proofSeconds) seconds, plan=\(planSeconds) seconds, total=\(elapsed) seconds")
        XCTAssertEqual(found?.startKey, "turn:recent-turn")
        XCTAssertEqual(found?.lastKnownActivity, "Synthetic detail")
        XCTAssertGreaterThan(fileSize, 90 * 1_048_576)
        XCTAssertLessThan(bytesRead, Int(fileSize), "The scan must not traverse the unrelated older history")
        XCTAssertLessThanOrEqual(bytesRead, 3 * Int(fileSize - turnBoundary + 262_144))
    }

    func testLongUnindexedTurnAppearsAndMatchingCompletionClosesIt() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        let file = try rollout(root, fileID: first)
        try appendLongTurnFiller(to: file, lines: 6)
        try append("agent_reasoning", to: file)
        let reader = CodexTaskReader(codexHome: root)
        var task: MonitoredTask?
        for _ in 0..<10 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            if let found = snapshot.tasks.first(where: { $0.id == first }) { task = found; break }
        }
        XCTAssertEqual(task?.displayedActivity, "Last: Synthetic detail")
        try append("task_complete", to: file)
        var ended = false
        for _ in 0..<10 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            XCTAssertFalse(snapshot.tasks.contains { $0.id == first })
            if snapshot.terminalIDs.contains(first) { ended = true; break }
        }
        XCTAssertTrue(ended)
    }

    func testLongTurnBeforeMonitorUsesRecentResponseItem() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let old = formatter.string(from: observedSince.addingTimeInterval(-3_600))
        let rows: [[String: Any]] = [
            ["type": "session_meta", "payload": ["id": first, "source": "cli", "thread_source": "user"]],
            ["timestamp": old, "type": "event_msg", "payload": ["type": "task_started", "turn_id": "fixture-turn"]]
        ]
        var initial = Data()
        for row in rows {
            initial.append(try JSONSerialization.data(withJSONObject: row))
            initial.append(0x0a)
        }
        try writeFixture(initial, to: file)
        try appendLongTurnFiller(to: file, lines: 80)
        let response: [String: Any] = ["timestamp": formatter.string(from: Date()), "type": "response_item",
            "payload": ["type": "reasoning", "summary": [["type": "summary_text", "text": "**Recent response**"]]]]
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        var bytes = try JSONSerialization.data(withJSONObject: response)
        bytes.append(0x0a)
        try handle.write(contentsOf: bytes)
        try handle.close()
        let reader = CodexTaskReader(codexHome: root)
        var result: MonitoredTask?
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            if let found = snapshot.tasks.first(where: { $0.id == first }) { result = found; break }
        }
        XCTAssertEqual(result?.lastKnownActivity, "Recent response")
        XCTAssertEqual(result?.startKey, "turn:fixture-turn")
    }

    func testLongTurnRejectsForeignResponseAsRecentActivity() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        let file = try rollout(root, fileID: first)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let old = formatter.string(from: observedSince.addingTimeInterval(-3_600))
        let rows: [[String: Any]] = [
            ["type": "session_meta", "payload": ["id": first, "source": "exec", "thread_source": "user"]],
            ["timestamp": old, "type": "event_msg", "payload": ["type": "task_started", "turn_id": "fixture-turn"]]
        ]
        var initial = Data()
        for row in rows {
            initial.append(try JSONSerialization.data(withJSONObject: row))
            initial.append(0x0a)
        }
        try writeFixture(initial, to: file)
        try appendLongTurnFiller(to: file, lines: 6)
        let foreign: [String: Any] = ["timestamp": formatter.string(from: Date()), "type": "response_item",
            "payload": ["thread_id": second, "turn_id": "fixture-turn", "type": "reasoning",
                        "summary": [["type": "summary_text", "text": "Foreign activity"]]]]
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        var bytes = try JSONSerialization.data(withJSONObject: foreign)
        bytes.append(0x0a)
        try handle.write(contentsOf: bytes)
        try handle.close()
        let reader = CodexTaskReader(codexHome: root)
        for _ in 0..<5 {
            XCTAssertFalse(try reader.readSnapshot(observedSince: observedSince).tasks.contains { $0.id == first })
        }
        try append("agent_reasoning", to: file)
        var result: MonitoredTask?
        for _ in 0..<10 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            if let found = snapshot.tasks.first(where: { $0.id == first }) { result = found; break }
        }
        XCTAssertEqual(result?.lastKnownActivity, "Synthetic detail")
    }

    func testLongTurnKeepsVerifiedActivityWhenARecordArrivesDuringRead() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        try appendLongTurnFiller(to: file, lines: 80)
        try append("agent_reasoning", to: file)

        var armed = false
        var appendError: Error?
        let reader = CodexTaskReader(codexHome: root, afterLongChunkReadForTests: { id, _ in
            guard id == self.first, armed else { return }
            armed = false
            do { try self.append("token_count", to: file) } catch { appendError = error }
        })
        defer { reader.waitForAmbiguousObservationForTests() }
        var initial: MonitoredTask?
        for _ in 0..<32 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            if let task = snapshot.tasks.first(where: { $0.id == first }),
               task.displayedActivity == "Last: Synthetic detail" {
                initial = task
                break
            }
        }
        XCTAssertNotNil(initial, "The long-turn proof must be established before the append race")
        guard initial != nil else { return }

        armed = true
        let raced = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
        XCTAssertFalse(armed, "The append must happen during the long-turn read")
        XCTAssertNil(appendError)
        let task = try XCTUnwrap(raced.tasks.first { $0.id == first },
            "A benign append must not remove an already verified task")
        XCTAssertEqual(task.startKey, "turn:fixture-turn")
        XCTAssertEqual(task.displayedActivity, "Last: Synthetic detail")
    }

    func testDisappearingIndexedFileDoesNotDiscardNeighbor() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "First"), (second, "Second")])
        let missing = try rollout(root, fileID: first, source: "cli")
        _ = try rollout(root, fileID: second, source: "cli")
        var injected = false
        var failure: Error?
        let reader = CodexTaskReader(codexHome: root, beforeIndexedAttributesForTests: { id in
            guard id == self.first, !injected else { return }
            injected = true
            do { try FileManager.default.removeItem(at: missing) } catch { failure = error }
        })
        defer { reader.waitForAmbiguousObservationForTests() }
        let snapshot = try reader.readSnapshot()
        XCTAssertTrue(injected)
        XCTAssertNil(failure)
        XCTAssertTrue(snapshot.isPartial)
        XCTAssertFalse(snapshot.tasks.contains { $0.id == first })
        XCTAssertTrue(snapshot.tasks.contains { $0.id == second })
    }

    func testChangedLongParentKeepsChildAndIndependentGroup() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let otherChild = "019127f4-35ae-7c73-9e72-a10123456781"
        try indexRows(root, [(first, "Parent"), (second, "Independent")])
        let parentFile = try rollout(root, fileID: first, source: "cli")
        try appendLongTurnFiller(to: parentFile, lines: 80)
        try append("agent_reasoning", to: parentFile)
        _ = try rollout(root, fileID: second, source: "cli")
        try subagentRollout(root, id: revision, parent: first)
        try subagentRollout(root, id: otherChild, parent: second)

        var armed = false
        var sawParentProof = false
        var injected = false
        var failure: Error?
        let reader = CodexTaskReader(codexHome: root, afterUnindexedRecordForTests: { id in
            guard armed, sawParentProof, id == self.revision, !injected else { return }
            injected = true
            do { try self.append("task_complete", to: parentFile) } catch { failure = error }
        }, afterLongTurnProofForTests: { id in
            if id == self.first { sawParentProof = true }
        })
        defer { reader.waitForAmbiguousObservationForTests() }
        var snapshot = try reader.readSnapshot()
        for _ in 0..<48 {
            if sawParentProof, snapshot.tasks.contains(where: { $0.id == first && $0.startKey == "turn:fixture-turn" }),
               snapshot.verifiedAgentIdentities[first]?.isRoot == true,
               snapshot.verifiedAgentIdentities[revision]?.parentID == first,
               snapshot.verifiedAgentIdentities[second]?.isRoot == true,
               snapshot.verifiedAgentIdentities[otherChild]?.parentID == second { break }
            reader.waitForAmbiguousObservationForTests()
            snapshot = try reader.readSnapshot(previouslyObserved: [first, second, revision, otherChild])
        }
        XCTAssertTrue(sawParentProof, "The long parent must be proved before the race")
        XCTAssertTrue(snapshot.tasks.contains { $0.id == first && $0.startKey == "turn:fixture-turn" })
        XCTAssertEqual(snapshot.verifiedAgentIdentities[first]?.isRoot, true)
        XCTAssertEqual(snapshot.verifiedAgentIdentities[second]?.isRoot, true)
        XCTAssertEqual(snapshot.verifiedAgentIdentities[revision]?.parentID, first)
        XCTAssertEqual(snapshot.verifiedAgentIdentities[otherChild]?.parentID, second)
        guard sawParentProof, snapshot.tasks.contains(where: { $0.id == first && $0.startKey == "turn:fixture-turn" }),
              snapshot.verifiedAgentIdentities[first]?.isRoot == true,
              snapshot.verifiedAgentIdentities[second]?.isRoot == true,
              snapshot.verifiedAgentIdentities[revision]?.parentID == first,
              snapshot.verifiedAgentIdentities[otherChild]?.parentID == second else { return }
        sawParentProof = false
        armed = true
        let raced = try reader.readSnapshot(previouslyObserved: [first, second, revision, otherChild])
        armed = false
        XCTAssertTrue(injected)
        XCTAssertNil(failure)
        XCTAssertTrue(raced.isPartial)
        XCTAssertFalse(raced.tasks.contains { $0.id == first })
        XCTAssertFalse(raced.terminalIDs.contains(first))
        XCTAssertNil(raced.subagentParents[revision])
        XCTAssertNil(raced.verifiedAgentIdentities[revision])
        XCTAssertTrue(raced.tasks.contains { $0.id == revision })
        XCTAssertTrue(raced.tasks.contains { $0.id == second })
        XCTAssertTrue(raced.tasks.contains { $0.id == otherChild })
        XCTAssertEqual(raced.verifiedAgentIdentities[otherChild]?.parentID, second)
        var retention = CodexAgentRetention()
        let groups = retention.observe(tasks: raced.tasks, identities: raced.verifiedAgentIdentities)
        let projection = CodexTaskGrouping.makeRetainedProjection(raced.tasks, groups: groups.groups,
            titles: raced.subagentTitles, verifiedChildren: raced.verifiedAgentIdentities)
        XCTAssertTrue(projection.tasks.contains { $0.id == revision })
        XCTAssertTrue(projection.tasks.contains { $0.id == second })
        let independent = try XCTUnwrap(projection.tasks.first { $0.id == second })
        XCTAssertTrue(independent.codexAgents?.contains(where: { $0.id == otherChild }) == true)
        XCTAssertFalse(projection.tasks.contains { $0.id == otherChild })

        var ended = false
        for _ in 0..<48 {
            reader.waitForAmbiguousObservationForTests()
            let next = try reader.readSnapshot(previouslyObserved: [first, second, revision, otherChild])
            XCTAssertTrue(next.tasks.contains { $0.id == second })
            if next.terminalIDs.contains(first) { ended = true; break }
        }
        XCTAssertTrue(ended)
    }

    @MainActor
    func testTaskStoreKeepsPreviouslyGroupedNeighborsWhenParentChangesAfterSnapshot() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let otherChild = "019127f4-35ae-7c73-9e72-a10123456781"
        let independentID = "019127f4-35ae-7c73-9e72-a10123456782"
        let parentFile = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(first))
        let independentFile = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(independentID))
        let lock = NSLock()
        var armed = false
        var injected = false
        var failure: Error?
        var mutationTarget = "parent"
        let reader = CodexTaskReader(codexHome: root, afterSnapshotForTests: { snapshot in
            lock.lock()
            let target = mutationTarget
            let candidate = target == "parent" ? self.first : independentID
            let shouldInject = armed && snapshot.tasks.contains(where: { $0.id == candidate }) &&
                snapshot.tasks.contains(where: { $0.id == self.second })
            if shouldInject { armed = false }
            lock.unlock()
            guard shouldInject else { return }
            do {
                if target == "parent" {
                    let handle = try FileHandle(forWritingTo: parentFile)
                    defer { try? handle.close() }
                    try handle.seekToEnd()
                    try handle.write(contentsOf: Data("{\"type\":\"event_msg\"".utf8))
                } else {
                    try self.append("task_complete", to: independentFile)
                }
                lock.lock(); injected = true; lock.unlock()
                // Force TaskStore to revalidate this changing snapshot rather
                // than relying on the hosted runner's speed.
                Thread.sleep(forTimeInterval: 2.1)
            } catch {
                lock.lock(); failure = error; lock.unlock()
            }
        })
        defer { reader.waitForAmbiguousObservationForTests() }
        let store = TaskStore(codexReader: reader,
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("unused")),
                              previewTasks: [])
        Thread.sleep(forTimeInterval: 0.02)
        try indexRows(root, [(first, "Parent"), (second, "Independent"), (independentID, "Other chat")])
        _ = try rollout(root, fileID: first, source: "cli")
        try appendLongTurnFiller(to: parentFile, lines: 80)
        try append("agent_reasoning", to: parentFile)
        _ = try rollout(root, fileID: second, source: "cli")
        _ = try rollout(root, fileID: independentID, source: "cli")
        try subagentRollout(root, id: revision, parent: first)
        try subagentRollout(root, id: otherChild, parent: second)

        var grouped = false
        let groupingDeadline = ProcessInfo.processInfo.systemUptime + 90
        for _ in 0..<48 {
            let remaining = groupingDeadline - ProcessInfo.processInfo.systemUptime
            guard remaining > 0 else { break }
            store.refresh()
            waitForCodexRead(store, timeout: min(30, remaining))
            guard !store.testCodexReadInFlight else { return }
            reader.waitForAmbiguousObservationForTests()
            let p = store.tasks.first { $0.id == first }
            let q = store.tasks.first { $0.id == second }
            if p?.codexAgents?.contains(where: { $0.id == revision }) == true,
               q?.codexAgents?.contains(where: { $0.id == otherChild }) == true {
                grouped = true
                break
            }
        }
        XCTAssertTrue(grouped, "Both groups must be stored before the race")
        guard grouped else { return }
        store.testClearInvalidReadEvidence()
        lock.lock(); armed = true; lock.unlock()
        let raceDeadline = ProcessInfo.processInfo.systemUptime + 30
        for _ in 0..<8 {
            let remaining = raceDeadline - ProcessInfo.processInfo.systemUptime
            guard remaining > 0 else { break }
            store.refresh()
            waitForCodexRead(store, timeout: remaining)
            guard !store.testCodexReadInFlight else { return }
            lock.lock(); let done = injected || failure != nil; lock.unlock()
            if done { break }
        }
        lock.lock(); let didInject = injected; let mutationFailure = failure; lock.unlock()
        XCTAssertTrue(didInject)
        XCTAssertNil(mutationFailure)
        XCTAssertTrue(store.testInvalidReadReplacedIDs.contains(second))
        XCTAssertTrue(store.testInvalidReadReplacedIDs.contains(otherChild))
        XCTAssertTrue(store.testInvalidReadRetainedIDs.contains(second))
        XCTAssertTrue(store.testInvalidReadRetainedIDs.contains(otherChild))
        let p = try XCTUnwrap(store.tasks.first { $0.id == first })
        let q = try XCTUnwrap(store.tasks.first { $0.id == second })
        XCTAssertTrue(p.codexAgents?.contains(where: { $0.id == revision }) == true)
        XCTAssertTrue(q.codexAgents?.contains(where: { $0.id == otherChild }) == true)
        XCTAssertTrue(q.isUnconfirmed)
        XCTAssertFalse(q.isActive)
        let independentAgent = try XCTUnwrap(q.codexAgents?.first { $0.id == otherChild })
        XCTAssertTrue(independentAgent.isUnconfirmed)
        XCTAssertFalse(independentAgent.isActive)
        XCTAssertFalse(store.tasks.contains { $0.id == revision || $0.id == otherChild })
        XCTAssertFalse(store.compactTasks.contains { $0.id == revision || $0.id == otherChild })

        // A second disputed read must carry the same bindings even though the
        // previous cards are already uncertain and inactive.
        store.testClearInvalidReadEvidence()
        lock.lock(); mutationTarget = "independent"; injected = false; armed = true; lock.unlock()
        let secondRaceDeadline = ProcessInfo.processInfo.systemUptime + 30
        for _ in 0..<8 {
            let remaining = secondRaceDeadline - ProcessInfo.processInfo.systemUptime
            guard remaining > 0 else { break }
            store.refresh()
            waitForCodexRead(store, timeout: remaining)
            guard !store.testCodexReadInFlight else { return }
            lock.lock(); let done = injected || failure != nil; lock.unlock()
            if done { break }
        }
        lock.lock(); let secondInjected = injected; let secondFailure = failure; lock.unlock()
        XCTAssertTrue(secondInjected)
        XCTAssertNil(secondFailure)
        XCTAssertTrue(store.testInvalidReadReplacedIDs.contains(second))
        XCTAssertTrue(store.testInvalidReadReplacedIDs.contains(otherChild))
        XCTAssertTrue(store.testInvalidReadRetainedIDs.contains(second))
        XCTAssertTrue(store.testInvalidReadRetainedIDs.contains(otherChild))
        let qAfterSecondRead = try XCTUnwrap(store.tasks.first { $0.id == second })
        let agentAfterSecondRead = try XCTUnwrap(qAfterSecondRead.codexAgents?.first { $0.id == otherChild })
        XCTAssertTrue(qAfterSecondRead.isUnconfirmed)
        XCTAssertFalse(qAfterSecondRead.isActive)
        XCTAssertTrue(agentAfterSecondRead.isUnconfirmed)
        XCTAssertFalse(agentAfterSecondRead.isActive)
        XCTAssertFalse(store.tasks.contains { $0.id == otherChild })
        XCTAssertFalse(store.compactTasks.contains { $0.id == otherChild })
    }

    func testUnchangedGroupBindingRejectsConflictingSnapshots() throws {
        let rootIdentity = CodexVerifiedAgentIdentity(file: CodexFileIdentity(device: 1, inode: 10),
            headerDigest: Data(repeating: 1, count: 32), parentID: nil, isRoot: true)
        let childIdentity = CodexVerifiedAgentIdentity(file: CodexFileIdentity(device: 1, inode: 20),
            headerDigest: Data(repeating: 2, count: 32), parentID: first, isRoot: false, nickname: "Synthetic")
        func task(_ id: String, identity: CodexVerifiedAgentIdentity) -> MonitoredTask {
            MonitoredTask(id: id, provider: .codex, title: "Synthetic", activity: "", isActive: true,
                progress: nil, progressKind: .none, steps: [], updatedAt: Date(), startKey: "turn:synthetic",
                lastActivityIdentityConfirmed: true, lastActivityFileIdentity: identity.file,
                verifiedTitleHeaderDigest: identity.headerDigest)
        }
        let parent = task(first, identity: rootIdentity), child = task(second, identity: childIdentity)
        let identities = [first: rootIdentity, second: childIdentity]
        var retention = CodexAgentRetention()
        let groups = retention.observe(tasks: [parent, child], identities: identities).groups
        let group = try XCTUnwrap(groups.first)
        let token = try XCTUnwrap(group.rootBinding)
        let roots = [first: token]
        let cards = [second: CodexRetainedAgentCard(file: childIdentity.file, startKey: child.startKey)]
        var initial = CodexTaskSnapshot()
        initial.tasks = [parent, child]
        initial.verifiedAgentIdentities = identities
        initial.subagentParents = [second: first]
        initial.confirmedSubagentRoots = [first]
        func kept(_ snapshots: [CodexTaskSnapshot], previous: [MonitoredTask]? = nil,
                  conflicts: Set<String> = []) -> Set<String> {
            CodexUnchangedGroupBindings.ids(previous: previous ?? [parent, child], snapshots: snapshots, groups: groups,
                rootBindings: roots, cardBindings: cards, conflicts: conflicts)
        }
        XCTAssertEqual(kept([initial, initial]), Set([first, second]))
        XCTAssertTrue(kept([initial]).isEmpty)
        XCTAssertTrue(kept([initial, initial], conflicts: [first]).isEmpty)
        XCTAssertTrue(kept([initial, initial], conflicts: [second]).isEmpty)
        var carriedParent = parent, carriedChild = child
        carriedParent.isActive = false; carriedParent.isUnconfirmed = true
        carriedChild.isActive = false; carriedChild.isUnconfirmed = true
        carriedParent.lastActivityIdentityConfirmed = false
        carriedChild.lastActivityIdentityConfirmed = false
        let carried = [carriedParent, carriedChild]
        XCTAssertEqual(kept([initial, initial], previous: carried), Set([first, second]))
        var wrongTurn = carried
        wrongTurn[1].startKey = "turn:new"
        XCTAssertTrue(kept([initial, initial], previous: wrongTurn).isEmpty)
        var wrongFile = carried
        wrongFile[1].lastActivityFileIdentity = CodexFileIdentity(device: 1, inode: 99)
        XCTAssertTrue(kept([initial, initial], previous: wrongFile).isEmpty)
        var falselyActive = carried
        falselyActive[1].isActive = true
        XCTAssertTrue(kept([initial, initial], previous: falselyActive).isEmpty)

        let childStamp = CodexAppendFingerprintCache.Stamp(path: "/synthetic", file: childIdentity.file,
            size: 1, modifiedSeconds: 1, modifiedNanoseconds: 0, changedSeconds: 1,
            changedNanoseconds: 0, headerDigest: childIdentity.headerDigest)
        let transition = CodexAppendFingerprintCache.Proof(stamp: childStamp, file: childIdentity.file,
            headerDigest: childIdentity.headerDigest, precedingStartKey: child.startKey,
            currentStartKey: "turn:new", currentIsTerminal: false)
        let cached = CodexAppendFingerprintCache.Proof(stamp: childStamp, file: childIdentity.file,
            headerDigest: childIdentity.headerDigest, precedingStartKey: "turn:previous",
            currentStartKey: child.startKey, currentIsTerminal: false)
        let wrongProofFile = CodexAppendFingerprintCache.Proof(stamp: childStamp, file: rootIdentity.file,
            headerDigest: childIdentity.headerDigest, precedingStartKey: "turn:previous",
            currentStartKey: child.startKey, currentIsTerminal: false)
        let wrongStamp = CodexAppendFingerprintCache.Stamp(path: "/synthetic", file: rootIdentity.file,
            size: 1, modifiedSeconds: 1, modifiedNanoseconds: 0, changedSeconds: 1,
            changedNanoseconds: 0, headerDigest: childIdentity.headerDigest)
        let wrongStampProof = CodexAppendFingerprintCache.Proof(stamp: wrongStamp, file: childIdentity.file,
            headerDigest: childIdentity.headerDigest, precedingStartKey: "turn:previous",
            currentStartKey: child.startKey, currentIsTerminal: false)
        let wrongHeaderProof = CodexAppendFingerprintCache.Proof(stamp: childStamp, file: childIdentity.file,
            headerDigest: rootIdentity.headerDigest, precedingStartKey: "turn:previous",
            currentStartKey: child.startKey, currentIsTerminal: false)
        let terminalProof = CodexAppendFingerprintCache.Proof(stamp: childStamp, file: childIdentity.file,
            headerDigest: childIdentity.headerDigest, precedingStartKey: "turn:previous",
            currentStartKey: child.startKey, currentIsTerminal: true)
        var withCachedProof = initial
        withCachedProof.verifiedAppendProofs[second] = cached
        XCTAssertEqual(kept([withCachedProof, withCachedProof], previous: carried), Set([first, second]))
        XCTAssertEqual(kept([initial, withCachedProof], previous: carried), Set([first, second]))
        let changes: [(String, (inout CodexTaskSnapshot) -> Void)] = [
            ("root-file", { $0.tasks[0].lastActivityFileIdentity = CodexFileIdentity(device: 1, inode: 99) }),
            ("child-file", { $0.tasks[1].lastActivityFileIdentity = CodexFileIdentity(device: 1, inode: 99) }),
            ("root-header", { $0.tasks[0].verifiedTitleHeaderDigest = Data(repeating: 9, count: 32) }),
            ("child-header", { $0.tasks[1].verifiedTitleHeaderDigest = Data(repeating: 9, count: 32) }),
            ("root-turn", { $0.tasks[0].startKey = "turn:new" }),
            ("child-turn", { $0.tasks[1].startKey = "turn:new" }),
            ("unconfirmed-file", { $0.tasks[1].lastActivityIdentityConfirmed = false }),
            ("missing-task", { _ = $0.tasks.removeLast() }),
            ("duplicate-task", { $0.tasks.append(child) }),
            ("missing-proof", { _ = $0.verifiedAgentIdentities.removeValue(forKey: self.second) }),
            ("wrong-parent", { $0.subagentParents[self.second] = self.revision }),
            ("child-is-root", { _ = $0.confirmedSubagentRoots.insert(self.second) }),
            ("root-terminal", { _ = $0.terminalIDs.insert(self.first) }),
            ("child-terminal", { _ = $0.terminalIDs.insert(self.second) }),
            ("child-transition", { $0.verifiedAppendProofs[self.second] = transition }),
            ("child-proof-file", { $0.verifiedAppendProofs[self.second] = wrongProofFile }),
            ("child-proof-stamp", { $0.verifiedAppendProofs[self.second] = wrongStampProof }),
            ("child-proof-header", { $0.verifiedAppendProofs[self.second] = wrongHeaderProof }),
            ("child-proof-terminal", { $0.verifiedAppendProofs[self.second] = terminalProof }),
            ("root-evidence", { $0.terminalEvidence[self.first] = CodexTerminalEvidence(file: rootIdentity.file,
                                                                                         startKey: parent.startKey) })
        ]
        for (name, change) in changes {
            var changed = initial
            change(&changed)
            XCTAssertTrue(kept([initial, changed]).isEmpty, name)
            XCTAssertTrue(kept([changed, initial]).isEmpty, name)
            XCTAssertTrue(kept([initial, changed], previous: carried).isEmpty, "carried: " + name)
            XCTAssertTrue(kept([changed, initial], previous: carried).isEmpty, "carried: " + name)
        }
    }

    func testLongTurnBoundaryAfterProofDoesNotPublishOldTask() throws {
        for scenario in ["terminal", "new-turn"] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            try indexRows(root, [(first, "First"), (second, "Independent")])
            let file = try rollout(root, fileID: first, source: "cli")
            try appendLongTurnFiller(to: file, lines: 80)
            try append("agent_reasoning", to: file)
            _ = try rollout(root, fileID: second, source: "cli")
            var armed = false
            var injected = false
            var failure: Error?
            let reader = CodexTaskReader(codexHome: root, afterLongTurnProofForTests: { id in
                guard armed, id == self.first else { return }
                armed = false
                injected = true
                do {
                    try self.append("task_complete", to: file)
                    if scenario == "new-turn" { try self.append("task_started", to: file, turn: "new-turn") }
                } catch { failure = error }
            })
            defer { reader.waitForAmbiguousObservationForTests() }
            var ready = false
            for _ in 0..<32 {
                let snapshot = try reader.readSnapshot(previouslyObserved: [first, second])
                if snapshot.tasks.contains(where: { $0.id == first }) { ready = true; break }
            }
            XCTAssertTrue(ready, scenario)
            guard ready else { continue }
            armed = true
            let raced = try reader.readSnapshot(previouslyObserved: [first, second])
            XCTAssertTrue(injected, scenario)
            XCTAssertNil(failure)
            XCTAssertTrue(raced.isPartial)
            XCTAssertFalse(raced.tasks.contains { $0.id == first && $0.startKey == "turn:fixture-turn" })
            XCTAssertFalse(raced.terminalIDs.contains(first))
            XCTAssertTrue(raced.tasks.contains { $0.id == second })

            var recovered = false
            for _ in 0..<32 {
                let next = try reader.readSnapshot(previouslyObserved: [first, second])
                XCTAssertTrue(next.tasks.contains { $0.id == second })
                if scenario == "terminal" && next.terminalIDs.contains(first) { recovered = true; break }
                if scenario == "new-turn" && next.tasks.contains(where: { $0.id == first && $0.startKey == "turn:new-turn" }) {
                    XCTAssertFalse(next.terminalIDs.contains(first))
                    recovered = true
                    break
                }
            }
            XCTAssertTrue(recovered, scenario)
        }
    }

    func testLongTurnSurvivesBenignAppendsAfterSnapshot() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try indexRows(root, [(first, "First"), (second, "Independent")])
        let file = try rollout(root, fileID: first, source: "cli")
        try appendLongTurnFiller(to: file, lines: 80)
        try append("agent_reasoning", to: file)
        _ = try rollout(root, fileID: second, source: "cli")
        var armed = false
        var count = 0
        var failure: Error?
        let reader = CodexTaskReader(codexHome: root, afterSnapshotForTests: { snapshot in
            guard armed, snapshot.tasks.contains(where: { $0.id == self.first }) else { return }
            do {
                if count == 2 {
                    let row: [String: Any] = ["type": "event_msg", "payload": ["type": "agent_reasoning",
                        "turn_id": "fixture-turn", "text": "**Fresh synthetic activity**\nPRIVATE_SYNTHETIC_REASONING"]]
                    var data = try JSONSerialization.data(withJSONObject: row)
                    data.append(0x0a)
                    let handle = try FileHandle(forWritingTo: file)
                    defer { try? handle.close() }
                    try handle.seekToEnd()
                    try handle.write(contentsOf: data)
                } else {
                    try self.append("token_count", to: file)
                }
                count += 1
            } catch { failure = error }
        })
        defer { reader.waitForAmbiguousObservationForTests() }
        var ready = false
        for _ in 0..<32 {
            let snapshot = try reader.readSnapshot(previouslyObserved: [first, second])
            if snapshot.tasks.first(where: { $0.id == first })?.displayedActivity == "Last: Synthetic detail" {
                ready = true
                break
            }
        }
        XCTAssertTrue(ready)
        guard ready else { return }
        armed = true
        for round in 0..<5 {
            let snapshot = try reader.readSnapshot(previouslyObserved: [first, second])
            let task = try XCTUnwrap(snapshot.tasks.first { $0.id == first })
            XCTAssertEqual(task.startKey, "turn:fixture-turn")
            XCTAssertEqual(task.displayedActivity, round < 2 ? "Last: Synthetic detail" : "Last: Fresh synthetic activity")
            XCTAssertFalse(task.displayedActivity.contains("PRIVATE_SYNTHETIC_REASONING"))
            XCTAssertTrue(snapshot.tasks.contains { $0.id == second })
            XCTAssertFalse(snapshot.terminalIDs.contains(first))
        }
        armed = false
        XCTAssertEqual(count, 5)
        XCTAssertNil(failure)
        let next = try reader.readSnapshot(previouslyObserved: [first, second])
        XCTAssertEqual(next.tasks.first { $0.id == first }?.displayedActivity, "Last: Fresh synthetic activity")
        XCTAssertTrue(next.tasks.contains { $0.id == second })
    }

    func testLongTurnRejectsUnsafeAppendsAfterSnapshot() throws {
        for scenario in ["terminal", "new-turn", "partial", "replacement", "wrong-turn", "rewrite-anchor"] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            try indexRows(root, [(first, "First"), (second, "Independent")])
            let file = try rollout(root, fileID: first, source: "cli")
            try appendLongTurnFiller(to: file, lines: 80)
            try append("agent_reasoning", to: file)
            _ = try rollout(root, fileID: second, source: "cli")
            var armed = false
            var injected = false
            var failure: Error?
            let reader = CodexTaskReader(codexHome: root, afterSnapshotForTests: { snapshot in
                guard armed, snapshot.tasks.contains(where: { $0.id == self.first }) else { return }
                armed = false
                injected = true
                do {
                    switch scenario {
                    case "terminal":
                        try self.append("task_complete", to: file)
                    case "new-turn":
                        try self.append("task_complete", to: file)
                        try self.append("task_started", to: file, turn: "new-turn")
                    case "partial":
                        let handle = try FileHandle(forWritingTo: file)
                        defer { try? handle.close() }
                        try handle.seekToEnd()
                        try handle.write(contentsOf: Data("{\"type\":\"event_msg\"".utf8))
                    case "replacement":
                        let parked = root.appendingPathComponent("parked-synthetic-rollout")
                        try FileManager.default.moveItem(at: file, to: parked)
                        _ = try self.rollout(root, fileID: self.first, source: "cli")
                    case "wrong-turn":
                        try self.append("agent_reasoning", to: file, turn: "other-turn")
                    default:
                        let size = try XCTUnwrap((FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.uint64Value)
                        let handle = try FileHandle(forWritingTo: file)
                        try handle.seek(toOffset: size - 2)
                        try handle.write(contentsOf: Data([0x20]))
                        try handle.close()
                        try self.append("token_count", to: file)
                    }
                } catch { failure = error }
            })
            defer { reader.waitForAmbiguousObservationForTests() }
            var ready = false
            for _ in 0..<32 {
                let snapshot = try reader.readSnapshot(previouslyObserved: [first, second])
                if snapshot.tasks.contains(where: { $0.id == first }) { ready = true; break }
            }
            XCTAssertTrue(ready, scenario)
            guard ready else { continue }
            armed = true
            let raced = try reader.readSnapshot(previouslyObserved: [first, second])
            XCTAssertTrue(injected, scenario)
            XCTAssertNil(failure)
            XCTAssertTrue(raced.isPartial, scenario)
            XCTAssertFalse(raced.tasks.contains { $0.id == first }, scenario)
            XCTAssertFalse(raced.terminalIDs.contains(first), scenario)
            XCTAssertTrue(raced.tasks.contains { $0.id == second }, scenario)
        }
    }

    func testIndexedLongTurnKeepsActivityWhenAppendPrecedesProof() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        for point in ["between-stamps", "after-stamps"] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let observedSince = Date().addingTimeInterval(-5)
            try index(root, id: first)
            let file = try rollout(root, fileID: first, source: "cli")
            try appendLongTurnFiller(to: file, lines: 80)
            try append("agent_reasoning", to: file)
            var armed = false
            var appendCount = 0
            var appendError: Error?
            let inject: (String) -> Void = { id in
                guard armed, id == self.first else { return }
                do {
                    try self.append("token_count", to: file)
                    appendCount += 1
                } catch { appendError = error }
            }
            let reader = CodexTaskReader(codexHome: root,
                afterIndexedMetadataForTests: point == "between-stamps" ? inject : nil,
                afterIndexedAttributesForTests: point == "after-stamps" ? inject : nil)
            defer { reader.waitForAmbiguousObservationForTests() }
            var verified = false
            for _ in 0..<32 {
                let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
                if snapshot.tasks.first(where: { $0.id == first })?.displayedActivity == "Last: Synthetic detail" {
                    verified = true
                    break
                }
            }
            XCTAssertTrue(verified, point)
            guard verified else { continue }
            armed = true
            for _ in 0..<5 {
                let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
                if point == "between-stamps" {
                    XCTAssertNil(snapshot.tasks.first { $0.id == first }, point)
                    XCTAssertTrue(snapshot.isPartial, point)
                } else {
                    let task = try XCTUnwrap(snapshot.tasks.first { $0.id == first }, point)
                    XCTAssertEqual(task.startKey, "turn:fixture-turn", point)
                    XCTAssertEqual(task.displayedActivity, "Last: Synthetic detail", point)
                }
            }
            armed = false
            XCTAssertEqual(appendCount, 5, point)
            XCTAssertNil(appendError)
        }
    }

    func testUnindexedLongTurnKeepsActivityWhenAppendPrecedesProof() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let observedSince = Date().addingTimeInterval(-5)
        let file = try rollout(root, fileID: first)
        try appendLongTurnFiller(to: file, lines: 6)
        try append("agent_reasoning", to: file)
        var armed = false
        var appendCount = 0
        var appendError: Error?
        let reader = CodexTaskReader(codexHome: root, afterUnindexedRecordForTests: { id in
            guard armed, id == self.first else { return }
            do {
                try self.append("token_count", to: file)
                appendCount += 1
            } catch { appendError = error }
        })
        defer { reader.waitForAmbiguousObservationForTests() }
        var verified = false
        for _ in 0..<32 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            if snapshot.tasks.first(where: { $0.id == first })?.displayedActivity == "Last: Synthetic detail" {
                verified = true
                break
            }
        }
        XCTAssertTrue(verified)
        guard verified else { return }
        armed = true
        for _ in 0..<5 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            XCTAssertNil(snapshot.tasks.first { $0.id == first })
            XCTAssertTrue(snapshot.isPartial)
        }
        armed = false
        XCTAssertEqual(appendCount, 5)
        XCTAssertNil(appendError)
    }

    func testLongTurnBeforeProofRejectsBoundariesAndReplacement() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let cases = [("between-stamps", "terminal"), ("between-stamps", "replacement"),
                     ("after-stamps", "new-turn"), ("after-stamps", "partial"),
                     ("unindexed", "terminal"), ("unindexed", "new-turn"),
                     ("unindexed", "partial"), ("unindexed", "replacement")]
        for (point, scenario) in cases {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let observedSince = Date().addingTimeInterval(-5)
            if point != "unindexed" { try index(root, id: first) }
            let file = try rollout(root, fileID: first, source: point == "unindexed" ? "exec" : "cli")
            try appendLongTurnFiller(to: file, lines: point == "unindexed" ? 6 : 80)
            try append("agent_reasoning", to: file)
            var armed = false
            var mutationError: Error?
            let inject: (String) -> Void = { id in
                guard armed, id == self.first else { return }
                armed = false
                do {
                    switch scenario {
                    case "terminal":
                        try self.append("task_complete", to: file)
                    case "new-turn":
                        try self.append("task_complete", to: file)
                        try self.append("task_started", to: file, turn: "new-turn")
                    case "partial":
                        let handle = try FileHandle(forWritingTo: file)
                        defer { try? handle.close() }
                        try handle.seekToEnd()
                        try handle.write(contentsOf: Data("{\"type\":\"event_msg\",\"payload\":".utf8))
                    default:
                        let parked = root.appendingPathComponent("parked-synthetic-rollout")
                        try FileManager.default.moveItem(at: file, to: parked)
                        _ = try self.rollout(root, fileID: self.first,
                                             source: point == "unindexed" ? "exec" : "cli")
                    }
                } catch { mutationError = error }
            }
            let reader = CodexTaskReader(codexHome: root,
                afterIndexedMetadataForTests: point == "between-stamps" ? inject : nil,
                afterIndexedAttributesForTests: point == "after-stamps" ? inject : nil,
                afterUnindexedRecordForTests: point == "unindexed" ? inject : nil)
            defer { reader.waitForAmbiguousObservationForTests() }
            var verified = false
            for _ in 0..<32 {
                let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
                if snapshot.tasks.first(where: { $0.id == first })?.displayedActivity == "Last: Synthetic detail" {
                    verified = true
                    break
                }
            }
            XCTAssertTrue(verified, "\(point): \(scenario)")
            guard verified else { continue }
            armed = true
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            XCTAssertFalse(armed, "\(point): \(scenario)")
            XCTAssertNil(mutationError)
            let visible = snapshot.tasks.first { $0.id == first }?.displayedActivity ?? ""
            XCTAssertFalse(visible.contains("Synthetic detail"), "\(point): \(scenario)")
            if scenario == "new-turn" { XCTAssertFalse(snapshot.terminalIDs.contains(first)) }
        }
    }

    func testLongTurnShowsSafeActivityAppendedDuringRead() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let cases: [(String, [String: Any], String)] = [
            ("event_msg", ["type": "agent_reasoning", "turn_id": "fixture-turn",
                            "text": "**New synthetic heading**\nPrivate reasoning remains private"],
             "Last: New synthetic heading"),
            ("response_item", ["type": "reasoning", "turn_id": "fixture-turn",
                               "summary": [["type": "summary_text", "text": "New synthetic summary"]]],
             "Last: New synthetic summary"),
            ("event_msg", ["type": "agent_message", "turn_id": "fixture-turn",
                            "phase": "commentary", "message": "New synthetic commentary"],
             "Last: New synthetic commentary"),
            ("event_msg", ["type": "item_started", "thread_id": first, "turn_id": "fixture-turn",
                            "item": ["type": "McpToolCall", "arguments": ["code": "PRIVATE_TOOL_ARGUMENT"]]], ""),
            ("event_msg", ["type": "item_completed", "thread_id": first, "turn_id": "fixture-turn",
                            "item": ["type": "CommandExecution", "output": "PRIVATE_TOOL_OUTPUT"]], ""),
            ("response_item", ["type": "function_call", "turn_id": "fixture-turn",
                               "namespace": "mcp__cua_repl", "name": "js", "call_id": "synthetic-call",
                               "arguments": "{\"title\":\"Synthetic operation\",\"code\":\"PRIVATE_CODE\"}"], ""),
            ("response_item", ["type": "function_call_output", "turn_id": "fixture-turn",
                               "call_id": "synthetic-call", "output": "PRIVATE_TOOL_OUTPUT"], "")
        ]
        for (recordType, payload, expected) in cases {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let observedSince = Date().addingTimeInterval(-5)
            try index(root, id: first)
            let file = try rollout(root, fileID: first, source: "cli")
            try appendLongTurnFiller(to: file, lines: 80)
            try append("agent_reasoning", to: file)
            var armed = false
            var appendError: Error?
            let reader = CodexTaskReader(codexHome: root, afterLongChunkReadForTests: { id, _ in
                guard id == self.first, armed else { return }
                armed = false
                do {
                    let handle = try FileHandle(forWritingTo: file)
                    defer { try? handle.close() }
                    try handle.seekToEnd()
                    var row = try JSONSerialization.data(withJSONObject: ["type": recordType, "payload": payload])
                    row.append(0x0a)
                    try handle.write(contentsOf: row)
                } catch { appendError = error }
            })
            defer { reader.waitForAmbiguousObservationForTests() }
            var verified = false
            for _ in 0..<32 {
                let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
                if snapshot.tasks.first(where: { $0.id == first })?.displayedActivity == "Last: Synthetic detail" {
                    verified = true
                    break
                }
            }
            XCTAssertTrue(verified)
            guard verified else { continue }
            armed = true
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            XCTAssertFalse(armed)
            XCTAssertNil(appendError)
            let task = try XCTUnwrap(snapshot.tasks.first { $0.id == first })
            XCTAssertEqual(task.startKey, "turn:fixture-turn")
            XCTAssertEqual(task.displayedActivity, expected)
            XCTAssertFalse(task.displayedActivity.contains("Private reasoning"))
            XCTAssertFalse(task.displayedActivity.contains("PRIVATE_"))
        }
    }

    func testUnindexedLongTurnKeepsVerifiedActivityDuringAppend() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let observedSince = Date().addingTimeInterval(-5)
        let file = try rollout(root, fileID: first)
        try appendLongTurnFiller(to: file, lines: 6)
        try append("agent_reasoning", to: file)
        var armed = false
        var appendError: Error?
        let reader = CodexTaskReader(codexHome: root, afterLongChunkReadForTests: { id, _ in
            guard id == self.first, armed else { return }
            armed = false
            do { try self.append("token_count", to: file) } catch { appendError = error }
        })
        defer { reader.waitForAmbiguousObservationForTests() }
        var verified = false
        for _ in 0..<32 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            if snapshot.tasks.first(where: { $0.id == first })?.displayedActivity == "Last: Synthetic detail" {
                verified = true
                break
            }
        }
        XCTAssertTrue(verified)
        guard verified else { return }
        armed = true
        let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
        XCTAssertFalse(armed)
        XCTAssertNil(appendError)
        let task = try XCTUnwrap(snapshot.tasks.first { $0.id == first })
        XCTAssertEqual(task.startKey, "turn:fixture-turn")
        XCTAssertEqual(task.displayedActivity, "Last: Synthetic detail")
    }

    func testLongTurnKeepsActivityWhileEveryChunkReceivesCompleteAppend() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        try appendLongTurnFiller(to: file, lines: 80)
        try append("agent_reasoning", to: file)
        var armed = false
        var appendCount = 0
        var appendError: Error?
        let reader = CodexTaskReader(codexHome: root, afterLongChunkReadForTests: { id, _ in
            guard id == self.first, armed else { return }
            do {
                try self.append("token_count", to: file)
                appendCount += 1
            } catch { appendError = error }
        })
        defer { reader.waitForAmbiguousObservationForTests() }
        var verified = false
        for _ in 0..<32 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            if snapshot.tasks.first(where: { $0.id == first })?.displayedActivity == "Last: Synthetic detail" {
                verified = true
                break
            }
        }
        XCTAssertTrue(verified)
        guard verified else { return }
        armed = true
        for _ in 0..<5 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            let task = try XCTUnwrap(snapshot.tasks.first { $0.id == first })
            XCTAssertEqual(task.startKey, "turn:fixture-turn")
            XCTAssertEqual(task.displayedActivity, "Last: Synthetic detail")
        }
        armed = false
        XCTAssertNil(appendError)
        XCTAssertGreaterThan(appendCount, 5)
        try append("task_complete", to: file)
        var ended = false
        for _ in 0..<32 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            if snapshot.terminalIDs.contains(first) { ended = true; break }
        }
        XCTAssertTrue(ended)
    }

    func testLongTurnReadRejectsConcurrentBoundariesAndReplacement() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        for scenario in ["terminal", "new-turn", "partial", "replacement", "unsafe"] {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let observedSince = Date().addingTimeInterval(-5)
            try index(root, id: first)
            let file = try rollout(root, fileID: first, source: "cli")
            try appendLongTurnFiller(to: file, lines: 80)
            try append("agent_reasoning", to: file)

            var armed = false
            var mutationError: Error?
            let reader = CodexTaskReader(codexHome: root, afterLongChunkReadForTests: { id, _ in
                guard id == self.first, armed else { return }
                armed = false
                do {
                    switch scenario {
                    case "terminal":
                        try self.append("task_complete", to: file)
                    case "new-turn":
                        try self.append("task_complete", to: file)
                        try self.append("task_started", to: file, turn: "new-turn")
                    case "partial":
                        let handle = try FileHandle(forWritingTo: file)
                        defer { try? handle.close() }
                        try handle.seekToEnd()
                        try handle.write(contentsOf: Data("{\"type\":\"event_msg\",\"payload\":".utf8))
                    case "replacement":
                        let parked = root.appendingPathComponent("parked-synthetic-rollout")
                        try FileManager.default.moveItem(at: file, to: parked)
                        _ = try self.rollout(root, fileID: self.first, source: "cli")
                    default:
                        let row: [String: Any] = ["type": "event_msg", "payload": [
                            "type": "agent_reasoning", "turn_id": "fixture-turn",
                            "text": "**api_key=PRIVATE_SYNTHETIC_SECRET**"]]
                        var data = try JSONSerialization.data(withJSONObject: row)
                        data.append(0x0a)
                        let handle = try FileHandle(forWritingTo: file)
                        defer { try? handle.close() }
                        try handle.seekToEnd()
                        try handle.write(contentsOf: data)
                    }
                } catch { mutationError = error }
            })
            defer { reader.waitForAmbiguousObservationForTests() }
            var initial: MonitoredTask?
            for _ in 0..<32 {
                let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
                if let task = snapshot.tasks.first(where: { $0.id == first }),
                   task.displayedActivity == "Last: Synthetic detail" {
                    initial = task
                    break
                }
            }
            XCTAssertNotNil(initial, "The long turn must be verified before testing \(scenario)")
            guard initial != nil else { continue }

            armed = true
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
            XCTAssertFalse(armed, "The \(scenario) change must occur during the long-turn read")
            XCTAssertNil(mutationError)
            let visible = snapshot.tasks.first { $0.id == first }?.displayedActivity ?? ""
            XCTAssertFalse(visible.contains("Synthetic detail"), "The \(scenario) change exposed old activity")
            XCTAssertFalse(visible.contains("PRIVATE_SYNTHETIC_SECRET"))
            if scenario == "new-turn" { XCTAssertFalse(snapshot.terminalIDs.contains(first)) }

            if scenario == "partial" {
                let handle = try FileHandle(forWritingTo: file)
                try handle.seekToEnd()
                try handle.write(contentsOf: Data("{\"type\":\"token_count\"}}\n".utf8))
                try handle.close()
            }
            var recovered = false
            for _ in 0..<32 {
                let next = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
                let task = next.tasks.first { $0.id == first }
                if scenario == "terminal", next.terminalIDs.contains(first) { recovered = true; break }
                if scenario == "new-turn", task?.startKey == "turn:new-turn" {
                    XCTAssertFalse(next.terminalIDs.contains(first))
                    XCTAssertFalse(task?.displayedActivity.contains("Synthetic detail") == true)
                    recovered = true
                    break
                }
                if scenario == "partial", task?.displayedActivity == "Last: Synthetic detail" {
                    recovered = true
                    break
                }
                if scenario == "replacement", let task {
                    XCTAssertFalse(task.displayedActivity.contains("Synthetic detail"))
                    recovered = true
                    break
                }
                if scenario == "unsafe", let task {
                    XCTAssertFalse(task.displayedActivity.contains("PRIVATE_SYNTHETIC_SECRET"))
                    XCTAssertFalse(task.displayedActivity.contains("Synthetic detail"))
                    recovered = true
                    break
                }
            }
            XCTAssertTrue(recovered, "The \(scenario) source did not settle safely")
        }
    }

    func testGrowingLongTurnMakesProgressAndUsesNewTurn() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        try appendLongTurnFiller(to: file, lines: 80)
        try append("agent_reasoning", to: file)
        let reader = CodexTaskReader(codexHome: root)
        _ = try reader.readSnapshot(observedSince: observedSince)
        for _ in 0..<20 {
            try append("agent_reasoning", to: file)
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            if let task = snapshot.tasks.first(where: { $0.id == first }), task.lastKnownActivity == "Synthetic detail" {
                try append("task_complete", to: file)
                try append("task_started", to: file, turn: "new-turn")
                try append("agent_reasoning", to: file, turn: "new-turn")
                let next = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [first])
                XCTAssertEqual(next.tasks.first(where: { $0.id == first })?.startKey, "turn:new-turn")
                XCTAssertFalse(next.terminalIDs.contains(first))
                return
            }
        }
        XCTFail("The bounded scan did not catch up with ordinary appends")
    }

    func testNewLongTurnDuringRecoveryCannotRevivePreviousTurn() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        try appendLongTurnFiller(to: file, lines: 80)
        try append("agent_reasoning", to: file)
        let reader = CodexTaskReader(codexHome: root)
        XCTAssertFalse(try reader.readSnapshot(observedSince: observedSince).tasks.contains { $0.id == first })
        try append("task_complete", to: file)
        try append("task_started", to: file, turn: "new-turn")
        try appendLongTurnFiller(to: file, lines: 65)
        try append("agent_reasoning", to: file, turn: "new-turn")
        var found: MonitoredTask?
        for _ in 0..<32 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            if let task = snapshot.tasks.first(where: { $0.id == first }) {
                XCTAssertEqual(task.startKey, "turn:new-turn")
                found = task
                break
            }
        }
        XCTAssertEqual(found?.lastKnownActivity, "Synthetic detail")
    }

    func testLongTurnMiddleRewriteCannotPublishStaleActiveState() throws {
        let root = try makeRoot()
        let observedSince = Date().addingTimeInterval(-5)
        try index(root, id: first)
        let file = try rollout(root, fileID: first, source: "cli")
        try appendLongTurnFiller(to: file, lines: 5)
        let handle = try FileHandle(forWritingTo: file)
        let markerOffset = try handle.seekToEnd()
        try handle.close()
        try append("turn_started", to: file)
        try appendLongTurnFiller(to: file, lines: 75)
        try append("agent_reasoning", to: file)
        let reader = CodexTaskReader(codexHome: root)
        XCTAssertFalse(try reader.readSnapshot(observedSince: observedSince).tasks.contains { $0.id == first })
        XCTAssertFalse(try reader.readSnapshot(observedSince: observedSince).tasks.contains { $0.id == first })
        let update = try FileHandle(forUpdating: file)
        try update.seek(toOffset: markerOffset)
        let marker = try XCTUnwrap(try update.read(upToCount: 1_024))
        let text = String(decoding: marker, as: UTF8.self)
        let range = try XCTUnwrap(text.range(of: "turn_started"))
        let offset = UInt64(text[..<range.lowerBound].utf8.count)
        try update.seek(toOffset: markerOffset + offset)
        try update.write(contentsOf: Data("turn_aborted".utf8))
        try update.close()
        // A simultaneous append keeps the file growing, so checking only the
        // old end-of-file anchor would not catch this in-place rewrite.
        try append("agent_reasoning", to: file)
        var ended = false
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            XCTAssertFalse(snapshot.tasks.contains { $0.id == first && $0.isActive })
            if snapshot.terminalIDs.contains(first) { ended = true; break }
        }
        XCTAssertTrue(ended)
    }

    func testLongTurnReadBudgetsDoNotStarveUnindexedTask() throws {
        let root = try makeRoot()
        let third = "019127f4-35ae-7c73-9e72-a10123456781"
        let observedSince = Date().addingTimeInterval(-5)
        try indexRows(root, [(first, "First indexed"), (second, "Second indexed")])
        for id in [first, second] {
            let file = try rollout(root, fileID: id, source: "cli")
            try appendLongTurnFiller(to: file, lines: 80)
            try append("agent_reasoning", to: file)
        }
        let extraFile = try rollout(root, fileID: third)
        try appendLongTurnFiller(to: extraFile, lines: 6)
        try append("agent_reasoning", to: extraFile)
        var bytes: [String: Int] = [:]
        let reader = CodexTaskReader(codexHome: root, afterLongChunkReadForTests: { id, count in
            bytes[id, default: 0] += count
        })
        var visited = Set<String>()
        for _ in 0..<12 {
            bytes.removeAll()
            _ = try reader.readSnapshot(observedSince: observedSince)
            XCTAssertLessThanOrEqual(bytes.values.reduce(0, +), 16_777_216)
            XCTAssertTrue(bytes.values.allSatisfy { $0 <= 4_194_304 })
            visited.formUnion(bytes.keys)
            if visited == Set([first, second, third]) { break }
        }
        XCTAssertEqual(visited, Set([first, second, third]))
    }

    func testLongUnindexedAssistantStaysInsideParentTask() throws {
        let root = try makeRoot()
        try indexRows(root, [(first, "Parent task")])
        _ = try rollout(root, fileID: first, source: "cli")
        try subagentRollout(root, id: second, parent: first)
        let child = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        try appendLongTurnFiller(to: child, lines: 6)
        try append("agent_reasoning", to: child)
        let reader = CodexTaskReader(codexHome: root)
        defer { reader.waitForAmbiguousObservationForTests() }
        var snapshot = try reader.readSnapshot()
        for _ in 0..<20 {
            if snapshot.verifiedAgentIdentities[second] != nil,
               snapshot.verifiedAgentIdentities[first]?.isRoot == true,
               snapshot.tasks.contains(where: { $0.id == second && $0.lastKnownActivity == "Synthetic detail" }) { break }
            reader.waitForAmbiguousObservationForTests()
            snapshot = try reader.readSnapshot()
        }
        let rootProof = try XCTUnwrap(snapshot.verifiedAgentIdentities[first], "The root identity must be confirmed before grouping")
        let childProof = try XCTUnwrap(snapshot.verifiedAgentIdentities[second], "The child identity must be confirmed before grouping")
        XCTAssertTrue(rootProof.isRoot)
        XCTAssertEqual(childProof.parentID, first)
        XCTAssertEqual(childProof.nickname, "Sparrow")
        var retention = CodexAgentRetention()
        let groups = retention.observe(tasks: snapshot.tasks, identities: snapshot.verifiedAgentIdentities)
        let projection = CodexTaskGrouping.makeRetainedProjection(snapshot.tasks, groups: groups.groups,
                                                                  titles: snapshot.subagentTitles,
                                                                  verifiedChildren: snapshot.verifiedAgentIdentities)
        let task = try XCTUnwrap(projection.tasks.first { $0.id == first })
        XCTAssertEqual(projection.tasks.count, 1)
        XCTAssertEqual(task.title, "Parent task")
        XCTAssertEqual(task.codexAgents?.first?.title, "Sparrow")
        XCTAssertEqual(task.codexAgents?.first?.activity, "Synthetic detail")
    }

    @MainActor
    func testLongUnindexedAssistantTaskStoreDuringDelayedProof() throws {
        let root = try makeRoot()
        let gate = ChildMetadataGate()
        let childID = second
        let reader = CodexTaskReader(codexHome: root, beforeSubagentMetadataLoadForTests: { candidate in
            gate.pause(candidate, target: childID)
        })
        defer {
            gate.release.signal()
            reader.waitForAmbiguousObservationForTests()
        }
        let store = TaskStore(codexReader: reader,
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("unused")),
                              previewTasks: [])
        Thread.sleep(forTimeInterval: 0.02)
        try indexRows(root, [(first, "Parent task"), (revision, "Independent chat")])
        _ = try rollout(root, fileID: first, source: "cli")
        _ = try rollout(root, fileID: revision, source: "cli")
        try subagentRollout(root, id: second, parent: first)
        let child = root.appendingPathComponent("sessions/2026/11/16").appendingPathComponent(rolloutName(second))
        try appendLongTurnFiller(to: child, lines: 6)
        try append("agent_reasoning", to: child)
        store.refresh()
        waitForCodexRead(store)
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 5), .success)
        XCTAssertTrue(gate.isWaiting)
        XCTAssertFalse(gate.didTimeOut)
        var early = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        for _ in 0..<8 where early.verifiedAgentIdentities[second] == nil || !early.tasks.contains(where: { $0.id == second }) {
            early = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        }
        XCTAssertEqual(early.verifiedAgentIdentities[second]?.parentID, first)
        XCTAssertNil(early.verifiedAgentIdentities[first], "The root proof must still be delayed")
        XCTAssertTrue(early.tasks.contains { $0.id == second }, "The long child must be present in the source snapshot")
        store.refresh()
        waitForCodexRead(store)
        XCTAssertEqual(store.tasks.filter { $0.id == first }.count, 1)
        XCTAssertTrue(store.tasks.contains { $0.id == revision })
        XCTAssertFalse(store.tasks.contains { $0.id == second }, "A verified child must not be shown as another task")
        XCTAssertFalse(store.compactTasks.contains { $0.id == second })
        XCTAssertTrue(gate.isWaiting)
        XCTAssertFalse(gate.didTimeOut)
        gate.release.signal()
        reader.waitForAmbiguousObservationForTests()
        var grouped = false
        for _ in 0..<24 {
            store.refresh()
            waitForCodexRead(store)
            reader.waitForAmbiguousObservationForTests()
            if let parent = store.tasks.first(where: { $0.id == first }),
               parent.codexAgentCount == 1,
               parent.codexAgents?.first(where: { $0.id == second })?.activity == "Synthetic detail" {
                grouped = true
                break
            }
        }
        XCTAssertTrue(grouped, "The complete chain must attach the long child and its current action")
        XCTAssertFalse(gate.didTimeOut)
        XCTAssertEqual(store.tasks.count, 2)
        XCTAssertTrue(store.tasks.contains { $0.id == revision })
        XCTAssertFalse(store.tasks.contains { $0.id == second })
        XCTAssertFalse(store.compactTasks.contains { $0.id == second })
        let parent = try XCTUnwrap(store.tasks.first { $0.id == first })
        XCTAssertEqual(parent.title, "Parent task")
        XCTAssertEqual(parent.codexAgents?.first(where: { $0.id == second })?.title, "Sparrow")
        XCTAssertEqual(parent.codexAgents?.first(where: { $0.id == second })?.activity, "Synthetic detail")
    }

    func testLongUnindexedHistoryWithoutVisibleStartDoesNotEndPreviousTask() throws {
        let root = try makeRoot()
        let file = try rollout(root, fileID: first)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        let filler = Data((String(repeating: "x", count: 300_000) + "\n").utf8)
        try handle.write(contentsOf: filler)
        try handle.close()
        try append("task_complete", to: file)
        let snapshot = try CodexTaskReader(codexHome: root)
            .readSnapshot(observedSince: Date().addingTimeInterval(-60), previouslyObserved: [first])
        XCTAssertTrue(snapshot.isPartial)
        XCTAssertFalse(snapshot.terminalIDs.contains(first))
    }

    func testPartialHistoryDoesNotAssertUnindexedCompletion() throws {
        let root = try makeRoot()
        let old = root.appendingPathComponent("sessions/2001/01/01", isDirectory: true)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        for _ in 0..<300 {
            let file = old.appendingPathComponent("rollout-2001-01-01T00-00-00-\(UUID().uuidString.lowercased()).jsonl")
            try writeFixture(Data(), to: file)
        }
        let original = try rollout(root, fileID: first)
        try append("task_complete", to: original)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.dateComponents([.year, .month, .day], from: Date())
        let recent = root.appendingPathComponent(String(format: "sessions/%04d/%02d/%02d",
            try XCTUnwrap(date.year), try XCTUnwrap(date.month), try XCTUnwrap(date.day)), isDirectory: true)
        try FileManager.default.createDirectory(at: recent, withIntermediateDirectories: true)
        let destination = recent.appendingPathComponent(original.lastPathComponent)
        if destination.standardizedFileURL != original.standardizedFileURL {
            try FileManager.default.moveItem(at: original, to: destination)
        }
        let snapshot = try CodexTaskReader(codexHome: root)
            .readSnapshot(observedSince: Date().addingTimeInterval(-60), previouslyObserved: [first])
        XCTAssertTrue(snapshot.isPartial)
        XCTAssertFalse(snapshot.terminalIDs.contains(first))
    }

    func testUnindexedKnownPlanDoesNotShowCertainProgress() throws {
        let root = try makeRoot()
        let file = try rollout(root, fileID: first)
        let plan = #"{"plan":[{"step":"Synthetic step","status":"in_progress"}]}"#
        let event: [String: Any] = ["type": "response_item", "payload":
            ["type": "function_call", "name": "update_plan", "arguments": plan]]
        var data = try JSONSerialization.data(withJSONObject: event)
        data.append(0x0a)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
        try handle.close()
        let task = try XCTUnwrap(CodexTaskReader(codexHome: root).readSnapshot().tasks.first)
        XCTAssertEqual(task.steps.map(\.title), ["Synthetic step"])
        XCTAssertTrue(task.isUnconfirmed)
        XCTAssertNil(task.progress)
        XCTAssertNil(task.progressLabel)
        XCTAssertNotNil(task.planStatusNote)
    }

    func testEarlierExecWithWriterFileAppearsUnconfirmedAfterMonitorStarts() throws {
        let root = try makeRoot()
        _ = try rollout(root, fileID: first)
        let locks = root.appendingPathComponent("thread-writer-locks", isDirectory: true)
        try FileManager.default.createDirectory(at: locks, withIntermediateDirectories: false)
        try writeFixture(Data(), to: locks.appendingPathComponent(first + ".lock"))
        let observedSince = Date().addingTimeInterval(60)
        let snapshot = try CodexTaskReader(codexHome: root)
            .readSnapshot(now: observedSince.addingTimeInterval(1), observedSince: observedSince)
        let task = try XCTUnwrap(snapshot.tasks.first { $0.id == first })
        XCTAssertTrue(task.isUnconfirmed)
        XCTAssertFalse(task.isActive)
        XCTAssertNil(task.progressLabel)
    }

    func testEarlierExecWithoutWriterFileIsNotShownAsActive() throws {
        let root = try makeRoot()
        _ = try rollout(root, fileID: first)
        let observedSince = Date().addingTimeInterval(60)
        let snapshot = try CodexTaskReader(codexHome: root)
            .readSnapshot(now: observedSince.addingTimeInterval(1), observedSince: observedSince)
        XCTAssertFalse(snapshot.tasks.contains { $0.id == first })
    }

    func testWriterLockSymlinkIsNotTreatedAsEvidence() throws {
        let root = try makeRoot()
        _ = try rollout(root, fileID: first)
        let locks = root.appendingPathComponent("thread-writer-locks", isDirectory: true)
        try FileManager.default.createDirectory(at: locks, withIntermediateDirectories: false)
        let target = root.appendingPathComponent("synthetic-target")
        try writeFixture(Data(), to: target)
        try FileManager.default.createSymbolicLink(at: locks.appendingPathComponent(first + ".lock"), withDestinationURL: target)
        let observedSince = Date().addingTimeInterval(60)
        let snapshot = try CodexTaskReader(codexHome: root)
            .readSnapshot(now: observedSince.addingTimeInterval(1), observedSince: observedSince)
        XCTAssertFalse(snapshot.tasks.contains { $0.id == first })
        XCTAssertTrue(snapshot.isPartial)
    }

    func testTodayDirectoryOverBudgetEventuallyReachesLaterFile() throws {
        let root = try makeRoot()
        let sessions = root.appendingPathComponent("sessions", isDirectory: true)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.dateComponents([.year, .month, .day], from: Date())
        let today = root.appendingPathComponent(String(format: "sessions/%04d/%02d/%02d",
            try XCTUnwrap(date.year), try XCTUnwrap(date.month), try XCTUnwrap(date.day)), isDirectory: true)
        try FileManager.default.createDirectory(at: today, withIntermediateDirectories: true)
        var candidates: [String: String] = [:]
        for _ in 0..<600 {
            let id = UUID().uuidString.lowercased()
            let path = today.appendingPathComponent("rollout-2026-11-16T15-31-00-\(id).jsonl")
            try writeFixture(Data(), to: path)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: path.path)
            candidates[path.standardizedFileURL.path] = id
        }
        func firstPage(_ directory: URL) throws -> Set<String> {
            guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil,
                                                                   options: [.skipsHiddenFiles]) else {
                throw CocoaError(.fileReadNoSuchFile)
            }
            var paths: Set<String> = []
            for _ in 0..<256 {
                guard let value = enumerator.nextObject() as? URL else { break }
                paths.insert(value.standardizedFileURL.path)
            }
            return paths
        }
        let initiallyScanned = try firstPage(today).union(firstPage(sessions))
        let chosen = try XCTUnwrap(candidates.first { !initiallyScanned.contains($0.key) })
        let target = URL(fileURLWithPath: chosen.key)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = formatter.string(from: Date())
        let rows: [[String: Any]] = [
            ["timestamp": timestamp, "type": "session_meta", "payload": ["id": chosen.value, "source": "exec"]],
            ["timestamp": timestamp, "type": "event_msg", "payload": ["type": "task_started", "turn_id": "fixture-turn"]]
        ]
        var bytes = Data()
        for row in rows {
            bytes.append(try JSONSerialization.data(withJSONObject: row))
            bytes.append(0x0a)
        }
        let handle = try FileHandle(forWritingTo: target)
        try handle.write(contentsOf: bytes)
        try handle.close()
        let reader = CodexTaskReader(codexHome: root)
        let observedSince = Date().addingTimeInterval(-60)
        var found = false
        for round in 0..<12 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince)
            XCTAssertTrue(snapshot.isPartial)
            if round == 0 { XCTAssertFalse(snapshot.tasks.contains { $0.id == chosen.value }) }
            if let task = snapshot.tasks.first(where: { $0.id == chosen.value }) {
                XCTAssertTrue(task.isUnconfirmed)
                XCTAssertFalse(task.isActive)
                found = true
                break
            }
        }
        XCTAssertTrue(found)
    }

    func testObservedExecFinishesAfterPagedHistoryVerification() throws {
        let root = try makeRoot()
        let old = root.appendingPathComponent("sessions/2001/01/01", isDirectory: true)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        for _ in 0..<300 {
            let path = old.appendingPathComponent("rollout-2001-01-01T00-00-00-\(UUID().uuidString.lowercased()).jsonl")
            try writeFixture(Data(), to: path)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: path.path)
        }
        let original = try rollout(root, fileID: first)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.dateComponents([.year, .month, .day], from: Date())
        let today = root.appendingPathComponent(String(format: "sessions/%04d/%02d/%02d",
            try XCTUnwrap(date.year), try XCTUnwrap(date.month), try XCTUnwrap(date.day)), isDirectory: true)
        try FileManager.default.createDirectory(at: today, withIntermediateDirectories: true)
        let file = today.appendingPathComponent(original.lastPathComponent)
        if file.standardizedFileURL != original.standardizedFileURL { try FileManager.default.moveItem(at: original, to: file) }
        let reader = CodexTaskReader(codexHome: root)
        let since = Date().addingTimeInterval(-60)
        let before = try reader.readSnapshot(observedSince: since)
        XCTAssertTrue(try XCTUnwrap(before.tasks.first { $0.id == first }).isUnconfirmed)
        try append("task_complete", to: file)
        var finished = false
        for _ in 0..<12 {
            let after = try reader.readSnapshot(observedSince: since, previouslyObserved: [first])
            if after.terminalIDs.contains(first) {
                let merged = TaskSnapshotMerger.merge(previous: before.tasks, current: after.tasks, terminalIDs: after.terminalIDs)
                XCTAssertFalse(merged.contains { $0.id == first })
                finished = true
                break
            }
        }
        XCTAssertTrue(finished)
    }

    func testCachedUniquePathDoesNotConfirmTerminalDuringNextIncompleteSweep() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let old = root.appendingPathComponent("sessions/2001/01/01", isDirectory: true)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        for _ in 0..<320 {
            let path = old.appendingPathComponent("rollout-2001-01-01T00-00-00-\(UUID().uuidString.lowercased()).jsonl")
            try writeFixture(Data(), to: path)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: path.path)
        }
        let original = try rollout(root, fileID: first)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.dateComponents([.year, .month, .day], from: Date())
        let today = root.appendingPathComponent(String(format: "sessions/%04d/%02d/%02d",
            try XCTUnwrap(date.year), try XCTUnwrap(date.month), try XCTUnwrap(date.day)), isDirectory: true)
        try FileManager.default.createDirectory(at: today, withIntermediateDirectories: true)
        let file = today.appendingPathComponent(original.lastPathComponent)
        if file.standardizedFileURL != original.standardizedFileURL { try FileManager.default.moveItem(at: original, to: file) }
        let reader = CodexTaskReader(codexHome: root)
        defer { reader.waitForAmbiguousObservationForTests() }
        let before = try reader.readSnapshot()
        XCTAssertTrue(before.tasks.contains { $0.id == first })
        var completed = 0
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(previouslyObserved: [first])
            if snapshot.didCompleteUnindexedSweep { completed += 1 }
            if completed == 2 { break }
        }
        XCTAssertEqual(completed, 2)
        guard completed == 2 else { return }
        try append("task_complete", to: file)
        let incomplete = try reader.readSnapshot(previouslyObserved: [first])
        XCTAssertFalse(incomplete.didCompleteUnindexedSweep)
        XCTAssertFalse(incomplete.terminalIDs.contains(first))
        let retained = TaskSnapshotMerger.merge(previous: before.tasks, current: incomplete.tasks, terminalIDs: incomplete.terminalIDs)
        XCTAssertTrue(retained.contains { $0.id == first && $0.isUnconfirmed })
        var ended = false
        for _ in 0..<20 {
            let snapshot = try reader.readSnapshot(previouslyObserved: [first])
            if snapshot.terminalIDs.contains(first) {
                XCTAssertTrue(snapshot.didCompleteUnindexedSweep)
                ended = true
                break
            }
        }
        XCTAssertTrue(ended)
        reader.waitForAmbiguousObservationForTests()
    }

    func testPagedHistoryDuplicatePreventsFalseCompletion() throws {
        let root = try makeRoot()
        let old = root.appendingPathComponent("sessions/2001/01/01", isDirectory: true)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        for _ in 0..<300 {
            let path = old.appendingPathComponent("rollout-2001-01-01T00-00-00-\(UUID().uuidString.lowercased()).jsonl")
            try writeFixture(Data(), to: path)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: path.path)
        }
        let original = try rollout(root, fileID: first)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.dateComponents([.year, .month, .day], from: Date())
        let today = root.appendingPathComponent(String(format: "sessions/%04d/%02d/%02d",
            try XCTUnwrap(date.year), try XCTUnwrap(date.month), try XCTUnwrap(date.day)), isDirectory: true)
        try FileManager.default.createDirectory(at: today, withIntermediateDirectories: true)
        let file = today.appendingPathComponent(original.lastPathComponent)
        if file.standardizedFileURL != original.standardizedFileURL { try FileManager.default.moveItem(at: original, to: file) }
        let reader = CodexTaskReader(codexHome: root)
        let since = Date().addingTimeInterval(-60)
        let before = try reader.readSnapshot(observedSince: since)
        XCTAssertTrue(try XCTUnwrap(before.tasks.first { $0.id == first }).isUnconfirmed)
        let duplicate = old.appendingPathComponent("rollout-2001-01-01T00-00-00-\(first)_\(revision).jsonl")
        try FileManager.default.copyItem(at: file, to: duplicate)
        try append("task_complete", to: file)
        for _ in 0..<12 {
            let after = try reader.readSnapshot(observedSince: since, previouslyObserved: [first])
            XCTAssertTrue(after.isPartial)
            XCTAssertFalse(after.terminalIDs.contains(first))
            let kept = TaskSnapshotMerger.merge(previous: before.tasks, current: after.tasks, terminalIDs: after.terminalIDs)
            XCTAssertTrue(kept.contains { $0.id == first && $0.isUnconfirmed })
        }
    }

    @MainActor
    func testBrokenIndexWithoutReadableExecStaysFullyUnavailable() throws {
        let root = try makeRoot()
        try writeFixture(Data(repeating: 0x78, count: 1_048_577), to: root.appendingPathComponent("session_index.jsonl"))
        let store = TaskStore(codexReader: CodexTaskReader(codexHome: root),
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("unused")),
                              journal: DiagnosticJournal(directory: root.appendingPathComponent("journal")))
        store.refresh()
        waitForCodexRead(store)
        XCTAssertTrue(store.unavailableSources.contains(.codex))
        XCTAssertFalse(store.codexPartiallyUnavailable)
    }

    func testPagedCompletionWaitsForWriterFileToDisappear() throws {
        let root = try makeRoot()
        let old = root.appendingPathComponent("sessions/2001/01/01", isDirectory: true)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        for _ in 0..<300 {
            let path = old.appendingPathComponent("rollout-2001-01-01T00-00-00-\(UUID().uuidString.lowercased()).jsonl")
            try writeFixture(Data(), to: path)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: path.path)
        }
        let original = try rollout(root, fileID: first)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.dateComponents([.year, .month, .day], from: Date())
        let today = root.appendingPathComponent(String(format: "sessions/%04d/%02d/%02d",
            try XCTUnwrap(date.year), try XCTUnwrap(date.month), try XCTUnwrap(date.day)), isDirectory: true)
        try FileManager.default.createDirectory(at: today, withIntermediateDirectories: true)
        let file = today.appendingPathComponent(original.lastPathComponent)
        if file.standardizedFileURL != original.standardizedFileURL { try FileManager.default.moveItem(at: original, to: file) }
        let locks = root.appendingPathComponent("thread-writer-locks", isDirectory: true)
        try FileManager.default.createDirectory(at: locks, withIntermediateDirectories: false)
        let marker = locks.appendingPathComponent(first + ".lock")
        try writeFixture(Data(), to: marker)
        let reader = CodexTaskReader(codexHome: root)
        let since = Date().addingTimeInterval(-60)
        let before = try reader.readSnapshot(observedSince: since)
        XCTAssertTrue(try XCTUnwrap(before.tasks.first { $0.id == first }).isUnconfirmed)
        try append("task_complete", to: file)
        for _ in 0..<8 {
            let after = try reader.readSnapshot(observedSince: since, previouslyObserved: [first])
            XCTAssertFalse(after.terminalIDs.contains(first))
            XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
        }
        try FileManager.default.removeItem(at: marker)
        var finished = false
        for _ in 0..<12 {
            let after = try reader.readSnapshot(observedSince: since, previouslyObserved: [first])
            if after.terminalIDs.contains(first) { finished = true; break }
        }
        XCTAssertTrue(finished)
    }
}
