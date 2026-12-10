import Foundation
import CryptoKit

/// A bounded background proof for one append-only rollout. It stores hashes
/// and at most one incomplete JSON record, never a copy of the transcript.
final class CodexAppendFingerprintCache {
    struct Stamp: Equatable {
        let path: String
        let file: CodexFileIdentity
        let size: UInt64
        let modifiedSeconds: Int64
        let modifiedNanoseconds: Int64
        let changedSeconds: Int64
        let changedNanoseconds: Int64
        let headerDigest: Data
    }

    struct Proof: Equatable {
        let stamp: Stamp
        let file: CodexFileIdentity
        let headerDigest: Data
        let precedingStartKey: String
        let currentStartKey: String
        let currentIsTerminal: Bool
    }

    private struct Signature: Equatable {
        let turn: String
        let startKey: String
        let running: Bool
        let terminal: Bool

        init?(_ state: CodexLifecycleState) {
            guard state.sawStart, !state.turnID.isEmpty, state.startKey == "turn:" + state.turnID,
                  !state.terminalUncertain, state.running != state.terminal else { return nil }
            turn = state.turnID
            startKey = state.startKey
            running = state.running
            terminal = state.terminal
        }
    }

    /// Parses only the new suffix. A new turn is accepted only after an
    /// explicit matching end of the previously observed turn.
    private struct Suffix {
        var line = Data()
        var valid = true
        var turn: String
        var running: Bool
        var sawLaterStart = false
        var seen: Set<String>
        let sessionID: String
        let maximumLineBytes = 8_388_608

        init(_ base: Signature, sessionID: String) {
            turn = base.turn
            running = base.running
            seen = [base.turn]
            self.sessionID = sessionID
        }

        mutating func consumeLine(_ bytes: Data) {
            guard valid else { return }
            if bytes.allSatisfy({ $0 == 9 || $0 == 13 || $0 == 32 }) { return }
            guard CodexUniqueJSONKeys.accepts(bytes, maximumBytes: maximumLineBytes),
                  let record = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any] else {
                valid = false; return
            }
            guard record.string("type") == "event_msg" else { return }
            guard let payload = record.object("payload") else { valid = false; return }
            if let raw = payload["thread_id"] {
                guard let thread = raw as? String, thread.isEmpty || thread == sessionID else { valid = false; return }
            }
            let kind = payload.string("type"), eventTurn = payload.string("turn_id")
            if kind == "thread_rolled_back" { valid = false; return }
            if ["task_started", "turn_started"].contains(kind) {
                guard !running, !eventTurn.isEmpty, seen.count < 2_048,
                      seen.insert(eventTurn).inserted, FileHelpers.isoDate(record["timestamp"]) != nil else {
                    valid = false; return
                }
                turn = eventTurn
                running = true
                sawLaterStart = true
            } else if ["task_complete", "turn_complete", "turn_aborted"].contains(kind) {
                guard running, !eventTurn.isEmpty, eventTurn == turn,
                      FileHelpers.isoDate(record["timestamp"]) != nil,
                      payload["error"] == nil || payload["error"] is NSNull else { valid = false; return }
                running = false
            }
        }

        mutating func append(_ data: Data) {
            guard valid else { return }
            var start = data.startIndex
            while start < data.endIndex, let end = data[start...].firstIndex(of: 10) {
                let part = data[start..<end]
                guard line.count + part.count <= maximumLineBytes else { valid = false; return }
                line.append(contentsOf: part)
                consumeLine(line)
                line.removeAll(keepingCapacity: false)
                start = data.index(after: end)
            }
            let rest = data[start..<data.endIndex]
            guard line.count + rest.count <= maximumLineBytes else { valid = false; return }
            line.append(contentsOf: rest)
        }

        func matches(_ final: Signature) -> Bool {
            valid && line.isEmpty && turn == final.turn && running == final.running
        }
    }

    private final class Entry {
        let id: String
        var baselineStamp: Stamp
        var baselineState: Signature
        var baselineOffset: UInt64 = 0
        var baselineHash = SHA256()
        var baselineDigest: Data?
        var baselineEndsInNewline = false
        var candidateStamp: Stamp?
        var candidateState: Signature?
        var candidateOffset: UInt64 = 0
        var candidateHash = SHA256()
        var prefixVerified = false
        var suffix: Suffix?
        var cachedProof: Proof?
        var access: UInt64 = 0

        init(id: String, stamp: Stamp, state: Signature) {
            self.id = id
            baselineStamp = stamp
            baselineState = state
        }

        func resetCandidate(stamp: Stamp, state: Signature) {
            candidateStamp = stamp
            candidateState = state
            candidateOffset = 0
            candidateHash = SHA256()
            prefixVerified = false
            suffix = Suffix(baselineState, sessionID: id)
            cachedProof = nil
        }
    }

    private let lock = NSLock()
    private var entries: [String: Entry] = [:]
    private var clock: UInt64 = 0
    private var rotation = 0
    private let maximumEntries = 256
    private let maximumRetainedBytes = 33_554_432
    private let maximumPerFile = 4_194_304
    private let chunkSize = 262_144

    func ordered(_ ids: [String]) -> [String] {
        lock.lock(); defer { lock.unlock() }
        let sorted = ids.sorted()
        guard !sorted.isEmpty else { return [] }
        let start = rotation % sorted.count
        rotation = (start + 1) % sorted.count
        return Array(sorted[start...]) + Array(sorted[..<start])
    }

    func hasBaseline(id: String, file: CodexFileIdentity, headerDigest: Data) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[id] else { return false }
        return entry.baselineStamp.file == file && entry.baselineStamp.headerDigest == headerDigest
    }

    func discard(id: String) {
        lock.lock(); defer { lock.unlock() }
        entries.removeValue(forKey: id)
    }

    private func digest(_ hash: SHA256) -> Data {
        var copy = hash
        return Data(copy.finalize())
    }

    /// `read` must return bytes from exactly `stamp` or throw. The caller
    /// shares `budget` across sessions and invokes this on its source queue.
    func observe(id: String, stamp: Stamp, state: CodexLifecycleState, budget: inout Int,
                 read: (UInt64, Int) throws -> Data) throws -> Proof? {
        lock.lock(); defer { lock.unlock() }
        guard let signature = Signature(state), stamp.headerDigest.count == 32, stamp.size > 0 else { return nil }
        var entry = entries[id]
        if let old = entry, old.baselineStamp.path != stamp.path || old.baselineStamp.file != stamp.file ||
            old.baselineStamp.headerDigest != stamp.headerDigest || stamp.size < old.baselineStamp.size {
            entries.removeValue(forKey: id)
            entry = nil
        }
        if entry == nil {
            guard signature.running else { return nil }
            if entries.count >= maximumEntries, let oldest = entries.min(by: { $0.value.access < $1.value.access })?.key {
                entries.removeValue(forKey: oldest)
            }
            entry = Entry(id: id, stamp: stamp, state: signature)
            entries[id] = entry
        }
        guard let current = entry else { return nil }
        clock &+= 1
        current.access = clock
        var quota = min(max(0, budget), maximumPerFile)
        func readPart(offset: UInt64, limit: UInt64) throws -> Data? {
            guard offset < limit, quota > 0 else { return nil }
            let count = Int(min(UInt64(min(quota, chunkSize)), limit - offset))
            quota -= count
            budget -= count
            let bytes = try read(offset, count)
            guard bytes.count == count else { throw CocoaError(.fileReadUnknown) }
            return bytes
        }

        if current.baselineDigest == nil {
            // No historical proof can be reconstructed after the snapshot
            // changes before its entire baseline has been fingerprinted.
            guard stamp == current.baselineStamp, signature == current.baselineState else {
                entries.removeValue(forKey: id)
                return nil
            }
            while let part = try readPart(offset: current.baselineOffset, limit: stamp.size) {
                current.baselineHash.update(data: part)
                current.baselineOffset += UInt64(part.count)
                if current.baselineOffset == stamp.size { current.baselineEndsInNewline = part.last == 10 }
            }
            if current.baselineOffset == stamp.size {
                current.baselineDigest = digest(current.baselineHash)
            }
            return nil
        }

        if stamp == current.baselineStamp, signature == current.baselineState { return current.cachedProof }
        if !current.baselineEndsInNewline {
            // An incomplete record cannot establish continuity, but a later
            // complete snapshot of the same turn can form a new baseline.
            if signature == current.baselineState, stamp.size > current.baselineStamp.size {
                entries[id] = Entry(id: id, stamp: stamp, state: signature)
            }
            return nil
        }
        guard stamp.size >= current.baselineStamp.size else { return nil }
        if signature == current.baselineState { return nil }
        if current.candidateStamp != stamp || current.candidateState != signature {
            current.resetCandidate(stamp: stamp, state: signature)
        }
        while !current.prefixVerified,
              let part = try readPart(offset: current.candidateOffset, limit: current.baselineStamp.size) {
            current.candidateHash.update(data: part)
            current.candidateOffset += UInt64(part.count)
        }
        if !current.prefixVerified, current.candidateOffset == current.baselineStamp.size {
            guard digest(current.candidateHash) == current.baselineDigest else {
                entries.removeValue(forKey: id)
                return nil
            }
            current.prefixVerified = true
        }
        guard current.prefixVerified else { return nil }
        while let part = try readPart(offset: current.candidateOffset, limit: stamp.size) {
            current.candidateHash.update(data: part)
            current.suffix?.append(part)
            current.candidateOffset += UInt64(part.count)
        }
        let retained = entries.values.reduce(0) { $0 + ($1.suffix?.line.count ?? 0) }
        guard retained <= maximumRetainedBytes else { entries.removeValue(forKey: id); return nil }
        guard current.candidateOffset == stamp.size, let suffix = current.suffix, suffix.matches(signature) else { return nil }
        let proof = suffix.sawLaterStart ? Proof(stamp: stamp, file: stamp.file, headerDigest: stamp.headerDigest,
            precedingStartKey: current.baselineState.startKey, currentStartKey: signature.startKey,
            currentIsTerminal: signature.terminal) : nil
        current.baselineStamp = stamp
        current.baselineState = signature
        current.baselineOffset = stamp.size
        current.baselineHash = current.candidateHash
        current.baselineDigest = digest(current.candidateHash)
        current.baselineEndsInNewline = true
        current.candidateStamp = nil
        current.candidateState = nil
        current.suffix = nil
        current.cachedProof = proof
        return proof
    }
}
