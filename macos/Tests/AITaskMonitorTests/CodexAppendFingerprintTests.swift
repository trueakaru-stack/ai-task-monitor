import Foundation
import XCTest
@testable import AITaskMonitor

final class CodexAppendFingerprintTests: XCTestCase {
    private let session = "20000000-0000-0000-0000-000000000001"
    private let file = CodexFileIdentity(device: 1, inode: 2)
    private let header = Data(repeating: 7, count: 32)

    private func state(_ turn: String, terminal: Bool = false) -> CodexLifecycleState {
        var value = CodexLifecycleState()
        value.turnID = turn
        value.startKey = "turn:" + turn
        value.running = !terminal
        value.terminal = terminal
        value.sawStart = true
        return value
    }

    private func stamp(_ data: Data, version: Int64, header: Data? = nil,
                       file: CodexFileIdentity? = nil) -> CodexAppendFingerprintCache.Stamp {
        CodexAppendFingerprintCache.Stamp(path: "/synthetic/agent.jsonl", file: file ?? self.file,
            size: UInt64(data.count), modifiedSeconds: version, modifiedNanoseconds: 0,
            changedSeconds: version, changedNanoseconds: 0, headerDigest: header ?? self.header)
    }

    private func event(_ kind: String, _ turn: String) throws -> Data {
        let record: [String: Any] = ["timestamp": "2026-01-01T00:00:00Z", "type": "event_msg",
                                     "payload": ["type": kind, "turn_id": turn]]
        var bytes = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        bytes.append(10)
        return bytes
    }

    private func oldData() -> Data {
        var bytes = Data(repeating: 0x61, count: 5_242_880)
        bytes.append(10)
        return bytes
    }

    private func pass(_ cache: CodexAppendFingerprintCache, bytes: Data,
                      state: CodexLifecycleState, stamp: CodexAppendFingerprintCache.Stamp,
                      budget: inout Int) throws -> CodexAppendFingerprintCache.Proof? {
        try cache.observe(id: session, stamp: stamp, state: state, budget: &budget) { offset, count in
            bytes.subdata(in: Int(offset)..<(Int(offset) + count))
        }
    }

    private func warm(_ cache: CodexAppendFingerprintCache, bytes: Data,
                      stamp: CodexAppendFingerprintCache.Stamp) throws {
        for _ in 0..<2 {
            var budget = 8_388_608
            XCTAssertNil(try pass(cache, bytes: bytes, state: state("A"), stamp: stamp, budget: &budget))
            XCTAssertGreaterThanOrEqual(budget, 4_194_304, "One file cannot monopolize the shared read budget")
        }
    }

    func testLargePrefixProvesMissedTurnAndRevalidates() throws {
        let cache = CodexAppendFingerprintCache(), baseline = oldData()
        try warm(cache, bytes: baseline, stamp: stamp(baseline, version: 1))
        var after = baseline
        try after.append(event("task_complete", "A"))
        try after.append(event("task_started", "B"))
        try after.append(event("task_complete", "B"))
        let finalStamp = stamp(after, version: 2)
        var proof: CodexAppendFingerprintCache.Proof?
        for _ in 0..<3 {
            var budget = 8_388_608
            proof = try pass(cache, bytes: after, state: state("B", terminal: true), stamp: finalStamp,
                             budget: &budget) ?? proof
        }
        XCTAssertEqual(proof?.precedingStartKey, "turn:A")
        XCTAssertEqual(proof?.currentStartKey, "turn:B")
        XCTAssertEqual(proof?.currentIsTerminal, true)
        var revalidationBudget = 8_388_608
        XCTAssertEqual(try pass(cache, bytes: after, state: state("B", terminal: true), stamp: finalStamp,
                                budget: &revalidationBudget), proof)
        XCTAssertEqual(revalidationBudget, 8_388_608)

        try after.append(event("task_started", "C"))
        var next: CodexAppendFingerprintCache.Proof?
        for _ in 0..<3 {
            var budget = 8_388_608
            next = try pass(cache, bytes: after, state: state("C"), stamp: stamp(after, version: 3),
                            budget: &budget) ?? next
        }
        XCTAssertEqual(next?.precedingStartKey, "turn:B")
        XCTAssertEqual(next?.currentStartKey, "turn:C")
        XCTAssertEqual(next?.currentIsTerminal, false)
    }

    func testChangedMiddleWithSameHeaderAndEndsCannotProveContinuity() throws {
        let cache = CodexAppendFingerprintCache(), baseline = oldData()
        try warm(cache, bytes: baseline, stamp: stamp(baseline, version: 1))
        var changed = baseline
        changed[changed.count / 2] = 0x62
        XCTAssertEqual(changed.prefix(128), baseline.prefix(128))
        XCTAssertEqual(changed.suffix(128), baseline.suffix(128))
        try changed.append(event("task_complete", "A"))
        try changed.append(event("task_started", "B"))
        try changed.append(event("task_complete", "B"))
        for _ in 0..<4 {
            var budget = 8_388_608
            XCTAssertNil(try pass(cache, bytes: changed, state: state("B", terminal: true),
                                  stamp: stamp(changed, version: 2), budget: &budget))
        }
    }

    func testChangedFileBeforeBaselineCompletesCannotProveOldState() throws {
        let cache = CodexAppendFingerprintCache(), baseline = oldData()
        var budget = 8_388_608
        XCTAssertNil(try pass(cache, bytes: baseline, state: state("A"),
                              stamp: stamp(baseline, version: 1), budget: &budget))
        var after = baseline
        try after.append(event("task_complete", "A"))
        try after.append(event("task_started", "B"))
        try after.append(event("task_complete", "B"))
        for _ in 0..<4 {
            budget = 8_388_608
            XCTAssertNil(try pass(cache, bytes: after, state: state("B", terminal: true),
                                  stamp: stamp(after, version: 2), budget: &budget))
        }
    }

    func testChangedHeaderOrFileIdentityCannotReuseBaseline() throws {
        for replaceHeader in [false, true] {
            let cache = CodexAppendFingerprintCache(), baseline = oldData()
            try warm(cache, bytes: baseline, stamp: stamp(baseline, version: 1))
            var after = baseline
            try after.append(event("task_complete", "A"))
            try after.append(event("task_started", "B"))
            try after.append(event("task_complete", "B"))
            let altered = stamp(after, version: 2,
                header: replaceHeader ? Data(repeating: 8, count: 32) : header,
                file: replaceHeader ? file : CodexFileIdentity(device: 1, inode: 3))
            for _ in 0..<4 {
                var budget = 8_388_608
                XCTAssertNil(try pass(cache, bytes: after, state: state("B", terminal: true),
                                      stamp: altered, budget: &budget))
            }
        }
    }

    func testContinuousAppendDoesNotPretendToHaveAnOldFingerprint() throws {
        let cache = CodexAppendFingerprintCache()
        var bytes = oldData()
        for version in 1...4 {
            var budget = 8_388_608
            XCTAssertNil(try pass(cache, bytes: bytes, state: state("A"),
                                  stamp: stamp(bytes, version: Int64(version)), budget: &budget))
            bytes.append(10)
        }
        try bytes.append(event("task_complete", "A"))
        try bytes.append(event("task_started", "B"))
        try bytes.append(event("task_complete", "B"))
        for _ in 0..<4 {
            var budget = 8_388_608
            XCTAssertNil(try pass(cache, bytes: bytes, state: state("B", terminal: true),
                                  stamp: stamp(bytes, version: 5), budget: &budget),
                         "Changing a file faster than the bounded baseline may prevent proof")
        }
    }

    func testCompletedPartialRecordFormsNewBaselineBeforeLaterTurn() throws {
        let cache = CodexAppendFingerprintCache()
        var bytes = Data("synthetic\npartial".utf8)
        var budget = 8_388_608
        XCTAssertNil(try pass(cache, bytes: bytes, state: state("A"), stamp: stamp(bytes, version: 1), budget: &budget))
        bytes.append(Data(" record\n".utf8))
        for _ in 0..<2 {
            budget = 8_388_608
            XCTAssertNil(try pass(cache, bytes: bytes, state: state("A"), stamp: stamp(bytes, version: 2), budget: &budget))
        }
        try bytes.append(event("task_complete", "A"))
        try bytes.append(event("task_started", "B"))
        try bytes.append(event("task_complete", "B"))
        budget = 8_388_608
        let proof = try pass(cache, bytes: bytes, state: state("B", terminal: true),
                             stamp: stamp(bytes, version: 3), budget: &budget)
        XCTAssertEqual(proof?.currentStartKey, "turn:B")
    }

    func testNonEventRecordWithoutPayloadDoesNotInvalidateContinuation() throws {
        let cache = CodexAppendFingerprintCache(), baseline = Data("synthetic\n".utf8)
        try warm(cache, bytes: baseline, stamp: stamp(baseline, version: 1))
        var after = baseline
        after.append(Data("{\"type\":\"other\"}\n".utf8))
        try after.append(event("task_complete", "A"))
        try after.append(event("task_started", "B"))
        try after.append(event("task_complete", "B"))
        var budget = 8_388_608
        let proof = try pass(cache, bytes: after, state: state("B", terminal: true),
                             stamp: stamp(after, version: 2), budget: &budget)
        XCTAssertEqual(proof?.currentStartKey, "turn:B")
    }

    func testTruncatedFinalRecordCannotProveUntilCompleted() throws {
        let cache = CodexAppendFingerprintCache(), baseline = Data("synthetic\n".utf8)
        try warm(cache, bytes: baseline, stamp: stamp(baseline, version: 1))
        var after = baseline
        try after.append(event("task_complete", "A"))
        try after.append(event("task_started", "B"))
        let final = try event("task_complete", "B")
        let split = final.count / 2
        after.append(final.prefix(split))
        var budget = 8_388_608
        XCTAssertNil(try pass(cache, bytes: after, state: state("B", terminal: true),
                              stamp: stamp(after, version: 2), budget: &budget))
        after.append(final.dropFirst(split))
        budget = 8_388_608
        let proof = try pass(cache, bytes: after, state: state("B", terminal: true),
                             stamp: stamp(after, version: 3), budget: &budget)
        XCTAssertEqual(proof?.currentStartKey, "turn:B")
    }

    func testForeignTerminalAndRollbackDoNotProveContinuation() throws {
        for bad in ["foreign-terminal", "rollback"] {
            let cache = CodexAppendFingerprintCache(), baseline = Data("synthetic\n".utf8)
            try warm(cache, bytes: baseline, stamp: stamp(baseline, version: 1))
            var after = baseline
            try after.append(event("task_complete", "A"))
            try after.append(event("task_started", "B"))
            if bad == "rollback" { try after.append(event("thread_rolled_back", "B")) }
            else { try after.append(event("task_complete", "foreign")) }
            try after.append(event("task_complete", "B"))
            var budget = 8_388_608
            XCTAssertNil(try pass(cache, bytes: after, state: state("B", terminal: true),
                                  stamp: stamp(after, version: 2), budget: &budget), bad)
        }
    }
}
