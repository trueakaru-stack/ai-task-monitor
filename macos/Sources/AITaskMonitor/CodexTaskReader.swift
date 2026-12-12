import Foundation
import Darwin
import CryptoKit

struct CodexTerminalEvidence: Equatable {
    let file: CodexFileIdentity
    let startKey: String
}

struct CodexTerminalActivity: Equatable {
    let file: CodexFileIdentity
    let startKey: String
    let headerDigest: Data
    let activity: String?
}

struct CodexTaskSnapshot {
    var tasks: [MonitoredTask] = []
    var terminalIDs: Set<String> = []
    var terminalEvidence: [String: CodexTerminalEvidence] = [:]
    var terminalActivities: [String: CodexTerminalActivity] = [:]
    // Only a freshly proven child may have a continuity proof.
    var verifiedAppendProofs: [String: CodexAppendFingerprintCache.Proof] = [:]
    var interruptedIDs: Set<String> = []
    var toolEvents: [String: [CodexToolEvent]] = [:]
    var subagentParents: [String: String] = [:]
    var confirmedSubagentRoots: Set<String> = []
    var verifiedActivityFiles: [String: CodexFileIdentity] = [:]
    var subagentCandidates: Set<String> = []
    var subagentTitles: [String: String] = [:]
    // Proofs describe one freshly checked file/header only. They do not
    // establish complete coverage or uninterrupted agent lifetime.
    var verifiedAgentIdentities: [String: CodexVerifiedAgentIdentity] = [:]
    var agentIdentityPartial = false
    // IDs nominate a bounded selection only; their headers are read afresh.
    var selectedAgentProofIDs: Set<String> = []
    var selectedStandaloneChildProofIDs: Set<String> = []
    var isPartial = false
    var didCompleteUnindexedSweep = false

    // A delayed read can be accepted only when a second serial read agrees on
    // task state and diagnostics. Agent proof slices are revalidated
    // separately because bounded proof rotation can visit different agents.
    // Ambiguous duplicate task identities never become a confirmation.
    func agreesWith(_ other: CodexTaskSnapshot) -> Bool {
        let first = Dictionary(grouping: tasks, by: { $0.compactSelectionKey })
        let second = Dictionary(grouping: other.tasks, by: { $0.compactSelectionKey })
        guard first.keys.count == second.keys.count,
              first.allSatisfy({ key, values in
                  values.count == 1 && second[key]?.count == 1 && second[key]?.first == values.first
              }) else { return false }
        return terminalIDs == other.terminalIDs && terminalEvidence == other.terminalEvidence &&
            terminalActivities == other.terminalActivities &&
            interruptedIDs == other.interruptedIDs &&
            toolEvents == other.toolEvents && subagentParents == other.subagentParents &&
            confirmedSubagentRoots == other.confirmedSubagentRoots &&
            verifiedActivityFiles == other.verifiedActivityFiles &&
            subagentCandidates == other.subagentCandidates && subagentTitles == other.subagentTitles &&
            isPartial == other.isPartial && didCompleteUnindexedSweep == other.didCompleteUnindexedSweep
    }

    // Do not combine proofs from separate slices. Every published proof must
    // be identical in the two reads; missing or changed coverage is partial.
    func revalidatingAgentEvidence(against earlier: CodexTaskSnapshot) -> CodexTaskSnapshot {
        var result = self
        result.verifiedAgentIdentities = verifiedAgentIdentities.filter { id, proof in
            earlier.verifiedAgentIdentities[id] == proof
        }
        result.verifiedAppendProofs = verifiedAppendProofs.filter { id, proof in
            earlier.verifiedAppendProofs[id] == proof
        }
        let earlierTasks = Dictionary(grouping: earlier.tasks, by: { $0.id.lowercased() })
        let currentTasks = Dictionary(grouping: result.tasks, by: { $0.id.lowercased() })
        for index in result.tasks.indices {
            let task = result.tasks[index]
            guard currentTasks[task.id.lowercased()]?.count == 1,
                  let old = earlierTasks[task.id.lowercased()], old.count == 1,
                  let digest = task.verifiedTitleHeaderDigest, digest.count == 32,
                  old[0].verifiedTitleHeaderDigest == digest,
                  old[0].lastActivityFileIdentity == task.lastActivityFileIdentity,
                  old[0].startKey == task.startKey else {
                result.tasks[index].verifiedTitleHeaderDigest = nil
                continue
            }
        }
        result.agentIdentityPartial = agentIdentityPartial || earlier.agentIdentityPartial ||
            verifiedAgentIdentities != earlier.verifiedAgentIdentities
        return result
    }
}

struct CodexTaskReader {
    static let maximumConfirmedAge: TimeInterval = 7_200
    private struct TerminalFileIdentity: Equatable {
        let device: UInt64
        let inode: UInt64
        let size: UInt64
        let modified: Date

        init?(_ attributes: [FileAttributeKey: Any]) {
            guard let device = (attributes[.systemNumber] as? NSNumber)?.uint64Value,
                  let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value,
                  let size = (attributes[.size] as? NSNumber)?.uint64Value,
                  let modified = attributes[.modificationDate] as? Date else { return nil }
            self.device = device
            self.inode = inode
            self.size = size
            self.modified = modified
        }
    }

    private struct CandidateSubagentTitle {
        let parentID: String
        let title: String
        let device: UInt64
        let inode: UInt64
        let headerDigest: Data
    }

    private struct ContinuityCandidate {
        let file: URL
        let stamp: AgentProofStamp
        let metadata: CodexSubagentMetadataWorker.Stamp
        let state: CodexLifecycleState
    }

    let codexHome: URL
    private let fileManager = FileManager.default
    private let lifecycleCache = CodexLifecycleCache()
    private let indexCache = CodexSessionIndexCache()
    private let execDiscovery = CodexExecDiscoveryCache()
    private let planCache = CodexPlanHistoryCache()
    private let ambiguousRollouts = CodexAmbiguousRolloutWorker()
    private let subagentMetadata = CodexSubagentMetadataWorker()
    private let ambiguousRootMetadata = CodexAmbiguousRootMetadataWorker()
    private let agentProofSelection = CodexAgentProofSelection()
    private let standaloneChildProofSelection = CodexAgentProofSelection()
    private let coldTerminalCache = ColdTerminalCache()
    private let longTurnCache = LongTurnCache()
    private let appendFingerprints = CodexAppendFingerprintCache()
    private let afterDiscoveryForTests: (() -> Void)?
    private let beforeTerminalRecheckForTests: (() -> Void)?
    private let beforeIndexedAttributesForTests: ((String) -> Void)?
    private let afterIndexedMetadataForTests: ((String) -> Void)?
    private let afterIndexedAttributesForTests: ((String) -> Void)?
    private let afterSnapshotForTests: ((CodexTaskSnapshot) -> Void)?
    private let afterUnindexedTailForTests: ((String) -> Void)?
    private let afterUnindexedRecordForTests: ((String) -> Void)?
    private let beforeUnindexedTerminalRecheckForTests: ((String) -> Void)?
    private let afterAgentProofSelectionForTests: (() -> Void)?
    private let beforeSubagentMetadataLoadForTests: ((String) -> Void)?
    private let beforeColdTerminalRecheckForTests: (() -> Void)?
    private let afterColdTailReadForTests: ((Int) -> Void)?
    private let afterColdProgressForTests: ((String, UInt64) -> Void)?
    private let afterLongChunkReadForTests: ((String, Int) -> Void)?
    private let afterLongTurnProofForTests: ((String) -> Void)?
    private let beforePlanReadForTests: ((String) -> Void)?
    private let afterPlanReadForTests: ((String) -> Void)?
    private let afterAppendFingerprintForTests: ((String) -> Void)?
    private let beforeStandaloneChildProofForTests: ((String) -> Void)?

    init(codexHome: URL? = nil, afterDiscoveryForTests: (() -> Void)? = nil,
         beforeTerminalRecheckForTests: (() -> Void)? = nil,
         beforeIndexedAttributesForTests: ((String) -> Void)? = nil,
         afterIndexedMetadataForTests: ((String) -> Void)? = nil,
         afterIndexedAttributesForTests: ((String) -> Void)? = nil,
         afterSnapshotForTests: ((CodexTaskSnapshot) -> Void)? = nil,
         afterUnindexedTailForTests: ((String) -> Void)? = nil,
         afterUnindexedRecordForTests: ((String) -> Void)? = nil,
         beforeUnindexedTerminalRecheckForTests: ((String) -> Void)? = nil,
         afterAgentProofSelectionForTests: (() -> Void)? = nil,
         beforeSubagentMetadataLoadForTests: ((String) -> Void)? = nil,
         beforeColdTerminalRecheckForTests: (() -> Void)? = nil,
         afterColdTailReadForTests: ((Int) -> Void)? = nil,
         afterColdProgressForTests: ((String, UInt64) -> Void)? = nil,
         afterLongChunkReadForTests: ((String, Int) -> Void)? = nil,
         afterLongTurnProofForTests: ((String) -> Void)? = nil,
         beforePlanReadForTests: ((String) -> Void)? = nil,
         afterPlanReadForTests: ((String) -> Void)? = nil,
         afterAppendFingerprintForTests: ((String) -> Void)? = nil,
         beforeStandaloneChildProofForTests: ((String) -> Void)? = nil) {
        self.afterDiscoveryForTests = afterDiscoveryForTests
        self.beforeTerminalRecheckForTests = beforeTerminalRecheckForTests
        self.beforeIndexedAttributesForTests = beforeIndexedAttributesForTests
        self.afterIndexedMetadataForTests = afterIndexedMetadataForTests
        self.afterIndexedAttributesForTests = afterIndexedAttributesForTests
        self.afterSnapshotForTests = afterSnapshotForTests
        self.afterUnindexedTailForTests = afterUnindexedTailForTests
        self.afterUnindexedRecordForTests = afterUnindexedRecordForTests
        self.beforeUnindexedTerminalRecheckForTests = beforeUnindexedTerminalRecheckForTests
        self.afterAgentProofSelectionForTests = afterAgentProofSelectionForTests
        self.beforeSubagentMetadataLoadForTests = beforeSubagentMetadataLoadForTests
        self.beforeColdTerminalRecheckForTests = beforeColdTerminalRecheckForTests
        self.afterColdTailReadForTests = afterColdTailReadForTests
        self.afterColdProgressForTests = afterColdProgressForTests
        self.afterLongChunkReadForTests = afterLongChunkReadForTests
        self.afterLongTurnProofForTests = afterLongTurnProofForTests
        self.beforePlanReadForTests = beforePlanReadForTests
        self.afterPlanReadForTests = afterPlanReadForTests
        self.afterAppendFingerprintForTests = afterAppendFingerprintForTests
        self.beforeStandaloneChildProofForTests = beforeStandaloneChildProofForTests
        if let codexHome {
            self.codexHome = codexHome
        } else if let configured = ProcessInfo.processInfo.environment["CODEX_HOME"], !configured.isEmpty {
            self.codexHome = URL(fileURLWithPath: configured, isDirectory: true)
        } else {
            self.codexHome = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex", isDirectory: true)
        }
    }

    func readTasks(now: Date = Date(), observedSince: Date? = nil) -> [MonitoredTask] {
        (try? readSnapshot(now: now, observedSince: observedSince).tasks) ?? []
    }

    // Synthetic tests use this to observe the actual asynchronous worker
    // deterministically. The application never waits for it.
    func waitForAmbiguousObservationForTests() {
        ambiguousRollouts.waitUntilIdleForTests()
        subagentMetadata.waitUntilIdleForTests()
        ambiguousRootMetadata.waitUntilIdleForTests()
    }

    func readSnapshot(now: Date = Date(), observedSince: Date? = nil, previouslyObserved: Set<String> = [],
                      priorityAgentProofIDs: [String] = [], repeatingAgentProofIDs: Set<String>? = nil,
                      repeatingStandaloneChildProofIDs: Set<String>? = nil) throws -> CodexTaskSnapshot {
        let index = codexHome.appendingPathComponent("session_index.jsonl")
        if !fileManager.fileExists(atPath: codexHome.path) { return CodexTaskSnapshot() }
        let sessions: [String: [String: Any]]
        var indexFailure: Error?
        do {
            sessions = try indexCache.read(from: index)
            execDiscovery.noteIndexAvailable()
        } catch {
            if !Self.pathIsMissing(index) || execDiscovery.hasSeenIndex() { indexFailure = error }
            sessions = [:]
        }

        let indexedIDs = Set(sessions.keys)
        let extra: (ids: Set<String>, fastFiles: [String: URL], verifiedFiles: [String: URL],
                    freshlyVerifiedFiles: [String: URL], isPartial: Bool, didCompleteSweep: Bool)
        do {
            extra = try unindexedOwners(excluding: indexedIDs, now: now, observedSince: observedSince,
                                        previouslyObserved: previouslyObserved)
        } catch {
            guard !indexedIDs.isEmpty else { throw error }
            extra = ([], [:], [:], [:], true, false)
        }
        let discovered = try sessionFiles(for: indexedIDs, now: now, observedSince: observedSince,
                                          previouslyObserved: previouslyObserved)
        let extraFiles: (files: [String: URL], ambiguousCandidates: [String: [URL]], ambiguousIDs: Set<String>,
                         isPartial: Bool, didHitLimit: Bool, rootCandidates: [String: [URL]])
        do {
            extraFiles = try sessionFiles(for: extra.ids, now: now, observedSince: observedSince,
                                          previouslyObserved: previouslyObserved, maximumVisited: 256)
        } catch {
            guard !indexedIDs.isEmpty else { throw error }
            extraFiles = ([:], [:], [], true, false, [:])
        }
        let files = discovered.files
        afterDiscoveryForTests?()
        var result = CodexTaskSnapshot()
        result.didCompleteUnindexedSweep = extra.didCompleteSweep
        var visibleMetadataStamps: [String: CodexSubagentMetadataWorker.Stamp] = [:]
        var visibleAgentStamps: [String: AgentProofStamp] = [:]
        var continuityCandidates: [String: ContinuityCandidate] = [:]
        var checkedLongFiles: [String: (file: URL, stamp: AgentProofStamp, turn: String,
                                       anchor: LongTurnAnchor)] = [:]
        var candidateSubagentTitles: [String: CandidateSubagentTitle] = [:]
        var indexedEndings: [String: (file: URL, identity: TerminalFileIdentity, startKey: String, interrupted: Bool, toolEvents: [CodexToolEvent]?, activity: CodexTerminalActivity?)] = [:]
        result.isPartial = indexFailure != nil || discovered.isPartial || extra.isPartial || extraFiles.isPartial
        let uncertain = ambiguousRollouts.poll(
            candidates: discovered.ambiguousCandidates, ambiguousIDs: discovered.ambiguousIDs,
            uniqueFiles: files, previouslyObserved: previouslyObserved,
            sessionsDirectory: codexHome.appendingPathComponent("sessions", isDirectory: true),
            observedSince: observedSince
        )
        var recognizedUnindexedSource = false
        // The two source classes have separate budgets so one cannot starve
        // the other. Both loops rotate before applying their per-file quota.
        // Long-turn slices are verified by reading them twice. Account for
        // both physical reads while keeping source classes independent.
        var indexedLongTurnBudget = 16_777_216
        var unindexedLongTurnBudget = 16_777_216
        let indexedOrder = longTurnCache.ordered(Array(sessions.keys), group: 0)
        for (position, sessionID) in indexedOrder.enumerated() {
            guard let session = sessions[sessionID] else { continue }
            let id = session.string("id")
            let title = session.string("thread_name")
            let hasTitle = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            guard !id.isEmpty, title != "Guardian review", let file = files[id] else { continue }
            let fresh = uncertain.freshStarts[id]
            let recovered = fresh == nil ? uncertain.recovered[id] : nil
            if uncertain.protects(id) && fresh == nil {
                result.isPartial = true
                continue
            }
            let shouldCheckAgentStamp = visibleAgentStamps.count < 2_048
            let beforeAgentStamp = shouldCheckAgentStamp ? (try? agentProofStamp(file)) : nil
            beforeIndexedAttributesForTests?(id)
            guard let attributes = try? fileManager.attributesOfItem(atPath: file.path),
                  let expectedStamp = CodexSubagentMetadataWorker.Stamp(attributes) else {
                result.isPartial = true
                continue
            }
            afterIndexedMetadataForTests?(id)
            let expectedAgentStamp: AgentProofStamp?
            if shouldCheckAgentStamp { expectedAgentStamp = try? agentProofStamp(file) }
            else { expectedAgentStamp = nil }
            if shouldCheckAgentStamp {
                guard let beforeAgentStamp, let expectedAgentStamp,
                      beforeAgentStamp == expectedAgentStamp,
                      expectedAgentStamp.device == expectedStamp.device,
                      expectedAgentStamp.inode == expectedStamp.inode,
                      expectedAgentStamp.size == expectedStamp.size else {
                    result.isPartial = true
                    continue
                }
            }
            let modified = expectedStamp.modified
            afterIndexedAttributesForTests?(id)
            if let recovered {
                guard recovered.path == file.standardizedFileURL.path,
                      (attributes[.systemNumber] as? NSNumber)?.uint64Value == recovered.device,
                      (attributes[.systemFileNumber] as? NSNumber)?.uint64Value == recovered.inode else {
                    result.isPartial = true
                    continue
                }
            }
            if let fresh {
                guard fresh.path == file.standardizedFileURL.path,
                      (attributes[.systemNumber] as? NSNumber)?.uint64Value == fresh.device,
                      (attributes[.systemFileNumber] as? NSNumber)?.uint64Value == fresh.inode,
                      (attributes[.size] as? NSNumber)?.uint64Value == fresh.size else {
                    result.isPartial = true
                    continue
                }
            }
            if let observedSince, modified < observedSince && !previouslyObserved.contains(id) { continue }
            let tailLimit = 4_194_304
            let tail: String
            if let fresh {
                guard let checked = try Self.freshTail(of: file, proof: fresh, maximumBytes: tailLimit) else {
                    result.isPartial = true
                    continue
                }
                tail = checked
            } else {
                do { tail = try readIndexedTail(file, expected: expectedStamp, maximumBytes: tailLimit) }
                catch { result.isPartial = true; continue }
            }
            guard currentIdentity(of: file, matches: expectedStamp) else { result.isPartial = true; continue }
            let cached = try? lifecycleCache.previous(for: file, attributes: attributes, maximumAppend: UInt64(tailLimit))
            if recovered != nil && cached == nil {
                result.isPartial = true
                continue
            }
            var historyKnown = cached?.scannedPrior == true || cached?.state.sawStart == true || cached?.state.running == true
            var state = CodexLifecycleState.parse(tail, seed: cached?.state, sessionID: id)
            let currentSince = previouslyObserved.contains(id) ? nil : observedSince
            let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
            var longEvidence: LongTurnEvidence?
            if !state.sawStart && size > UInt64(tailLimit) {
                if let proof = expectedAgentStamp, proof.device == expectedStamp.device,
                   proof.inode == expectedStamp.inode, proof.size == size,
                   let digest = verifiedTitleHeaderDigest(file, id: id, expected: expectedStamp) {
                    let remaining = max(1, indexedOrder.count - position)
                    var allowance = min(indexedLongTurnBudget, max(1_048_576, indexedLongTurnBudget / remaining))
                    let initialAllowance = allowance
                    longEvidence = try? readLongTurn(file, id: id, stamp: proof, headerDigest: digest, tail: tail,
                                                     budget: &allowance)
                    indexedLongTurnBudget -= initialAllowance - allowance
                }
                if let longEvidence {
                    state = longEvidence.state
                    historyKnown = true
                    if let stamp = longEvidence.checkedStamp, let anchor = longEvidence.checkedAnchor {
                        checkedLongFiles[id] = (file, stamp, state.turnID, anchor)
                    }
                } else {
                    // Do not promote an older cached state while the range is
                    // being checked or has just failed a rewrite check.
                    result.isPartial = true
                    continue
                }
            }
            if state.sawStart { historyKnown = true }
            if longEvidence == nil {
                try? lifecycleCache.store(for: file, attributes: attributes, state: state, scannedPrior: historyKnown)
            }
            if let fresh, (state.terminal || !state.running || state.turnID != fresh.turnID) {
                result.isPartial = true
                continue
            }
            if fresh == nil, recovered == nil, let stamp = expectedAgentStamp,
               stamp.device == expectedStamp.device, stamp.inode == expectedStamp.inode,
               stamp.size == expectedStamp.size, state.sawStart, tail.utf8.last == 0x0a {
                continuityCandidates[id] = ContinuityCandidate(file: file, stamp: stamp,
                                                                metadata: expectedStamp, state: state)
            }
            if state.terminal {
                // A terminal belongs to this card only when the complete
                // tail contains a matching start and a non-error ending.
                let longEnding = longEvidence.flatMap { $0.state.turnID == state.turnID ? $0.interrupted : nil }
                guard !state.terminalUncertain, tail.utf8.last == 0x0a,
                      let interrupted = longEnding ?? Self.recoveredTerminal(in: tail, id: id, turn: state.turnID) else {
                    result.isPartial = true
                    continue
                }
                var recognized = false
                if let observedSince {
                    if let ended = state.terminalDate, ended >= observedSince { recognized = true }
                } else {
                    recognized = true
                }
                if recognized {
                    guard let identity = TerminalFileIdentity(attributes) else {
                        result.isPartial = true
                        continue
                    }
                    var events: [CodexToolEvent]?
                    if previouslyObserved.contains(id), let observedSince {
                        events = CodexToolEventParser.parse(tail: tail, since: observedSince, now: now,
                            sessionID: id, file: CodexFileIdentity(device: expectedStamp.device, inode: expectedStamp.inode),
                            startKey: state.startKey)
                    }
                    var activity: CodexTerminalActivity?
                    if let digest = verifiedTitleHeaderDigest(file, id: id, expected: expectedStamp) {
                        activity = CodexTerminalActivity(file: CodexFileIdentity(device: identity.device, inode: identity.inode),
                            startKey: state.startKey, headerDigest: digest,
                            activity: lastObservationBeforeTerminal(in: tail, id: id, turn: state.turnID))
                    }
                    indexedEndings[id] = (file, identity, state.startKey, interrupted, events, activity)
                }
                continue
            }
            guard state.isRunning(observedSince: currentSince, fileModified: modified,
                                  fileCreated: attributes[.creationDate] as? Date) else { continue }
            if let recovered, state.turnID != recovered.turnID {
                guard Self.hasRecoveredStart(in: tail, id: id, turn: state.turnID),
                      let device = (attributes[.systemNumber] as? NSNumber)?.uint64Value,
                      let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value,
                      ambiguousRollouts.updateRecovered(id, previous: recovered, current: CodexRolloutHint(
                        path: file.standardizedFileURL.path, device: device, inode: inode, size: size,
                        modified: modified, turnID: state.turnID
                      )) else {
                    result.isPartial = true
                    continue
                }
            }
            if let observedSince {
                result.toolEvents[id] = CodexToolEventParser.parse(tail: tail, since: observedSince, now: now,
                    sessionID: id, file: CodexFileIdentity(device: expectedStamp.device, inode: expectedStamp.inode),
                    startKey: state.startKey)
            }

            beforePlanReadForTests?(id)
            let plan = try planCache.read(from: file, sessionID: id)
            afterPlanReadForTests?(id)
            guard currentIdentity(of: file, matches: expectedStamp) else { result.isPartial = true; continue }
            if let fresh, !ambiguousRollouts.acceptFresh(id, hint: fresh) {
                result.isPartial = true
                continue
            }
            let steps = plan.steps
            let tailActivity = parseActivity(from: tail, sessionID: id, preferLatestObservation: true,
                                             verifiedTurn: longEvidence?.state.turnID)
            let activity = longEvidence?.appendedContainsActivity == true
                ? (longEvidence?.appendedActivity ?? "")
                : (tailActivity.isEmpty ? (longEvidence?.lastAvailableActivity ?? "") : tailActivity)
            // Capture the title's session identity during the same source
            // read, before the asynchronous agent-link worker can lag behind.
            let titleDigest = verifiedTitleHeaderDigest(file, id: id, expected: expectedStamp)
            // Matching a new start to the previously observed file establishes
            // its provenance, not whether the turn is still running now.
            if state.terminalUncertain || tail.utf8.last != 0x0a { result.isPartial = true }
            let recoveredUnconfirmed = fresh != nil || recovered != nil || state.terminalUncertain || tail.utf8.last != 0x0a
            let progress = recoveredUnconfirmed ? nil : MonitoredTask.progress(for: steps)
            let unconfirmed = recoveredUnconfirmed || now.timeIntervalSince(modified) >= Self.maximumConfirmedAge
            if !hasTitle, let record = try? readUnindexedSession(file, id: id),
               record.device == expectedStamp.device, record.inode == expectedStamp.inode,
               let reference = record.subagent, let derived = subagentTitle(reference, sessions: sessions) {
                candidateSubagentTitles[id] = CandidateSubagentTitle(parentID: reference.parentID, title: derived,
                    device: record.device, inode: record.inode, headerDigest: record.headerDigest)
            }
            if !state.turnID.isEmpty,
               let device = (attributes[.systemNumber] as? NSNumber)?.uint64Value,
               let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value {
                ambiguousRollouts.noteKnown(id, hint: CodexRolloutHint(
                    path: file.standardizedFileURL.path, device: device, inode: inode, size: size,
                    modified: modified, turnID: state.turnID
                ))
            }
            result.tasks.append(MonitoredTask(
                id: id,
                provider: .codex,
                title: hasTitle ? title : tr("Задача Codex", "Codex task"),
                // Rollout records may describe completed or approval-pending calls.
                // They do not establish which operation is running now.
                activity: unconfirmed ? tr("Статус не подтверждён", "Status unconfirmed") : "",
                isActive: !unconfirmed,
                progress: progress,
                progressKind: progress == nil ? .none : .exact,
                steps: steps,
                updatedAt: modified,
                isUnconfirmed: unconfirmed,
                startedAt: state.startedAt ?? .distantPast,
                startKey: state.startKey,
                planConfirmed: !recoveredUnconfirmed && plan.confirmed,
                lastKnownActivity: activity.isEmpty ? nil : activity,
                lastActivityIdentityConfirmed: true,
                lastActivityFileIdentity: CodexFileIdentity(device: expectedStamp.device, inode: expectedStamp.inode),
                titleIsFallback: !hasTitle,
                verifiedTitleHeaderDigest: titleDigest
            ))
            visibleMetadataStamps[id] = CodexSubagentMetadataWorker.Stamp(attributes)
            if let expectedAgentStamp, expectedAgentStamp.device == expectedStamp.device,
               expectedAgentStamp.inode == expectedStamp.inode, expectedAgentStamp.size == expectedStamp.size {
                visibleAgentStamps[id] = expectedAgentStamp
            }
        }
        if !indexedEndings.isEmpty {
            beforeTerminalRecheckForTests?()
            do {
                // One bounded rescan narrows, but cannot eliminate, a race
                // with another rollout appearing after this verification.
                let checked = try sessionFiles(for: Set(indexedEndings.keys), now: now, observedSince: observedSince,
                                               previouslyObserved: previouslyObserved, maximumVisited: 256)
                if checked.didHitLimit { result.isPartial = true }
                for (id, ending) in indexedEndings {
                    guard !checked.didHitLimit, !checked.ambiguousIDs.contains(id),
                          checked.files[id]?.standardizedFileURL == ending.file.standardizedFileURL,
                          let currentAttributes = try? fileManager.attributesOfItem(atPath: ending.file.path),
                          TerminalFileIdentity(currentAttributes) == ending.identity else {
                        result.isPartial = true
                        continue
                    }
                    result.terminalIDs.insert(id)
                    result.terminalEvidence[id] = CodexTerminalEvidence(
                        file: CodexFileIdentity(device: ending.identity.device, inode: ending.identity.inode),
                        startKey: ending.startKey)
                    if let activity = ending.activity { result.terminalActivities[id] = activity }
                    if ending.interrupted { result.interruptedIDs.insert(id) }
                    if let events = ending.toolEvents { result.toolEvents[id] = events }
                }
            } catch {
                result.isPartial = true
            }
        }
        // During a revert, older rollouts can coexist with the new one. New
        // complete records are evidence of a write, not proof of the selected
        // history or of a task's current state. Never emit terminal IDs or
        // progress from this fallback.
        for (id, hint) in uncertain.hints where !previouslyObserved.contains(id) {
            guard let session = sessions[id], session.string("thread_name") != "Guardian review" else { continue }
            let title = session.string("thread_name")
            let hasTitle = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            result.tasks.append(MonitoredTask(
                id: id, provider: .codex,
                title: hasTitle ? title : tr("Задача Codex", "Codex task"),
                activity: tr("Статус не подтверждён", "Status unconfirmed"),
                isActive: false, progress: nil, progressKind: .none, steps: [],
                updatedAt: hint.modified, isUnconfirmed: true, planConfirmed: false, titleIsFallback: !hasTitle
            ))
        }
        let unindexedOrder = longTurnCache.ordered(Array(extra.ids), group: 1)
        for (position, id) in unindexedOrder.enumerated() {
            let available = extraFiles.didHitLimit ? extra.fastFiles : extraFiles.files
            guard let file = available[id] else { continue }
            do {
                guard let record = try readUnindexedSession(file, id: id) else { continue }
                afterUnindexedRecordForTests?(id)
                guard let attributes = try? fileManager.attributesOfItem(atPath: file.path),
                      let stamp = CodexSubagentMetadataWorker.Stamp(attributes),
                      stamp.device == record.device, stamp.inode == record.inode,
                      stamp.size == record.size, unindexedFileUnchanged(record, at: file) else {
                    result.isPartial = true
                    continue
                }
                recognizedUnindexedSource = true
                var lateWithWriterFile = false
                if let observedSince, record.modified < observedSince && !previouslyObserved.contains(id) {
                    switch writerLockStatus(for: id) {
                    case .present: lateWithWriterFile = true
                    case .absent: continue
                    case .unknown: result.isPartial = true; continue
                    }
                }
                var state = CodexLifecycleState.parse(record.tail, sessionID: id)
                var longEvidence: LongTurnEvidence?
                // A bounded tail without its start cannot establish which turn a
                // later event belongs to. Keep the existing card uncertain.
                if record.truncated && !state.sawStart {
                    let proof = AgentProofStamp(device: record.device, inode: record.inode, size: record.size,
                        modifiedSeconds: record.modifiedSeconds, modifiedNanoseconds: record.modifiedNanoseconds,
                        changedSeconds: record.changedSeconds, changedNanoseconds: record.changedNanoseconds)
                    let remaining = max(1, unindexedOrder.count - position)
                    var allowance = min(unindexedLongTurnBudget, max(1_048_576, unindexedLongTurnBudget / remaining))
                    let initialAllowance = allowance
                    longEvidence = try? readLongTurn(file, id: id, stamp: proof, headerDigest: record.headerDigest, tail: record.tail,
                                                     budget: &allowance)
                    unindexedLongTurnBudget -= initialAllowance - allowance
                    guard let longEvidence else { result.isPartial = true; continue }
                    state = longEvidence.state
                    if let stamp = longEvidence.checkedStamp, let anchor = longEvidence.checkedAnchor {
                        checkedLongFiles[id] = (file, stamp, state.turnID, anchor)
                    }
                }
                if state.sawStart, record.tail.utf8.last == 0x0a {
                    let proof = AgentProofStamp(device: record.device, inode: record.inode, size: record.size,
                        modifiedSeconds: record.modifiedSeconds, modifiedNanoseconds: record.modifiedNanoseconds,
                        changedSeconds: record.changedSeconds, changedNanoseconds: record.changedNanoseconds)
                    continuityCandidates[id] = ContinuityCandidate(file: file, stamp: proof,
                                                                    metadata: stamp, state: state)
                }
                if state.terminal {
                    // A partial filename scan may have missed a competing
                    // rollout. Do not close a previously observed task then.
                    if extraFiles.didHitLimit {
                        // A completed turn is not the only possible rollout for
                        // this ID. Wait for the writer file to disappear and
                        // a full sweep to confirm the same previously seen file.
                        guard case .absent = writerLockStatus(for: id),
                              previouslyObserved.contains(id),
                              extra.freshlyVerifiedFiles[id]?.standardizedFileURL == file.standardizedFileURL,
                              execDiscovery.matchesObserved(id: id, file: file, device: record.device,
                                                            inode: record.inode, startKey: state.startKey) else {
                            result.isPartial = true
                            continue
                        }
                    }
                    let longEnding = longEvidence.flatMap { $0.state.turnID == state.turnID ? $0.interrupted : nil }
                    guard state.sawStart, !state.terminalUncertain, record.tail.utf8.last == 0x0a,
                          let interrupted = longEnding ?? Self.recoveredTerminal(in: record.tail, id: id, turn: state.turnID) else {
                        result.isPartial = true
                        continue
                    }
                    let recognized = observedSince.map { since in
                        state.terminalDate.map { $0 >= since } ?? false
                    } ?? true
                    if recognized {
                        let digest = verifiedTitleHeaderDigest(file, id: id, expected: stamp)
                        let activity = digest == record.headerDigest
                            ? lastObservationBeforeTerminal(in: record.tail, id: id, turn: state.turnID) : nil
                        beforeUnindexedTerminalRecheckForTests?(id)
                        guard unindexedFileUnchanged(record, at: file) else {
                            result.isPartial = true
                            continue
                        }
                        result.terminalIDs.insert(id)
                        result.terminalEvidence[id] = CodexTerminalEvidence(
                            file: CodexFileIdentity(device: record.device, inode: record.inode),
                            startKey: state.startKey)
                        if let digest, digest == record.headerDigest {
                            result.terminalActivities[id] = CodexTerminalActivity(
                                file: CodexFileIdentity(device: record.device, inode: record.inode),
                                startKey: state.startKey, headerDigest: digest, activity: activity)
                        }
                        if interrupted { result.interruptedIDs.insert(id) }
                        if previouslyObserved.contains(id), let observedSince {
                            result.toolEvents[id] = CodexToolEventParser.parse(tail: record.tail, since: observedSince, now: now,
                                sessionID: id, file: CodexFileIdentity(device: record.device, inode: record.inode),
                                startKey: state.startKey)
                        }
                    }
                    continue
                }
                let currentSince = (previouslyObserved.contains(id) || lateWithWriterFile) ? nil : observedSince
                guard state.isRunning(observedSince: currentSince, fileModified: record.modified,
                                      fileCreated: attributes[.creationDate] as? Date) else { continue }
                if let observedSince {
                    result.toolEvents[id] = CodexToolEventParser.parse(tail: record.tail, since: observedSince, now: now,
                        sessionID: id, file: CodexFileIdentity(device: record.device, inode: record.inode),
                        startKey: state.startKey)
                }
                let plan = CodexPlanParser.parse(record.tail, sessionID: id)
                let steps = plan.steps
                let tailActivity = parseActivity(from: record.tail, sessionID: id, preferLatestObservation: true,
                                                 verifiedTurn: longEvidence?.state.turnID)
                let detail = longEvidence?.appendedContainsActivity == true
                    ? (longEvidence?.appendedActivity ?? "")
                    : (tailActivity.isEmpty ? (longEvidence?.lastAvailableActivity ?? "") : tailActivity)
                let candidateDigest = verifiedTitleHeaderDigest(file, id: id, expected: stamp)
                let titleDigest = candidateDigest == record.headerDigest && unindexedFileUnchanged(record, at: file)
                    ? candidateDigest : nil
                let status = tr("Статус не подтверждён", "Status unconfirmed")
                if let reference = record.subagent, let derived = subagentTitle(reference, sessions: sessions) {
                    candidateSubagentTitles[id] = CandidateSubagentTitle(parentID: reference.parentID, title: derived,
                        device: record.device, inode: record.inode, headerDigest: record.headerDigest)
                }
                execDiscovery.remember(id: id, file: file, device: record.device, inode: record.inode,
                                       startKey: state.startKey)
                result.tasks.append(MonitoredTask(
                    id: id,
                    provider: .codex,
                    title: tr("Задача Codex", "Codex task"),
                    activity: detail.isEmpty ? status : status + ": " + detail,
                    isActive: false,
                    progress: nil,
                    progressKind: .none,
                    steps: steps,
                    updatedAt: record.modified,
                    isUnconfirmed: true,
                    startedAt: state.startedAt ?? .distantPast,
                    startKey: state.startKey,
                    planConfirmed: plan.confirmed,
                    lastKnownActivity: detail.isEmpty ? nil : detail,
                    lastActivityIdentityConfirmed: true,
                    lastActivityFileIdentity: CodexFileIdentity(device: record.device, inode: record.inode),
                    titleIsFallback: true,
                    verifiedTitleHeaderDigest: titleDigest
                ))
                visibleMetadataStamps[id] = stamp
                if visibleAgentStamps.count < 2_048 {
                    visibleAgentStamps[id] = AgentProofStamp(device: record.device, inode: record.inode, size: record.size,
                        modifiedSeconds: record.modifiedSeconds, modifiedNanoseconds: record.modifiedNanoseconds,
                        changedSeconds: record.changedSeconds, changedNanoseconds: record.changedNanoseconds)
                }
            } catch {
                // A changing, inaccessible or linked file is not evidence that
                // a previously observed task finished.
                result.isPartial = true
            }
        }
        if let indexFailure, !recognizedUnindexedSource { throw indexFailure }
        var metadataCandidates = files
        if !extraFiles.didHitLimit {
            metadataCandidates.merge(extraFiles.files) { first, _ in first }
        }
        // A completed bounded history sweep may retain a unique path for a
        // previously observed session, even when it was not selected in this
        // page. It remains usable only while path and file identity match.
        for (id, file) in extra.verifiedFiles {
            guard extra.fastFiles[id]?.standardizedFileURL == file.standardizedFileURL else { continue }
            let stamp = visibleMetadataStamps[id] ?? (try? fileManager.attributesOfItem(atPath: file.path))
                .flatMap { CodexSubagentMetadataWorker.Stamp($0) }
            guard let stamp, execDiscovery.matchesVerified(id: id, file: file, device: stamp.device, inode: stamp.inode) else { continue }
            metadataCandidates[id] = file
        }
        let visibleIDs = Set(result.tasks.map(\.id).filter { UUID(uuidString: $0) != nil })
        result.subagentCandidates = visibleIDs
        let knownIDs = visibleIDs.union(previouslyObserved.filter { UUID(uuidString: $0) != nil })
        let metadata = subagentMetadata.poll(candidates: metadataCandidates, visibleIDs: knownIDs) { id, file in
            self.beforeSubagentMetadataLoadForTests?(id)
            let before = try self.fileManager.attributesOfItem(atPath: file.path)
            guard let stamp = CodexSubagentMetadataWorker.Stamp(before) else { throw CocoaError(.fileReadUnknown) }
            let metadata = try self.readSubagentParent(file, id: id)
            let after = try self.fileManager.attributesOfItem(atPath: file.path)
            guard let current = CodexSubagentMetadataWorker.Stamp(after),
                  current.device == stamp.device, current.inode == stamp.inode,
                  current.size >= stamp.size, current.modified >= stamp.modified,
                  metadata.device == current.device, metadata.inode == current.inode,
                  metadata.size <= current.size else { throw CocoaError(.fileReadUnknown) }
            return CodexSubagentMetadataWorker.Observation(file: file, stamp: current, parentID: metadata.parentID,
                                                           isConfirmedRoot: metadata.rootClassification != nil, headerDigest: metadata.headerDigest)
        }
        var verifiedMetadata: Set<String> = []
        var checkedAncestors = 0
        for id in metadata.keys.sorted() {
            guard let observation = metadata[id] else { continue }
            let current: CodexSubagentMetadataWorker.Stamp?
            if visibleIDs.contains(id) {
                guard let stamp = visibleMetadataStamps[id], let file = metadataCandidates[id],
                      currentIdentity(of: file, matches: stamp) else { result.isPartial = true; continue }
                current = visibleMetadataStamps[id]
            } else {
                guard checkedAncestors < 32 else { result.isPartial = true; continue }
                checkedAncestors += 1
                current = (try? fileManager.attributesOfItem(atPath: observation.file.path))
                    .flatMap { CodexSubagentMetadataWorker.Stamp($0) }
            }
            guard let current else { continue }
            let checked = current == observation.stamp
            // While an append is being rechecked, preserve a recently verified
            // header on the same file. A concurrent rewrite can only be
            // detected when the background header read finishes.
            let appending = current.device == observation.stamp.device && current.inode == observation.stamp.inode &&
                current.size > observation.stamp.size && current.modified >= observation.stamp.modified &&
                ProcessInfo.processInfo.systemUptime - observation.observedAt <= 10
            guard checked || appending else { continue }
            verifiedMetadata.insert(id)
            result.verifiedActivityFiles[id] = CodexFileIdentity(device: current.device, inode: current.inode)
            if let parent = observation.parentID { result.subagentParents[id] = parent }
            if observation.isConfirmedRoot { result.confirmedSubagentRoots.insert(id.lowercased()) }
            if let candidate = candidateSubagentTitles[id], observation.parentID == candidate.parentID,
               observation.stamp.device == candidate.device, observation.stamp.inode == candidate.inode,
               observation.headerDigest == candidate.headerDigest,
               let index = result.tasks.firstIndex(where: { $0.id == id }) {
                result.tasks[index].title = candidate.title
                result.tasks[index].usesDerivedCodexParentTitle = true
                result.tasks[index].titleIsFallback = false
            }
        }
        // Pending metadata alone does not make the separately visible tasks
        // unavailable. Once a relationship is used, disclose incomplete
        // metadata coverage for the other visible tasks.
        if !result.subagentParents.isEmpty && !visibleIDs.subtracting(verifiedMetadata).isEmpty {
            result.isPartial = true
        }
        // Cached links only nominate a complete chain. A separate strict read
        // proves every node, including the root, in this same snapshot.
        var proofCandidates = discovered.files
        if !extraFiles.didHitLimit { proofCandidates.merge(extraFiles.files) { first, _ in first } }
        let ambiguousProofIDs = discovered.ambiguousIDs.union(extraFiles.ambiguousIDs)
            .union(discovered.rootCandidates.keys).union(extraFiles.rootCandidates.keys)
        let agentProofs = verifiedAgentProofs(tasks: result.tasks, candidates: proofCandidates,
                                               observations: metadata, visibleStamps: visibleMetadataStamps,
                                               visibleAgentStamps: visibleAgentStamps,
                                               ambiguousIDs: ambiguousProofIDs, priority: priorityAgentProofIDs,
                                               repeating: repeatingAgentProofIDs)
        result.verifiedAgentIdentities = agentProofs.identities
        result.agentIdentityPartial = agentProofs.partial || discovered.didHitLimit || extraFiles.didHitLimit
        result.selectedAgentProofIDs = agentProofs.selected

        // On the first scan the metadata worker may not have returned yet.
        // Independently classify a bounded number of visible child headers;
        // full ancestry still comes only from the regular proof worker.
        if result.tasks.count <= 2_048 {
            let taskGroups = Dictionary(grouping: result.tasks.filter {
                $0.provider == .codex && UUID(uuidString: $0.id) != nil
            }, by: { $0.id.lowercased() })
            let fileGroups = Dictionary(grouping: proofCandidates.keys.compactMap { raw -> (String, String)? in
                guard let uuid = UUID(uuidString: raw) else { return nil }
                return (uuid.uuidString.lowercased(), raw)
            }, by: { $0.0 })
            let ambiguous = Set(ambiguousProofIDs.compactMap { UUID(uuidString: $0)?.uuidString.lowercased() })
            var chains: [String: [String]] = [:]
            for (id, matches) in taskGroups where matches.count == 1 && !ambiguous.contains(id) {
                guard result.verifiedAgentIdentities[id] == nil, let task = matches.first,
                      task.lastActivityIdentityConfirmed == true,
                      task.lastActivityFileIdentity != nil, task.verifiedTitleHeaderDigest?.count == 32,
                      fileGroups[id]?.count == 1, visibleMetadataStamps[task.id] != nil,
                      visibleAgentStamps[task.id] != nil else { continue }
                chains[id] = [id]
            }
            let standalone = standaloneChildProofSelection.next(chains: chains, maximumNodes: 32,
                prioritizing: priorityAgentProofIDs, repeating: repeatingStandaloneChildProofIDs)
            result.selectedStandaloneChildProofIDs = standalone.childIDs
            for id in standalone.childIDs.sorted() {
                beforeStandaloneChildProofForTests?(id)
                guard let task = taskGroups[id]?.first, let rawFile = fileGroups[id]?.first?.1,
                      let file = proofCandidates[rawFile], let stamp = visibleMetadataStamps[task.id],
                      let agentStamp = visibleAgentStamps[task.id], let digest = task.verifiedTitleHeaderDigest,
                      task.lastActivityFileIdentity == CodexFileIdentity(device: agentStamp.device, inode: agentStamp.inode),
                      let first = try? readStandaloneChildProof(file, id: task.id, expectedTaskStamp: stamp,
                          expectedAgentStamp: agentStamp, expectedHeaderDigest: digest),
                      let second = try? readStandaloneChildProof(file, id: task.id, expectedTaskStamp: stamp,
                          expectedAgentStamp: agentStamp, expectedHeaderDigest: digest), first == second else { continue }
                result.verifiedAgentIdentities[id] = second.identity
            }
        }

        // Prepare continuity evidence only for a freshly verified assistant.
        // An ordinary matching terminal never waits for this optional proof.
        // Work stays on the source queue and rotates under a shared budget.
        var fingerprintBudget = 8_388_608
        for id in appendFingerprints.ordered(Array(continuityCandidates.keys)) where fingerprintBudget > 0 {
            guard let candidate = continuityCandidates[id] else { continue }
            let fileIdentity = CodexFileIdentity(device: candidate.stamp.device, inode: candidate.stamp.inode)
            let header: Data
            if let identity = result.verifiedAgentIdentities[id], !identity.isRoot,
               identity.parentID != nil, identity.file == fileIdentity {
                header = identity.headerDigest
            } else if let terminal = result.terminalActivities[id], terminal.file == fileIdentity,
                      appendFingerprints.hasBaseline(id: id, file: fileIdentity, headerDigest: terminal.headerDigest) {
                header = terminal.headerDigest
            } else {
                continue
            }
            guard (try? agentProofStamp(candidate.file)) == candidate.stamp,
                  verifiedTitleHeaderDigest(candidate.file, id: id, expected: candidate.metadata) == header else { continue }
            let stamp = CodexAppendFingerprintCache.Stamp(path: candidate.file.standardizedFileURL.path,
                file: fileIdentity, size: candidate.stamp.size,
                modifiedSeconds: candidate.stamp.modifiedSeconds,
                modifiedNanoseconds: candidate.stamp.modifiedNanoseconds,
                changedSeconds: candidate.stamp.changedSeconds,
                changedNanoseconds: candidate.stamp.changedNanoseconds, headerDigest: header)
            let proof = try? appendFingerprints.observe(id: id, stamp: stamp, state: candidate.state,
                                                        budget: &fingerprintBudget) { offset, count in
                try self.readColdChunk(candidate.file, expected: candidate.stamp, offset: offset, maximumBytes: count)
            }
            if proof != nil { afterAppendFingerprintForTests?(id) }
            guard (try? agentProofStamp(candidate.file)) == candidate.stamp,
                  verifiedTitleHeaderDigest(candidate.file, id: id, expected: candidate.metadata) == header else {
                appendFingerprints.discard(id: id)
                continue
            }
            guard let proof else { continue }
            result.verifiedAppendProofs[id] = proof
        }
        if let observedSince, !discovered.didHitLimit, !extraFiles.didHitLimit {
            // A live child may point to an indexed root that ended before the
            // monitor started. Inspect only roots in this fresh proof batch;
            // the bounded history, header and complete file stamp must agree.
            var coldEndings: [String: (file: URL, stamp: AgentProofStamp, evidence: CodexTerminalEvidence,
                                       activity: CodexTerminalActivity, interrupted: Bool)] = [:]
            var coldReadBudget = 16_777_216
            let coldLimits = [262_144, 1_048_576]
            let coldRoots = agentProofs.identities.filter { $0.value.isRoot && !previouslyObserved.contains($0.key) }
                .map { $0.key }.sorted()
            for id in coldTerminalCache.ordered(coldRoots) {
                guard let proof = agentProofs.identities[id] else { continue }
                guard !result.tasks.contains(where: { $0.id.lowercased() == id }),
                      result.terminalEvidence[id] == nil, let file = proofCandidates[id],
                      let attributes = try? fileManager.attributesOfItem(atPath: file.path),
                      let stamp = CodexSubagentMetadataWorker.Stamp(attributes), stamp.modified < observedSince,
                      stamp.device == proof.file.device, stamp.inode == proof.file.inode,
                      let before = try? agentProofStamp(file), before.size == stamp.size else { continue }
                let cacheKey = ColdTerminalKey(file: file.standardizedFileURL, stamp: before,
                                               headerDigest: proof.headerDigest)
                var value: ColdTerminalValue
                var cacheNewValue = false
                var madeProgress = false
                if let cached = coldTerminalCache.value(for: id, key: cacheKey) {
                    value = cached
                } else {
                    // Try a short tail first. Longer unchanged files advance
                    // incrementally so one root cannot monopolize a snapshot.
                    var tail = ""
                    var state = CodexLifecycleState()
                    var budgetExhausted = false
                    var readFailed = false
                    for limit in coldLimits {
                        guard coldReadBudget >= limit else { budgetExhausted = true; break }
                        coldReadBudget -= limit
                        afterColdTailReadForTests?(limit)
                        guard let candidate = try? readIndexedTail(file, expected: stamp, maximumBytes: limit),
                              candidate.utf8.last == 0x0a else { readFailed = true; break }
                        tail = candidate
                        state = CodexLifecycleState.parse(candidate, sessionID: id)
                        if state.sawStart || stamp.size <= UInt64(limit) { break }
                    }
                    if readFailed { result.isPartial = true; continue }
                    if budgetExhausted || (!state.sawStart && stamp.size > UInt64(coldLimits[coldLimits.count - 1])) {
                        value = .pending(ColdTerminalProgress())
                    } else {
                        let interrupted = state.sawStart && state.terminal && !state.terminalUncertain
                            ? Self.recoveredTerminal(in: tail, id: id, turn: state.turnID) : nil
                        value = .parsed(state, interrupted: interrupted)
                    }
                    cacheNewValue = true
                }
                if case .pending(var progress) = value {
                    var advanced = 0
                    var readFailed = false
                    while progress.offset < before.size && advanced < 2_097_152 {
                        let requested = Int(min(UInt64(262_144), before.size - progress.offset))
                        guard requested <= coldReadBudget else { break }
                        coldReadBudget -= requested; advanced += requested
                        afterColdTailReadForTests?(requested)
                        guard let chunk = try? readColdChunk(file, expected: before, offset: progress.offset,
                                                             maximumBytes: requested), chunk.count == requested else {
                            readFailed = true; break
                        }
                        progress.append(chunk, id: id)
                        progress.offset += UInt64(requested)
                        madeProgress = true
                    }
                    if readFailed { result.isPartial = true; continue }
                    value = progress.offset == before.size ? progress.result() : .pending(progress)
                    cacheNewValue = true
                }
                guard let digest = verifiedTitleHeaderDigest(file, id: id, expected: stamp),
                      digest == proof.headerDigest,
                      let after = try? agentProofStamp(file), after == before,
                      let finalAttributes = try? fileManager.attributesOfItem(atPath: file.path),
                      CodexSubagentMetadataWorker.Stamp(finalAttributes) == stamp else { result.isPartial = true; continue }
                if cacheNewValue {
                    coldTerminalCache.store(value, for: id, key: cacheKey)
                    if madeProgress, case let .pending(progress) = value { afterColdProgressForTests?(id, progress.offset) }
                }
                guard case let .parsed(state, interrupted) = value else { result.isPartial = true; continue }
                guard state.sawStart, state.terminal, !state.terminalUncertain,
                      let ended = state.terminalDate, ended < observedSince,
                      let interrupted else { continue }
                coldEndings[id] = (file, after,
                    CodexTerminalEvidence(file: proof.file, startKey: state.startKey),
                    CodexTerminalActivity(file: proof.file, startKey: state.startKey, headerDigest: digest, activity: nil),
                    interrupted)
            }
            if !coldEndings.isEmpty {
                beforeColdTerminalRecheckForTests?()
                do {
                    let checked = try sessionFiles(for: Set(coldEndings.keys), now: now, observedSince: observedSince,
                                                   previouslyObserved: previouslyObserved, maximumVisited: 256)
                    if checked.didHitLimit { result.isPartial = true }
                    for (id, ending) in coldEndings {
                        guard !checked.didHitLimit, !checked.ambiguousIDs.contains(id),
                              checked.files[id]?.standardizedFileURL == ending.file.standardizedFileURL,
                              (try? agentProofStamp(ending.file)) == ending.stamp else {
                            result.isPartial = true
                            continue
                        }
                        result.terminalIDs.insert(id)
                        result.terminalEvidence[id] = ending.evidence
                        result.terminalActivities[id] = ending.activity
                        if ending.interrupted { result.interruptedIDs.insert(id) }
                    }
                } catch {
                    result.isPartial = true
                }
            }
        }
        let ambiguousRootIDs = ambiguousRootMetadata.poll(candidates: discovered.rootCandidates,
            targets: Set(result.subagentParents.values)) { id, files in
                self.verifyAmbiguousRoot(id: id, files: files)
            }
        result.confirmedSubagentRoots.formUnion(ambiguousRootIDs.map { $0.lowercased() })
        for parent in Set(result.subagentParents.values) {
            guard let title = sessions[parent]?.string("thread_name"),
                  !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  title != "Guardian review" else { continue }
            result.subagentTitles[parent] = title
        }
        result.tasks.sort { $0.updatedAt > $1.updatedAt }
        afterSnapshotForTests?(result)
        // The rest of the snapshot can take long enough for a writer to append.
        // Recheck a bounded suffix and the previously verified anchor rather
        // than discarding a still-running task for every harmless token update.
        // Rotate the budget so a busy file cannot indefinitely starve a neighbor.
        var staleLongIDs = Set<String>()
        var finalRecheckBudget = 8_388_608
        let finalRecheckOrder = longTurnCache.ordered(Array(checkedLongFiles.keys), group: 2)
        for id in finalRecheckOrder {
            guard let checked = checkedLongFiles[id],
                  let current = try? agentProofStamp(checked.file) else {
                staleLongIDs.insert(id.lowercased())
                continue
            }
            if current == checked.stamp { continue }
            guard current.extends(checked.stamp), current.size > checked.stamp.size,
                  finalRecheckBudget >= checked.anchor.count else {
                staleLongIDs.insert(id.lowercased())
                continue
            }
            var suffixBudget = min(262_144, finalRecheckBudget - checked.anchor.count)
            let suffixAllowance = suffixBudget
            guard let (end, activity, hasActivity) = try? checkedLongAppend(
                checked.file, id: id, turn: checked.turn, after: checked.stamp, budget: &suffixBudget
            ) else {
                finalRecheckBudget -= suffixAllowance - suffixBudget
                staleLongIDs.insert(id.lowercased())
                continue
            }
            finalRecheckBudget -= suffixAllowance - suffixBudget
            finalRecheckBudget -= checked.anchor.count
            guard let anchor = try? readColdChunk(checked.file, expected: end,
                    offset: checked.anchor.offset, maximumBytes: checked.anchor.count),
                  anchor.count == checked.anchor.count,
                  Data(SHA256.hash(data: anchor)) == checked.anchor.digest,
                  let attributes = try? fileManager.attributesOfItem(atPath: checked.file.path),
                  let visible = CodexSubagentMetadataWorker.Stamp(attributes),
                  visible.device == end.device, visible.inode == end.inode, visible.size == end.size,
                  verifiedTitleHeaderDigest(checked.file, id: id, expected: visible) == checked.anchor.headerDigest,
                  (try? agentProofStamp(checked.file)) == end else {
                staleLongIDs.insert(id.lowercased())
                continue
            }
            if hasActivity, let index = result.tasks.firstIndex(where: { $0.id == id }) {
                result.tasks[index].lastKnownActivity = activity
            }
        }
        if !staleLongIDs.isEmpty {
            var affectedProofIDs = staleLongIDs
            var grew = true
            while grew {
                grew = false
                for (child, parent) in result.subagentParents where affectedProofIDs.contains(parent.lowercased()) {
                    if affectedProofIDs.insert(child.lowercased()).inserted { grew = true }
                }
                for (child, proof) in result.verifiedAgentIdentities {
                    if let parent = proof.parentID, affectedProofIDs.contains(parent.lowercased()),
                       affectedProofIDs.insert(child.lowercased()).inserted { grew = true }
                }
            }
            result.tasks.removeAll { staleLongIDs.contains($0.id.lowercased()) }
            result.terminalIDs = Set(result.terminalIDs.filter { !staleLongIDs.contains($0.lowercased()) })
            result.interruptedIDs = Set(result.interruptedIDs.filter { !staleLongIDs.contains($0.lowercased()) })
            result.terminalEvidence = result.terminalEvidence.filter { !staleLongIDs.contains($0.key.lowercased()) }
            result.terminalActivities = result.terminalActivities.filter { !staleLongIDs.contains($0.key.lowercased()) }
            result.toolEvents = result.toolEvents.filter { !staleLongIDs.contains($0.key.lowercased()) }
            result.verifiedActivityFiles = result.verifiedActivityFiles.filter { !staleLongIDs.contains($0.key.lowercased()) }
            result.subagentCandidates = Set(result.subagentCandidates.filter { !staleLongIDs.contains($0.lowercased()) })
            result.subagentTitles = result.subagentTitles.filter { !staleLongIDs.contains($0.key.lowercased()) }
            result.subagentParents = result.subagentParents.filter {
                !affectedProofIDs.contains($0.key.lowercased()) && !affectedProofIDs.contains($0.value.lowercased())
            }
            result.confirmedSubagentRoots = Set(result.confirmedSubagentRoots.filter {
                !affectedProofIDs.contains($0.lowercased())
            })
            result.verifiedAgentIdentities = result.verifiedAgentIdentities.filter {
                !affectedProofIDs.contains($0.key.lowercased())
            }
            result.verifiedAppendProofs = result.verifiedAppendProofs.filter {
                !affectedProofIDs.contains($0.key.lowercased())
            }
            result.selectedAgentProofIDs = Set(result.selectedAgentProofIDs.filter {
                !affectedProofIDs.contains($0.lowercased())
            })
            result.selectedStandaloneChildProofIDs = Set(result.selectedStandaloneChildProofIDs.filter {
                !affectedProofIDs.contains($0.lowercased())
            })
            result.isPartial = true
            result.agentIdentityPartial = true
        }
        return result
    }

    func isRunning(tail: String, observedSince: Date? = nil) -> Bool {
        CodexLifecycleState.parse(tail).isRunning(observedSince: observedSince)
    }

    /// Compare the raw filesystem timestamp, not two independently rounded
    /// Date representations, and read the same file descriptor that was checked.
    private static func freshTail(of url: URL, proof: CodexRolloutHint, maximumBytes: Int) throws -> String? {
        guard let seconds = proof.modifiedSeconds, let nanoseconds = proof.modifiedNanoseconds else { return nil }
        let descriptor = url.path.withCString { open($0, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK) }
        guard descriptor >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        func matches() -> Bool {
            var info = stat()
            guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
                  info.st_size >= 0 else { return false }
            return UInt64(bitPattern: Int64(info.st_dev)) == proof.device &&
                UInt64(info.st_ino) == proof.inode && UInt64(info.st_size) == proof.size &&
                Int64(info.st_mtimespec.tv_sec) == seconds && Int64(info.st_mtimespec.tv_nsec) == nanoseconds
        }
        guard matches() else { return nil }
        let count = Int(min(proof.size, UInt64(maximumBytes)))
        try handle.seek(toOffset: proof.size - UInt64(count))
        let data = try handle.read(upToCount: count) ?? Data()
        guard data.count == count, matches() else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// A recovered card can close only on a terminal for the same visible
    /// turn. Missing IDs and error completions are not successful finishes.
    private static func recoveredTerminal(in tail: String, id: String, turn: String) -> Bool? {
        guard !turn.isEmpty else { return nil }
        var current = ""
        var terminal: Bool?
        var sawTerminal = false
        var inconsistent = false
        for line in tail.split(whereSeparator: \.isNewline) {
            guard CodexUniqueJSONKeys.accepts(Data(line.utf8), maximumBytes: 1_048_576),
                  let record = FileHelpers.jsonObject(line), let payload = record.object("payload") else {
                if !current.isEmpty { current = ""; terminal = nil }
                continue
            }
            guard record.string("type") == "event_msg" else { continue }
            if let rawThread = payload["thread_id"] {
                guard let thread = rawThread as? String else { current = ""; terminal = nil; continue }
                if !thread.isEmpty && thread != id { continue }
            }
            let kind = payload.string("type")
            if kind == "thread_rolled_back" {
                if !current.isEmpty { current = ""; terminal = nil }
                continue
            }
            let eventTurn = payload.string("turn_id")
            if ["task_started", "turn_started"].contains(kind) {
                if eventTurn == turn && sawTerminal {
                    inconsistent = true
                } else if eventTurn != turn {
                    sawTerminal = false
                    inconsistent = false
                }
                current = FileHelpers.isoDate(record["timestamp"]) == nil ? "" : eventTurn
                terminal = nil
            } else if ["task_complete", "turn_complete", "turn_aborted"].contains(kind),
                      current == turn, eventTurn == turn,
                      FileHelpers.isoDate(record["timestamp"]) != nil {
                let hasError = payload["error"] != nil && !(payload["error"] is NSNull)
                let outcome: Bool? = hasError ? nil : (kind == "turn_aborted")
                if sawTerminal && (outcome == nil || terminal != outcome) { inconsistent = true }
                if outcome == nil { inconsistent = true }
                sawTerminal = true
                terminal = outcome
            }
        }
        return inconsistent ? nil : terminal
    }

    // The returned observation precedes a matching terminal and is never
    // presented as proof that an operation is still running.
    private func lastObservationBeforeTerminal(in tail: String, id: String, turn: String) -> String? {
        guard Self.recoveredTerminal(in: tail, id: id, turn: turn) != nil else { return nil }
        let lines = tail.split(whereSeparator: \.isNewline)
        guard let ending = lines.indices.reversed().first(where: { index in
            guard let record = FileHelpers.jsonObject(lines[index]), record.string("type") == "event_msg",
                  let payload = record.object("payload"),
                  ["task_complete", "turn_complete", "turn_aborted"].contains(payload.string("type")),
                  payload.string("turn_id") == turn else { return false }
            if let rawThread = payload["thread_id"] {
                return (rawThread as? String).map { $0.isEmpty || $0 == id } ?? false
            }
            return true
        }) else { return nil }
        let prefix = lines[..<ending].joined(separator: "\n")
        let activity = parseActivity(from: prefix, sessionID: id, preferLatestObservation: true)
        return activity.isEmpty ? nil : activity
    }

    private static func hasRecoveredStart(in tail: String, id: String, turn: String) -> Bool {
        guard !turn.isEmpty else { return false }
        var current = ""
        for line in tail.split(whereSeparator: \.isNewline) {
            guard let record = FileHelpers.jsonObject(line), let payload = record.object("payload") else {
                if !current.isEmpty { current = "" }
                continue
            }
            guard record.string("type") == "event_msg" else { continue }
            if let rawThread = payload["thread_id"] {
                guard let thread = rawThread as? String else { current = ""; continue }
                if !thread.isEmpty && thread != id { continue }
            }
            let kind = payload.string("type")
            if ["task_started", "turn_started"].contains(kind) {
                current = FileHelpers.isoDate(record["timestamp"]) == nil ? "" : payload.string("turn_id")
            } else if ["task_complete", "turn_complete", "turn_aborted"].contains(kind),
                      payload.string("turn_id").isEmpty || payload.string("turn_id") == current {
                current = ""
            }
        }
        return current == turn
    }

    func parsePlan(from tail: String) -> [TaskStep] {
        CodexPlanParser.parse(tail).steps
    }

    func parseActivity(from tail: String, sessionID: String? = nil, preferLatestObservation: Bool = false,
                       verifiedTurn: String? = nil) -> String {
        func decodedJSONContains(_ line: Substring, _ value: String) -> Bool {
            guard line.contains("\\u"), let record = FileHelpers.jsonObject(line) else { return false }
            var pending: [Any] = [record]
            var visited = 0
            while let item = pending.popLast() {
                visited += 1
                // If the decoded structure is unexpectedly large, fail closed.
                if visited > 100_000 || pending.count > 100_000 { return true }
                if let text = item as? String {
                    if text.contains(value) { return true }
                } else if let object = item as? [String: Any] {
                    if object.keys.contains(where: { $0.contains(value) }) { return true }
                    pending.append(contentsOf: object.values)
                } else if let array = item as? [Any] {
                    pending.append(contentsOf: array)
                }
            }
            return false
        }

        var latestSummary = ""
        var latestCommentary = ""
        var latestSummaryIndex = -1
        var latestCommentaryIndex = -1
        var latestOtherItemIndex = -1
        var latestFigma: (description: String, index: Int)?
        var seenFigmaIDs: Set<String> = []
        var completedFigmaDescriptions: [String: String] = [:]
        var figmaTrackingReliable = true
        // A seed is supplied only after the complete earlier range has been
        // checked for this session and turn. Open calls cannot be promoted on
        // the basis of an incomplete earlier call-ID history.
        var turnID = verifiedTurn ?? ""
        var hasVisibleTurnStart = !turnID.isEmpty && sessionID?.isEmpty == false
        var turnStartIndex: Int?
        var activeCalls: [String: (title: String, order: Int, index: Int)] = [:]
        var latestCompletedCall: (title: String, index: Int)?
        var latestOpaqueActionIndex = -1
        var seenCallIDs: Set<String> = []
        var callOrder = 0
        var callTrackingReliable = true
        let lines = tail.split(whereSeparator: \.isNewline)
        let activeWindowStart = max(0, lines.count - 512)
        for (lineIndex, line) in lines.enumerated() {
            guard line.utf8.count <= 1_048_576,
                  let record = FileHelpers.jsonObject(line), let payload = record.object("payload") else {
                if hasVisibleTurnStart {
                    activeCalls.removeAll()
                    callTrackingReliable = false
                    latestOpaqueActionIndex = lineIndex
                }
                continue
            }
            let recordType = record.string("type")
            let kind = payload.string("type")
            let eventTurnID = payload.string("turn_id")
            let eventThreadID = payload.string("thread_id")
            if let sessionID, let rawThread = payload["thread_id"] {
                guard let thread = rawThread as? String, thread.isEmpty || thread == sessionID else { continue }
            }
            if recordType == "event_msg", ["task_started", "turn_started"].contains(kind) {
                turnID = eventTurnID
                latestSummary = ""
                latestCommentary = ""
                latestSummaryIndex = -1
                latestCommentaryIndex = -1
                latestOtherItemIndex = -1
                latestFigma = nil
                seenFigmaIDs.removeAll()
                completedFigmaDescriptions.removeAll()
                figmaTrackingReliable = true
                hasVisibleTurnStart = !eventTurnID.isEmpty
                turnStartIndex = hasVisibleTurnStart ? lineIndex : nil
                activeCalls.removeAll()
                latestCompletedCall = nil
                latestOpaqueActionIndex = -1
                seenCallIDs.removeAll()
                callOrder = 0
                callTrackingReliable = true
                continue
            }
            if !turnID.isEmpty && !eventTurnID.isEmpty && turnID != eventTurnID { continue }
            if recordType == "event_msg", ["task_complete", "turn_complete", "turn_aborted"].contains(kind) {
                hasVisibleTurnStart = false
                turnStartIndex = nil
                activeCalls.removeAll()
                seenCallIDs.removeAll()
                latestFigma = nil
                seenFigmaIDs.removeAll()
                completedFigmaDescriptions.removeAll()
                continue
            }
            if hasVisibleTurnStart && callTrackingReliable && figmaTrackingReliable,
               recordType == "event_msg", kind == "item_completed",
               let sessionID, !sessionID.isEmpty {
                let item = payload.object("item")
                let itemType = item?.string("type") ?? ""
                var duplicateFigma = false
                let matches = eventThreadID == sessionID && eventTurnID == turnID
                let couldMatch = (eventThreadID.isEmpty || eventThreadID == sessionID) &&
                                 (eventTurnID.isEmpty || eventTurnID == turnID)
                if matches, let item, itemType == "McpToolCall", item.string("server") == "codex_apps",
                   item.string("tool") == "figma.use_figma" {
                    let id = item.string("id")
                    let bytes = id.utf8
                    let validID = !bytes.isEmpty && bytes.count <= 256 && bytes.allSatisfy {
                        (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
                    }
                    var description = ""
                    if let rawDescription = item.object("arguments")?["description"] as? String,
                       rawDescription.utf16.count <= 4_096 {
                        description = FileHelpers.safeActivityLabel(rawDescription, limit: 4_096) ?? ""
                    }
                    let result = item.object("result")
                    let errorFlag = result?["isError"]
                    let successfulResult = (item["result"] == nil || result != nil) &&
                                           (errorFlag == nil || (errorFlag as? Bool) == false)
                    let completed = item.string("status") == "completed" &&
                                    (item["error"] == nil || item["error"] is NSNull) && successfulResult && !description.isEmpty
                    if validID {
                        let firstRecord = seenFigmaIDs.insert(id).inserted
                        if seenFigmaIDs.count > 4_096 {
                            figmaTrackingReliable = false
                            latestFigma = nil
                        } else if firstRecord && completed {
                            completedFigmaDescriptions[id] = description
                            latestFigma = (description, lineIndex)
                        } else if !firstRecord && completed && completedFigmaDescriptions[id] == description {
                            duplicateFigma = true
                        }
                    }
                }
                if couldMatch && !duplicateFigma &&
                   (!matches || (itemType != "Reasoning" && itemType != "AgentMessage")) {
                    latestOtherItemIndex = lineIndex
                    if latestFigma?.index != lineIndex { latestOpaqueActionIndex = lineIndex }
                }
            }
            if hasVisibleTurnStart && callTrackingReliable && recordType == "response_item" {
                let callID = payload.string("call_id")
                let candidateBytes = callID.utf8
                let candidateIDAllowed = !candidateBytes.isEmpty && candidateBytes.count <= 256 && candidateBytes.allSatisfy {
                    (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
                }
                if lineIndex < activeWindowStart {
                    if kind == "function_call_output" && (callID.isEmpty || callID.utf8.count > 256) {
                        activeCalls.removeAll()
                        callTrackingReliable = false
                    }
                } else if kind == "function_call_output" {
                    if callID.isEmpty || callID.utf8.count > 256 {
                        activeCalls.removeAll()
                        callTrackingReliable = false
                        latestOpaqueActionIndex = lineIndex
                    } else {
                        if let completed = activeCalls.removeValue(forKey: callID) {
                            latestCompletedCall = (completed.title, lineIndex)
                        } else {
                            latestOpaqueActionIndex = lineIndex
                        }
                        seenCallIDs.insert(callID)
                    }
                } else if kind == "function_call", payload.string("namespace") == "mcp__cua_repl",
                          payload.string("name") == "js", candidateIDAllowed,
                          !seenCallIDs.contains(callID) {
                    seenCallIDs.insert(callID)
                    let arguments = payload.string("arguments")
                    if arguments.utf8.count <= 1_048_576,
                       let fields = FileHelpers.jsonObject(Substring(arguments)),
                       let rawTitle = fields["title"] as? String,
                       rawTitle.utf16.count <= 4_096 {
                        let title = FileHelpers.safeActivityLabel(rawTitle, limit: 4_096) ?? ""
                        if !title.isEmpty {
                            callOrder += 1
                            activeCalls[callID] = (title, callOrder, lineIndex)
                        }
                    }
                    if activeCalls[callID] == nil { latestOpaqueActionIndex = lineIndex }
                } else if kind == "function_call" {
                    latestOpaqueActionIndex = lineIndex
                }
                if seenCallIDs.count > 4_096 {
                    activeCalls.removeAll()
                    callTrackingReliable = false
                }
            }
            var summary = ""
            if recordType == "event_msg", kind == "agent_reasoning" {
                summary = payload.string("text")
            } else if recordType == "response_item", kind == "reasoning" {
                for part in payload.array("summary") where part.string("type") == "summary_text" {
                    let text = part.string("text")
                    if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { summary = text }
                }
            } else if recordType == "event_msg", kind == "agent_message", payload.string("phase") == "commentary" {
                let message = payload.string("message")
                if !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if let clean = FileHelpers.safeActivityLabel(message) {
                        latestCommentary = clean
                        latestCommentaryIndex = lineIndex
                    } else { latestCommentary = ""; latestCommentaryIndex = -1; latestOpaqueActionIndex = lineIndex }
                }
            } else if recordType == "response_item", kind == "message", payload.string("phase") == "commentary",
                      payload.string("role") == "assistant" {
                for part in payload.array("content") where part.string("type") == "output_text" {
                    let text = part.string("text")
                    if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        if let clean = FileHelpers.safeActivityLabel(text) {
                            latestCommentary = clean
                            latestCommentaryIndex = lineIndex
                        } else { latestCommentary = ""; latestCommentaryIndex = -1; latestOpaqueActionIndex = lineIndex }
                    }
                }
            } else if kind == "item_completed", let item = payload.object("item") {
                if let sessionID, !sessionID.isEmpty,
                   (eventThreadID != sessionID || eventTurnID != turnID || turnID.isEmpty) { continue }
                if item.string("type") == "Reasoning" {
                    for part in (item["summary_text"] as? [String] ?? []) where !part.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { summary = part }
                } else if item.string("type") == "AgentMessage", item.string("phase") == "commentary" {
                    for part in item.array("content") where part.string("type") == "Text" {
                        let text = part.string("text")
                        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            if let clean = FileHelpers.safeActivityLabel(text) {
                                latestCommentary = clean
                                latestCommentaryIndex = lineIndex
                            } else { latestCommentary = ""; latestCommentaryIndex = -1; latestOpaqueActionIndex = lineIndex }
                        }
                    }
                }
            }
            if !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if let extracted = FileHelpers.reasoningActivity(summary,
                    requiresHeading: recordType == "event_msg" && kind == "agent_reasoning") {
                    latestSummary = extracted
                    latestSummaryIndex = lineIndex
                } else { latestSummary = ""; latestSummaryIndex = -1; latestOpaqueActionIndex = lineIndex }
            }
        }
        if preferLatestObservation {
            guard hasVisibleTurnStart else { return "" }
            var candidates: [(index: Int, text: String)] = []
            if latestSummaryIndex >= 0 { candidates.append((latestSummaryIndex, latestSummary)) }
            if latestCommentaryIndex >= 0 { candidates.append((latestCommentaryIndex, latestCommentary)) }
            if callTrackingReliable, figmaTrackingReliable, let latestFigma {
                candidates.append((latestFigma.index, tr("Действие в Figma: ", "Figma action: ") + latestFigma.description))
            }
            if callTrackingReliable, let latestCompletedCall {
                candidates.append((latestCompletedCall.index, tr("Ответ инструмента: ", "Tool response: ") + latestCompletedCall.title))
            }
            if callTrackingReliable, let turnStartIndex {
                let earlierStart = min(turnStartIndex + 1, activeWindowStart)
                let earlierLines = lines[earlierStart..<activeWindowStart]
                for (callID, active) in activeCalls {
                    if !earlierLines.contains(where: { $0.contains(callID) || decodedJSONContains($0, callID) }) {
                        candidates.append((active.index, active.title))
                    }
                }
            }
            guard let latest = candidates.max(by: { $0.index < $1.index }),
                  latest.index > latestOpaqueActionIndex else { return "" }
            return FileHelpers.normalized(latest.text, limit: 600)
        }
        if hasVisibleTurnStart && callTrackingReliable, let turnStartIndex {
            let earlierStart = min(turnStartIndex + 1, activeWindowStart)
            let earlierLines = lines[earlierStart..<activeWindowStart]
            for (callID, active) in activeCalls.sorted(by: { $0.value.order > $1.value.order }) {
                let seenEarlier = earlierLines.contains { line in
                    line.contains(callID) || decodedJSONContains(line, callID)
                }
                if !seenEarlier { return active.title }
            }
        }
        if hasVisibleTurnStart && callTrackingReliable && figmaTrackingReliable, let latestFigma,
           latestFigma.index > max(latestSummaryIndex, latestCommentaryIndex),
           latestFigma.index >= latestOtherItemIndex {
            return tr("Последнее действие в Figma: ", "Last Figma action: ") + latestFigma.description
        }
        let latestText = latestCommentaryIndex > latestSummaryIndex ? latestCommentary : latestSummary
        return FileHelpers.normalized(latestText, limit: 600)
    }

    // A supported timestamped basename is exactly the form emitted by the
    // pinned upstream writer. Parsing the whole basename prevents a short ID
    // from claiming a longer identifier merely because their suffixes match.
    fileprivate static func canonicalOwner(in stem: String) -> String? {
        let bytes = Array(stem.utf8)
        let prefix = Array("rollout-".utf8)
        guard bytes.starts(with: prefix), bytes.count >= prefix.count + 20 else { return nil }
        let stamp = Array(bytes[prefix.count..<(prefix.count + 19)])
        let separators: [Int: UInt8] = [4: 45, 7: 45, 10: 84, 13: 45, 16: 45]
        for index in 0..<19 {
            if let separator = separators[index] {
                guard stamp[index] == separator else { return nil }
            } else {
                guard (48...57).contains(stamp[index]) else { return nil }
            }
        }
        guard bytes[prefix.count + 19] == 45 else { return nil }
        func value(_ range: Range<Int>) -> Int {
            stamp[range].reduce(0) { $0 * 10 + Int($1 - 48) }
        }
        let year = value(0..<4), month = value(5..<7), day = value(8..<10)
        let hour = value(11..<13), minute = value(14..<16), second = value(17..<19)
        guard year >= 1, (1...12).contains(month), hour <= 23, minute <= 59, second <= 59 else { return nil }
        let leap = year % 400 == 0 || (year % 4 == 0 && year % 100 != 0)
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard day >= 1 && day <= days[month - 1] else { return nil }
        let encoded = String(decoding: bytes[(prefix.count + 20)...], as: UTF8.self)
        let parts = encoded.split(separator: "_", omittingEmptySubsequences: false)
        guard (parts.count == 1 || parts.count == 2), parts.allSatisfy({ part in
            part.utf8.count == 36 && UUID(uuidString: String(part)) != nil
        }) else { return nil }
        return String(parts[0])
    }

    private static func pathIsMissing(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) != 0 && errno == ENOENT
    }

    /// Each refresh examines at most 256 recent-day entries and 256 entries
    /// from a progressing history scan. Partial scans do not claim completeness.
    private func unindexedOwners(excluding indexedIDs: Set<String>, now: Date, observedSince: Date?,
                                 previouslyObserved: Set<String>) throws -> (ids: Set<String>, fastFiles: [String: URL],
                                     verifiedFiles: [String: URL], freshlyVerifiedFiles: [String: URL],
                                     isPartial: Bool, didCompleteSweep: Bool) {
        let directory = codexHome.appendingPathComponent("sessions", isDirectory: true)
        if Self.pathIsMissing(directory) { return ([], [:], [:], [:], false, true) }
        let excluded = Set(indexedIDs.map { $0.lowercased() })
        var modifiedByOwner: [String: Date] = [:]
        var fastVariants: [String: [String: URL]] = [:]
        var unknownStems: [String] = []
        var partial = false
        var fastComplete = true

        func consider(_ url: URL, fast: Bool) {
            let name = url.lastPathComponent
            let suffix: String
            if name.hasSuffix(".jsonl.zst") { suffix = ".jsonl.zst" }
            else if name.hasSuffix(".jsonl") { suffix = ".jsonl" }
            else { return }
            let stem = String(name.dropLast(suffix.count))
            guard let owner = Self.canonicalOwner(in: stem) else {
                unknownStems.append(stem.lowercased())
                return
            }
            guard !excluded.contains(owner.lowercased()) else { return }
            guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
                  let modified = attributes[.modificationDate] as? Date else {
                partial = true
                return
            }
            if let observedSince, !previouslyObserved.contains(owner), modified < observedSince {
                switch writerLockStatus(for: owner) {
                case .present: break
                case .absent: return
                case .unknown: partial = true; return
                }
            }
            if modifiedByOwner[owner].map({ modified > $0 }) ?? true { modifiedByOwner[owner] = modified }
            if fast { fastVariants[owner, default: [:]][url.standardizedFileURL.path] = url }
        }

        // Previously verified paths let an ongoing task survive across dates
        // without rereading its owner's entire history on every refresh.
        for (_, file) in execDiscovery.files(for: previouslyObserved) { consider(file, fast: true) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        var recentVisited = 0
        for offset in [0, -1, 1] {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            guard let year = parts.year, let month = parts.month, let date = parts.day else { continue }
            let subpath = String(format: "%04d/%02d/%02d", year, month, date)
            let recent = directory.appendingPathComponent(subpath, isDirectory: true)
            if Self.pathIsMissing(recent) { continue }
            var recentError: Error?
            guard let enumerator = fileManager.enumerator(at: recent, includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles], errorHandler: { _, error in recentError = error; return false }) else {
                partial = true
                fastComplete = false
                continue
            }
            for case let url as URL in enumerator {
                recentVisited += 1
                if recentVisited > 256 { partial = true; fastComplete = false; break }
                consider(url, fast: true)
            }
            if recentError != nil { partial = true; fastComplete = false }
            if !fastComplete { break }
        }

        let page = try execDiscovery.nextHistoryPage(directory: directory, limit: 256, previouslyObserved: previouslyObserved)
        if !page.complete { partial = true }
        for url in page.urls { consider(url, fast: true) }
        let ordered = modifiedByOwner.sorted {
            $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
        }.map(\.key)
        let existing = ordered.filter { previouslyObserved.contains($0) }
        let unseen = ordered.filter { !previouslyObserved.contains($0) }
        if existing.count + unseen.count > 16 { partial = true }
        let selected = execDiscovery.selectFair(existing: existing, unseen: unseen, limit: 16)
        var fastFiles: [String: URL] = [:]
        // A partial page can yield a verified session record, but only as an
        // unconfirmed card. Terminal events still require a complete scan.
        do {
            for id in selected.union(page.verifiedFiles.keys) {
                let lowerID = id.lowercased()
                if unknownStems.contains(where: { $0 == lowerID || $0.hasSuffix("-" + lowerID) || $0.contains("-" + lowerID + "_") }) {
                    partial = true
                    continue
                }
                let variants = Array(fastVariants[id, default: [:]].values)
                let plainPaths = Set(variants.filter { !$0.lastPathComponent.hasSuffix(".zst") }.map { $0.standardizedFileURL.path })
                let distinct = variants.filter { file in
                    guard file.lastPathComponent.hasSuffix(".jsonl.zst") else { return true }
                    return !plainPaths.contains(String(file.standardizedFileURL.path.dropLast(4)))
                }
                guard distinct.count == 1, let file = distinct.first,
                      !file.lastPathComponent.hasSuffix(".jsonl.zst") else {
                    if !distinct.isEmpty { partial = true }
                    continue
                }
                fastFiles[id] = file
            }
        }
        return (selected, fastFiles, page.verifiedFiles, page.complete ? page.verifiedFiles : [:], partial, page.complete)
    }

    private enum WriterLockStatus {
        case present, absent, unknown
    }

    /// Check only lock-file metadata, without opening or taking its lock.
    private func writerLockStatus(for id: String) -> WriterLockStatus {
        let directory = codexHome.appendingPathComponent("thread-writer-locks", isDirectory: true).path
        let parent = directory.withCString { open($0, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW) }
        guard parent >= 0 else { return errno == ENOENT ? .absent : .unknown }
        defer { Darwin.close(parent) }
        var info = stat()
        let result = (id + ".lock").withCString { fstatat(parent, $0, &info, AT_SYMLINK_NOFOLLOW) }
        guard result == 0 else { return errno == ENOENT ? .absent : .unknown }
        return (info.st_mode & S_IFMT) == S_IFREG ? .present : .unknown
    }

    private struct SubagentReference {
        let parentID: String
        let nickname: String?
    }

    private struct UnindexedSessionRecord {
        var tail: String
        var modified: Date
        var truncated: Bool
        var device: UInt64
        var inode: UInt64
        var size: UInt64
        var modifiedSeconds: Int64
        var modifiedNanoseconds: Int64
        var changedSeconds: Int64
        var changedNanoseconds: Int64
        var subagent: SubagentReference?
        var headerDigest: Data
    }

    private func unindexedFileUnchanged(_ record: UnindexedSessionRecord, at url: URL) -> Bool {
        guard let descriptor = try? openSessionFile(url) else { return false }
        defer { Darwin.close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_size >= 0 else { return false }
        return UInt64(bitPattern: Int64(info.st_dev)) == record.device && UInt64(info.st_ino) == record.inode &&
            UInt64(info.st_size) == record.size && Int64(info.st_mtimespec.tv_sec) == record.modifiedSeconds &&
            Int64(info.st_mtimespec.tv_nsec) == record.modifiedNanoseconds &&
            Int64(info.st_ctimespec.tv_sec) == record.changedSeconds &&
            Int64(info.st_ctimespec.tv_nsec) == record.changedNanoseconds
    }

    private func subagentReference(_ payload: [String: Any], id: String) -> SubagentReference? {
        if let threadSource = payload["thread_source"], !(threadSource is NSNull) {
            guard let value = threadSource as? String, value == "subagent" else { return nil }
        }
        guard id.utf8.count == 36, UUID(uuidString: id) != nil,
              let source = payload.object("source"), let subagent = source.object("subagent"),
              let spawn = subagent.object("thread_spawn") else { return nil }
        let parentID = payload.string("parent_thread_id")
        guard parentID.utf8.count == 36, UUID(uuidString: parentID) != nil,
              parentID == spawn.string("parent_thread_id"), parentID.lowercased() != id.lowercased() else { return nil }
        let path = payload.string("agent_path")
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard path.utf8.count <= 1_024, path == spawn.string("agent_path"),
              parts.count >= 3, parts[0].isEmpty, parts[1] == "root",
              parts.dropFirst(2).allSatisfy({ part in
                  !part.isEmpty && part.utf8.allSatisfy {
                      (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
                  }
              }) else { return nil }
        let outerName = payload.string("agent_nickname")
        let innerName = spawn.string("agent_nickname")
        if !outerName.isEmpty && !innerName.isEmpty &&
            Array(outerName.utf8) != Array(innerName.utf8) { return nil }
        let trimmed = outerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let nickname: String?
        if Array(outerName.utf8) == Array(innerName.utf8), !trimmed.isEmpty, trimmed.utf16.count <= 256,
           !outerName.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
            nickname = trimmed
        } else {
            nickname = nil
        }
        return SubagentReference(parentID: parentID, nickname: nickname)
    }

    private func confirmedSubagentRoot(_ payload: [String: Any]) -> String? {
        guard let source = payload["source"] as? String, ["cli", "vscode", "exec", "mcp"].contains(source),
              let classification = payload["thread_source"] as? String,
              ["user", "agent_created_thread"].contains(classification) else { return nil }
        if let parent = payload["parent_thread_id"], !(parent is NSNull) { return nil }
        if let path = payload["agent_path"], !(path is NSNull) {
            guard let path = path as? String, path == "/root" else { return nil }
        }
        if let nickname = payload["agent_nickname"], !(nickname is NSNull) { return nil }
        return classification
    }

    private func subagentTitle(_ reference: SubagentReference?, sessions: [String: [String: Any]]) -> String? {
        guard let reference, let nickname = reference.nickname, let parent = sessions[reference.parentID] else { return nil }
        let title = parent.string("thread_name")
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, trimmedTitle != "Guardian review" else { return nil }
        return title + " " + tr("(агент \(nickname))", "(agent \(nickname))")
    }

    /// Open only regular files beneath the sessions directory without following
    /// links in any enumerated component.
    private func openSessionFile(_ url: URL) throws -> Int32 {
        let directory = codexHome.appendingPathComponent("sessions", isDirectory: true).standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(directory + "/") else { throw CocoaError(.fileReadUnknown) }
        let relative = path.dropFirst(directory.count + 1)
        let components = relative.split(separator: "/", omittingEmptySubsequences: false)
        guard !components.isEmpty, components.count <= 16,
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw CocoaError(.fileReadUnknown)
        }
        var parent = directory.withCString { open($0, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW) }
        guard parent >= 0 else { throw CocoaError(.fileReadUnknown) }
        for component in components.dropLast() {
            let next = String(component).withCString { openat(parent, $0, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW) }
            Darwin.close(parent)
            guard next >= 0 else { throw CocoaError(.fileReadUnknown) }
            parent = next
        }
        let descriptor = String(components.last!).withCString { openat(parent, $0, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK) }
        Darwin.close(parent)
        guard descriptor >= 0 else { throw CocoaError(.fileReadUnknown) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            Darwin.close(descriptor)
            throw CocoaError(.fileReadUnknown)
        }
        return descriptor
    }

    private func currentIdentity(of url: URL, matches expected: CodexSubagentMetadataWorker.Stamp) -> Bool {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let current = CodexSubagentMetadataWorker.Stamp(attributes) else { return false }
        return current.device == expected.device && current.inode == expected.inode &&
            current.size >= expected.size && (current.size > expected.size || current.modified == expected.modified)
    }

    private func readIndexedTail(_ url: URL, expected: CodexSubagentMetadataWorker.Stamp,
                                 maximumBytes: Int) throws -> String {
        let descriptor = try openSessionFile(url)
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var before = stat()
        guard fstat(descriptor, &before) == 0, before.st_size >= 0,
              UInt64(bitPattern: Int64(before.st_dev)) == expected.device,
              UInt64(before.st_ino) == expected.inode,
              UInt64(before.st_size) >= expected.size else { throw CocoaError(.fileReadUnknown) }
        // Read the prefix represented by the attributes captured for this
        // snapshot. A later append must not mix a newer tail with an older
        // long-turn proof.
        let length = expected.size
        let count = min(UInt64(maximumBytes), length)
        try handle.seek(toOffset: length - count)
        let data = try handle.read(upToCount: Int(count)) ?? Data()
        var after = stat()
        guard data.count == Int(count), fstat(descriptor, &after) == 0,
              before.st_dev == after.st_dev, before.st_ino == after.st_ino,
              after.st_size >= 0, UInt64(after.st_size) >= length else { throw CocoaError(.fileReadUnknown) }
        return String(decoding: data, as: UTF8.self)
    }

    private struct AgentProofStamp: Equatable {
        let device: UInt64
        let inode: UInt64
        let size: UInt64
        let modifiedSeconds: Int64
        let modifiedNanoseconds: Int64
        let changedSeconds: Int64
        let changedNanoseconds: Int64

        func extends(_ earlier: AgentProofStamp) -> Bool {
            guard device == earlier.device, inode == earlier.inode, size >= earlier.size else { return false }
            if size == earlier.size { return self == earlier }
            let modifiedNotEarlier = modifiedSeconds > earlier.modifiedSeconds ||
                (modifiedSeconds == earlier.modifiedSeconds && modifiedNanoseconds >= earlier.modifiedNanoseconds)
            let changedNotEarlier = changedSeconds > earlier.changedSeconds ||
                (changedSeconds == earlier.changedSeconds && changedNanoseconds >= earlier.changedNanoseconds)
            return modifiedNotEarlier && changedNotEarlier
        }
    }

    private struct ColdTerminalKey: Equatable {
        let file: URL
        let stamp: AgentProofStamp
        let headerDigest: Data
    }

    private enum ColdTerminalValue {
        case parsed(CodexLifecycleState, interrupted: Bool?)
        case pending(ColdTerminalProgress)
        case unconfirmable
    }

    /// A bounded, forward-only scan. Cold terminal proofs retain no activity;
    /// long live-turn scans may retain one bounded, explicitly observed label.
    private struct ColdTerminalProgress {
        var offset: UInt64 = 0
        private var line = Data()
        private var discarding = false
        private var uncertain = false
        private var state = CodexLifecycleState()
        private var targetTurn = ""
        private var currentTurn = ""
        private var outcome: Bool?
        private var sawTerminal = false
        private var inconsistent = false
        private let maximumLineBytes: Int
        private let captureActivity: Bool
        private(set) var lastAvailableActivity: String?
        private var lastActivityIsFigma = false
        private var seenFigmaIDs: [Data: Data] = [:]
        private var figmaTrackingReliable = true

        init(maximumLineBytes: Int = 1_048_576, captureActivity: Bool = false) {
            self.maximumLineBytes = maximumLineBytes
            self.captureActivity = captureActivity
        }
        var retainedBytes: Int { line.count + (lastAvailableActivity?.utf8.count ?? 0) + seenFigmaIDs.count * 96 }
        var hasConsistentTurn: Bool { !inconsistent && !currentTurn.isEmpty && currentTurn == targetTurn }
        var localizedActivity: String? {
            guard let value = lastAvailableActivity else { return nil }
            return lastActivityIsFigma ? tr("Действие в Figma: ", "Figma action: ") + value : value
        }

        private mutating func invalidate() {
            // Preserve whether this turn ID already ended: a damaged record
            // must not make a reused ID look like a fresh, provable turn.
            state = CodexLifecycleState(); currentTurn = ""; outcome = nil; uncertain = true
            lastAvailableActivity = nil; lastActivityIsFigma = false
            seenFigmaIDs.removeAll(); figmaTrackingReliable = false
        }

        private mutating func observe(_ record: [String: Any], payload: [String: Any], id: String) {
            guard captureActivity, state.running, hasConsistentTurn else { return }
            let threadMatches = payload["thread_id"] == nil ||
                ((payload["thread_id"] as? String).map { $0.isEmpty || $0 == id } ?? false)
            let turnMatches = payload["turn_id"] == nil ||
                ((payload["turn_id"] as? String).map { $0.isEmpty || $0 == currentTurn } ?? false)
            guard threadMatches, turnMatches else { return }
            let recordType = record.string("type")
            let kind = payload.string("type")
            var summary = ""
            var commentary = ""
            if recordType == "event_msg", kind == "agent_reasoning" {
                summary = payload.string("text")
            } else if recordType == "response_item", kind == "reasoning" {
                for part in payload.array("summary") where part.string("type") == "summary_text" {
                    let value = part.string("text")
                    if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { summary = value }
                }
            } else if recordType == "event_msg", kind == "agent_message", payload.string("phase") == "commentary" {
                commentary = payload.string("message")
            } else if recordType == "response_item", kind == "message", payload.string("phase") == "commentary",
                      payload.string("role") == "assistant" {
                for part in payload.array("content") where part.string("type") == "output_text" {
                    let value = part.string("text")
                    if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { commentary = value }
                }
            } else if recordType == "event_msg", kind == "item_completed",
                      payload.string("thread_id") == id, payload.string("turn_id") == currentTurn,
                      let item = payload.object("item") {
                if item.string("type") == "Reasoning" {
                    for value in (item["summary_text"] as? [String] ?? []) where !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { summary = value }
                } else if item.string("type") == "AgentMessage", item.string("phase") == "commentary" {
                    for part in item.array("content") where part.string("type") == "Text" {
                        let value = part.string("text")
                        if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { commentary = value }
                    }
                } else if item.string("type") == "McpToolCall", item.string("server") == "codex_apps",
                          item.string("tool") == "figma.use_figma", figmaTrackingReliable {
                    let itemID = item.string("id")
                    let validID = !itemID.isEmpty && itemID.utf8.count <= 256 && itemID.utf8.allSatisfy {
                        (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
                    }
                    if validID {
                        let key = Data(SHA256.hash(data: Data(itemID.utf8)))
                        let result = item.object("result")
                        let errorFlag = result?["isError"]
                        let successful = (item["result"] == nil || result != nil) &&
                            (errorFlag == nil || (errorFlag as? Bool) == false)
                        let raw = item.object("arguments")?["description"] as? String
                        let clean = raw.flatMap { FileHelpers.safeActivityLabel($0) } ?? ""
                        let completed = item.string("status") == "completed" &&
                            (item["error"] == nil || item["error"] is NSNull) && successful && !clean.isEmpty
                        let descriptionHash = completed ? Data(SHA256.hash(data: Data(clean.utf8))) : Data()
                        if let earlier = seenFigmaIDs[key] {
                            if (!completed || earlier != descriptionHash) && lastActivityIsFigma {
                                lastAvailableActivity = nil; lastActivityIsFigma = false
                            }
                        } else if seenFigmaIDs.count >= 4_096 {
                            figmaTrackingReliable = false; seenFigmaIDs.removeAll()
                            if lastActivityIsFigma { lastAvailableActivity = nil; lastActivityIsFigma = false }
                        } else {
                            seenFigmaIDs[key] = descriptionHash
                            if completed { lastAvailableActivity = clean; lastActivityIsFigma = true }
                        }
                    }
                }
            }
            if !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lastAvailableActivity = FileHelpers.reasoningActivity(summary,
                    requiresHeading: recordType == "event_msg" && kind == "agent_reasoning")
                lastActivityIsFigma = false
            }
            if !commentary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lastAvailableActivity = FileHelpers.safeActivityLabel(commentary)
                lastActivityIsFigma = false
            }
        }

        private mutating func accept(_ bytes: Data, id: String) {
            if bytes.allSatisfy({ $0 == 9 || $0 == 10 || $0 == 13 || $0 == 32 }) { return }
            guard let record = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any],
                  let payload = record.object("payload") else { invalidate(); return }
            // Ambiguous lifecycle fields must never prove a closure. The
            // existing strict parser also enforces a bounded JSON record.
            guard CodexUniqueJSONKeys.accepts(bytes, maximumBytes: maximumLineBytes) else { invalidate(); return }
            if record.string("type") == "response_item", state.running {
                let threadMatches = payload["thread_id"] == nil ||
                    ((payload["thread_id"] as? String).map { $0.isEmpty || $0 == id } ?? false)
                let turnMatches = payload["turn_id"] == nil ||
                    ((payload["turn_id"] as? String).map { $0.isEmpty || $0 == state.turnID } ?? false)
                if threadMatches && turnMatches { state.observeActiveTimestamp(record["timestamp"]) }
                observe(record, payload: payload, id: id)
            }
            guard record.string("type") == "event_msg" else { return }
            if let rawThread = payload["thread_id"] {
                guard let thread = rawThread as? String else { invalidate(); return }
                if !thread.isEmpty && thread != id { return }
            }
            let type = payload.string("type")
            if type == "thread_rolled_back" { invalidate(); return }
            let turn = payload.string("turn_id")
            let validDate = FileHelpers.isoDate(record["timestamp"]) != nil
            if ["task_started", "turn_started"].contains(type) {
                if turn == targetTurn && sawTerminal { inconsistent = true }
                else if turn != targetTurn { sawTerminal = false; inconsistent = false }
                targetTurn = turn; currentTurn = validDate ? turn : ""; outcome = nil; uncertain = false
                lastAvailableActivity = nil; lastActivityIsFigma = false
                seenFigmaIDs.removeAll(); figmaTrackingReliable = true
            } else if ["task_complete", "turn_complete", "turn_aborted"].contains(type),
                      !turn.isEmpty, currentTurn == targetTurn, turn == targetTurn, validDate {
                let hasError = payload["error"] != nil && !(payload["error"] is NSNull)
                let next: Bool? = hasError ? nil : (type == "turn_aborted")
                if sawTerminal && (next == nil || outcome != next) { inconsistent = true }
                if next == nil { inconsistent = true }
                sawTerminal = true; outcome = next
            }
            state.consume(record, sessionID: id)
            observe(record, payload: payload, id: id)
        }

        mutating func append(_ data: Data, id: String) {
            var start = data.startIndex
            while start < data.endIndex, let newline = data[start...].firstIndex(of: 10) {
                let piece = data[start..<newline]
                if discarding { discarding = false; invalidate() }
                else if line.count + piece.count > maximumLineBytes { invalidate() }
                else { line.append(contentsOf: piece); let complete = line; accept(complete, id: id) }
                line.removeAll(keepingCapacity: false)
                start = data.index(after: newline)
            }
            let remainder = data[start..<data.endIndex]
            guard !discarding else { return }
            if line.count + remainder.count > maximumLineBytes {
                line.removeAll(keepingCapacity: false); discarding = true; invalidate()
            } else {
                line.append(contentsOf: remainder)
            }
        }

        func result() -> ColdTerminalValue {
            guard !discarding, line.isEmpty, !uncertain else { return .unconfirmable }
            return .parsed(state, interrupted: inconsistent || !sawTerminal ? nil : outcome)
        }
    }

    /// An in-memory optimization only. Callers still recheck the selected
    /// file before using a cached ending and never infer one from a miss.
    private final class ColdTerminalCache {
        private struct Entry {
            let key: ColdTerminalKey
            let value: ColdTerminalValue
            var access: UInt64
        }
        private let lock = NSLock()
        private var entries: [String: Entry] = [:]
        private var clock: UInt64 = 0
        private var nextOffset = 0

        func ordered(_ ids: [String]) -> [String] {
            lock.lock(); defer { lock.unlock() }
            guard !ids.isEmpty else { return [] }
            let offset = nextOffset % ids.count
            nextOffset = (offset + 1) % ids.count
            return Array(ids[offset...]) + Array(ids[..<offset])
        }

        private func pendingBytes(_ value: ColdTerminalValue) -> Int {
            if case let .pending(progress) = value { return progress.retainedBytes }
            return 0
        }

        func value(for id: String, key: ColdTerminalKey) -> ColdTerminalValue? {
            lock.lock(); defer { lock.unlock() }
            guard var entry = entries[id], entry.key == key else { return nil }
            clock &+= 1; entry.access = clock; entries[id] = entry
            return entry.value
        }

        func store(_ value: ColdTerminalValue, for id: String, key: ColdTerminalKey) {
            lock.lock(); defer { lock.unlock() }
            // Partial lines can contain large tool output. Bound aggregate
            // memory without evicting ordinary small cursors at 16 roots.
            var retained = entries.reduce(0) { total, entry in
                total + (entry.key == id ? 0 : pendingBytes(entry.value.value))
            }
            let incoming = pendingBytes(value)
            while retained + incoming > 16_777_216 {
                guard let oldest = entries.filter({ $0.key != id && pendingBytes($0.value.value) > 0 })
                    .min(by: { $0.value.access < $1.value.access }) else { return }
                retained -= pendingBytes(oldest.value.value)
                entries.removeValue(forKey: oldest.key)
            }
            if entries[id] == nil, entries.count >= 256 {
                let complete = entries.filter { candidate in
                    if case .pending = candidate.value.value { return false }
                    return true
                }
                let evictable = complete.isEmpty ? entries : complete
                if let oldest = evictable.min(by: { $0.value.access < $1.value.access })?.key {
                    entries.removeValue(forKey: oldest)
                }
            }
            clock &+= 1
            entries[id] = Entry(key: key, value: value, access: clock)
        }
    }

    private struct LongTurnAnchor {
        let offset: UInt64
        let count: Int
        let digest: Data
        let headerDigest: Data
    }

    private struct LongTurnEvidence {
        let state: CodexLifecycleState
        let interrupted: Bool?
        let lastAvailableActivity: String?
        var appendedActivity: String?
        var appendedContainsActivity = false
        var checkedStamp: AgentProofStamp? = nil
        var checkedAnchor: LongTurnAnchor? = nil
    }

    /// Searches backward from the end and then verifies the selected chunks
    /// while parsing them forward. Later appends are read in order; periodic
    /// hash passes detect a rewrite of an already observed range.
    /// This relies on the normal append-only rollout convention between checks.
    private final class LongTurnCache {
        private struct Segment {
            let offset: UInt64
            let count: Int
            let digest: Data
        }

        private final class Entry {
            let path: String
            let device: UInt64
            let inode: UInt64
            let headerDigest: Data
            let initialSize: UInt64
            var lastStamp: AgentProofStamp
            var progress = ColdTerminalProgress(maximumLineBytes: 8_388_608, captureActivity: true)
            var searchOffset: UInt64
            var searchSuffix = Data()
            var discarding = false
            var exhausted = false
            var segments: [Segment] = []
            var replayIndex = -1
            var verifiedStart: UInt64 = 0
            var offset: UInt64 = 0
            var hash = SHA256()
            var checkHash = SHA256()
            var checkOffset: UInt64 = 0
            var checkLimit: UInt64 = 0
            var checkDigest: Data?
            var verified = false
            var initialCheckComplete = false
            var changedDuringProof = false
            var access: UInt64 = 0

            init(file: URL, stamp: AgentProofStamp, headerDigest: Data) {
                path = file.standardizedFileURL.path
                device = stamp.device
                inode = stamp.inode
                self.headerDigest = headerDigest
                initialSize = stamp.size
                searchOffset = stamp.size
                lastStamp = stamp
            }

            var retainedBytes: Int {
                progress.retainedBytes + searchSuffix.count + segments.count * 96
            }
        }

        private let lock = NSLock()
        private var entries: [String: Entry] = [:]
        private var clock: UInt64 = 0
        private var rotations = [0, 0, 0]

        func ordered(_ ids: [String], group: Int) -> [String] {
            lock.lock(); defer { lock.unlock() }
            let sorted = ids.sorted()
            guard !sorted.isEmpty, rotations.indices.contains(group) else { return sorted }
            let start = rotations[group] % sorted.count
            rotations[group] = (start + 1) % sorted.count
            return Array(sorted[start...]) + Array(sorted[..<start])
        }

        private func digest(_ hash: SHA256) -> Data {
            var copy = hash
            return Data(copy.finalize())
        }

        private func isStart(_ bytes: Data, id: String) -> Bool {
            guard !bytes.isEmpty, bytes.count <= 8_388_608,
                  let text = String(data: bytes, encoding: .utf8), text.contains("\"event_msg\""),
                  text.contains("task_started") || text.contains("turn_started"),
                  CodexUniqueJSONKeys.accepts(bytes, maximumBytes: 8_388_608),
                  let record = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any],
                  record.string("type") == "event_msg", let payload = record.object("payload"),
                  ["task_started", "turn_started"].contains(payload.string("type")),
                  !payload.string("turn_id").isEmpty, FileHelpers.isoDate(record["timestamp"]) != nil else { return false }
            if let rawThread = payload["thread_id"] {
                return (rawThread as? String).map { $0.isEmpty || $0 == id } ?? false
            }
            return true
        }

        private func findStart(in part: Data, at start: UInt64, entry: Entry, id: String) -> Bool {
            var combined = part
            if !entry.discarding { combined.append(entry.searchSuffix) }
            let bytes = [UInt8](combined)
            var end = bytes.count
            var foundNewline = false
            for index in bytes.indices.reversed() where bytes[index] == 0x0a {
                foundNewline = true
                if entry.discarding { entry.discarding = false }
                else if isStart(Data(bytes[(index + 1)..<end]), id: id) { return true }
                end = index
            }
            if start == 0 {
                if !entry.discarding, isStart(Data(bytes[0..<end]), id: id) { return true }
                entry.exhausted = true
                entry.searchSuffix.removeAll(keepingCapacity: false)
                entry.segments.removeAll(keepingCapacity: false)
                return false
            }
            if entry.discarding && !foundNewline {
                entry.searchSuffix.removeAll(keepingCapacity: false)
            } else if end > 8_388_608 {
                entry.searchSuffix.removeAll(keepingCapacity: false)
                entry.discarding = true
            } else {
                entry.searchSuffix = Data(bytes[0..<end])
            }
            return false
        }

        func advance(id: String, file: URL, stamp: AgentProofStamp, headerDigest: Data,
                     budget: inout Int, read: (UInt64, Int) throws -> Data) throws -> LongTurnEvidence? {
            lock.lock(); defer { lock.unlock() }
            // Do not create or refresh an entry if no chunk can be read.
            // Otherwise empty requests can evict progressing sessions.
            guard budget >= 2 else { return nil }
            guard headerDigest.count == 32 else { entries.removeValue(forKey: id); return nil }
            var entry = entries[id]
            if let old = entry,
               (old.path != file.standardizedFileURL.path || old.device != stamp.device ||
                old.inode != stamp.inode || old.headerDigest != headerDigest ||
                stamp.size < old.lastStamp.size || stamp.size < old.offset ||
                (old.exhausted && stamp.size > old.initialSize) ||
                (stamp.size == old.lastStamp.size && stamp != old.lastStamp)) {
                entries.removeValue(forKey: id)
                entry = nil
            }
            if entry == nil {
                if entries.count >= 256, let oldest = entries.min(by: { $0.value.access < $1.value.access })?.key {
                    entries.removeValue(forKey: oldest)
                }
                entry = Entry(file: file, stamp: stamp, headerDigest: headerDigest)
                entries[id] = entry
            }
            guard let current = entry else { return nil }
            clock &+= 1
            current.access = clock
            if !current.verified && stamp != current.lastStamp { current.changedDuringProof = true }
            current.lastStamp = stamp
            // Each long-turn chunk is read twice for the append-safe check.
            // Account for both reads within the existing source budget.
            var quota = min(budget / 2, 2_097_152)

            func readPart(offset: UInt64, limit: UInt64, allowance: Int) throws -> Data? {
                guard offset < limit, quota > 0, allowance > 0 else { return nil }
                let count = Int(min(UInt64(min(min(quota, allowance), 262_144)), limit - offset))
                quota -= count
                budget -= count * 2
                let bytes = try read(offset, count)
                guard bytes.count == count else { throw CocoaError(.fileReadUnknown) }
                return bytes
            }

            if !current.verified {
                while !current.exhausted && current.replayIndex < 0 && current.searchOffset > 0 && quota > 0 {
                    guard current.segments.count < 32_768 else {
                        entries.removeValue(forKey: id)
                        return nil
                    }
                    let count = Int(min(UInt64(min(quota, 262_144)), current.searchOffset))
                    let start = current.searchOffset - UInt64(count)
                    guard let part = try readPart(offset: start, limit: current.searchOffset, allowance: count) else { break }
                    current.segments.append(Segment(offset: start, count: part.count,
                                                    digest: Data(SHA256.hash(data: part))))
                    current.searchOffset = start
                    if findStart(in: part, at: start, entry: current, id: id) {
                        current.replayIndex = current.segments.count - 1
                        current.verifiedStart = start
                        current.offset = start
                        current.searchSuffix.removeAll(keepingCapacity: false)
                    }
                }
                while current.replayIndex >= 0 {
                    let segment = current.segments[current.replayIndex]
                    guard quota >= segment.count,
                          let part = try readPart(offset: segment.offset,
                            limit: segment.offset + UInt64(segment.count), allowance: segment.count) else { break }
                    guard segment.offset == current.offset, Data(SHA256.hash(data: part)) == segment.digest else {
                        entries.removeValue(forKey: id)
                        return nil
                    }
                    current.hash.update(data: part)
                    current.progress.append(part, id: id)
                    current.offset += UInt64(part.count)
                    current.replayIndex -= 1
                    if current.replayIndex < 0 {
                        current.verified = true
                        // If the full file stamp stayed unchanged, the replay
                        // already rechecked one stable snapshot. Appends while
                        // proving it require one more pass over the range.
                        current.initialCheckComplete = !current.changedDuringProof
                        current.segments.removeAll(keepingCapacity: false)
                    }
                }
            } else {
                // A fixed-size periodic pass checks previously read bytes even
                // while the live writer appends more data to the file.
                if current.checkDigest == nil {
                    current.checkLimit = current.offset
                    current.checkOffset = current.verifiedStart
                    current.checkHash = SHA256()
                    current.checkDigest = digest(current.hash)
                }
                let pending = Int(min(UInt64(262_144), stamp.size - min(stamp.size, current.offset)))
                let appendReserve = current.initialCheckComplete ? min(quota, pending) : 0
                var checkAllowance = current.initialCheckComplete ? min(quota - appendReserve, 1_048_576) : quota
                while current.checkOffset < current.checkLimit,
                      let part = try readPart(offset: current.checkOffset, limit: current.checkLimit, allowance: checkAllowance) {
                    current.checkHash.update(data: part)
                    current.checkOffset += UInt64(part.count)
                    checkAllowance -= part.count
                }
                if current.checkOffset == current.checkLimit {
                    guard let expected = current.checkDigest, digest(current.checkHash) == expected else {
                        entries.removeValue(forKey: id)
                        return nil
                    }
                    current.checkDigest = nil
                    current.initialCheckComplete = true
                }
            }

            if current.verified && current.initialCheckComplete {
                while current.offset < stamp.size,
                      let part = try readPart(offset: current.offset, limit: stamp.size, allowance: quota) {
                    current.hash.update(data: part)
                    current.progress.append(part, id: id)
                    current.offset += UInt64(part.count)
                }
            }
            var retained = entries.values.reduce(0) { $0 + $1.retainedBytes }
            while retained > 33_554_432,
                  let oldest = entries.filter({ $0.key != id && $0.value.retainedBytes > 0 })
                    .min(by: { $0.value.access < $1.value.access }) {
                retained -= oldest.value.retainedBytes
                entries.removeValue(forKey: oldest.key)
            }
            guard current.verified, current.initialCheckComplete, current.offset == stamp.size,
                  current.progress.hasConsistentTurn,
                  case let .parsed(state, interrupted) = current.progress.result(),
                  state.sawStart, !state.turnID.isEmpty else { return nil }
            return LongTurnEvidence(state: state, interrupted: interrupted,
                                    lastAvailableActivity: current.progress.localizedActivity)
        }
    }

    private struct AgentProofRead: Equatable {
        let identity: CodexVerifiedAgentIdentity
        let stamp: AgentProofStamp
    }

    private struct AgentProofCandidate {
        let rawID: String
        let file: URL
        let observation: CodexSubagentMetadataWorker.Observation
    }

    private func agentProofStamp(_ file: URL) throws -> AgentProofStamp {
        let descriptor = try openSessionFile(file)
        defer { Darwin.close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_size >= 0,
              (info.st_mode & S_IFMT) == S_IFREG else { throw CocoaError(.fileReadUnknown) }
        return AgentProofStamp(device: UInt64(bitPattern: Int64(info.st_dev)), inode: UInt64(info.st_ino),
                               size: UInt64(info.st_size), modifiedSeconds: Int64(info.st_mtimespec.tv_sec),
                               modifiedNanoseconds: Int64(info.st_mtimespec.tv_nsec),
                               changedSeconds: Int64(info.st_ctimespec.tv_sec),
                               changedNanoseconds: Int64(info.st_ctimespec.tv_nsec))
    }

    private func readColdChunk(_ file: URL, expected: AgentProofStamp,
                               offset: UInt64, maximumBytes: Int,
                               allowConcurrentAppend: Bool = false) throws -> Data {
        guard offset <= expected.size else { throw CocoaError(.fileReadUnknown) }
        let descriptor = try openSessionFile(file)
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        func matches() -> Bool {
            var info = stat()
            guard fstat(descriptor, &info) == 0, info.st_size >= 0,
                  (info.st_mode & S_IFMT) == S_IFREG else { return false }
            let actual = AgentProofStamp(device: UInt64(bitPattern: Int64(info.st_dev)), inode: UInt64(info.st_ino),
                                         size: UInt64(info.st_size), modifiedSeconds: Int64(info.st_mtimespec.tv_sec),
                                         modifiedNanoseconds: Int64(info.st_mtimespec.tv_nsec),
                                         changedSeconds: Int64(info.st_ctimespec.tv_sec),
                                         changedNanoseconds: Int64(info.st_ctimespec.tv_nsec))
            return allowConcurrentAppend ? actual.extends(expected) : actual == expected
        }
        guard matches() else { throw CocoaError(.fileReadUnknown) }
        let count = Int(min(UInt64(maximumBytes), expected.size - offset))
        try handle.seek(toOffset: offset)
        let data = try handle.read(upToCount: count) ?? Data()
        if allowConcurrentAppend {
            try handle.seek(toOffset: offset)
            let rechecked = try handle.read(upToCount: count) ?? Data()
            guard data == rechecked else { throw CocoaError(.fileReadUnknown) }
        }
        guard let current = try? agentProofStamp(file), data.count == count, matches(),
              (allowConcurrentAppend ? current.extends(expected) : current == expected) else {
            throw CocoaError(.fileReadUnknown)
        }
        return data
    }

    // Accept only complete, understood records after the proven prefix. In
    // particular, a boundary, an unsafe label, or an unknown event must not
    // cause an earlier activity to be presented as the latest one.
    private func checkedLongAppend(_ file: URL, id: String, turn: String,
                                   after stamp: AgentProofStamp, budget: inout Int) throws -> (AgentProofStamp, String?, Bool)? {
        let end = try agentProofStamp(file)
        guard end.extends(stamp) else { return nil }
        let count = end.size - stamp.size
        guard count <= 2_097_152, count <= UInt64(budget) else { return nil }
        if count == 0 { return (end, nil, false) }
        budget -= Int(count)
        let bytes = try readColdChunk(file, expected: end, offset: stamp.size, maximumBytes: Int(count))
        guard bytes.count == Int(count), bytes.last == 0x0a,
              String(data: bytes, encoding: .utf8) != nil else { return nil }
        var hasActivity = false
        var lastActivity: String?
        for part in bytes.split(separator: 0x0a, omittingEmptySubsequences: false).dropLast() {
            let line = Data(part)
            guard !line.isEmpty, CodexUniqueJSONKeys.accepts(line, maximumBytes: 1_048_576),
                  let record = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  let payload = record.object("payload") else { return nil }
            for (key, expected) in [("thread_id", id), ("turn_id", turn)] {
                if let raw = payload[key] {
                    guard let value = raw as? String, value.isEmpty || value == expected else { return nil }
                }
            }
            let type = record.string("type")
            let kind = payload.string("type")
            if type == "event_msg", kind == "token_count" { continue }
            if type == "event_msg", kind == "agent_reasoning" {
                lastActivity = FileHelpers.reasoningActivity(payload.string("text"), requiresHeading: true)
            } else if type == "response_item", kind == "reasoning" {
                let parts = payload.array("summary").filter { $0.string("type") == "summary_text" }
                let labels = parts.compactMap { FileHelpers.reasoningActivity($0.string("text"), requiresHeading: false) }
                lastActivity = !parts.isEmpty && parts.count == labels.count ? labels.last : nil
            } else if type == "event_msg", kind == "agent_message", payload.string("phase") == "commentary" {
                lastActivity = FileHelpers.safeActivityLabel(payload.string("message"))
            } else if type == "response_item", kind == "message", payload.string("role") == "assistant",
                      payload.string("phase") == "commentary" {
                let parts = payload.array("content").filter { $0.string("type") == "output_text" }
                let labels = parts.compactMap { FileHelpers.safeActivityLabel($0.string("text")) }
                lastActivity = !parts.isEmpty && parts.count == labels.count ? labels.last : nil
            } else if type == "event_msg", ["item_started", "item_completed"].contains(kind) {
                guard payload.string("thread_id") == id, payload.string("turn_id") == turn,
                      let item = payload.object("item"), !item.string("type").isEmpty else { return nil }
                // Item contents can contain commands, arguments, or results.
                // They are not evidence of a safe live label on their own.
                lastActivity = nil
            } else if type == "response_item",
                      ["function_call", "function_call_output", "custom_tool_call", "custom_tool_call_output"].contains(kind) {
                // A bounded tail cannot prove the complete call-ID history.
                // Keep the task but do not present an old or private operation.
                lastActivity = nil
            } else {
                return nil
            }
            hasActivity = true
        }
        guard (try? agentProofStamp(file)) == end else { return nil }
        return (end, lastActivity, hasActivity)
    }

    private func readLongTurn(_ file: URL, id: String, stamp: AgentProofStamp,
                              headerDigest: Data, tail: String, budget: inout Int) throws -> LongTurnEvidence? {
        func headerMatches(allowAppend: Bool = false) -> Bool {
            guard let attributes = try? fileManager.attributesOfItem(atPath: file.path),
                  let visible = CodexSubagentMetadataWorker.Stamp(attributes),
                  visible.device == stamp.device, visible.inode == stamp.inode, visible.size >= stamp.size,
                  verifiedTitleHeaderDigest(file, id: id, expected: visible) == headerDigest,
                  let current = try? agentProofStamp(file) else { return false }
            return allowAppend ? current.extends(stamp) : current == stamp
        }
        guard headerMatches(allowAppend: true) else { return nil }
        // Unindexed tails are 256 KiB; use their inner portion so a UTF-8
        // character split at the tail's leading edge cannot alter the proof.
        let checkpointCount = Int(min(stamp.size, 131_072))
        guard checkpointCount > 0, budget >= checkpointCount * 2 else { return nil }
        let checkpointOffset = stamp.size - UInt64(checkpointCount)
        let checkpoint = Data(tail.utf8.suffix(checkpointCount))
        guard checkpoint.count == checkpointCount, checkpoint.last == 0x0a else { return nil }
        // Reserve the two later checkpoint reads before the cache uses its quota.
        budget -= checkpointCount * 2
        let checkpointDigest = Data(SHA256.hash(data: checkpoint))
        // Keep room to validate a small suffix that arrives during the scan.
        let suffixReserve = min(262_144, budget / 8)
        var cacheBudget = budget - suffixReserve
        let maybeEvidence = try longTurnCache.advance(id: id, file: file, stamp: stamp,
            headerDigest: headerDigest, budget: &cacheBudget) { offset, count in
                let part = try readColdChunk(file, expected: stamp, offset: offset, maximumBytes: count,
                                             allowConcurrentAppend: true)
                afterLongChunkReadForTests?(id, part.count)
                return part
            }
        budget = cacheBudget + suffixReserve
        guard var evidence = maybeEvidence, headerMatches(allowAppend: true) else { return nil }
        let rechecked = try readColdChunk(file, expected: stamp, offset: checkpointOffset,
                                         maximumBytes: checkpointCount, allowConcurrentAppend: true)
        guard Data(SHA256.hash(data: rechecked)) == checkpointDigest,
              let (end, suffixActivity, hasActivity) = try checkedLongAppend(file, id: id, turn: evidence.state.turnID,
                                                                             after: stamp, budget: &budget),
              headerMatches(allowAppend: true), (try? agentProofStamp(file)) == end else { return nil }
        evidence.appendedActivity = suffixActivity
        evidence.appendedContainsActivity = hasActivity
        evidence.checkedStamp = end
        evidence.checkedAnchor = LongTurnAnchor(offset: checkpointOffset, count: checkpointCount,
                                               digest: checkpointDigest, headerDigest: headerDigest)
        afterLongTurnProofForTests?(id)
        guard (try? agentProofStamp(file)) == end else { return nil }
        return evidence
    }

    private func readFreshAgentProof(_ candidate: AgentProofCandidate,
                                     expectedTaskStamp: CodexSubagentMetadataWorker.Stamp?,
                                     expectedAgentStamp: AgentProofStamp?) throws -> AgentProofRead {
        if let expectedTaskStamp {
            let attributes = try fileManager.attributesOfItem(atPath: candidate.file.path)
            guard CodexSubagentMetadataWorker.Stamp(attributes) == expectedTaskStamp else { throw CocoaError(.fileReadUnknown) }
        }
        let before = try agentProofStamp(candidate.file)
        if let expectedAgentStamp, before != expectedAgentStamp { throw CocoaError(.fileReadUnknown) }
        let header = try readSubagentParent(candidate.file, id: candidate.rawID)
        let after = try agentProofStamp(candidate.file)
        guard before == after, before.device == header.device, before.inode == header.inode,
              before.size == header.size, before.device == candidate.observation.stamp.device,
              before.inode == candidate.observation.stamp.inode,
              candidate.observation.headerDigest == header.headerDigest,
              candidate.observation.parentID?.lowercased() == header.parentID?.lowercased(),
              candidate.observation.isConfirmedRoot == (header.rootClassification != nil),
              (header.parentID != nil) != (header.rootClassification != nil) else {
            throw CocoaError(.fileReadUnknown)
        }
        if let expectedTaskStamp {
            let attributes = try fileManager.attributesOfItem(atPath: candidate.file.path)
            guard CodexSubagentMetadataWorker.Stamp(attributes) == expectedTaskStamp else { throw CocoaError(.fileReadUnknown) }
        }
        let identity = CodexVerifiedAgentIdentity(file: CodexFileIdentity(device: before.device, inode: before.inode),
                                                  headerDigest: header.headerDigest,
                                                  parentID: header.parentID?.lowercased(),
                                                  isRoot: header.rootClassification != nil,
                                                  nickname: header.nickname)
        return AgentProofRead(identity: identity, stamp: before)
    }

    // Classification alone does not establish a usable parent chain. It lets
    // projection avoid briefly presenting a proven child as a separate chat
    // while the bounded metadata worker continues establishing that chain.
    private func readStandaloneChildProof(_ file: URL, id: String,
                                          expectedTaskStamp: CodexSubagentMetadataWorker.Stamp,
                                          expectedAgentStamp: AgentProofStamp,
                                          expectedHeaderDigest: Data) throws -> AgentProofRead {
        let before = try agentProofStamp(file)
        guard before == expectedAgentStamp, currentIdentity(of: file, matches: expectedTaskStamp),
              let child = UUID(uuidString: id) else { throw CocoaError(.fileReadUnknown) }
        let header = try readSubagentParent(file, id: id)
        let after = try agentProofStamp(file)
        guard before == after, before.device == header.device, before.inode == header.inode,
              before.size == header.size, header.headerDigest == expectedHeaderDigest,
              header.rootClassification == nil, let rawParent = header.parentID,
              let parent = UUID(uuidString: rawParent), parent != child,
              currentIdentity(of: file, matches: expectedTaskStamp) else { throw CocoaError(.fileReadUnknown) }
        if let nickname = header.nickname {
            guard !nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  nickname.utf16.count <= 256,
                  !nickname.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        let identity = CodexVerifiedAgentIdentity(file: CodexFileIdentity(device: before.device, inode: before.inode),
            headerDigest: header.headerDigest, parentID: parent.uuidString.lowercased(), isRoot: false,
            nickname: header.nickname)
        return AgentProofRead(identity: identity, stamp: before)
    }

    private func verifiedAgentProofs(tasks: [MonitoredTask], candidates: [String: URL],
                                     observations: [String: CodexSubagentMetadataWorker.Observation],
                                     visibleStamps: [String: CodexSubagentMetadataWorker.Stamp],
                                     visibleAgentStamps: [String: AgentProofStamp],
                                     ambiguousIDs: Set<String>, priority: [String], repeating: Set<String>?)
        -> (identities: [String: CodexVerifiedAgentIdentity], partial: Bool, selected: Set<String>) {
        func normalized(_ value: String) -> String? {
            guard value.utf8.count == 36, let uuid = UUID(uuidString: value) else { return nil }
            return uuid.uuidString.lowercased()
        }
        let taskGroups = Dictionary(grouping: tasks.filter { $0.provider == .codex && normalized($0.id) != nil }) {
            normalized($0.id)!
        }
        let candidateGroups = Dictionary(grouping: candidates.keys.compactMap { id in normalized(id).map { ($0, id) } }, by: { $0.0 })
        let observationGroups = Dictionary(grouping: observations.keys.compactMap { id in normalized(id).map { ($0, id) } }, by: { $0.0 })
        let stampGroups = Dictionary(grouping: visibleStamps.keys.compactMap { id in normalized(id).map { ($0, id) } }, by: { $0.0 })
        let ambiguous = Set(ambiguousIDs.compactMap(normalized))
        var nodes: [String: AgentProofCandidate] = [:]
        for (id, variants) in observationGroups where variants.count == 1 && !ambiguous.contains(id) {
            guard let candidateKeys = candidateGroups[id], candidateKeys.count == 1,
                  let file = candidates[candidateKeys[0].1], let observation = observations[variants[0].1],
                  candidateKeys[0].1 == variants[0].1,
                  file.standardizedFileURL == observation.file.standardizedFileURL,
                  (taskGroups[id]?.count ?? 0) <= 1 else { continue }
            nodes[id] = AgentProofCandidate(rawID: variants[0].1, file: file, observation: observation)
        }
        let taskIDs = taskGroups.keys.sorted()
        var partial = taskIDs.count > 2_048
        var chains: [String: [String]] = [:]
        for id in taskIDs.prefix(2_048) {
            guard let task = taskGroups[id]?.first, taskGroups[id]?.count == 1,
                  task.lastActivityIdentityConfirmed == true, let taskFile = task.lastActivityFileIdentity,
                  let node = nodes[id], taskFile == CodexFileIdentity(device: node.observation.stamp.device,
                                                                       inode: node.observation.stamp.inode) else {
                partial = true
                continue
            }
            if node.observation.isConfirmedRoot && node.observation.parentID == nil {
                // A fresh root proof lets an already known group retain its
                // count while a child temporarily disappears from the scan.
                chains[id] = [id]
                continue
            }
            var chain: [String] = []
            var seen: Set<String> = []
            var cursor = id
            var foundRoot = false
            for _ in 0..<128 {
                guard seen.insert(cursor).inserted, let entry = nodes[cursor] else { break }
                chain.append(cursor)
                if entry.observation.isConfirmedRoot && entry.observation.parentID == nil {
                    foundRoot = true
                    break
                }
                guard !entry.observation.isConfirmedRoot, let rawParent = entry.observation.parentID,
                      let parent = normalized(rawParent) else { break }
                cursor = parent
            }
            if foundRoot && chain.count >= 2 { chains[id] = chain }
            else {
                // A fresh child header can establish only that this card is
                // an assistant even when its complete ancestry is unavailable.
                // Retention still requires the whole chain in one snapshot.
                if node.observation.parentID != nil && !node.observation.isConfirmedRoot { chains[id] = [id] }
                partial = true
            }
        }
        let batch = agentProofSelection.next(chains: chains, prioritizing: priority, repeating: repeating)
        partial = partial || batch.incomplete
        if !batch.nodeIDs.isEmpty { afterAgentProofSelectionForTests?() }
        var firstReads: [String: AgentProofRead] = [:]
        for id in batch.nodeIDs.sorted() {
            guard let entry = nodes[id] else { partial = true; continue }
            let expected: CodexSubagentMetadataWorker.Stamp?
            let expectedAgent: AgentProofStamp?
            if taskGroups[id] != nil {
                guard let keys = stampGroups[id], keys.count == 1, let value = visibleStamps[keys[0].1],
                      let agentStamp = visibleAgentStamps[keys[0].1] else {
                    partial = true; continue
                }
                expected = value
                expectedAgent = agentStamp
            } else { expected = nil; expectedAgent = nil }
            guard let proof = try? readFreshAgentProof(entry, expectedTaskStamp: expected,
                                                       expectedAgentStamp: expectedAgent) else { partial = true; continue }
            if let task = taskGroups[id]?.first, task.lastActivityFileIdentity != proof.identity.file {
                partial = true; continue
            }
            firstReads[id] = proof
        }
        var checked: [String: CodexVerifiedAgentIdentity] = [:]
        for (id, first) in firstReads {
            guard let entry = nodes[id] else { partial = true; continue }
            let expected = stampGroups[id].flatMap { $0.count == 1 ? visibleStamps[$0[0].1] : nil }
            let expectedAgent = stampGroups[id].flatMap { $0.count == 1 ? visibleAgentStamps[$0[0].1] : nil }
            guard let second = try? readFreshAgentProof(entry, expectedTaskStamp: expected,
                                                        expectedAgentStamp: expectedAgent), first == second else {
                partial = true; continue
            }
            checked[id] = second.identity
        }
        let fileOwners = Dictionary(grouping: checked.keys, by: { checked[$0]!.file })
        let sharedFiles = Set(fileOwners.filter { $0.value.count > 1 }.keys)
        var accepted: [String: CodexVerifiedAgentIdentity] = [:]
        for child in batch.childIDs {
            guard let chain = chains[child], chain.allSatisfy({ id in
                guard let proof = checked[id] else { return false }
                return !sharedFiles.contains(proof.file)
            }) else { partial = true; continue }
            for id in chain { accepted[id] = checked[id] }
        }
        return (accepted, partial, batch.childIDs)
    }

    private func verifiedTitleHeaderDigest(_ url: URL, id: String,
                                           expected: CodexSubagentMetadataWorker.Stamp) -> Data? {
        guard let header = try? readSubagentParent(url, id: id),
              header.device == expected.device, header.inode == expected.inode,
              header.size >= expected.size, currentIdentity(of: url, matches: expected) else { return nil }
        return header.headerDigest
    }

    private func readSubagentParent(_ url: URL, id: String) throws -> (parentID: String?, rootClassification: String?, device: UInt64, inode: UInt64, size: UInt64, headerDigest: Data, nickname: String?) {
        let descriptor = try openSessionFile(url)
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var before = stat()
        guard fstat(descriptor, &before) == 0, before.st_size >= 0 else { throw CocoaError(.fileReadUnknown) }
        let prefix = try handle.read(upToCount: 65_536) ?? Data()
        guard let newline = prefix.firstIndex(of: 0x0a),
              CodexUniqueJSONKeys.accepts(Data(prefix[..<newline])),
              let header = try? JSONSerialization.jsonObject(with: Data(prefix[..<newline])) as? [String: Any],
              header.string("type") == "session_meta", let payload = header.object("payload"),
              payload.string("id") == id else { throw CocoaError(.fileReadCorruptFile) }
        let originalHeader = Data(prefix[...newline])
        try handle.seek(toOffset: 0)
        guard try handle.read(upToCount: originalHeader.count) == originalHeader else { throw CocoaError(.fileReadUnknown) }
        var after = stat()
        guard fstat(descriptor, &after) == 0, before.st_dev == after.st_dev, before.st_ino == after.st_ino,
              after.st_size >= before.st_size else { throw CocoaError(.fileReadUnknown) }
        let reference = subagentReference(payload, id: id)
        return (reference?.parentID, confirmedSubagentRoot(payload),
                UInt64(bitPattern: Int64(after.st_dev)), UInt64(after.st_ino), UInt64(after.st_size),
                Data(SHA256.hash(data: originalHeader)), reference?.nickname)
    }

    private func verifyAmbiguousRoot(id: String, files: [URL]) -> Bool {
        guard (2...8).contains(files.count) else { return false }
        var evidence: [(file: URL, device: UInt64, inode: UInt64, digest: Data, classification: String)] = []
        var classification: String?
        for file in files {
            guard let metadata = try? readSubagentParent(file, id: id), metadata.parentID == nil,
                  let kind = metadata.rootClassification,
                  classification == nil || classification == kind,
                  let attributes = try? fileManager.attributesOfItem(atPath: file.path),
                  let stamp = CodexSubagentMetadataWorker.Stamp(attributes),
                  stamp.device == metadata.device, stamp.inode == metadata.inode,
                  stamp.size >= metadata.size else { return false }
            classification = kind
            evidence.append((file, metadata.device, metadata.inode, metadata.headerDigest, kind))
        }
        for entry in evidence {
            guard let metadata = try? readSubagentParent(entry.file, id: id), metadata.parentID == nil,
                  metadata.rootClassification == entry.classification,
                  metadata.device == entry.device, metadata.inode == entry.inode,
                  metadata.headerDigest == entry.digest,
                  let attributes = try? fileManager.attributesOfItem(atPath: entry.file.path),
                  let stamp = CodexSubagentMetadataWorker.Stamp(attributes),
                  stamp.device == entry.device, stamp.inode == entry.inode else { return false }
        }
        return true
    }

    /// A live session keeps writing the same descriptor while this bounded
    /// snapshot is read.
    private func readUnindexedSession(_ url: URL, id: String) throws -> UnindexedSessionRecord? {
        let descriptor = try openSessionFile(url)
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var before = stat()
        guard fstat(descriptor, &before) == 0, before.st_size >= 0 else { throw CocoaError(.fileReadUnknown) }
        let prefix = try handle.read(upToCount: 65_536) ?? Data()
        guard let newline = prefix.firstIndex(of: 0x0a),
              let header = try? JSONSerialization.jsonObject(with: Data(prefix[..<newline])) as? [String: Any],
              header.string("type") == "session_meta", let payload = header.object("payload") else {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard payload.string("id") == id else { return nil }
        let subagent = subagentReference(payload, id: id)
        // Conflicting parent metadata never becomes a relationship, but a
        // file with this exact ID and a subagent source can remain visible.
        let unconfirmedSubagent = subagent == nil &&
            payload.object("source")?.object("subagent")?.object("thread_spawn") != nil
        let source = payload.string("source")
        let classifiedCLIChild = source == "cli" && payload.string("thread_source") == "subagent"
        // A root CLI session can also be live while its index entry is absent.
        // Require the same strict root classification used for agent links.
        let classifiedCLIRoot = source == "cli" && confirmedSubagentRoot(payload) != nil
        guard ["exec", "vscode"].contains(source) || classifiedCLIChild || classifiedCLIRoot ||
                subagent != nil || unconfirmedSubagent else { return nil }
        let end = try handle.seekToEnd()
        guard end == UInt64(before.st_size) else { throw CocoaError(.fileReadUnknown) }
        let count = min(end, UInt64(262_144))
        try handle.seek(toOffset: end - count)
        let bytes = try handle.read(upToCount: Int(count)) ?? Data()
        afterUnindexedTailForTests?(id)
        var info = stat()
        guard bytes.count == Int(count), fstat(descriptor, &info) == 0,
              info.st_dev == before.st_dev, info.st_ino == before.st_ino,
              info.st_size >= 0, UInt64(info.st_size) == end,
              info.st_mtimespec.tv_sec == before.st_mtimespec.tv_sec,
              info.st_mtimespec.tv_nsec == before.st_mtimespec.tv_nsec,
              info.st_ctimespec.tv_sec == before.st_ctimespec.tv_sec,
              info.st_ctimespec.tv_nsec == before.st_ctimespec.tv_nsec else { throw CocoaError(.fileReadUnknown) }
        let modified = Date(timeIntervalSince1970: Double(info.st_mtimespec.tv_sec) +
                            Double(info.st_mtimespec.tv_nsec) / 1_000_000_000)
        return UnindexedSessionRecord(tail: String(decoding: bytes, as: UTF8.self), modified: modified,
                                      truncated: end > count, device: UInt64(bitPattern: Int64(info.st_dev)),
                                      inode: UInt64(info.st_ino), size: UInt64(info.st_size),
                                      modifiedSeconds: Int64(info.st_mtimespec.tv_sec),
                                      modifiedNanoseconds: Int64(info.st_mtimespec.tv_nsec),
                                      changedSeconds: Int64(info.st_ctimespec.tv_sec),
                                      changedNanoseconds: Int64(info.st_ctimespec.tv_nsec), subagent: subagent,
                                      headerDigest: Data(SHA256.hash(data: Data(prefix[...newline]))))
    }

    private func sessionFiles(for ids: Set<String>, now: Date, observedSince: Date?,
                              previouslyObserved: Set<String>, maximumVisited: Int? = nil) throws -> (files: [String: URL], ambiguousCandidates: [String: [URL]], ambiguousIDs: Set<String>, isPartial: Bool, didHitLimit: Bool, rootCandidates: [String: [URL]]) {
        guard !ids.isEmpty else { return ([:], [:], [], false, false, [:]) }
        let sessions = codexHome.appendingPathComponent("sessions", isDirectory: true)
        var enumerationError: Error?
        guard let enumerator = fileManager.enumerator(at: sessions, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles], errorHandler: { _, error in
            enumerationError = error
            return false
        }) else { throw CocoaError(.fileReadNoSuchFile) }
        let uuidIDs = ids.filter { $0.utf8.count == 36 && UUID(uuidString: $0) != nil }
        var files: [String: URL] = [:]
        var ambiguousCandidates: [String: [URL]] = [:]
        var rootCandidates: [String: [URL]] = [:]
        var candidates: [String: [URL]] = [:]
        var variants: [String: [String]] = [:]
        for id in uuidIDs { variants[id.lowercased(), default: []].append(id) }
        var ambiguous = Set(variants.values.filter { $0.count > 1 }.flatMap { $0 })
        var visited = 0
        for case let url as URL in enumerator {
            visited += 1
            // Do not claim an unindexed task when a bounded scan cannot rule
            // out a second rollout or an ambiguous filename later in the tree.
            if let maximumVisited, visited > maximumVisited { return ([:], [:], [], true, true, [:]) }
            let file = url.lastPathComponent
            let compressed = file.hasSuffix(".jsonl.zst")
            let suffix = compressed ? ".jsonl.zst" : ".jsonl"
            guard file.hasSuffix(suffix) else { continue }
            let stem = String(file.dropLast(suffix.count))
            guard let owner = Self.canonicalOwner(in: stem) else {
                // An unrecognised name that might contain a known UUID must
                // not leave an older file eligible for a confirmed result.
                let lowerStem = stem.lowercased()
                for id in uuidIDs {
                    let lowerID = id.lowercased()
                    if lowerStem == lowerID || lowerStem.hasSuffix("-" + lowerID) || lowerStem.contains("-" + lowerID + "_") {
                        files.removeValue(forKey: id)
                        ambiguous.insert(id)
                    }
                }
                continue
            }
            guard let matching = variants[owner.lowercased()] else { continue }
            guard matching.count == 1 && matching[0] == owner else {
                for id in matching {
                    files.removeValue(forKey: id)
                    ambiguous.insert(id)
                }
                continue
            }
            candidates[owner, default: []].append(url)
        }
        if let enumerationError { throw enumerationError }
        for (owner, variantsForOwner) in candidates {
            if ambiguous.contains(owner) { continue }
            let plainPaths = Set(variantsForOwner.filter { !$0.lastPathComponent.hasSuffix(".zst") }
                .map { $0.standardizedFileURL.path })
            // Upstream prefers a plain file to its exact .zst sibling. Compare
            // full paths so equal basenames in different folders remain distinct.
            let distinct = variantsForOwner.filter { url in
                guard url.lastPathComponent.hasSuffix(".jsonl.zst") else { return true }
                let path = url.standardizedFileURL.path
                return !plainPaths.contains(String(path.dropLast(4)))
            }
            func predatesObservation(_ url: URL) -> Bool {
                guard let observedSince, !previouslyObserved.contains(owner),
                      let attributes = try? fileManager.attributesOfItem(atPath: url.path),
                      let modified = attributes[.modificationDate] as? Date,
                      modified < observedSince else { return false }
                if url.lastPathComponent.hasSuffix(".jsonl.zst") {
                    return now.timeIntervalSince(modified) >= 7 * 24 * 60 * 60
                }
                return true
            }
            guard distinct.count == 1, let chosen = distinct.first else {
                // Baseline even cold histories, so one later event can be
                // observed without treating old records as new activity.
                if maximumVisited == nil {
                    ambiguousCandidates[owner] = distinct
                    // Root proof sees even compressed siblings; it must not
                    // silently assume that an unread version agrees.
                    rootCandidates[owner] = variantsForOwner
                }
                // Entirely old histories that have never been observed do not
                // imply an active ambiguity. Check every variant first.
                if !distinct.isEmpty && distinct.allSatisfy(predatesObservation) { continue }
                ambiguous.insert(owner)
                continue
            }
            if chosen.lastPathComponent.hasSuffix(".jsonl.zst") {
                // A single old compressed history predating observation is not
                // a live task. Fresh, observed or unreadable histories remain
                // visibly uncertain until a plain rollout is available.
                guard predatesObservation(chosen) else {
                    ambiguous.insert(owner)
                    continue
                }
                continue
            }
            files[owner] = chosen
        }
        return (files, ambiguousCandidates, ambiguous, !ambiguous.isEmpty || uuidIDs.count != ids.count, false, rootCandidates)
    }

}

/// Small in-memory cache for paths that were already validated as unindexed
/// rollouts. It never writes the Codex index or stores session contents.
final class CodexExecDiscoveryCache {
    private final class EnumerationErrors {
        var value: Error?
    }

    private struct Observation: Equatable {
        var file: URL
        var device: UInt64
        var inode: UInt64
        var startKey: String
    }

    private let lock = NSLock()
    private var seenIndex = false
    private var observations: [String: Observation] = [:]
    private var order: [String] = []
    private var historyPath = ""
    private var historyDevice: UInt64?
    private var historyInode: UInt64?
    private var historyEnumerator: FileManager.DirectoryEnumerator?
    private var historyErrors: EnumerationErrors?
    private var sweepTargets: Set<String> = []
    private var sweepObservations: [String: Observation] = [:]
    private var sweepPaths: [String: Set<String>] = [:]
    private var sweepAmbiguous: Set<String> = []
    private var verified: [String: Observation] = [:]
    private var verifiedAt: TimeInterval?
    private var existingCursor: String?
    private var unseenCursor: String?

    func noteIndexAvailable() {
        lock.lock()
        seenIndex = true
        lock.unlock()
    }

    func hasSeenIndex() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return seenIndex
    }

    func selectFair(existing: [String], unseen: [String], limit: Int) -> Set<String> {
        guard limit > 0 else { return [] }
        lock.lock()
        defer { lock.unlock() }
        let old = existing.sorted(), fresh = unseen.sorted()
        var oldCount = min(old.count, fresh.isEmpty ? limit : (limit + 1) / 2)
        var newCount = min(fresh.count, limit - oldCount)
        oldCount += min(old.count - oldCount, limit - oldCount - newCount)
        newCount += min(fresh.count - newCount, limit - oldCount - newCount)
        func pick(_ items: [String], count: Int, cursor: inout String?) -> [String] {
            guard !items.isEmpty, count > 0 else { return [] }
            let start = cursor.flatMap { last in items.firstIndex(where: { $0 > last }) } ?? 0
            let selected = (0..<count).map { items[(start + $0) % items.count] }
            cursor = selected.last
            return selected
        }
        let selectedOld = pick(old, count: oldCount, cursor: &existingCursor)
        let selectedNew: [String]
        if newCount > 0, let newest = unseen.first {
            let rest = fresh.filter { $0 != newest }
            let additional = pick(rest, count: newCount - 1, cursor: &unseenCursor)
            if additional.isEmpty { unseenCursor = newest }
            selectedNew = [newest] + additional
        } else {
            selectedNew = pick(fresh, count: newCount, cursor: &unseenCursor)
        }
        return Set(selectedOld + selectedNew)
    }

    func files(for ids: Set<String>) -> [String: URL] {
        lock.lock()
        defer { lock.unlock() }
        return observations.filter { ids.contains($0.key) }.mapValues(\.file)
    }

    func remember(id: String, file: URL, device: UInt64, inode: UInt64, startKey: String) {
        lock.lock()
        defer { lock.unlock() }
        let current = Observation(file: file, device: device, inode: inode, startKey: startKey)
        if let old = observations[id], old != current {
            verified.removeValue(forKey: id)
            sweepObservations.removeValue(forKey: id)
        }
        if observations[id] == nil {
            if order.count >= 64, let oldest = order.first {
                order.removeFirst()
                observations.removeValue(forKey: oldest)
                verified.removeValue(forKey: oldest)
                sweepObservations.removeValue(forKey: oldest)
            }
            order.append(id)
        }
        observations[id] = current
    }

    func matchesObserved(id: String, file: URL, device: UInt64, inode: UInt64, startKey: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let observed = observations[id], !startKey.isEmpty else { return false }
        return observed.file.standardizedFileURL == file.standardizedFileURL &&
            observed.device == device && observed.inode == inode && observed.startKey == startKey
    }

    func matchesVerified(id: String, file: URL, device: UInt64, inode: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let proof = verified[id], let current = observations[id], current == proof,
              !proof.startKey.isEmpty else { return false }
        return proof.file.standardizedFileURL == file.standardizedFileURL &&
            proof.device == device && proof.inode == inode
    }

    /// Keep the iterator across refreshes. A complete sweep can confirm that
    /// an already observed task has only one recognized rollout path.
    func nextHistoryPage(directory: URL, limit: Int, previouslyObserved: Set<String>)
        throws -> (urls: [URL], complete: Bool, verifiedFiles: [String: URL]) {
        guard limit > 0 else { throw CocoaError(.fileReadUnknown) }
        lock.lock()
        defer { lock.unlock() }
        if let verifiedAt, ProcessInfo.processInfo.systemUptime - verifiedAt > 60 {
            verified.removeAll()
            self.verifiedAt = nil
        }
        let attributes: [FileAttributeKey: Any]
        do { attributes = try FileManager.default.attributesOfItem(atPath: directory.path) }
        catch {
            verified.removeAll()
            historyEnumerator = nil
            historyErrors = nil
            throw error
        }
        guard let device = (attributes[.systemNumber] as? NSNumber)?.uint64Value,
              let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value else {
            verified.removeAll()
            historyEnumerator = nil
            historyErrors = nil
            throw CocoaError(.fileReadUnknown)
        }
        if historyPath != directory.path || historyDevice != device || historyInode != inode {
            historyEnumerator = nil
            historyErrors = nil
            verified.removeAll()
            historyPath = directory.path
            historyDevice = device
            historyInode = inode
        }
        if historyEnumerator == nil {
            let errors = EnumerationErrors()
            guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles], errorHandler: { _, error in errors.value = error; return false }) else {
                verified.removeAll()
                throw CocoaError(.fileReadNoSuchFile)
            }
            historyEnumerator = enumerator
            historyErrors = errors
            sweepTargets = Set(previouslyObserved.filter { observations[$0] != nil })
            sweepObservations = observations.filter { sweepTargets.contains($0.key) }
            sweepPaths.removeAll(keepingCapacity: true)
            sweepAmbiguous.removeAll(keepingCapacity: true)
        }
        verified = verified.filter { previouslyObserved.contains($0.key) }

        func observe(_ url: URL) {
            let name = url.lastPathComponent
            let suffix: String
            if name.hasSuffix(".jsonl.zst") { suffix = ".jsonl.zst" }
            else if name.hasSuffix(".jsonl") { suffix = ".jsonl" }
            else { return }
            let stem = String(name.dropLast(suffix.count))
            if let owner = CodexTaskReader.canonicalOwner(in: stem) {
                let matching = sweepTargets.filter { $0.lowercased() == owner.lowercased() }
                guard matching.count == 1, let id = matching.first, id == owner else {
                    sweepAmbiguous.formUnion(matching)
                    for id in matching { verified.removeValue(forKey: id) }
                    return
                }
                var found = sweepPaths[id, default: []]
                found.insert(url.standardizedFileURL.path)
                if found.count > 3 {
                    sweepAmbiguous.insert(id)
                    sweepPaths.removeValue(forKey: id)
                    verified.removeValue(forKey: id)
                } else {
                    sweepPaths[id] = found
                    let plain = Set(found.filter { !$0.hasSuffix(".zst") })
                    let distinct = found.filter { path in
                        !path.hasSuffix(".jsonl.zst") || !plain.contains(String(path.dropLast(4)))
                    }
                    if distinct.count > 1 { verified.removeValue(forKey: id) }
                }
            } else {
                let lower = stem.lowercased()
                for id in sweepTargets {
                    let target = id.lowercased()
                    if lower == target || lower.hasSuffix("-" + target) || lower.contains("-" + target + "_") {
                        sweepAmbiguous.insert(id)
                        verified.removeValue(forKey: id)
                    }
                }
            }
        }

        func uniqueFiles() -> [String: URL] {
            var result: [String: URL] = [:]
            for id in sweepTargets where !sweepAmbiguous.contains(id) {
                let variants = sweepPaths[id, default: []]
                let plain = Set(variants.filter { !$0.hasSuffix(".zst") })
                let distinct = variants.filter { path in
                    guard path.hasSuffix(".jsonl.zst") else { return true }
                    return !plain.contains(String(path.dropLast(4)))
                }
                if distinct.count == 1, let path = distinct.first, !path.hasSuffix(".jsonl.zst") {
                    result[id] = URL(fileURLWithPath: path)
                }
            }
            return result
        }

        var urls: [URL] = []
        for _ in 0..<limit {
            guard let item = historyEnumerator?.nextObject() else {
                let error = historyErrors?.value
                historyEnumerator = nil
                historyErrors = nil
                if let error { verified.removeAll(); throw error }
                let found = uniqueFiles()
                verified.removeAll()
                for (id, file) in found {
                    guard let initial = sweepObservations[id], observations[id] == initial,
                          !initial.startKey.isEmpty,
                          initial.file.standardizedFileURL == file.standardizedFileURL else { continue }
                    verified[id] = initial
                }
                verifiedAt = verified.isEmpty ? nil : ProcessInfo.processInfo.systemUptime
                return (urls, true, verified.mapValues(\.file))
            }
            if let url = item as? URL {
                urls.append(url)
                observe(url)
            }
        }
        if let error = historyErrors?.value {
            historyEnumerator = nil
            historyErrors = nil
            verified.removeAll()
            throw error
        }
        return (urls, false, verified.mapValues(\.file))
    }
}

/// Reads each complete index line without limiting discovery to a fixed tail.
/// The cached snapshot is reused while the file identity, length and timestamp
/// remain unchanged. Malformed lines are ignored; oversized lines make the
/// source unavailable rather than silently hiding an unknown session.
final class CodexSessionIndexCache {
    private struct Signature: Equatable {
        let path: String
        let device: UInt64
        let inode: UInt64
        let size: UInt64
        let modified: Date
    }

    private let lock = NSLock()
    private var signature: Signature?
    private var cached: [String: [String: Any]] = [:]

    func read(from url: URL) throws -> [String: [String: Any]] {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let current: Signature?
        if let device = (attributes[.systemNumber] as? NSNumber)?.uint64Value,
           let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value,
           let size = (attributes[.size] as? NSNumber)?.uint64Value,
           let modified = attributes[.modificationDate] as? Date {
            current = Signature(path: url.path, device: device, inode: inode, size: size, modified: modified)
        } else {
            current = nil
        }
        lock.lock()
        if let current, current == signature {
            let result = cached
            lock.unlock()
            return result
        }
        lock.unlock()

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var sessions: [String: [String: Any]] = [:]
        var line = Data()
        var oversized = false
        let maximumLine = 1_048_576
        func consumeLine() throws {
            if oversized { throw CocoaError(.fileReadTooLarge) }
            if !oversized, let item = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] {
                let id = item.string("id")
                if !id.isEmpty {
                    // Local Codex IDs must never occupy a provider-prefixed
                    // namespace used by Claude, cloud or external sources.
                    // Validate before inserting into Swift's String-keyed cache.
                    guard Self.supportsSessionID(id) else { throw CocoaError(.fileReadUnknown) }
                    sessions[id] = item
                }
            }
            line.removeAll(keepingCapacity: true)
            oversized = false
        }
        while let chunk = try handle.read(upToCount: 65_536), !chunk.isEmpty {
            for byte in chunk {
                if byte == 10 { try consumeLine() }
                else if !oversized {
                    if line.count < maximumLine { line.append(byte) }
                    else { line.removeAll(keepingCapacity: true); oversized = true }
                }
            }
        }
        if !line.isEmpty || oversized { try consumeLine() }
        lock.lock()
        signature = current
        cached = sessions
        lock.unlock()
        return sessions
    }

    private static func supportsSessionID(_ id: String) -> Bool {
        let bytes = id.utf8
        guard !bytes.isEmpty, bytes.count <= 128 else { return false }
        return bytes.allSatisfy { (48...57).contains($0) || (65...90).contains($0) ||
                                   (97...122).contains($0) || $0 == 45 || $0 == 95 }
    }
}
