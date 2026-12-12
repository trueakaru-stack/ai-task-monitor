import Foundation
import XCTest
@testable import AITaskMonitor

final class CodexLifecycleTimestampTests: XCTestCase {
    private let boundary = Date(timeIntervalSince1970: 1_767_225_600.1235)

    private func running(_ timestamp: String) -> CodexLifecycleState {
        var state = CodexLifecycleState()
        state.consume(["type": "event_msg", "timestamp": timestamp,
                       "payload": ["type": "task_started", "turn_id": "synthetic-turn"]])
        return state
    }

    func testSubmillisecondTimestampPreservesWhichSideOfMonitorStartItIsOn() {
        let later = running("2026-01-01T00:00:00.123600000Z")
        let earlier = running("2026-01-01T00:00:00.123400000Z")
        XCTAssertTrue(later.isRunning(observedSince: boundary))
        XCTAssertFalse(earlier.isRunning(observedSince: boundary,
                                         fileModified: boundary.addingTimeInterval(1),
                                         fileCreated: boundary.addingTimeInterval(1)))
    }

    func testCoarseBoundaryRequiresANewAndFreshRollout() {
        let state = running("2026-01-01T00:00:00.123Z")
        let before = boundary.addingTimeInterval(-1)
        let after = boundary.addingTimeInterval(1)
        XCTAssertTrue(state.isRunning(observedSince: boundary, fileModified: after, fileCreated: after))
        XCTAssertFalse(state.isRunning(observedSince: boundary, fileModified: after, fileCreated: before))
        XCTAssertFalse(state.isRunning(observedSince: boundary, fileModified: before, fileCreated: after))
        XCTAssertFalse(state.isRunning(observedSince: boundary, fileModified: after))
        XCTAssertFalse(running("2026-01-01T00:00:00.122Z")
            .isRunning(observedSince: boundary, fileModified: after, fileCreated: after))
    }

    func testLaterLongTurnActivityKeepsItsSubmillisecondTime() {
        var state = running("2026-01-01T00:00:00.122Z")
        state.observeActiveTimestamp("2026-01-01T00:00:00.123600Z")
        XCTAssertTrue(state.isRunning(observedSince: boundary))
    }

    func testNanosecondTimestampNearNextSecondAndTimezoneOffset() throws {
        let nearNextSecond = Date(timeIntervalSince1970: 1_767_225_601)
        let cutoff = nearNextSecond.addingTimeInterval(-0.0005)
        for timestamp in ["2026-01-01T00:00:00.999999999Z", "2026-01-01T03:00:00.999999999+03:00"] {
            let state = running(timestamp)
            let actual = try XCTUnwrap(state.startedAt)
            XCTAssertEqual(actual.timeIntervalSince(nearNextSecond), 0, accuracy: 0.000001)
            XCTAssertTrue(state.isRunning(observedSince: cutoff), timestamp)
        }
    }

    func testCompletedTurnStaysTerminalAtThePrecisionBoundary() {
        var state = running("2026-01-01T00:00:00.123400000Z")
        state.consume(["type": "event_msg", "timestamp": "2026-01-01T00:00:00.123450000Z",
                       "payload": ["type": "task_complete", "turn_id": "synthetic-turn"]])
        XCTAssertTrue(state.terminal)
        XCTAssertFalse(state.terminalUncertain)
        XCTAssertFalse(state.isRunning(observedSince: boundary,
                                       fileModified: boundary.addingTimeInterval(1),
                                       fileCreated: boundary.addingTimeInterval(1)))
        XCTAssertLessThan(state.terminalDate ?? .distantFuture, boundary)
    }
}
