import Foundation
import XCTest
@testable import AITaskMonitor

final class LoopDetectorTests: XCTestCase {
    func testPollsDoNotCombineFailuresAcrossTurns() throws {
        let now = Date()
        let base = now.addingTimeInterval(-30)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func record(_ payload: [String: Any], at offset: TimeInterval) throws -> String {
            let row: [String: Any] = ["timestamp": formatter.string(from: base.addingTimeInterval(offset)),
                                      "type": "event_msg", "payload": payload]
            return String(decoding: try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]), as: UTF8.self)
        }
        func failure(_ id: String, at offset: TimeInterval, thread: String? = nil, turn: String? = nil) throws -> String {
            var payload: [String: Any] = ["type": "item_completed", "item": ["id": id, "type": "CommandExecution",
                "command": ["synthetic"], "cwd": "/synthetic", "status": "failed", "exit_code": 1]]
            if let thread { payload["thread_id"] = thread }
            if let turn { payload["turn_id"] = turn }
            return try record(payload, at: offset)
        }
        func consume(_ lines: [String], with detector: inout LoopDetector, startKey: String,
                     file: CodexFileIdentity = CodexFileIdentity(device: 1, inode: 1)) {
            let events = CodexToolEventParser.parse(tail: lines.joined(separator: "\n"),
                since: base.addingTimeInterval(-1), now: now, sessionID: "session-one", file: file, startKey: startKey)
            for event in events { _ = detector.consume(event, now: now) }
        }

        let firstStart = try record(["type": "task_started", "turn_id": "first"], at: 0)
        let firstFailures = try (1...4).map { try failure("first-\($0)", at: Double($0)) }
        let end = try record(["type": "task_complete", "turn_id": "first"], at: 5)
        let nextStart = try record(["type": "task_started", "turn_id": "second"], at: 6)
        let nextFirst = try failure("second-1", at: 7)
        let firstPoll = [firstStart] + firstFailures
        var detector = LoopDetector()
        var otherTask = LoopDetector()
        consume(firstPoll, with: &detector, startKey: "turn:first")
        consume(firstPoll, with: &otherTask, startKey: "turn:first")
        XCTAssertNil(detector.warning)

        let foreignStart = try record(["type": "task_started", "turn_id": "foreign", "thread_id": "session-two"], at: 5)
        let foreignError = try failure("foreign-error", at: 5, thread: "session-two")
        let wrongTurn = try failure("wrong-turn", at: 5, thread: "session-one", turn: "other")
        consume(firstPoll + [foreignStart, foreignError, wrongTurn], with: &detector, startKey: "turn:first")
        XCTAssertNil(detector.warning, "A different chat or turn must not add failures")
        consume(firstPoll + [foreignStart, foreignError, wrongTurn, try failure("first-5", at: 5)],
                with: &detector, startKey: "turn:first")
        XCTAssertNotNil(detector.warning, "A different chat must not reset the current sequence")

        var secondPoll = firstPoll + [end, nextStart, nextFirst]
        consume(secondPoll, with: &detector, startKey: "turn:second")
        consume(secondPoll, with: &detector, startKey: "turn:second")
        XCTAssertNil(detector.warning, "Overlapping reads must not combine failures across turns")
        consume(firstPoll + [try failure("other-task-5", at: 7)], with: &otherTask, startKey: "turn:first")
        XCTAssertNotNil(otherTask.warning, "A different task must retain its own failure sequence")

        secondPoll += try (2...4).map { try failure("second-\($0)", at: Double($0 + 6)) }
        consume(secondPoll, with: &detector, startKey: "turn:second")
        XCTAssertNil(detector.warning)
        secondPoll.append(try failure("second-5", at: 11))
        consume(secondPoll, with: &detector, startKey: "turn:second")
        XCTAssertNotNil(detector.warning, "Five failures within the new turn must still be detected")

        secondPoll.append(try record(["type": "thread_rolled_back"], at: 12))
        consume(secondPoll, with: &detector, startKey: "turn:second")
        XCTAssertNil(detector.warning, "A rollback must discard the earlier failure sequence")

        var missingStart = LoopDetector()
        consume(firstPoll, with: &missingStart, startKey: "turn:first")
        consume([nextFirst], with: &missingStart, startKey: "turn:second")
        XCTAssertNil(missingStart.warning, "A changed turn resets even if its start is outside the tail")

        var reusedIDs = LoopDetector()
        consume(firstPoll, with: &reusedIDs, startKey: "turn:first")
        let reusedFailures = try (1...5).map { try failure("first-\($0)", at: Double($0 + 6)) }
        consume([nextStart] + reusedFailures, with: &reusedIDs, startKey: "turn:second")
        XCTAssertNotNil(reusedIDs.warning, "Reused item IDs in a new turn must still be counted")

        var replacement = LoopDetector()
        consume(firstPoll, with: &replacement, startKey: "turn:first")
        consume([nextFirst], with: &replacement, startKey: "turn:first",
                file: CodexFileIdentity(device: 1, inode: 2))
        XCTAssertNil(replacement.warning, "A replacement file must not inherit an earlier failure sequence")
        let replacementFailures = try (2...4).map { try failure("replacement-\($0)", at: Double($0 + 6)) }
        consume([nextFirst] + replacementFailures, with: &replacement, startKey: "turn:first",
                file: CodexFileIdentity(device: 1, inode: 2))
        XCTAssertNil(replacement.warning)
        consume([try failure("original-again", at: 11)], with: &replacement, startKey: "turn:first")
        XCTAssertNil(replacement.warning, "Returning to an earlier file must reset the replacement sequence")
    }

    func testRepeatedFailuresWarnAndDismissUntilSequenceResets() {
        let now = Date()
        var detector = LoopDetector()
        for index in 0..<5 {
            XCTAssertEqual(detector.consume(failure(id: "failure-\(index)", at: now.addingTimeInterval(Double(index))), now: now.addingTimeInterval(10)), .toolFailed)
        }
        XCTAssertEqual(detector.warning, LoopWarning(threshold: 5, windowMinutes: 10))
        XCTAssertNil(detector.consume(failure(id: "failure-4", at: now.addingTimeInterval(4)), now: now.addingTimeInterval(10)))
        detector.dismiss()
        XCTAssertNil(detector.warning)
        _ = detector.consume(failure(id: "failure-5", at: now.addingTimeInterval(5)), now: now.addingTimeInterval(10))
        XCTAssertNil(detector.warning)
        _ = detector.consume(event(id: "changed", kind: .fileFinished, at: now.addingTimeInterval(6)), now: now.addingTimeInterval(10))
        for index in 0..<5 {
            _ = detector.consume(failure(id: "next-\(index)", at: now.addingTimeInterval(Double(index + 7))), now: now.addingTimeInterval(20))
        }
        XCTAssertNotNil(detector.warning)
    }

    func testDifferentCommandsCodesSuccessAndUnknownCommandsReset() {
        let now = Date()
        var detector = LoopDetector(threshold: 3, windowMinutes: 10)
        _ = detector.consume(failure(id: "one", at: now), now: now)
        _ = detector.consume(failure(id: "two", at: now.addingTimeInterval(1)), now: now)
        _ = detector.consume(failure(id: "other", at: now.addingTimeInterval(2), command: ["other"]), now: now)
        XCTAssertNil(detector.warning)
        _ = detector.consume(failure(id: "new-code", at: now.addingTimeInterval(3), code: 2), now: now)
        _ = detector.consume(event(id: "success", kind: .commandFinished, at: now.addingTimeInterval(4), status: "completed", code: 0), now: now)
        _ = detector.consume(failure(id: "three", at: now.addingTimeInterval(5)), now: now)
        _ = detector.consume(failure(id: "four", at: now.addingTimeInterval(6)), now: now)
        _ = detector.consume(event(id: "unknown", kind: .commandStarted, at: now.addingTimeInterval(7), command: nil), now: now)
        _ = detector.consume(failure(id: "five", at: now.addingTimeInterval(8)), now: now)
        XCTAssertNil(detector.warning)
    }

    func testSettingsWindowExpiryAndTaskIsolation() {
        let now = Date()
        var first = LoopDetector(threshold: 3, windowMinutes: 1)
        var second = LoopDetector(threshold: 3, windowMinutes: 1)
        for index in 0..<3 {
            _ = first.consume(failure(id: "same-\(index)", at: now.addingTimeInterval(Double(index))), now: now.addingTimeInterval(3))
        }
        XCTAssertNotNil(first.warning)
        XCTAssertNil(second.warning)
        _ = second.consume(failure(id: "same-0", at: now), now: now)
        first.refresh(now: now.addingTimeInterval(100))
        XCTAssertNil(first.warning)
        first.configure(threshold: 10, windowMinutes: 30)
        XCTAssertEqual(first.threshold, 10)
        XCTAssertEqual(first.windowMinutes, 30)
        first.configure(threshold: 2, windowMinutes: 31)
        XCTAssertEqual(first.threshold, 10)
        XCTAssertEqual(first.windowMinutes, 30)
    }

    func testParserAcceptsOnlyBoundedStructuredEvents() throws {
        let now = Date()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func line(id: String, event: String, itemType: String, exit: Any) throws -> String {
            let item: [String: Any] = ["id": id, "type": itemType, "command": ["synthetic"], "cwd": "/synthetic", "status": "failed", "exit_code": exit]
            let record: [String: Any] = ["timestamp": formatter.string(from: now), "type": "event_msg", "payload": ["type": event, "item": item]]
            return String(decoding: try JSONSerialization.data(withJSONObject: record), as: UTF8.self)
        }
        let valid = try line(id: "one", event: "item_completed", itemType: "CommandExecution", exit: 1)
        let invalidID = try line(id: "bad/path", event: "item_completed", itemType: "CommandExecution", exit: 1)
        let booleanCode = try line(id: "two", event: "item_completed", itemType: "CommandExecution", exit: true)
        let file = try line(id: "three", event: "item_completed", itemType: "FileChange", exit: 0)
        let identity = CodexFileIdentity(device: 1, inode: 1)
        let parsed = CodexToolEventParser.parse(tail: [valid, invalidID, booleanCode, file].joined(separator: "\n"),
            since: now.addingTimeInterval(-1), now: now, sessionID: "session-one", file: identity, startKey: "turn:one")
            .filter { $0.kind != .turnBoundary && $0.kind != .sourceIdentity }
        XCTAssertEqual(parsed.count, 3)
        XCTAssertEqual(parsed[0].exitCode, 1)
        XCTAssertNil(parsed[1].exitCode)
        XCTAssertEqual(parsed[2].kind, .fileFinished)
        let future = CodexToolEventParser.parse(tail: valid, since: now.addingTimeInterval(1), now: now,
            sessionID: "session-one", file: identity, startKey: "turn:one")
        XCTAssertTrue(future.allSatisfy { $0.kind == .sourceIdentity })

        var first = CodexTaskSnapshot()
        first.toolEvents["session-one"] = CodexToolEventParser.parse(tail: valid,
            since: now.addingTimeInterval(-1), now: now, sessionID: "session-one", file: identity, startKey: "turn:one")
        var next = CodexTaskSnapshot()
        next.toolEvents["session-one"] = CodexToolEventParser.parse(tail: valid,
            since: now.addingTimeInterval(-1), now: now.addingTimeInterval(2),
            sessionID: "session-one", file: identity, startKey: "turn:one")
        XCTAssertTrue(first.agreesWith(next), "Unchanged source markers must not prevent snapshot revalidation")
        next.toolEvents["session-one"] = CodexToolEventParser.parse(tail: valid + "\n" + file,
            since: now.addingTimeInterval(-1), now: now.addingTimeInterval(2),
            sessionID: "session-one", file: identity, startKey: "turn:one")
        XCTAssertFalse(first.agreesWith(next), "A real diagnostic event must still invalidate a stale snapshot")
    }

    private func failure(id: String, at: Date, command: [String] = ["synthetic"], code: Int = 1) -> CodexToolEvent {
        event(id: id, kind: .commandFinished, at: at, command: command, status: "failed", code: code)
    }

    private func event(id: String, kind: CodexToolEventKind, at: Date, command: [String]? = ["synthetic"], status: String = "", code: Int? = nil) -> CodexToolEvent {
        CodexToolEvent(id: id, kind: kind, time: at, command: command, workingDirectory: "/synthetic", status: status, exitCode: code)
    }
}
