import Foundation

func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else { fatalError(message) }
}

let epoch = Date(timeIntervalSince1970: 1767225600)
let monitor = epoch.addingTimeInterval(0.1231)
let trueStart = epoch.addingTimeInterval(0.1232)
let formatter = ISO8601DateFormatter()
formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
let encoded = formatter.string(from: trueStart)
guard let decoded = FileHelpers.isoDate(encoded) else { fatalError("fixture timestamp did not parse") }
var state = CodexLifecycleState()
state.consume(["timestamp": encoded, "type": "event_msg",
               "payload": ["type": "task_started", "turn_id": "synthetic-turn"]])
require(trueStart > monitor, "synthetic start must occur after monitor")
require(decoded < monitor, "formatter did not place the start before the monitor boundary")
require(state.running, "start event was not parsed")
require(!state.isRunning(observedSince: monitor), "the candidate no longer exhibits the boundary failure")
guard let root = ProcessInfo.processInfo.environment["AITM_SYNTHETIC_TEST_ROOT"] else {
    fatalError("synthetic root missing")
}
let directory = URL(fileURLWithPath: root, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
let file = directory.appendingPathComponent("timestamp-boundary-" + UUID().uuidString)
try Data("synthetic".utf8).write(to: file, options: .withoutOverwriting)
defer { try? FileManager.default.removeItem(at: file) }
try FileManager.default.setAttributes([.modificationDate: monitor.addingTimeInterval(0.5)], ofItemAtPath: file.path)
let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
guard let modified = attributes[.modificationDate] as? Date else { fatalError("synthetic mtime missing") }
require(modified >= monitor, "synthetic file freshness precondition failed")
print("Reproduced: a post-monitor start encoded at millisecond precision is rejected despite a fresh file.")
print("Encoded synthetic timestamp:", encoded)
for raw in ["2026-01-01T00:00:00.123200Z", "2026-01-01T00:00:00.123200000Z"] {
    guard let parsed = FileHelpers.isoDate(raw) else { fatalError("fractional precision did not parse") }
    var value = CodexLifecycleState()
    value.consume(["timestamp": raw, "type": "event_msg",
                   "payload": ["type": "task_started", "turn_id": "synthetic-turn"]])
    print("Synthetic fractional digits:", raw.split(separator: ".")[1].dropLast().count,
          "parsed delta from monitoring start (ms):", parsed.timeIntervalSince(monitor) * 1000,
          "reported running:", value.isRunning(observedSince: monitor))
}
