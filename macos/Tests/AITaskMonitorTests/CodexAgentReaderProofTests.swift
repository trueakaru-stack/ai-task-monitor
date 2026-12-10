import Foundation
import Darwin
import XCTest
@testable import AITaskMonitor

final class CodexAgentReaderProofTests: XCTestCase {
    func testRevalidationDoesNotCombineChangedAgentEvidence() {
        let root = "019127f4-35ae-7c73-9e72-a10123456789"
        let child = "019127f4-35ae-7c73-9e72-a10123456780"
        let next = "019127f4-35ae-7c73-9e72-a10123456781"
        let rootProof = CodexVerifiedAgentIdentity(file: CodexFileIdentity(device: 1, inode: 1),
            headerDigest: Data(repeating: 1, count: 32), parentID: nil, isRoot: true)
        let childProof = CodexVerifiedAgentIdentity(file: CodexFileIdentity(device: 1, inode: 2),
            headerDigest: Data(repeating: 2, count: 32), parentID: root, isRoot: false)
        let changedProof = CodexVerifiedAgentIdentity(file: CodexFileIdentity(device: 1, inode: 2),
            headerDigest: Data(repeating: 3, count: 32), parentID: root, isRoot: false)
        let nextProof = CodexVerifiedAgentIdentity(file: CodexFileIdentity(device: 1, inode: 3),
            headerDigest: Data(repeating: 4, count: 32), parentID: root, isRoot: false)
        var earlier = CodexTaskSnapshot()
        earlier.verifiedAgentIdentities = [root: rootProof, child: childProof]
        var later = earlier
        later.verifiedAgentIdentities = [root: rootProof, child: changedProof, next: nextProof]
        XCTAssertTrue(earlier.agreesWith(later), "Task-state agreement must not silently merge different proof slices")
        let safe = later.revalidatingAgentEvidence(against: earlier)
        XCTAssertEqual(safe.verifiedAgentIdentities, [root: rootProof])
        XCTAssertTrue(safe.agentIdentityPartial)
        XCTAssertNil(safe.verifiedAgentIdentities[child])
        XCTAssertNil(safe.verifiedAgentIdentities[next])

        let unchanged = earlier.revalidatingAgentEvidence(against: earlier)
        XCTAssertEqual(unchanged.verifiedAgentIdentities, earlier.verifiedAgentIdentities)
        XCTAssertFalse(unchanged.agentIdentityPartial)
        later = earlier
        later.agentIdentityPartial = true
        XCTAssertTrue(later.revalidatingAgentEvidence(against: earlier).agentIdentityPartial)
        XCTAssertTrue(earlier.revalidatingAgentEvidence(against: later).agentIdentityPartial)
    }

    func testRevalidationDoesNotCombineChangedContinuityProofs() {
        let id = "20000000-0000-0000-0000-000000000001"
        let identity = CodexFileIdentity(device: 1, inode: 2)
        let digest = Data(repeating: 2, count: 32)
        func proof(_ version: Int64) -> CodexAppendFingerprintCache.Proof {
            let stamp = CodexAppendFingerprintCache.Stamp(path: "/synthetic/agent.jsonl", file: identity,
                size: 2, modifiedSeconds: version, modifiedNanoseconds: 0,
                changedSeconds: version, changedNanoseconds: 0, headerDigest: digest)
            return CodexAppendFingerprintCache.Proof(stamp: stamp, file: identity, headerDigest: digest,
                precedingStartKey: "turn:A", currentStartKey: "turn:B", currentIsTerminal: true)
        }
        var first = CodexTaskSnapshot()
        first.verifiedAppendProofs[id] = proof(1)
        var second = first
        XCTAssertEqual(second.revalidatingAgentEvidence(against: first).verifiedAppendProofs[id], proof(1))
        second.verifiedAppendProofs[id] = proof(2)
        XCTAssertTrue(first.agreesWith(second))
        XCTAssertNil(second.revalidatingAgentEvidence(against: first).verifiedAppendProofs[id])
        second.verifiedAppendProofs.removeAll()
        XCTAssertNil(second.revalidatingAgentEvidence(against: first).verifiedAppendProofs[id])
    }

    private let rootID = "10000000-0000-0000-0000-000000000001"

    private final class MetadataGate {
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        private let lock = NSLock()
        private var armed = false
        private var blocked = false
        private var waiting = false
        private var timedOut = false
        func arm() { lock.lock(); armed = true; lock.unlock() }
        var isWaiting: Bool { lock.lock(); defer { lock.unlock() }; return waiting }
        var didTimeOut: Bool { lock.lock(); defer { lock.unlock() }; return timedOut }
        func pause(_ id: String, target: String) {
            lock.lock()
            let shouldWait = armed && !blocked && id == target
            if shouldWait { blocked = true; waiting = true }
            lock.unlock()
            guard shouldWait else { return }
            entered.signal()
            let result = release.wait(timeout: .now() + 20)
            lock.lock(); waiting = false; timedOut = result == .timedOut; lock.unlock()
        }
    }

    private final class RootProofProbe {
        private let lock = NSLock()
        private var found = false
        func observe(_ snapshot: CodexTaskSnapshot, id: String) {
            guard snapshot.verifiedAgentIdentities[id]?.isRoot == true else { return }
            lock.lock(); found = true; lock.unlock()
        }
        var hasRoot: Bool { lock.lock(); defer { lock.unlock() }; return found }
    }

    private final class RevalidationGate {
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        private let lock = NSLock()
        private var armed = false
        private var selections: [Set<String>] = []
        private var verified: [[String: CodexVerifiedAgentIdentity]] = []
        func arm() { lock.lock(); armed = true; selections = []; verified = []; lock.unlock() }
        func observe(_ snapshot: CodexTaskSnapshot) {
            lock.lock()
            let shouldRecord = armed
            if shouldRecord {
                selections.append(snapshot.selectedAgentProofIDs)
                verified.append(snapshot.verifiedAgentIdentities)
            }
            let shouldWait = shouldRecord && selections.count == 1
            lock.unlock()
            if shouldWait { entered.signal(); _ = release.wait(timeout: .now() + 12) }
        }
        var recorded: [Set<String>] { lock.lock(); defer { lock.unlock() }; return selections }
        var verifiedProofs: [[String: CodexVerifiedAgentIdentity]] { lock.lock(); defer { lock.unlock() }; return verified }
    }

    private final class Mutation {
        private let lock = NSLock()
        private var action: (() throws -> Void)?
        private(set) var performed = false
        private(set) var failure: Error?
        func schedule(_ action: @escaping () throws -> Void) {
            lock.lock(); self.action = action; lock.unlock()
        }
        func run() {
            lock.lock(); let next = action; action = nil; lock.unlock()
            guard let next else { return }
            do { try next(); lock.lock(); performed = true; lock.unlock() }
            catch { lock.lock(); performed = true; failure = error; lock.unlock() }
        }
        func result() -> (Bool, Error?) { lock.lock(); defer { lock.unlock() }; return (performed, failure) }
    }

    private final class ColdReadCounter {
        private let lock = NSLock()
        private var total = 0
        func add(_ amount: Int) { lock.lock(); total += amount; lock.unlock() }
        func reset() { lock.lock(); total = 0; lock.unlock() }
        var bytes: Int { lock.lock(); defer { lock.unlock() }; return total }
    }

    private final class ColdProgressTracker {
        private let lock = NSLock()
        private var offsets: [String: UInt64] = [:]
        private var resets: Set<String> = []
        func record(_ id: String, _ offset: UInt64) {
            lock.lock(); defer { lock.unlock() }
            if let previous = offsets[id], offset > 0 && offset <= previous { resets.insert(id) }
            offsets[id] = max(offsets[id] ?? 0, offset)
        }
        func offset(_ id: String) -> UInt64 { lock.lock(); defer { lock.unlock() }; return offsets[id] ?? 0 }
        var resetIDs: Set<String> { lock.lock(); defer { lock.unlock() }; return resets }
    }

    private func childID(_ index: Int) -> String {
        String(format: "20000000-0000-0000-0000-%012d", index)
    }

    private func rollout(_ directory: URL, id: String, parent: String?, suffix: String = "01",
                         startOffset: TimeInterval = 0) throws -> URL {
        let folder = directory.appendingPathComponent("sessions/2026/11/24", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("rollout-2026-11-24T00-00-\(suffix)-\(id).jsonl")
        let payload: [String: Any]
        if let parent {
            let path = "/root/child"
            payload = ["id": id, "thread_source": "subagent", "parent_thread_id": parent, "agent_path": path,
                       "source": ["subagent": ["thread_spawn": ["parent_thread_id": parent, "agent_path": path]]]]
        } else {
            payload = ["id": id, "thread_source": "user", "source": "cli", "agent_path": "/root"]
        }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let started: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(startOffset)), "type": "event_msg",
                                      "payload": ["type": "task_started", "turn_id": "synthetic-turn"]]
        var data = try JSONSerialization.data(withJSONObject: ["type": "session_meta", "payload": payload], options: [.sortedKeys])
        data.append(10)
        data.append(try JSONSerialization.data(withJSONObject: started, options: [.sortedKeys]))
        data.append(10)
        try data.write(to: file)
        return file
    }

    private func fixture(children: Int, rootStartOffset: TimeInterval = 0) throws -> (URL, [String], [String: URL]) {
        let root = try codexSyntheticDirectory(prefix: "aitm-agent-proof-")
        let ids = (0..<children).map(childID)
        var files: [String: URL] = [:]
        files[rootID] = try rollout(root, id: rootID, parent: nil, startOffset: rootStartOffset)
        for id in ids { files[id] = try rollout(root, id: id, parent: rootID) }
        var index = Data()
        for id in [rootID] + ids {
            index.append(try JSONSerialization.data(withJSONObject: ["id": id, "thread_name": "Synthetic task"], options: [.sortedKeys]))
            index.append(10)
        }
        try index.write(to: root.appendingPathComponent("session_index.jsonl"))
        return (root, ids, files)
    }

    private func appendLongSyntheticActivity(to file: URL, repetitions: Int = 300) throws {
        let record: [String: Any] = ["type": "response_item",
                                     "payload": ["type": "message", "content": String(repeating: "x", count: 1024)]]
        var line = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        line.append(10)
        var data = Data()
        for _ in 0..<repetitions { data.append(line) }
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd(); try handle.write(contentsOf: data); try handle.close()
        XCTAssertGreaterThan(data.count, 262_144)
    }

    private func awaitProof(_ reader: CodexTaskReader, id: String) throws -> CodexTaskSnapshot {
        var latest = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        for _ in 0..<30 {
            if latest.verifiedAgentIdentities[id] != nil && latest.verifiedAgentIdentities[rootID] != nil { return latest }
            reader.waitForAmbiguousObservationForTests()
            latest = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        }
        XCTFail("The synthetic complete chain was never verified")
        return latest
    }

    @MainActor
    func testColdChildIsNotPresentedAsAChatBeforeMetadataWorkerReturns() throws {
        let (root, ids, _) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = try XCTUnwrap(ids.first)
        let neighborID = "30000000-0000-0000-0000-000000000001"
        _ = try rollout(root, id: neighborID, parent: nil, suffix: "03")
        var index = Data()
        for (session, title) in [(rootID, "Primary chat"), (id, ""), (neighborID, "")] {
            index.append(try JSONSerialization.data(withJSONObject: ["id": session, "thread_name": title], options: [.sortedKeys]))
            index.append(10)
        }
        try index.write(to: root.appendingPathComponent("session_index.jsonl"))
        let gate = MetadataGate()
        gate.arm()
        let reader = CodexTaskReader(codexHome: root, beforeSubagentMetadataLoadForTests: { candidate in
            gate.pause(candidate, target: id)
        })
        defer {
            gate.release.signal()
            reader.waitForAmbiguousObservationForTests()
        }
        let snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 5), .success, "The synthetic metadata worker must be paused")
        let store = TaskStore(previewTasks: [])
        store.testSeedCodexTasks(snapshot.tasks)
        store.testSetCompactSnapshot(snapshot)
        store.testRefreshDisplayState()
        XCTAssertTrue(store.tasks.contains { $0.id == rootID })
        XCTAssertTrue(store.tasks.contains { $0.id == neighborID }, "An unrelated untitled root must stay visible")
        XCTAssertTrue(store.compactTasks.contains { $0.id == rootID })
        XCTAssertTrue(store.compactTasks.contains { $0.id == neighborID })
        XCTAssertFalse(store.tasks.contains { $0.id == id }, "A pending child must not become a separate chat")
        XCTAssertFalse(store.compactTasks.contains { $0.id == id }, "Compact mode must not offer the generic child card")
        gate.release.signal()
        reader.waitForAmbiguousObservationForTests()
        let linked = try awaitProof(reader, id: id)
        var retention = CodexAgentRetention()
        let grouped = retention.observe(tasks: linked.tasks, identities: linked.verifiedAgentIdentities,
                                        sourcePartial: linked.agentIdentityPartial)
        let projection = CodexTaskGrouping.makeRetainedProjection(linked.tasks, groups: grouped.groups,
            titles: linked.subagentTitles, verifiedChildren: linked.verifiedAgentIdentities)
        XCTAssertEqual(projection.tasks.filter { $0.id == rootID }.count, 1)
        let parent = try XCTUnwrap(projection.tasks.first { $0.id == rootID })
        XCTAssertEqual(parent.codexAgentCount, 1)
        XCTAssertTrue(parent.codexAgents?.contains { $0.id == id } == true)
        XCTAssertFalse(projection.tasks.contains { $0.id == id })
        XCTAssertTrue(projection.tasks.contains { $0.id == neighborID })
    }

    func testEarlyChildProofSurvivesRepeatedSnapshotValidation() throws {
        let (root, ids, _) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = try XCTUnwrap(ids.first)
        let gate = MetadataGate()
        gate.arm()
        let reader = CodexTaskReader(codexHome: root, beforeSubagentMetadataLoadForTests: { candidate in
            gate.pause(candidate, target: id)
        })
        defer {
            gate.release.signal()
            reader.waitForAmbiguousObservationForTests()
        }
        let since = Date().addingTimeInterval(-60)
        let first = try reader.readSnapshot(observedSince: since)
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 5), .success)
        let child = try XCTUnwrap(first.verifiedAgentIdentities[id])
        XCTAssertFalse(child.isRoot)
        XCTAssertEqual(child.parentID, rootID)
        let second = try reader.readSnapshot(observedSince: since,
            repeatingAgentProofIDs: first.selectedAgentProofIDs,
            repeatingStandaloneChildProofIDs: first.selectedStandaloneChildProofIDs)
        XCTAssertEqual(second.verifiedAgentIdentities[id], child)
        XCTAssertEqual(second.revalidatingAgentEvidence(against: first).verifiedAgentIdentities[id], child)
        XCTAssertTrue(gate.isWaiting)
        XCTAssertFalse(gate.didTimeOut)
    }

    func testEarlyChildProofSelectionRotatesPastThirtyTwoCandidates() throws {
        let (root, ids, _) = try fixture(children: 40)
        defer { try? FileManager.default.removeItem(at: root) }
        let firstChild = try XCTUnwrap(ids.first)
        let gate = MetadataGate()
        gate.arm()
        let reader = CodexTaskReader(codexHome: root, beforeSubagentMetadataLoadForTests: { candidate in
            gate.pause(candidate, target: firstChild)
        })
        defer {
            gate.release.signal()
            reader.waitForAmbiguousObservationForTests()
        }
        let since = Date().addingTimeInterval(-60)
        let first = try reader.readSnapshot(observedSince: since)
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 5), .success)
        XCTAssertEqual(first.selectedStandaloneChildProofIDs.count, 32)
        let second = try reader.readSnapshot(observedSince: since)
        XCTAssertEqual(second.selectedStandaloneChildProofIDs.count, 32)
        let classified = Set(first.verifiedAgentIdentities.filter { !$0.value.isRoot }.map(\.key))
            .union(second.verifiedAgentIdentities.filter { !$0.value.isRoot }.map(\.key))
        XCTAssertEqual(classified, Set(ids), "Later passes must not starve a child outside the first batch")
        XCTAssertTrue(first.tasks.contains { $0.id == rootID }, "The real root remains visible in the source")
        XCTAssertTrue(gate.isWaiting)
        XCTAssertFalse(gate.didTimeOut)
    }

    func testEarlyChildProofRetriesAfterConcurrentAppend() throws {
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = try XCTUnwrap(ids.first), file = try XCTUnwrap(files[id])
        let gate = MetadataGate(), mutation = Mutation()
        gate.arm()
        mutation.schedule {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data("{\"type\":\"synthetic-tail\"}\n".utf8))
        }
        let reader = CodexTaskReader(codexHome: root, beforeSubagentMetadataLoadForTests: { candidate in
            gate.pause(candidate, target: id)
        }, beforeStandaloneChildProofForTests: { candidate in
            if candidate == id { mutation.run() }
        })
        defer {
            gate.release.signal()
            reader.waitForAmbiguousObservationForTests()
        }
        let since = Date().addingTimeInterval(-60)
        let first = try reader.readSnapshot(observedSince: since)
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 5), .success)
        XCTAssertTrue(mutation.result().0)
        XCTAssertNil(mutation.result().1)
        XCTAssertTrue(first.selectedStandaloneChildProofIDs.contains(id))
        XCTAssertNil(first.verifiedAgentIdentities[id], "A changed file must not produce a stale child proof")
        XCTAssertTrue(first.tasks.contains { $0.id == rootID })
        let second = try reader.readSnapshot(observedSince: since)
        XCTAssertEqual(second.verifiedAgentIdentities[id]?.parentID, rootID,
                       "A subsequent unchanged read should classify the child")
        XCTAssertTrue(gate.isWaiting)
        XCTAssertFalse(gate.didTimeOut)
    }

    func testUnindexedChildProofDoesNotTrustPartialFileScan() throws {
        let (root, ids, _) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = try XCTUnwrap(ids.first)
        var index = try JSONSerialization.data(withJSONObject: ["id": rootID, "thread_name": "Primary chat"], options: [.sortedKeys])
        index.append(10)
        try index.write(to: root.appendingPathComponent("session_index.jsonl"))
        let gate = MetadataGate()
        gate.arm()
        let reader = CodexTaskReader(codexHome: root, beforeSubagentMetadataLoadForTests: { candidate in
            gate.pause(candidate, target: id)
        })
        defer {
            gate.release.signal()
            reader.waitForAmbiguousObservationForTests()
        }
        let since = Date().addingTimeInterval(-60), previouslyObserved: Set<String> = [rootID, id]
        let initial = try reader.readSnapshot(observedSince: since, previouslyObserved: previouslyObserved)
        XCTAssertTrue(initial.tasks.contains { $0.id == id }, "The synthetic unindexed child must be discovered first")
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 5), .success)
        let decoys = root.appendingPathComponent("sessions/synthetic-decoys", isDirectory: true)
        try FileManager.default.createDirectory(at: decoys, withIntermediateDirectories: true)
        for number in 0..<300 {
            try Data("fixture".utf8).write(to: decoys.appendingPathComponent(String(format: "%04d.txt", number)))
        }
        var sawIncomplete = false, sawComplete = false
        for _ in 0..<12 {
            let snapshot = try reader.readSnapshot(observedSince: since, previouslyObserved: previouslyObserved)
            XCTAssertTrue(snapshot.isPartial, "The bounded file scan must remain partial")
            XCTAssertTrue(snapshot.tasks.contains { $0.id == id })
            XCTAssertFalse(snapshot.selectedStandaloneChildProofIDs.contains(id),
                           "A fast path alone cannot prove a unique rollout")
            XCTAssertNil(snapshot.verifiedAgentIdentities[id])
            if !snapshot.didCompleteUnindexedSweep {
                sawIncomplete = true
            } else {
                sawComplete = true
                break
            }
        }
        XCTAssertTrue(sawIncomplete)
        XCTAssertTrue(sawComplete, "The synthetic history sweep must eventually complete")
        XCTAssertTrue(gate.isWaiting)
        XCTAssertFalse(gate.didTimeOut)
    }

    @MainActor
    func testColdChildDoesNotReappearAfterTemporarySourceFailure() throws {
        let (root, ids, files) = try fixture(children: 1)
        let id = try XCTUnwrap(ids.first)
        let neighborID = "30000000-0000-0000-0000-000000000001"
        let neighborFile = try rollout(root, id: neighborID, parent: nil, suffix: "03")
        var index = Data()
        for (session, title) in [(rootID, "Primary chat"), (id, ""), (neighborID, "")] {
            index.append(try JSONSerialization.data(withJSONObject: ["id": session, "thread_name": title], options: [.sortedKeys]))
            index.append(10)
        }
        let indexFile = root.appendingPathComponent("session_index.jsonl")
        try index.write(to: indexFile)
        let gate = MetadataGate()
        let rootProbe = RootProofProbe()
        gate.arm()
        let reader = CodexTaskReader(codexHome: root, afterSnapshotForTests: { snapshot in
            rootProbe.observe(snapshot, id: id)
        }, beforeSubagentMetadataLoadForTests: { candidate in
            gate.pause(candidate, target: id)
        })
        let store = TaskStore(codexReader: reader,
            claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("no-claude")), previewTasks: [])
        let parked = root.deletingLastPathComponent().appendingPathComponent(root.lastPathComponent + "-parked")
        defer {
            if !FileManager.default.fileExists(atPath: root.path), FileManager.default.fileExists(atPath: parked.path) {
                try? FileManager.default.moveItem(at: parked, to: root)
            }
            gate.release.signal()
            waitForCodexRead(store)
            reader.waitForAmbiguousObservationForTests()
            try? FileManager.default.removeItem(at: root)
        }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func row(_ type: String, _ payload: [String: Any]) throws -> Data {
            var bytes = try JSONSerialization.data(withJSONObject: ["timestamp": formatter.string(from: Date().addingTimeInterval(1)),
                "type": type, "payload": payload], options: [.sortedKeys])
            bytes.append(10)
            return bytes
        }
        let started = try row("event_msg", ["type": "task_started", "turn_id": "after-store-start"])
        for file in [try XCTUnwrap(files[rootID]), try XCTUnwrap(files[id]), neighborFile] {
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: started); try handle.close()
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(2)], ofItemAtPath: file.path)
        }
        store.refresh()
        waitForCodexRead(store)
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 5), .success)
        XCTAssertTrue(store.tasks.contains { $0.id == rootID })
        XCTAssertTrue(store.tasks.contains { $0.id == neighborID })
        XCTAssertTrue(store.compactTasks.contains { $0.id == rootID })
        XCTAssertTrue(store.compactTasks.contains { $0.id == neighborID })
        XCTAssertFalse(store.tasks.contains { $0.id == id })
        XCTAssertFalse(store.compactTasks.contains { $0.id == id })

        // Rename only the isolated synthetic home. Its inode is restored below.
        let homeBefore = try FileManager.default.attributesOfItem(atPath: root.path)
        let homeDevice = try XCTUnwrap((homeBefore[.systemNumber] as? NSNumber)?.uint64Value)
        let homeInode = try XCTUnwrap((homeBefore[.systemFileNumber] as? NSNumber)?.uint64Value)
        try FileManager.default.moveItem(at: root, to: parked)
        store.refresh()
        waitForCodexRead(store)
        XCTAssertTrue(store.unavailableSources.contains(.codex), "The reader must encounter a real source failure")
        XCTAssertTrue(store.tasks.contains { $0.id == rootID })
        XCTAssertTrue(store.tasks.contains { $0.id == neighborID }, "A real unrelated chat must remain visible")
        XCTAssertTrue(store.compactTasks.contains { $0.id == rootID })
        XCTAssertTrue(store.compactTasks.contains { $0.id == neighborID })
        XCTAssertFalse(store.tasks.contains { $0.id == id }, "A known child must not become a generic chat on source failure")
        XCTAssertFalse(store.compactTasks.contains { $0.id == id }, "Compact mode must not expose the carried child")
        store.refresh()
        waitForCodexRead(store)
        XCTAssertTrue(store.unavailableSources.contains(.codex))
        XCTAssertFalse(store.tasks.contains { $0.id == id }, "Repeated source failures must retain the child classification")
        XCTAssertFalse(store.compactTasks.contains { $0.id == id })
        XCTAssertTrue(store.tasks.contains { $0.id == neighborID })
        XCTAssertTrue(store.compactTasks.contains { $0.id == neighborID })

        try FileManager.default.moveItem(at: parked, to: root)
        let homeAfter = try FileManager.default.attributesOfItem(atPath: root.path)
        XCTAssertEqual(try XCTUnwrap((homeAfter[.systemNumber] as? NSNumber)?.uint64Value), homeDevice)
        XCTAssertEqual(try XCTUnwrap((homeAfter[.systemFileNumber] as? NSNumber)?.uint64Value), homeInode)
        let childFile = try XCTUnwrap(files[id])
        let before = try XCTUnwrap((FileManager.default.attributesOfItem(atPath: childFile.path)[.systemFileNumber] as? NSNumber)?.uint64Value)
        var rootBytes = try row("session_meta", ["id": id, "thread_source": "user", "source": "cli", "agent_path": "/root"])
        rootBytes.append(try row("event_msg", ["type": "task_started", "turn_id": "replacement-root"]))
        let handle = try FileHandle(forWritingTo: childFile)
        try handle.truncate(atOffset: 0); try handle.write(contentsOf: rootBytes); try handle.close()
        let after = try XCTUnwrap((FileManager.default.attributesOfItem(atPath: childFile.path)[.systemFileNumber] as? NSNumber)?.uint64Value)
        XCTAssertEqual(before, after, "The synthetic root replacement rewrites the same inode")
        var updatedIndex = Data()
        for (session, title) in [(rootID, "Primary chat"), (id, "Independent chat"), (neighborID, "")] {
            updatedIndex.append(try JSONSerialization.data(withJSONObject: ["id": session, "thread_name": title], options: [.sortedKeys]))
            updatedIndex.append(10)
        }
        try updatedIndex.write(to: indexFile)
        store.refresh()
        waitForCodexRead(store)
        XCTAssertTrue(gate.isWaiting, "The metadata worker must still be paused")
        XCTAssertFalse(gate.didTimeOut)
        XCTAssertNil(store.testGroupingParent(id), "The old child relationship must not bind the changed header")
        XCTAssertTrue(store.tasks.contains { $0.id == rootID })
        XCTAssertTrue(store.tasks.contains { $0.id == neighborID })
        XCTAssertTrue(store.compactTasks.contains { $0.id == rootID })
        XCTAssertTrue(store.compactTasks.contains { $0.id == neighborID })
        XCTAssertTrue(store.tasks.contains { $0.id == id && $0.title == "Independent chat" })
        XCTAssertTrue(store.compactTasks.contains { $0.id == id && $0.title == "Independent chat" })

        XCTAssertTrue(gate.isWaiting, "The metadata worker must remain blocked until this point")
        XCTAssertFalse(gate.didTimeOut)
        gate.release.signal()
        reader.waitForAmbiguousObservationForTests()
        for _ in 0..<30 {
            store.refresh()
            waitForCodexRead(store)
            if rootProbe.hasRoot && store.tasks.contains(where: { $0.id == id && $0.title == "Independent chat" }) { break }
            reader.waitForAmbiguousObservationForTests()
        }
        XCTAssertTrue(rootProbe.hasRoot, "The reader must verify the new root header")
        XCTAssertTrue(store.tasks.contains { $0.id == id && $0.title == "Independent chat" })
        XCTAssertTrue(store.compactTasks.contains { $0.id == id && $0.title == "Independent chat" })
        XCTAssertTrue(store.tasks.contains { $0.id == neighborID })
        XCTAssertTrue(store.compactTasks.contains { $0.id == neighborID })
    }

    @MainActor
    func testSlowTaskStoreRechecksVisibleGroupsWithoutStarvingRotation() throws {
        let root = try codexSyntheticDirectory(prefix: "aitm-proof-groups-")
        let secondRoot = "10000000-0000-0000-0000-000000000002"
        let ids = (0..<40).map(childID)
        var files: [String: URL] = [:]
        for (index, id) in ids.enumerated() {
            files[id] = try rollout(root, id: id, parent: index < 20 ? rootID : secondRoot, startOffset: 30)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(35)], ofItemAtPath: files[id]!.path)
        }
        for id in [rootID, secondRoot] {
            files[id] = try rollout(root, id: id, parent: nil, startOffset: 30)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(40)], ofItemAtPath: files[id]!.path)
        }
        var index = Data()
        for id in [rootID, secondRoot] + ids {
            index.append(try JSONSerialization.data(withJSONObject: ["id": id, "thread_name": "Synthetic task"], options: [.sortedKeys]))
            index.append(10)
        }
        try index.write(to: root.appendingPathComponent("session_index.jsonl"))
        let gate = RevalidationGate()
        let reader = CodexTaskReader(codexHome: root, afterSnapshotForTests: { gate.observe($0) })
        let store = TaskStore(codexReader: reader,
            claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("no-claude")), previewTasks: [])
        defer {
            gate.release.signal()
            waitForCodexRead(store, timeout: 8)
            try? FileManager.default.removeItem(at: root)
        }
        var ready = false
        for _ in 0..<30 {
            store.refresh()
            waitForCodexRead(store, timeout: 8)
            let groups = store.tasks.filter { $0.id == rootID || $0.id == secondRoot }
            if groups.contains(where: { $0.id == rootID && ($0.codexAgentCount ?? 0) > 0 }) &&
                groups.contains(where: { $0.id == secondRoot && ($0.codexAgentCount ?? 0) > 0 }) &&
                !store.tasks.contains(where: { $0.id == "codex-retained:" + rootID || $0.id == "codex-retained:" + secondRoot }) {
                ready = true
                break
            }
            reader.waitForAmbiguousObservationForTests()
        }
        XCTAssertTrue(ready, "Both parent groups need fresh proof before testing the transition")
        guard ready else { return }
        reader.waitForAmbiguousObservationForTests()
        let target = try XCTUnwrap(store.compactDots.first { $0.task.id == rootID || $0.task.id == secondRoot })
        gate.arm()
        store.refresh()
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 5), .success)
        store.selectCompactTask(dot: target)
        let selected = store.compactTasks[store.compactSelectedIndex].id
        RunLoop.current.run(until: Date().addingTimeInterval(2.1))
        gate.release.signal()
        waitForCodexRead(store, timeout: 8)
        let selections = gate.recorded
        XCTAssertGreaterThanOrEqual(selections.count, 2)
        if selections.count >= 2 { XCTAssertEqual(selections[0], selections[1]) }
        XCTAssertEqual(store.compactTasks[store.compactSelectedIndex].id, selected)
        let verified = gate.verifiedProofs
        let firstProofs = try XCTUnwrap(verified.first, "The first read must provide actual verified headers")
        let secondProofs = try XCTUnwrap(verified.dropFirst().first, "The second read must provide actual verified headers")
        for parent in [rootID, secondRoot] {
            let rootProof = try XCTUnwrap(firstProofs[parent], "The first read must verify each visible root")
            XCTAssertTrue(rootProof.isRoot)
            XCTAssertEqual(secondProofs[parent], rootProof, "The same root header must be verified again")
            let matchingChild = try XCTUnwrap(firstProofs.first { id, proof in
                proof.parentID == parent && !proof.isRoot && secondProofs[id] == proof
            }, "Each visible group must have a child verified in both reads")
            XCTAssertEqual(store.tasks.filter { $0.id == parent }.count, 1)
            XCTAssertFalse(store.tasks.contains { $0.id == "codex-retained:" + parent })
            XCTAssertFalse(store.compactTasks.contains { $0.id == matchingChild.key },
                           "A child with matching current proof must not become a separate compact card")
        }
    }

    @MainActor
    func testChangedHeaderBetweenSlowReadsCannotHideIndependentTask() throws {
        let root = try codexSyntheticDirectory(prefix: "aitm-proof-changed-")
        let child = childID(0)
        let parentFile = try rollout(root, id: rootID, parent: nil, startOffset: 30)
        let childFile = try rollout(root, id: child, parent: rootID, startOffset: 30)
        for file in [parentFile, childFile] {
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(35)], ofItemAtPath: file.path)
        }
        var index = Data()
        for id in [rootID, child] {
            index.append(try JSONSerialization.data(withJSONObject: ["id": id, "thread_name": "Synthetic task"], options: [.sortedKeys]))
            index.append(10)
        }
        try index.write(to: root.appendingPathComponent("session_index.jsonl"))
        let gate = RevalidationGate()
        let reader = CodexTaskReader(codexHome: root, afterSnapshotForTests: { gate.observe($0) })
        let store = TaskStore(codexReader: reader,
            claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("no-claude")), previewTasks: [])
        defer {
            gate.release.signal()
            waitForCodexRead(store, timeout: 8)
            try? FileManager.default.removeItem(at: root)
        }
        var ready = false
        for _ in 0..<20 {
            store.refresh()
            waitForCodexRead(store, timeout: 8)
            if store.tasks.contains(where: { $0.id == rootID && ($0.codexAgentCount ?? 0) == 1 }) &&
                !store.compactTasks.contains(where: { $0.id == child }) {
                ready = true
                break
            }
            reader.waitForAmbiguousObservationForTests()
        }
        XCTAssertTrue(ready)
        guard ready else { return }
        reader.waitForAmbiguousObservationForTests()
        var before = stat()
        XCTAssertEqual(childFile.path.withCString { lstat($0, &before) }, 0)
        gate.arm()
        store.refresh()
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 5), .success)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let rows: [[String: Any]] = [
            ["type": "session_meta", "payload": ["id": child, "source": "cli", "thread_source": "user", "agent_path": "/root"]],
            ["timestamp": formatter.string(from: Date().addingTimeInterval(30)), "type": "event_msg",
             "payload": ["type": "task_started", "turn_id": "new-independent-turn"]]
        ]
        var replacement = Data()
        for row in rows {
            replacement.append(try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]))
            replacement.append(10)
        }
        let handle = try FileHandle(forUpdating: childFile)
        try handle.truncate(atOffset: 0); try handle.seek(toOffset: 0)
        try handle.write(contentsOf: replacement); try handle.close()
        var after = stat()
        XCTAssertEqual(childFile.path.withCString { lstat($0, &after) }, 0)
        XCTAssertEqual(before.st_ino, after.st_ino)
        RunLoop.current.run(until: Date().addingTimeInterval(2.1))
        gate.release.signal()
        waitForCodexRead(store, timeout: 8)
        XCTAssertTrue(store.compactTasks.contains { $0.id == child && $0.isUnconfirmed },
                      "The changed same-inode header may be an independent task and must remain visible")
        XCTAssertFalse(store.tasks.contains { task in
            task.id == rootID && (task.codexAgents ?? []).contains { $0.id == child && $0.isActive }
        })
    }

    func testOneSnapshotProvesChildAndRootWithoutExposingHeader() throws {
        let (root, ids, _) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = CodexTaskReader(codexHome: root)
        let snapshot = try awaitProof(reader, id: ids[0])
        let child = try XCTUnwrap(snapshot.verifiedAgentIdentities[ids[0]])
        let parent = try XCTUnwrap(snapshot.verifiedAgentIdentities[rootID])
        XCTAssertEqual(child.parentID, rootID)
        XCTAssertFalse(child.isRoot)
        XCTAssertEqual(child.headerDigest.count, 32)
        XCTAssertTrue(parent.isRoot)
        XCTAssertNil(parent.parentID)
        var retention = CodexAgentRetention()
        let grouped = retention.observe(tasks: snapshot.tasks, identities: snapshot.verifiedAgentIdentities,
                                        sourcePartial: snapshot.agentIdentityPartial)
        XCTAssertEqual(grouped.groups.first?.knownCount, 1)
    }

    func testAmbiguousRootCannotProveAnyChildChain() throws {
        let (root, ids, _) = try fixture(children: 2)
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = CodexTaskReader(codexHome: root)
        _ = try awaitProof(reader, id: ids[0])
        let before = try awaitProof(reader, id: ids[1])
        let rootProof = try XCTUnwrap(before.verifiedAgentIdentities[rootID])
        let firstProof = try XCTUnwrap(before.verifiedAgentIdentities[ids[0]])
        let secondProof = try XCTUnwrap(before.verifiedAgentIdentities[ids[1]])
        var retained = CodexAgentRetention()
        let initial = retained.observe(tasks: before.tasks,
            identities: [rootID: rootProof, ids[0]: firstProof], sourcePartial: true)
        XCTAssertEqual(initial.groups.first?.knownCount, 1)
        _ = try rollout(root, id: rootID, parent: nil, suffix: "02")
        let snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60),
                                               previouslyObserved: Set([rootID] + ids))
        XCTAssertNil(snapshot.verifiedAgentIdentities[rootID])
        let first = try XCTUnwrap(snapshot.verifiedAgentIdentities[ids[0]])
        let second = try XCTUnwrap(snapshot.verifiedAgentIdentities[ids[1]])
        XCTAssertEqual(first, firstProof)
        XCTAssertEqual(second, secondProof)
        XCTAssertEqual(first.parentID, rootID)
        XCTAssertFalse(first.isRoot)
        XCTAssertEqual(second.parentID, rootID)
        XCTAssertFalse(second.isRoot)
        XCTAssertTrue(snapshot.agentIdentityPartial)

        var fresh = CodexAgentRetention()
        let unlinked = fresh.observe(tasks: snapshot.tasks, identities: snapshot.verifiedAgentIdentities,
                                     sourcePartial: snapshot.agentIdentityPartial)
        XCTAssertTrue(unlinked.groups.isEmpty, "A child header alone must not create a parent group")

        let previous = retained.observe(tasks: snapshot.tasks, identities: snapshot.verifiedAgentIdentities,
                                        sourcePartial: snapshot.agentIdentityPartial)
        let group = try XCTUnwrap(previous.groups.first)
        XCTAssertEqual(previous.groups.count, 1)
        XCTAssertEqual(group.knownCount, 1, "An unlinked child must not increase the retained count")
        XCTAssertEqual(group.members.map(\.id), [ids[0]])
        XCTAssertTrue(group.countUnconfirmed)
        XCTAssertFalse(group.canAttach)
        XCTAssertTrue(group.members.allSatisfy { !$0.current && !$0.active && $0.statusUnconfirmed })
    }

    func testAppendAfterTaskSnapshotCannotUseCachedHeaderAsProof() throws {
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try XCTUnwrap(files[ids[0]])
        var armed = false
        var injected = false
        var writeError: Error?
        let reader = CodexTaskReader(codexHome: root, afterAgentProofSelectionForTests: {
            guard armed, !injected else { return }
            injected = true
            do {
                let handle = try FileHandle(forWritingTo: file)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: Data("{\"type\":\"synthetic_tail\"}\n".utf8))
            } catch { writeError = error }
        })
        _ = try awaitProof(reader, id: ids[0])
        armed = true
        let snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        XCTAssertTrue(injected)
        XCTAssertNil(writeError)
        XCTAssertNil(snapshot.verifiedAgentIdentities[ids[0]])
        XCTAssertTrue(snapshot.agentIdentityPartial)
    }

    func testRewrittenHeaderOnSameInodeCannotUseOldLink() throws {
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try XCTUnwrap(files[ids[0]])
        let before = try FileManager.default.attributesOfItem(atPath: file.path)
        var armed = false
        var injected = false
        var writeError: Error?
        let reader = CodexTaskReader(codexHome: root, afterAgentProofSelectionForTests: {
            guard armed, !injected else { return }
            injected = true
            do {
                let original = try String(contentsOf: file, encoding: .utf8)
                let replacement = original.replacingOccurrences(of: self.rootID, with: self.childID(99))
                guard replacement != original else { throw CocoaError(.fileWriteUnknown) }
                let handle = try FileHandle(forUpdating: file)
                defer { try? handle.close() }
                try handle.truncate(atOffset: 0)
                try handle.seek(toOffset: 0)
                try handle.write(contentsOf: Data(replacement.utf8))
            } catch { writeError = error }
        })
        _ = try awaitProof(reader, id: ids[0])
        armed = true
        let snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        let after = try FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertTrue(injected)
        XCTAssertNil(writeError)
        XCTAssertEqual(before[.systemFileNumber] as? NSNumber, after[.systemFileNumber] as? NSNumber)
        XCTAssertNil(snapshot.verifiedAgentIdentities[ids[0]])
        XCTAssertTrue(snapshot.agentIdentityPartial)
    }

    @MainActor
    func testChildRewrittenAsRootCannotBeHiddenByStaleCachedMetadata() throws {
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try XCTUnwrap(files[ids[0]])
        let gate = MetadataGate()
        defer { gate.release.signal() }
        let reader = CodexTaskReader(codexHome: root, beforeSubagentMetadataLoadForTests: { id in
            gate.pause(id, target: ids[0])
        })
        _ = try awaitProof(reader, id: ids[0])
        reader.waitForAmbiguousObservationForTests()
        let before = try FileManager.default.attributesOfItem(atPath: file.path)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let header: [String: Any] = ["type": "session_meta", "payload":
            ["id": ids[0], "source": "cli", "thread_source": "user", "agent_path": "/root"]]
        let start: [String: Any] = ["timestamp": formatter.string(from: Date()), "type": "event_msg",
                                    "payload": ["type": "task_started", "turn_id": "new-root"]]
        let filler: [String: Any] = ["timestamp": formatter.string(from: Date()), "type": "event_msg",
                                     "payload": ["type": "agent_reasoning", "text": String(repeating: "x", count: 2_048)]]
        var data = Data()
        for row in [header, start, filler] {
            data.append(try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])); data.append(10)
        }
        let handle = try FileHandle(forUpdating: file)
        try handle.truncate(atOffset: 0); try handle.seek(toOffset: 0)
        try handle.write(contentsOf: data); try handle.close()
        let after = try FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertEqual(before[.systemFileNumber] as? NSNumber, after[.systemFileNumber] as? NSNumber)
        XCTAssertGreaterThan((after[.size] as? NSNumber)?.intValue ?? 0, (before[.size] as? NSNumber)?.intValue ?? 0)
        gate.arm()
        let snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60),
                                               previouslyObserved: Set([rootID] + ids))
        XCTAssertEqual(gate.entered.wait(timeout: .now() + 3), .success)
        XCTAssertEqual(snapshot.subagentParents[ids[0]], rootID, "The old cached link must be present in this interleaving")
        XCTAssertNil(snapshot.verifiedAgentIdentities[ids[0]], "A stale link is not a fresh child proof")
        let store = TaskStore(codexReader: reader, claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("unused")),
                              previewTasks: snapshot.tasks)
        store.testSetCompactSnapshot(snapshot)
        XCTAssertTrue(store.compactTasks.contains { $0.id == ids[0] }, "The rewritten root must remain visible")
        gate.release.signal()
        reader.waitForAmbiguousObservationForTests()
    }

    func testRewrittenTaskWithSameHeaderSizeAndMtimeCannotUseOldSnapshot() throws {
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try XCTUnwrap(files[ids[0]])
        var before = stat()
        XCTAssertEqual(file.path.withCString { lstat($0, &before) }, 0)
        var armed = false
        var injected = false
        var writeError: Error?
        let reader = CodexTaskReader(codexHome: root, afterAgentProofSelectionForTests: {
            guard armed, !injected else { return }
            injected = true
            do {
                let original = try String(contentsOf: file, encoding: .utf8)
                let replacement = original.replacingOccurrences(of: "synthetic-turn", with: "synthetic-xxxx")
                guard replacement != original, replacement.utf8.count == original.utf8.count else {
                    throw CocoaError(.fileWriteUnknown)
                }
                let handle = try FileHandle(forUpdating: file)
                defer { try? handle.close() }
                try handle.truncate(atOffset: 0)
                try handle.seek(toOffset: 0)
                try handle.write(contentsOf: Data(replacement.utf8))
                var times = [before.st_atimespec, before.st_mtimespec]
                guard times.withUnsafeMutableBufferPointer({ futimens(handle.fileDescriptor, $0.baseAddress) }) == 0 else {
                    throw CocoaError(.fileWriteUnknown)
                }
            } catch { writeError = error }
        })
        _ = try awaitProof(reader, id: ids[0])
        armed = true
        let snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
        var after = stat()
        XCTAssertEqual(file.path.withCString { lstat($0, &after) }, 0)
        XCTAssertTrue(injected)
        XCTAssertNil(writeError)
        XCTAssertEqual(before.st_ino, after.st_ino)
        XCTAssertEqual(before.st_size, after.st_size)
        XCTAssertEqual(before.st_mtimespec.tv_sec, after.st_mtimespec.tv_sec)
        XCTAssertEqual(before.st_mtimespec.tv_nsec, after.st_mtimespec.tv_nsec)
        XCTAssertNil(snapshot.verifiedAgentIdentities[ids[0]])
        XCTAssertTrue(snapshot.agentIdentityPartial)
    }

    func testRoundRobinReaderProvidesCompleteChainsForMoreThanOneBatch() throws {
        let (root, ids, _) = try fixture(children: 40)
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = CodexTaskReader(codexHome: root)
        var visited: Set<String> = []
        for _ in 0..<40 {
            let snapshot = try reader.readSnapshot(observedSince: Date().addingTimeInterval(-60))
            if snapshot.verifiedAgentIdentities[rootID]?.isRoot == true {
                for id in ids where snapshot.verifiedAgentIdentities[id]?.parentID == rootID { visited.insert(id) }
            }
            if visited.count == ids.count { break }
            reader.waitForAmbiguousObservationForTests()
        }
        XCTAssertEqual(visited, Set(ids))
    }

    @MainActor
    func testTaskStoreRetainsCountAndHidesCarriedAssistantInCompactMode() throws {
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = CodexTaskReader(codexHome: root)
        let store = TaskStore(codexReader: reader,
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("no-claude")),
                              previewTasks: [])
        Thread.sleep(forTimeInterval: 0.02)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = formatter.string(from: Date().addingTimeInterval(1))
        let started: [String: Any] = ["timestamp": timestamp, "type": "event_msg",
                                      "payload": ["type": "task_started", "turn_id": "store-turn"]]
        var record = try JSONSerialization.data(withJSONObject: started, options: [.sortedKeys])
        record.append(10)
        for file in files.values {
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: record); try handle.close()
        }
        var found = false
        for _ in 0..<20 {
            store.refresh()
            waitForCodexRead(store)
            reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 1 { found = true; break }
        }
        XCTAssertTrue(found, "The child must first be linked through a real fresh header chain")
        guard found else { return }
        XCTAssertEqual(store.compactTasks.count, 1)
        XCTAssertEqual(store.tasks.first(where: { $0.id == rootID })?.codexAgentCountUnconfirmed, true)

        let childFile = try XCTUnwrap(files[ids[0]])
        let parked = root.appendingPathComponent("parked-synthetic-child.jsonl")
        try FileManager.default.moveItem(at: childFile, to: parked)
        store.refresh()
        waitForCodexRead(store)
        let parent = try XCTUnwrap(store.tasks.first { $0.id == rootID })
        XCTAssertEqual(parent.codexAgentCount, 1)
        XCTAssertEqual(parent.codexAgentCountUnconfirmed, true)
        XCTAssertEqual(parent.codexAgentsUnconfirmed, true)
        XCTAssertEqual(parent.codexAgents?.first?.isUnconfirmed, true)
        XCTAssertEqual(store.compactTasks.map(\.id), [rootID])
        XCTAssertFalse(store.tasks.contains { $0.id == ids[0] }, "The carried assistant remains inside its parent")
    }

    @MainActor
    func testTaskStoreKeepsGroupWhenMatchingRootHeaderOutlivesRotatingProof() throws {
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let mutation = Mutation()
        let reader = CodexTaskReader(codexHome: root, afterAgentProofSelectionForTests: { mutation.run() })
        let store = TaskStore(codexReader: reader,
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("no-claude")),
                              previewTasks: [])
        Thread.sleep(forTimeInterval: 0.02)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let start: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(1)), "type": "event_msg",
                                    "payload": ["type": "task_started", "turn_id": "store-turn"]]
        var startBytes = try JSONSerialization.data(withJSONObject: start, options: [.sortedKeys])
        startBytes.append(10)
        for file in files.values {
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: startBytes); try handle.close()
        }
        var found = false
        for _ in 0..<20 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 1 { found = true; break }
        }
        XCTAssertTrue(found)
        guard found else { return }
        let selected = try XCTUnwrap(store.compactDots.first { $0.task.id == rootID })
        store.selectCompactTask(dot: selected)
        let rootFile = try XCTUnwrap(files[rootID])
        mutation.schedule {
            let event: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(2)), "type": "event_msg",
                                        "payload": ["type": "agent_reasoning", "text": "Synthetic new activity"]]
            var bytes = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys])
            bytes.append(10)
            let handle = try FileHandle(forWritingTo: rootFile)
            try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.close()
        }
        store.refresh(); waitForCodexRead(store)
        let result = mutation.result()
        XCTAssertTrue(result.0)
        XCTAssertNil(result.1)
        let retainedID = "codex-retained:" + rootID
        let parent = try XCTUnwrap(store.tasks.first { $0.id == rootID })
        XCTAssertEqual(parent.codexAgentCount, 1)
        XCTAssertEqual(parent.codexAgentCountUnconfirmed, true)
        XCTAssertFalse(store.tasks.contains { $0.id == retainedID || $0.id == ids[0] })
        XCTAssertEqual(store.tasks[store.compactIndex].id, rootID)

        reader.waitForAmbiguousObservationForTests()
        var recovered = false
        for _ in 0..<20 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 1 &&
                !store.tasks.contains(where: { $0.id == retainedID }) { recovered = true; break }
        }
        XCTAssertTrue(recovered)
        XCTAssertEqual(store.tasks[store.compactIndex].id, rootID)
        XCTAssertFalse(store.tasks.contains { $0.id == ids[0] })
    }

    @MainActor
    func testConfirmedRootEndingDoesNotResurrectOldFallback() throws {
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = CodexTaskReader(codexHome: root)
        let store = TaskStore(codexReader: reader,
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("no-claude")),
                              previewTasks: [])
        Thread.sleep(forTimeInterval: 0.02)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func event(_ kind: String, offset: TimeInterval) throws -> Data {
            let row: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(offset)),
                                      "type": "event_msg", "payload": ["type": kind, "turn_id": "store-turn"]]
            var data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
            data.append(10)
            return data
        }
        let started = try event("task_started", offset: 1)
        for file in files.values {
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: started); try handle.close()
        }
        var found = false
        for _ in 0..<20 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 1 { found = true; break }
        }
        XCTAssertTrue(found)
        guard found else { return }
        let childFile = try XCTUnwrap(files[ids[0]])
        try FileManager.default.moveItem(at: childFile, to: root.appendingPathComponent("parked-synthetic-child.jsonl"))
        let parent = try XCTUnwrap(files[rootID])
        let handle = try FileHandle(forWritingTo: parent)
        try handle.seekToEnd(); try handle.write(contentsOf: event("task_complete", offset: 2)); try handle.close()
        store.refresh(); waitForCodexRead(store); waitForClaudeRead(store)
        XCTAssertFalse(store.tasks.contains { $0.id == rootID || $0.id == "codex-retained:" + rootID })
        XCTAssertEqual(store.testRetainedAgentCount(root: rootID), 1, "A missing child is not proof of its exit")
        XCTAssertTrue(store.compactTasks.isEmpty, "The retained child must not become a separate compact task")
        XCTAssertEqual(store.compactEmptyMessage,
                       tr("Активных задач нет", "No active tasks"))
        store.refresh(); waitForCodexRead(store); waitForClaudeRead(store)
        XCTAssertFalse(store.tasks.contains { $0.id == rootID || $0.id == "codex-retained:" + rootID })
        XCTAssertEqual(store.testRetainedAgentCount(root: rootID), 1)
        XCTAssertTrue(store.compactTasks.isEmpty)
        XCTAssertEqual(store.compactEmptyMessage,
                       tr("Активных задач нет", "No active tasks"))
    }

    func testColdRootTerminalPreventsPhantomAndNewTurnAppears() throws {
        let (root, ids, files) = try fixture(children: 1, rootStartOffset: -700)
        defer { try? FileManager.default.removeItem(at: root) }
        let rootFile = try XCTUnwrap(files[rootID])
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func append(_ kind: String, turn: String, offset: TimeInterval) throws {
            let event: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(offset)),
                                        "type": "event_msg", "payload": ["type": kind, "turn_id": turn]]
            var bytes = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys])
            bytes.append(10)
            let handle = try FileHandle(forWritingTo: rootFile)
            try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.close()
        }
        try appendLongSyntheticActivity(to: rootFile)
        try append("task_complete", turn: "synthetic-turn", offset: -650)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: rootFile.path)
        let since = Date().addingTimeInterval(-60)
        let coldReads = ColdReadCounter()
        let reader = CodexTaskReader(codexHome: root, afterColdTailReadForTests: { coldReads.add($0) })
        var snapshot = try reader.readSnapshot(observedSince: since)
        for _ in 0..<20 where !snapshot.terminalIDs.contains(rootID) {
            reader.waitForAmbiguousObservationForTests()
            snapshot = try reader.readSnapshot(observedSince: since)
        }
        XCTAssertTrue(snapshot.tasks.contains { $0.id == ids[0] })
        XCTAssertTrue(snapshot.terminalIDs.contains(rootID))
        XCTAssertFalse(snapshot.tasks.contains { $0.id == rootID })
        XCTAssertGreaterThan(coldReads.bytes, 262_144, "The old start must require the longer history")
        coldReads.reset()
        let cached = try reader.readSnapshot(observedSince: since)
        XCTAssertTrue(cached.terminalIDs.contains(rootID))
        XCTAssertEqual(coldReads.bytes, 0, "An unchanged proved history should not be reread")
        var retention = CodexAgentRetention()
        let initial = retention.observe(tasks: snapshot.tasks, identities: snapshot.verifiedAgentIdentities,
                                        terminalEvidence: snapshot.terminalEvidence,
                                        terminalActivities: snapshot.terminalActivities)
        XCTAssertTrue(try XCTUnwrap(initial.groups.first).rootTurnEnded)
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection(snapshot.tasks, groups: initial.groups,
                                                                titles: [rootID: "Parent"]).tasks.isEmpty)

        try append("task_started", turn: "new-parent-turn", offset: 1)
        var next = try reader.readSnapshot(observedSince: since)
        for _ in 0..<20 where next.verifiedAgentIdentities[rootID] == nil {
            reader.waitForAmbiguousObservationForTests()
            next = try reader.readSnapshot(observedSince: since)
        }
        XCTAssertFalse(next.terminalIDs.contains(rootID))
        XCTAssertTrue(next.tasks.contains { $0.id == rootID && $0.startKey == "turn:new-parent-turn" })
        let resumed = retention.observe(tasks: next.tasks, identities: next.verifiedAgentIdentities,
                                        terminalEvidence: next.terminalEvidence,
                                        terminalActivities: next.terminalActivities)
        XCTAssertFalse(try XCTUnwrap(resumed.groups.first).rootTurnEnded)
        let projection = CodexTaskGrouping.makeRetainedProjection(next.tasks, groups: resumed.groups, titles: [:])
        XCTAssertEqual(projection.tasks.map(\.id), [rootID])
    }

    func testColdLongRootRejectsWrongTurnErrorsAndIncompleteRecords() throws {
        for scenario in ["wrong-turn", "error", "incomplete", "rollback", "duplicate"] {
            let (root, ids, files) = try fixture(children: 1, rootStartOffset: -700)
            defer { try? FileManager.default.removeItem(at: root) }
            let rootFile = try XCTUnwrap(files[rootID])
            try appendLongSyntheticActivity(to: rootFile)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var payload: [String: Any] = ["type": "task_complete",
                                         "turn_id": scenario == "wrong-turn" ? "different-turn" : "synthetic-turn"]
            if scenario == "error" { payload["error"] = ["message": "synthetic error"] }
            let event: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(-650)),
                                        "type": "event_msg", "payload": payload]
            var bytes: Data
            if scenario == "duplicate" {
                let timestamp = formatter.string(from: Date().addingTimeInterval(-650))
                bytes = Data("{\"timestamp\":\"\(timestamp)\",\"type\":\"event_msg\",\"payload\":{\"type\":\"task_complete\",\"turn_id\":\"synthetic-turn\",\"turn_id\":\"different-turn\"}}\n".utf8)
            } else {
                bytes = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys])
                if scenario != "incomplete" { bytes.append(10) }
                if scenario == "rollback" {
                    let rollback: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(-640)),
                                                   "type": "event_msg", "payload": ["type": "thread_rolled_back", "num_turns": 1]]
                    bytes.append(try JSONSerialization.data(withJSONObject: rollback, options: [.sortedKeys])); bytes.append(10)
                }
            }
            let handle = try FileHandle(forWritingTo: rootFile)
            try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.close()
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: rootFile.path)
            let reader = CodexTaskReader(codexHome: root)
            let since = Date().addingTimeInterval(-60)
            var snapshot = try reader.readSnapshot(observedSince: since)
            for _ in 0..<20 where snapshot.verifiedAgentIdentities[rootID] == nil {
                reader.waitForAmbiguousObservationForTests()
                snapshot = try reader.readSnapshot(observedSince: since)
            }
            XCTAssertNotNil(snapshot.verifiedAgentIdentities[rootID], scenario)
            XCTAssertTrue(snapshot.tasks.contains { $0.id == ids[0] }, scenario)
            XCTAssertFalse(snapshot.terminalIDs.contains(rootID), scenario)
            XCTAssertNil(snapshot.terminalEvidence[rootID], scenario)
        }
    }

    func testColdLongRootEndingIsRecheckedAfterNewTurn() throws {
        let (root, _, files) = try fixture(children: 1, rootStartOffset: -700)
        defer { try? FileManager.default.removeItem(at: root) }
        let rootFile = try XCTUnwrap(files[rootID])
        try appendLongSyntheticActivity(to: rootFile)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func append(_ kind: String, turn: String, offset: TimeInterval) throws {
            let event: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(offset)),
                                        "type": "event_msg", "payload": ["type": kind, "turn_id": turn]]
            var bytes = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys])
            bytes.append(10)
            let handle = try FileHandle(forWritingTo: rootFile)
            try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.close()
        }
        try append("task_complete", turn: "synthetic-turn", offset: -650)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: rootFile.path)
        let mutation = Mutation()
        mutation.schedule { try append("task_started", turn: "new-parent-turn", offset: 1) }
        let reader = CodexTaskReader(codexHome: root, beforeColdTerminalRecheckForTests: { mutation.run() })
        let since = Date().addingTimeInterval(-60)
        var snapshot = try reader.readSnapshot(observedSince: since)
        for _ in 0..<20 where !mutation.result().0 {
            reader.waitForAmbiguousObservationForTests()
            snapshot = try reader.readSnapshot(observedSince: since)
        }
        XCTAssertTrue(mutation.result().0, "The long-history ending must reach its final recheck")
        XCTAssertNil(mutation.result().1)
        XCTAssertFalse(snapshot.terminalIDs.contains(rootID), "A new turn must invalidate the old ending")
        XCTAssertNil(snapshot.terminalEvidence[rootID])
        var resumed = try reader.readSnapshot(observedSince: since)
        for _ in 0..<20 where !resumed.tasks.contains(where: { $0.id == rootID && $0.startKey == "turn:new-parent-turn" }) {
            reader.waitForAmbiguousObservationForTests()
            resumed = try reader.readSnapshot(observedSince: since)
        }
        XCTAssertTrue(resumed.tasks.contains { $0.id == rootID && $0.startKey == "turn:new-parent-turn" })
        XCTAssertFalse(resumed.terminalIDs.contains(rootID))
    }

    func testColdRootBeyondTailLimitIsConfirmedAcrossBoundedPasses() throws {
        let (root, _, files) = try fixture(children: 1, rootStartOffset: -700)
        defer { try? FileManager.default.removeItem(at: root) }
        let rootFile = try XCTUnwrap(files[rootID])
        try appendLongSyntheticActivity(to: rootFile, repetitions: 8_200)
        let largeOutput: [String: Any] = ["type": "response_item",
            "payload": ["type": "function_call_output", "output": String(repeating: "x", count: 100_000)]]
        var outputBytes = try JSONSerialization.data(withJSONObject: largeOutput, options: [.sortedKeys]); outputBytes.append(10)
        let outputHandle = try FileHandle(forWritingTo: rootFile)
        try outputHandle.seekToEnd(); try outputHandle.write(contentsOf: outputBytes); try outputHandle.close()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let event: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(-650)),
                                    "type": "event_msg", "payload": ["type": "task_complete", "turn_id": "synthetic-turn"]]
        var bytes = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys])
        bytes.append(10)
        let handle = try FileHandle(forWritingTo: rootFile)
        try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.close()
        let attributes = try FileManager.default.attributesOfItem(atPath: rootFile.path)
        XCTAssertGreaterThan((attributes[.size] as? NSNumber)?.uint64Value ?? 0, 8_388_608)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: rootFile.path)
        let counter = ColdReadCounter()
        let reader = CodexTaskReader(codexHome: root, afterColdTailReadForTests: { counter.add($0) })
        let since = Date().addingTimeInterval(-60)
        var snapshot = try reader.readSnapshot(observedSince: since)
        for _ in 0..<20 where snapshot.verifiedAgentIdentities[rootID] == nil {
            reader.waitForAmbiguousObservationForTests()
            counter.reset()
            snapshot = try reader.readSnapshot(observedSince: since)
            XCTAssertLessThanOrEqual(counter.bytes, 16_777_216)
        }
        XCTAssertNotNil(snapshot.verifiedAgentIdentities[rootID])
        XCTAssertTrue(snapshot.isPartial)
        XCTAssertFalse(snapshot.terminalIDs.contains(rootID))
        XCTAssertNil(snapshot.terminalEvidence[rootID])
        for _ in 0..<10 where !snapshot.terminalIDs.contains(rootID) {
            counter.reset()
            snapshot = try reader.readSnapshot(observedSince: since)
            XCTAssertLessThanOrEqual(counter.bytes, 16_777_216)
        }
        XCTAssertTrue(snapshot.terminalIDs.contains(rootID))
        XCTAssertEqual(snapshot.terminalEvidence[rootID]?.startKey, "turn:synthetic-turn")
        counter.reset()
        let cached = try reader.readSnapshot(observedSince: since)
        XCTAssertTrue(cached.terminalIDs.contains(rootID))
        XCTAssertEqual(counter.bytes, 0)
    }

    func testColdRootAcceptsLargeUnambiguousOutputInFastTail() throws {
        let (root, _, files) = try fixture(children: 1, rootStartOffset: -700)
        defer { try? FileManager.default.removeItem(at: root) }
        let rootFile = try XCTUnwrap(files[rootID])
        try appendLongSyntheticActivity(to: rootFile)
        let output: [String: Any] = ["type": "response_item",
            "payload": ["type": "function_call_output", "output": String(repeating: "x", count: 100_000)]]
        var bytes = try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys])
        XCTAssertFalse(CodexUniqueJSONKeys.accepts(bytes), "Identity parsing must retain its existing size limit")
        XCTAssertTrue(CodexUniqueJSONKeys.accepts(bytes, maximumBytes: 1_048_576))
        let duplicate = Data("{\"type\":\"response_item\",\"type\":\"event_msg\",\"payload\":{}}".utf8)
        XCTAssertFalse(CodexUniqueJSONKeys.accepts(duplicate, maximumBytes: 1_048_576))
        bytes.append(10)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let ending: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(-650)),
                                     "type": "event_msg", "payload": ["type": "task_complete", "turn_id": "synthetic-turn"]]
        bytes.append(try JSONSerialization.data(withJSONObject: ending, options: [.sortedKeys])); bytes.append(10)
        let handle = try FileHandle(forWritingTo: rootFile)
        try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.close()
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: rootFile.path)
        let reader = CodexTaskReader(codexHome: root)
        let since = Date().addingTimeInterval(-60)
        var snapshot = try reader.readSnapshot(observedSince: since)
        for _ in 0..<20 where !snapshot.terminalIDs.contains(rootID) {
            reader.waitForAmbiguousObservationForTests()
            snapshot = try reader.readSnapshot(observedSince: since)
        }
        XCTAssertTrue(snapshot.terminalIDs.contains(rootID))
        XCTAssertEqual(snapshot.terminalEvidence[rootID]?.startKey, "turn:synthetic-turn")
    }

    func testColdRootCacheInvalidatesSameFileSameSizeRewrite() throws {
        let (root, _, files) = try fixture(children: 1, rootStartOffset: -700)
        defer { try? FileManager.default.removeItem(at: root) }
        let rootFile = try XCTUnwrap(files[rootID])
        try appendLongSyntheticActivity(to: rootFile)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let ending: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(-650)),
                                     "type": "event_msg", "payload": ["type": "task_complete", "turn_id": "synthetic-turn"]]
        var bytes = try JSONSerialization.data(withJSONObject: ending, options: [.sortedKeys]); bytes.append(10)
        let writer = try FileHandle(forWritingTo: rootFile)
        try writer.seekToEnd(); try writer.write(contentsOf: bytes); try writer.close()
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: rootFile.path)
        let since = Date().addingTimeInterval(-60)
        let counter = ColdReadCounter()
        let reader = CodexTaskReader(codexHome: root, afterColdTailReadForTests: { counter.add($0) })
        var snapshot = try reader.readSnapshot(observedSince: since)
        for _ in 0..<20 where snapshot.terminalEvidence[rootID] == nil {
            reader.waitForAmbiguousObservationForTests(); snapshot = try reader.readSnapshot(observedSince: since)
        }
        XCTAssertEqual(snapshot.terminalEvidence[rootID]?.startKey, "turn:synthetic-turn")
        let before = try FileManager.default.attributesOfItem(atPath: rootFile.path)
        let oldModified = try XCTUnwrap(before[.modificationDate] as? Date)
        let original = try String(contentsOf: rootFile, encoding: .utf8)
        let rewritten = original.replacingOccurrences(of: "synthetic-turn", with: "different-turn")
        XCTAssertNotEqual(original, rewritten)
        XCTAssertEqual(original.utf8.count, rewritten.utf8.count)
        let rewrite = try FileHandle(forWritingTo: rootFile)
        try rewrite.truncate(atOffset: 0); try rewrite.write(contentsOf: Data(rewritten.utf8)); try rewrite.close()
        try FileManager.default.setAttributes([.modificationDate: oldModified], ofItemAtPath: rootFile.path)
        let after = try FileManager.default.attributesOfItem(atPath: rootFile.path)
        XCTAssertEqual(before[.systemFileNumber] as? NSNumber, after[.systemFileNumber] as? NSNumber)
        XCTAssertEqual(before[.size] as? NSNumber, after[.size] as? NSNumber)
        XCTAssertEqual(before[.modificationDate] as? Date, after[.modificationDate] as? Date)
        counter.reset()
        snapshot = try reader.readSnapshot(observedSince: since)
        for _ in 0..<20 where snapshot.terminalEvidence[rootID]?.startKey != "turn:different-turn" {
            reader.waitForAmbiguousObservationForTests(); snapshot = try reader.readSnapshot(observedSince: since)
        }
        XCTAssertEqual(snapshot.terminalEvidence[rootID]?.startKey, "turn:different-turn")
        XCTAssertGreaterThan(counter.bytes, 0, "A rewritten file must not reuse the cached ending")
    }

    func testIncrementalColdRootRejectsUnreliableEndings() throws {
        for scenario in ["wrong-turn", "rollback", "duplicate", "oversized"] {
            let (root, _, files) = try fixture(children: 1, rootStartOffset: -700)
            defer { try? FileManager.default.removeItem(at: root) }
            let rootFile = try XCTUnwrap(files[rootID])
            try appendLongSyntheticActivity(to: rootFile, repetitions: 8_200)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let timestamp = formatter.string(from: Date().addingTimeInterval(-650))
            let handle = try FileHandle(forWritingTo: rootFile)
            try handle.seekToEnd()
            if scenario == "duplicate" {
                let raw = "{\"timestamp\":\"\(timestamp)\",\"type\":\"event_msg\",\"payload\":{\"type\":\"task_complete\",\"turn_id\":\"synthetic-turn\",\"turn_id\":\"different-turn\"}}\n"
                try handle.write(contentsOf: Data(raw.utf8))
            } else {
                if scenario == "oversized" {
                    let large: [String: Any] = ["type": "response_item", "payload": ["type": "message", "content": String(repeating: "x", count: 1_048_576)]]
                    var data = try JSONSerialization.data(withJSONObject: large, options: [.sortedKeys]); data.append(10)
                    try handle.write(contentsOf: data)
                }
                let ending: [String: Any] = ["timestamp": timestamp, "type": "event_msg",
                    "payload": ["type": "task_complete", "turn_id": scenario == "wrong-turn" ? "different-turn" : "synthetic-turn"]]
                var data = try JSONSerialization.data(withJSONObject: ending, options: [.sortedKeys]); data.append(10)
                try handle.write(contentsOf: data)
                if scenario == "rollback" {
                    let rollback: [String: Any] = ["timestamp": timestamp, "type": "event_msg",
                                                   "payload": ["type": "thread_rolled_back", "num_turns": 1]]
                    var data = try JSONSerialization.data(withJSONObject: rollback, options: [.sortedKeys]); data.append(10)
                    try handle.write(contentsOf: data)
                }
            }
            try handle.close()
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: rootFile.path)
            let counter = ColdReadCounter()
            let reader = CodexTaskReader(codexHome: root, afterColdTailReadForTests: { counter.add($0) })
            let since = Date().addingTimeInterval(-60)
            var snapshot = try reader.readSnapshot(observedSince: since)
            var readHistory = counter.bytes > 0
            var finished = false
            for _ in 0..<20 {
                reader.waitForAmbiguousObservationForTests(); counter.reset()
                snapshot = try reader.readSnapshot(observedSince: since)
                XCTAssertLessThanOrEqual(counter.bytes, 16_777_216, scenario)
                if counter.bytes > 0 { readHistory = true }
                if readHistory && counter.bytes == 0 && snapshot.verifiedAgentIdentities[rootID] != nil { finished = true; break }
            }
            XCTAssertTrue(finished, scenario)
            XCTAssertFalse(snapshot.terminalIDs.contains(rootID), scenario)
            XCTAssertNil(snapshot.terminalEvidence[rootID], scenario)
        }
    }

    func testIncrementalColdRootDiscardsProgressAfterNewTurn() throws {
        let (root, _, files) = try fixture(children: 1, rootStartOffset: -700)
        defer { try? FileManager.default.removeItem(at: root) }
        let rootFile = try XCTUnwrap(files[rootID])
        try appendLongSyntheticActivity(to: rootFile, repetitions: 8_200)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func append(_ type: String, _ turn: String, _ offset: TimeInterval) throws {
            let event: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(offset)),
                                        "type": "event_msg", "payload": ["type": type, "turn_id": turn]]
            var data = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys]); data.append(10)
            let handle = try FileHandle(forWritingTo: rootFile)
            try handle.seekToEnd(); try handle.write(contentsOf: data); try handle.close()
        }
        try append("task_complete", "synthetic-turn", -650)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: rootFile.path)
        let counter = ColdReadCounter()
        let reader = CodexTaskReader(codexHome: root, afterColdTailReadForTests: { counter.add($0) })
        let since = Date().addingTimeInterval(-60)
        var snapshot = try reader.readSnapshot(observedSince: since)
        for _ in 0..<20 where snapshot.verifiedAgentIdentities[rootID] == nil {
            reader.waitForAmbiguousObservationForTests(); counter.reset()
            snapshot = try reader.readSnapshot(observedSince: since)
        }
        XCTAssertNotNil(snapshot.verifiedAgentIdentities[rootID])
        XCTAssertGreaterThan(counter.bytes, 1_310_720, "A forward slice must be stored before the mutation")
        XCTAssertFalse(snapshot.terminalIDs.contains(rootID))
        try append("task_started", "new-parent-turn", 1)
        snapshot = try reader.readSnapshot(observedSince: since)
        for _ in 0..<20 where !snapshot.tasks.contains(where: { $0.id == rootID && $0.startKey == "turn:new-parent-turn" }) {
            reader.waitForAmbiguousObservationForTests(); snapshot = try reader.readSnapshot(observedSince: since)
        }
        XCTAssertTrue(snapshot.tasks.contains { $0.id == rootID && $0.startKey == "turn:new-parent-turn" })
        XCTAssertFalse(snapshot.terminalIDs.contains(rootID))
    }

    func testColdRootsShareBudgetAndLaterPassMakesProgress() throws {
        let root = try codexSyntheticDirectory(prefix: "aitm-agent-proof-budget-")
        defer { try? FileManager.default.removeItem(at: root) }
        let otherRoot = "10000000-0000-0000-0000-000000000002"
        let parents = [rootID, otherRoot]
        let children = [childID(1), childID(2)]
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var index = Data()
        for (position, pair) in zip(parents, children).enumerated() {
            let (parent, child) = pair
            let file = try rollout(root, id: parent, parent: nil, startOffset: -700)
            _ = try rollout(root, id: child, parent: parent)
            try appendLongSyntheticActivity(to: file, repetitions: position == 0 ? 13_000 : 8_200)
            let ending: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(-650)),
                                         "type": "event_msg", "payload": ["type": "task_complete", "turn_id": "synthetic-turn"]]
            var data = try JSONSerialization.data(withJSONObject: ending, options: [.sortedKeys]); data.append(10)
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: data); try handle.close()
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            XCTAssertGreaterThan((attributes[.size] as? NSNumber)?.uint64Value ?? 0, 8_388_608)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: file.path)
            for id in [parent, child] {
                index.append(try JSONSerialization.data(withJSONObject: ["id": id, "thread_name": "Synthetic task"], options: [.sortedKeys]))
                index.append(10)
            }
        }
        try index.write(to: root.appendingPathComponent("session_index.jsonl"))
        let since = Date().addingTimeInterval(-60)
        let counter = ColdReadCounter()
        let progress = ColdProgressTracker()
        let reader = CodexTaskReader(codexHome: root, afterColdTailReadForTests: { counter.add($0) },
                                     afterColdProgressForTests: { progress.record($0, $1) })
        let expectedIDs = Set(parents + children)
        var warm = try reader.readSnapshot(observedSince: since, previouslyObserved: Set(parents))
        for _ in 0..<30 where !expectedIDs.isSubset(of: Set(warm.verifiedAgentIdentities.keys)) {
            reader.waitForAmbiguousObservationForTests()
            warm = try reader.readSnapshot(observedSince: since, previouslyObserved: Set(parents))
        }
        XCTAssertTrue(expectedIDs.isSubset(of: Set(warm.verifiedAgentIdentities.keys)))
        counter.reset()
        let first = try reader.readSnapshot(observedSince: since)
        XCTAssertLessThanOrEqual(counter.bytes, 16_777_216)
        XCTAssertFalse(first.terminalIDs.contains(rootID))
        XCTAssertFalse(first.terminalIDs.contains(otherRoot))
        XCTAssertGreaterThan(progress.offset(rootID), 0)
        XCTAssertGreaterThan(progress.offset(otherRoot), 0, "The second long root must progress while the first is pending")
        var second = first
        var smallerFinishedFirst = false
        for _ in 0..<20 where !Set(parents).isSubset(of: second.terminalIDs) {
            counter.reset()
            second = try reader.readSnapshot(observedSince: since)
            XCTAssertLessThanOrEqual(counter.bytes, 16_777_216)
            if second.terminalIDs.contains(otherRoot) && !second.terminalIDs.contains(rootID) { smallerFinishedFirst = true }
        }
        XCTAssertTrue(smallerFinishedFirst, "The smaller root must finish without waiting for the larger one")
        XCTAssertTrue(Set(parents).isSubset(of: second.terminalIDs))
        XCTAssertTrue(progress.resetIDs.isEmpty, "Unchanged root cursors must not restart")
        counter.reset()
        let third = try reader.readSnapshot(observedSince: since)
        XCTAssertTrue(Set(parents).isSubset(of: third.terminalIDs))
        XCTAssertEqual(counter.bytes, 0)
    }

    func testMoreThanSixteenColdRootsKeepTheirProgress() throws {
        let root = try codexSyntheticDirectory(prefix: "aitm-agent-proof-many-")
        defer { try? FileManager.default.removeItem(at: root) }
        let parents = (1...20).map { String(format: "10000000-0000-0000-0000-%012d", $0) }
        let children = (1...20).map(childID)
        let expectedParents = Set(parents)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var index = Data()
        for (parent, child) in zip(parents, children) {
            let file = try rollout(root, id: parent, parent: nil, startOffset: -700)
            _ = try rollout(root, id: child, parent: parent)
            try appendLongSyntheticActivity(to: file, repetitions: 5_000)
            let ending: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(-650)),
                "type": "event_msg", "payload": ["type": "task_complete", "turn_id": "synthetic-turn"]]
            var bytes = try JSONSerialization.data(withJSONObject: ending, options: [.sortedKeys]); bytes.append(10)
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.close()
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: file.path)
            for id in [parent, child] {
                index.append(try JSONSerialization.data(withJSONObject: ["id": id, "thread_name": "Synthetic task"], options: [.sortedKeys]))
                index.append(10)
            }
        }
        try index.write(to: root.appendingPathComponent("session_index.jsonl"))
        let since = Date().addingTimeInterval(-60)
        let counter = ColdReadCounter()
        let progress = ColdProgressTracker()
        let reader = CodexTaskReader(codexHome: root, afterColdTailReadForTests: { counter.add($0) },
                                     afterColdProgressForTests: { progress.record($0, $1) })
        let expectedProofs = Set(parents + children)
        var verified: Set<String> = []
        for _ in 0..<80 where !expectedProofs.isSubset(of: verified) {
            let warm = try reader.readSnapshot(observedSince: since, previouslyObserved: expectedParents)
            verified.formUnion(warm.verifiedAgentIdentities.keys)
            reader.waitForAmbiguousObservationForTests()
        }
        XCTAssertTrue(expectedProofs.isSubset(of: verified), "All synthetic chains must be selected over time")
        var completed: Set<String> = []
        for _ in 0..<100 where !expectedParents.isSubset(of: completed) {
            counter.reset()
            let snapshot = try reader.readSnapshot(observedSince: since)
            XCTAssertLessThanOrEqual(counter.bytes, 16_777_216)
            completed.formUnion(snapshot.terminalIDs)
        }
        XCTAssertTrue(expectedParents.isSubset(of: completed), "Every selected root must eventually reach its ending")
        for id in parents { XCTAssertGreaterThan(progress.offset(id), 0, id) }
        XCTAssertTrue(progress.resetIDs.isEmpty, "Unchanged cursors must survive rotation across more than sixteen roots")
    }

    func testColdRootTerminalRequiresCompleteUnambiguousRescan() throws {
        for scenario in ["competing", "limit"] {
            let (root, ids, files) = try fixture(children: 1, rootStartOffset: -700)
            defer { try? FileManager.default.removeItem(at: root) }
            let rootFile = try XCTUnwrap(files[rootID])
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let event: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(-650)),
                                        "type": "event_msg", "payload": ["type": "task_complete", "turn_id": "synthetic-turn"]]
            var bytes = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys])
            bytes.append(10)
            let handle = try FileHandle(forWritingTo: rootFile)
            try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.close()
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: rootFile.path)
            if scenario == "limit" {
                let folder = rootFile.deletingLastPathComponent()
                for number in 0..<270 {
                    try Data().write(to: folder.appendingPathComponent("synthetic-noise-\(number).jsonl"))
                }
            }
            let mutation = Mutation()
            if scenario == "competing" {
                mutation.schedule { _ = try self.rollout(root, id: self.rootID, parent: nil, suffix: "02") }
            } else {
                mutation.schedule { }
            }
            let reader = CodexTaskReader(codexHome: root, beforeColdTerminalRecheckForTests: { mutation.run() })
            let since = Date().addingTimeInterval(-60)
            var snapshot = try reader.readSnapshot(observedSince: since)
            for _ in 0..<20 where snapshot.verifiedAgentIdentities[rootID] == nil {
                reader.waitForAmbiguousObservationForTests()
                snapshot = try reader.readSnapshot(observedSince: since)
            }
            XCTAssertTrue(snapshot.tasks.contains { $0.id == ids[0] }, scenario)
            if scenario == "competing" {
                let result = mutation.result()
                XCTAssertTrue(result.0)
                XCTAssertNil(result.1)
            } else {
                XCTAssertNotNil(snapshot.verifiedAgentIdentities[rootID], "The bounded rescan must be reached")
                XCTAssertTrue(mutation.result().0, "The limited rescan must actually run")
            }
            XCTAssertFalse(snapshot.terminalIDs.contains(rootID), scenario)
            XCTAssertNil(snapshot.terminalEvidence[rootID], scenario)
            XCTAssertTrue(snapshot.isPartial, scenario)
        }
    }

    @MainActor
    func testTwentyFourFinishedAgentsLeaveCountAndNewTurnReturns() throws {
        let (root, ids, files) = try fixture(children: 24)
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = CodexTaskReader(codexHome: root)
        let store = TaskStore(codexReader: reader,
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("no-claude")),
                              previewTasks: [])
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func append(_ kind: String, turn: String, to file: URL, offset: TimeInterval) throws {
            let row: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(offset)),
                                      "type": "event_msg", "payload": ["type": kind, "turn_id": turn]]
            var data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
            data.append(10)
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: data); try handle.close()
        }
        for file in files.values { try append("task_started", turn: "bulk-turn", to: file, offset: 1) }
        var initialCount = false
        for _ in 0..<80 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 24 { initialCount = true; break }
        }
        XCTAssertTrue(initialCount, "All 24 started agents must belong to the same chat")
        guard initialCount else { return }
        for (index, id) in ids.enumerated() {
            try append(index.isMultiple(of: 2) ? "task_complete" : "turn_aborted",
                       turn: "bulk-turn", to: try XCTUnwrap(files[id]), offset: 2)
        }
        var allFinished = false
        for _ in 0..<80 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if let card = store.tasks.first(where: { $0.id == rootID }),
               card.codexAgentCount == 0, card.codexAgents?.isEmpty == true { allFinished = true; break }
        }
        XCTAssertTrue(allFinished, "An open relationship does not mean its last turn is still running")
        let resumedID = try XCTUnwrap(ids.last)
        try append("task_started", turn: "resumed-turn", to: try XCTUnwrap(files[resumedID]), offset: 3)
        var oneResumed = false
        for _ in 0..<80 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if let card = store.tasks.first(where: { $0.id == rootID }),
               card.codexAgentCount == 1, card.codexAgents?.first?.id == resumedID { oneResumed = true; break }
        }
        XCTAssertTrue(oneResumed, "A newly started turn must return only that agent to the same chat")
    }

    func testFingerprintRechecksStampAfterConcurrentAppend() throws {
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = try XCTUnwrap(ids.first), file = try XCTUnwrap(files[id])
        let mutation = Mutation()
        let reader = CodexTaskReader(codexHome: root, afterAppendFingerprintForTests: { candidate in
            if candidate == id { mutation.run() }
        })
        let observedSince = Date().addingTimeInterval(-60)
        let initial = try awaitProof(reader, id: id)
        let old = try XCTUnwrap(initial.tasks.first(where: { $0.id == id }))
        func append(_ payload: [String: Any]) throws {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let row: [String: Any] = ["timestamp": formatter.string(from: Date()), "type": "event_msg", "payload": payload]
            var bytes = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
            bytes.append(10)
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.close()
        }
        try append(["type": "task_complete", "turn_id": "synthetic-turn"])
        try append(["type": "task_started", "turn_id": "next"])
        try append(["type": "task_complete", "turn_id": "next"])
        mutation.schedule { try append(["type": "agent_message", "message": "synthetic"] ) }
        var changedSnapshot: CodexTaskSnapshot?
        for _ in 0..<30 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [rootID, id])
            if mutation.result().0 { changedSnapshot = snapshot; break }
            reader.waitForAmbiguousObservationForTests()
        }
        XCTAssertTrue(mutation.result().0)
        XCTAssertNil(mutation.result().1)
        let snapshot = try XCTUnwrap(changedSnapshot)
        XCTAssertNil(snapshot.verifiedAppendProofs[id], "An append after hashing must invalidate the proof")
        var guardState = CodexTerminalGuard()
        let reconciled = guardState.reconcile(snapshot, previous: [old])
        XCTAssertFalse(reconciled.terminalIDs.contains(id), "A changed proof must not hide the older live turn")
    }

    func testOverflowedHistoryAcceptsReaderProvenRestartWithoutOldReplay() throws {
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = try XCTUnwrap(ids.first), file = try XCTUnwrap(files[id])
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func row(_ kind: String, _ turn: String) throws -> Data {
            let value: [String: Any] = ["timestamp": formatter.string(from: Date()), "type": "event_msg",
                                       "payload": ["type": kind, "turn_id": turn]]
            var bytes = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
            bytes.append(10)
            return bytes
        }
        func append(_ bytes: Data) throws {
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.close()
        }
        var history = Data()
        for number in 0..<128 {
            try history.append(row("task_started", "turn-\(number)"))
            try history.append(row("task_complete", "turn-\(number)"))
        }
        try history.append(row("task_started", "turn-128"))
        try append(history)
        let observedSince = Date().addingTimeInterval(-60)
        let reader = CodexTaskReader(codexHome: root)
        let initial = try awaitProof(reader, id: id)
        let parent = try XCTUnwrap(initial.tasks.first(where: { $0.id == rootID }))
        let current = try XCTUnwrap(initial.tasks.first(where: { $0.id == id }))
        let rootProof = try XCTUnwrap(initial.verifiedAgentIdentities[rootID])
        let childProof = try XCTUnwrap(initial.verifiedAgentIdentities[id])
        let proofs = [rootID: rootProof, id: childProof]
        var retention = CodexAgentRetention()
        var old = current
        for number in 0..<128 {
            old.startKey = "turn:turn-\(number)"
            _ = retention.observe(tasks: [parent, old], identities: proofs)
            let ended = CodexTerminalEvidence(file: childProof.file, startKey: old.startKey)
            _ = retention.observe(tasks: [parent], identities: proofs, terminalEvidence: [id: ended])
        }
        let currentState = retention.observe(tasks: [parent, current], identities: proofs)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, current], groups: currentState.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 1)
        try append(row("task_complete", "turn-128"))
        var ending: CodexTaskSnapshot?
        for _ in 0..<30 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [rootID, id])
            if snapshot.terminalEvidence[id] != nil && snapshot.terminalActivities[id] != nil { ending = snapshot; break }
            reader.waitForAmbiguousObservationForTests()
        }
        let terminal = try XCTUnwrap(ending)
        let ended = retention.observe(tasks: [parent], identities: terminal.verifiedAgentIdentities,
                                      terminalEvidence: terminal.terminalEvidence,
                                      terminalActivities: terminal.terminalActivities)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent], groups: ended.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 0)
        old.startKey = "turn:turn-0"
        let replay = retention.observe(tasks: [parent, old], identities: proofs)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, old], groups: replay.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 0)
        try append(row("task_started", "turn-129"))
        var restarted: CodexTaskSnapshot?
        for _ in 0..<30 {
            let snapshot = try reader.readSnapshot(observedSince: observedSince, previouslyObserved: [rootID, id])
            if snapshot.verifiedAppendProofs[id] != nil && snapshot.verifiedAgentIdentities[id] != nil {
                restarted = snapshot; break
            }
            reader.waitForAmbiguousObservationForTests()
        }
        let resumed = try XCTUnwrap(restarted)
        let grouped = retention.observe(tasks: resumed.tasks, identities: resumed.verifiedAgentIdentities,
                                        continuityProofs: resumed.verifiedAppendProofs)
        let card = CodexTaskGrouping.makeRetainedProjection(resumed.tasks, groups: grouped.groups, titles: [:])
        XCTAssertEqual(card.tasks.first(where: { $0.id == rootID })?.codexAgentCount, 1,
                       "A real new start should recover after overflow without reviving an old one")
    }

    @MainActor
    func testFinishedAgentRecordAndFinishedRootWithLiveChild() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let (root, ids, files) = try fixture(children: 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = CodexTaskReader(codexHome: root)
        let store = TaskStore(codexReader: reader,
                              claudeReader: ClaudeTaskReader(eventFile: root.appendingPathComponent("no-claude")),
                              previewTasks: [])
        Thread.sleep(forTimeInterval: 0.02)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func append(_ payload: [String: Any], to file: URL, offset: TimeInterval) throws {
            let row: [String: Any] = ["timestamp": formatter.string(from: Date().addingTimeInterval(offset)),
                                      "type": "event_msg", "payload": payload]
            var data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
            data.append(10)
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd(); try handle.write(contentsOf: data); try handle.close()
        }
        for file in files.values {
            try append(["type": "task_started", "turn_id": "store-turn"], to: file, offset: 1)
        }
        var found = false
        for _ in 0..<20 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 1 { found = true; break }
        }
        XCTAssertTrue(found)
        guard found else { return }
        let childFile = try XCTUnwrap(files[ids[0]])
        let parentFile = try XCTUnwrap(files[rootID])
        try append(["type": "agent_message", "phase": "commentary", "message": "Checked fixtures"],
                   to: childFile, offset: 2)
        try append(["type": "task_complete", "turn_id": "store-turn"], to: childFile, offset: 3)
        var finishedHidden = false
        for _ in 0..<12 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if let card = store.tasks.first(where: { $0.id == rootID }),
               card.codexAgentCount == 0, card.codexAgents?.isEmpty == true {
                finishedHidden = true; break
            }
        }
        XCTAssertTrue(finishedHidden, "The finished turn must leave the running count and detail list")

        try append(["type": "task_started", "turn_id": "child-next"], to: childFile, offset: 4)
        var childResumed = false
        for _ in 0..<20 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 1 { childResumed = true; break }
        }
        XCTAssertTrue(childResumed, "A newly started child turn must return to the same chat")

        try append(["type": "turn_aborted", "turn_id": "child-next"], to: childFile, offset: 5)
        var interruptedHidden = false
        for _ in 0..<12 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 0 { interruptedHidden = true; break }
        }
        XCTAssertTrue(interruptedHidden, "An interrupted turn must leave the running count")
        try append(["type": "task_started", "turn_id": "child-third"], to: childFile, offset: 6)
        var childResumedAgain = false
        for _ in 0..<20 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 1 { childResumedAgain = true; break }
        }
        XCTAssertTrue(childResumedAgain)

        // Two complete child turns can pass between source polls. The older
        // displayed turn must not remain running after the later turn ended.
        try append(["type": "task_complete", "turn_id": "child-third"], to: childFile, offset: 7)
        try append(["type": "task_started", "turn_id": "child-missed"], to: childFile, offset: 8)
        try append(["type": "task_complete", "turn_id": "child-missed"], to: childFile, offset: 9)
        var missedEndingHidden = false
        for _ in 0..<20 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 0 { missedEndingHidden = true; break }
        }
        XCTAssertTrue(missedEndingHidden, "An intervening start and ending must not leave the older turn running")
        try append(["type": "task_started", "turn_id": "child-fourth"], to: childFile, offset: 10)
        var resumedAfterMissedTurn = false
        for _ in 0..<20 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 1 { resumedAfterMissedTurn = true; break }
        }
        XCTAssertTrue(resumedAfterMissedTurn, "A new start after the missed turn must be counted")

        try append(["type": "task_complete", "turn_id": "store-turn"], to: parentFile, offset: 11)
        var parentEnded = false
        for _ in 0..<12 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if !store.tasks.contains(where: { $0.id == rootID || $0.id.hasSuffix(rootID) }) &&
                !store.tasks.contains(where: { $0.id == ids[0] }) {
                parentEnded = true; break
            }
        }
        XCTAssertTrue(parentEnded, "Neither the finished chat nor its child may reappear")
        try append(["type": "task_started", "turn_id": "parent-next"], to: parentFile, offset: 12)
        var resumed = false
        for _ in 0..<20 {
            store.refresh(); waitForCodexRead(store); reader.waitForAmbiguousObservationForTests()
            if store.tasks.first(where: { $0.id == rootID })?.codexAgentCount == 1 { resumed = true; break }
        }
        XCTAssertTrue(resumed, "A newly verified parent turn becomes visible")
    }
}
