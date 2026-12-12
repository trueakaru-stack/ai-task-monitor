import Foundation
guard CommandLine.arguments.count == 2, ["before", "after"].contains(CommandLine.arguments[1]) else { fatalError("invalid case") }
var state = CodexLifecycleState()
state.consume(["type": "event_msg", "timestamp": "2026-01-01T00:00:00.123600000Z",
               "payload": ["type": "task_started", "turn_id": "synthetic-turn"]])
let record: [String: Any] = ["type": "event_msg", "timestamp": "2026-01-01T00:00:00.123700000Z",
                             "payload": ["type": "agent_reasoning", "turn_id": "synthetic-turn"]]
let count = 2_000
FileHelpers.calls = 0
let start = ProcessInfo.processInfo.systemUptime
for _ in 0..<count { state.consume(record) }
let elapsed = ProcessInfo.processInfo.systemUptime - start
let expected = count * (CommandLine.arguments[1] == "before" ? 2 : 1)
guard FileHelpers.calls == expected, state.running,
      state.isRunning(observedSince: Date(timeIntervalSince1970: 1_767_225_600.1235)) else {
    fatalError("Unexpected count or lifecycle outcome")
}
print("Case:", CommandLine.arguments[1], "events:", count, "isoDate calls:", FileHelpers.calls,
      "elapsed seconds (informational):", elapsed)
