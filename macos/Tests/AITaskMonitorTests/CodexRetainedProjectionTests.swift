import Foundation
import XCTest
@testable import AITaskMonitor

final class CodexRetainedProjectionTests: XCTestCase {
    private let root = "10000000-0000-0000-0000-000000000001"
    private let child = "20000000-0000-0000-0000-000000000001"

    private func identity(_ inode: UInt64, parent: String? = nil, root: Bool = false) -> CodexVerifiedAgentIdentity {
        CodexVerifiedAgentIdentity(file: CodexFileIdentity(device: 1, inode: inode),
                                   headerDigest: Data(repeating: UInt8(inode), count: 32),
                                   parentID: parent, isRoot: root)
    }

    private func task(_ id: String, inode: UInt64) -> MonitoredTask {
        MonitoredTask(id: id, provider: .codex, title: id, activity: "Synthetic activity", isActive: true,
                      progress: nil, progressKind: .none, steps: [], updatedAt: Date(), startKey: "turn",
                      lastActivityIdentityConfirmed: true,
                      lastActivityFileIdentity: CodexFileIdentity(device: 1, inode: inode))
    }

    func testVerifiedGroupWaitsForKnownParentTitle() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let assistant = task(child, inode: 2)
        var retention = CodexAgentRetention()
        let snapshot = retention.observe(tasks: [assistant], identities: [
            root: identity(1, root: true), child: identity(2, parent: root)
        ])
        XCTAssertTrue(try XCTUnwrap(snapshot.groups.first).canAttach)

        let projection = CodexTaskGrouping.makeRetainedProjection([assistant], groups: snapshot.groups, titles: [:])
        XCTAssertTrue(projection.tasks.isEmpty, "A child must not invent an unnamed parent chat")

        let named = CodexTaskGrouping.makeRetainedProjection([assistant], groups: snapshot.groups,
                                                              titles: [root: "Actual parent"])
        let card = try XCTUnwrap(named.tasks.first)
        XCTAssertEqual(named.tasks.count, 1)
        XCTAssertEqual(card.id, "codex-group:" + root)
        XCTAssertEqual(named.tasks.first?.title, "Actual parent")
        XCTAssertEqual(named.tasks.first?.titleIsFallback, false)
        XCTAssertEqual(card.codexAgentCount, 1)
        XCTAssertFalse(card.isActive, "An observed child does not prove the parent is running")
        XCTAssertEqual(card.displayedActivity, "")
        XCTAssertEqual(named.displayIDBySourceID[child], card.id)
        XCTAssertEqual(CodexTaskGrouping.compactVisibleIndices(named.tasks,
            confirmedChildren: [child: identity(2, parent: root).file]), [0])
        let excluded = CodexTaskGrouping.makeRetainedProjection([assistant], groups: snapshot.groups,
                                                                 titles: [root: "Guardian review"])
        XCTAssertTrue(excluded.tasks.isEmpty)
    }

    func testKnownCountSurvivesMissingChildWithSeparateUncertainty() throws {
        let parent = task(root, inode: 1), assistant = task(child, inode: 2)
        let parentProof = identity(1, root: true), childProof = identity(2, parent: root)
        var retention = CodexAgentRetention()
        let first = retention.observe(tasks: [parent, assistant], identities: [root: parentProof, child: childProof])
        let firstGroup = try XCTUnwrap(first.groups.first)
        let shown = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: first.groups, titles: [:])
        XCTAssertEqual(shown.tasks.count, 1)
        let task = try XCTUnwrap(shown.tasks.first)
        XCTAssertEqual(task.codexAgentCount, 1)
        XCTAssertEqual(task.codexAgentCountUnconfirmed, true)
        XCTAssertEqual(task.codexAgentsUnconfirmed, false)
        XCTAssertEqual(task.codexAgents?.first?.activity, assistant.activity)
        XCTAssertEqual(shown.displayIDBySourceID[child], root)
        let token = try XCTUnwrap(firstGroup.rootBinding)

        let missing = retention.observe(tasks: [parent], identities: [root: parentProof], sourcePartial: true)
        let missingProjection = CodexTaskGrouping.makeRetainedProjection([parent], groups: missing.groups, titles: [:])
        let retained = try XCTUnwrap(missingProjection.tasks.first)
        XCTAssertEqual(retained.codexAgentCount, 1)
        XCTAssertEqual(retained.codexAgentCountUnconfirmed, true)
        XCTAssertEqual(retained.codexAgentsUnconfirmed, true)
        XCTAssertEqual(retained.codexAgents?.first?.isUnconfirmed, true)

        var carriedChild = assistant
        carriedChild.isActive = false
        carriedChild.isUnconfirmed = true
        carriedChild.lastActivityIdentityConfirmed = false
        let withCarriedChild = retention.observe(tasks: [parent, carriedChild], identities: [root: parentProof], sourcePartial: true)
        let childBinding = CodexRetainedAgentCard(file: childProof.file, startKey: assistant.startKey)
        let grouped = CodexTaskGrouping.makeRetainedProjection([parent, carriedChild], groups: withCarriedChild.groups,
                                                               titles: [:], retainedCards: [child: childBinding])
        XCTAssertEqual(grouped.tasks.count, 1)
        XCTAssertEqual(grouped.tasks.first?.codexAgentCount, 1)
        XCTAssertEqual(grouped.tasks.first?.codexAgents?.first?.isUnconfirmed, true)
        var differentTurn = carriedChild
        differentTurn.startKey = "different-turn"
        let separate = CodexTaskGrouping.makeRetainedProjection([parent, differentTurn], groups: withCarriedChild.groups,
                                                                titles: [:], retainedCards: [child: childBinding])
        XCTAssertEqual(separate.tasks.count, 2, "A new or ambiguous card must not inherit old provenance")

        var carried = parent
        carried.isActive = false
        carried.isUnconfirmed = true
        carried.lastActivityIdentityConfirmed = false
        let unavailable = retention.observe(tasks: [carried], identities: [:], sourceUnavailable: true,
                                            retainedRootBindings: [root: token])
        let carriedProjection = CodexTaskGrouping.makeRetainedProjection([carried], groups: unavailable.groups, titles: [:])
        XCTAssertEqual(carriedProjection.tasks.first?.codexAgentCount, 1)
        XCTAssertEqual(carriedProjection.tasks.first?.codexAgentCountUnconfirmed, true)
        XCTAssertEqual(carriedProjection.tasks.first?.codexAgentsUnconfirmed, true)
    }

    func testMatchingTurnDoesNotConfirmMissingChainOrCarriedChild() throws {
        var parent = task(root, inode: 1), assistant = task(child, inode: 2)
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])

        let rootMissing = retention.observe(tasks: [parent, assistant], identities: [child: childProof], sourcePartial: true)
        let member = try XCTUnwrap(rootMissing.groups.first?.members.first)
        XCTAssertTrue(member.currentTurnMatches)
        XCTAssertFalse(member.current)
        XCTAssertTrue(member.statusUnconfirmed, "A matching turn does not prove the missing ancestry")
        let grouped = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: rootMissing.groups,
                                                                titles: [:], fallbackRoots: [root: parent])
        let card = try XCTUnwrap(grouped.tasks.first)
        XCTAssertEqual(card.id, root)
        XCTAssertEqual(card.codexAgentCount, 1)
        XCTAssertEqual(card.codexAgentsUnconfirmed, true)
        XCTAssertEqual(card.codexAgents?.first?.isUnconfirmed, true)

        assistant.isActive = false
        assistant.isUnconfirmed = true
        assistant.lastActivityIdentityConfirmed = false
        let carried = retention.observe(tasks: [parent, assistant], identities: [root: rootProof], sourcePartial: true)
        let carriedMember = try XCTUnwrap(carried.groups.first?.members.first)
        XCTAssertTrue(carriedMember.currentTurnMatches)
        XCTAssertFalse(carriedMember.current)
        XCTAssertTrue(carriedMember.statusUnconfirmed, "A carried child is not freshly confirmed")
        let binding = CodexRetainedAgentCard(file: childProof.file, startKey: assistant.startKey)
        let carriedProjection = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: carried.groups,
            titles: [:], retainedCards: [child: binding])
        let carriedCard = try XCTUnwrap(carriedProjection.tasks.first)
        XCTAssertEqual(carriedCard.codexAgentCount, 1)
        XCTAssertEqual(carriedCard.codexAgentsUnconfirmed, true)
        XCTAssertEqual(carriedCard.codexAgents?.first?.isUnconfirmed, true)
    }

    func testConflictingIdentityDoesNotHideOrAttachAnotherTask() throws {
        let parent = task(root, inode: 1), assistant = task(child, inode: 2)
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: identity(1, root: true), child: identity(2, parent: root)])
        let replacement = task(child, inode: 3)
        let conflicted = retention.observe(tasks: [parent, replacement],
            identities: [root: identity(1, root: true), child: identity(3, parent: root)])
        let result = CodexTaskGrouping.makeRetainedProjection([parent, replacement], groups: conflicted.groups, titles: [:])
        XCTAssertEqual(result.tasks.count, 2)
        XCTAssertTrue(result.tasks.contains { $0.id == child })
        XCTAssertNil(result.tasks.first { $0.id == root }?.codexAgentCount)
        XCTAssertNil(result.displayIDBySourceID[child])
    }

    func testColdVerifiedChildWaitsForRootWithoutHidingIndependentTasks() throws {
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        let neighbor = task("30000000-0000-0000-0000-000000000001", inode: 4)
        var claude = task(child, inode: 5)
        claude.provider = .claude
        let cold = CodexTaskGrouping.makeRetainedProjection([assistant, neighbor, claude], groups: [], titles: [:],
                                                            verifiedChildren: [child: childProof])
        XCTAssertFalse(cold.tasks.contains { $0.provider == .codex && $0.id == child })
        XCTAssertTrue(cold.tasks.contains { $0.provider == .codex && $0.id == neighbor.id && $0.isActive })
        XCTAssertTrue(cold.tasks.contains { $0.provider == .claude && $0.id == child })
        XCTAssertNil(cold.displayIDBySourceID[child], "A missing root must not be invented")

        var changedHeader = assistant
        changedHeader.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        let headerMismatch = CodexTaskGrouping.makeRetainedProjection([changedHeader], groups: [], titles: [:],
                                                                        verifiedChildren: [child: childProof])
        XCTAssertEqual(headerMismatch.tasks.map(\.id), [child])
        var changedFile = assistant
        changedFile.lastActivityFileIdentity = identity(6, root: true).file
        let fileMismatch = CodexTaskGrouping.makeRetainedProjection([changedFile], groups: [], titles: [:],
                                                                      verifiedChildren: [child: childProof])
        XCTAssertEqual(fileMismatch.tasks.map(\.id), [child])
        var unverified = assistant
        unverified.lastActivityIdentityConfirmed = false
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([unverified], groups: [], titles: [:],
                        verifiedChildren: [child: childProof]).tasks.map(\.id), [child])
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([assistant], groups: [], titles: [:],
                        verifiedChildren: [root: childProof]).tasks.map(\.id), [child])
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([assistant], groups: [], titles: [:],
                        verifiedChildren: [child: identity(2, root: true)]).tasks.map(\.id), [child])

        let mixedCaseID = "abcdef00-0000-0000-0000-000000000001"
        var mixedCaseTask = task(mixedCaseID, inode: 7)
        let mixedProof = identity(7, parent: root)
        mixedCaseTask.verifiedTitleHeaderDigest = mixedProof.headerDigest
        let conflictProof = CodexVerifiedAgentIdentity(file: mixedProof.file, headerDigest: Data(repeating: 8, count: 32),
                                                        parentID: root, isRoot: false)
        let conflicting = CodexTaskGrouping.makeRetainedProjection([mixedCaseTask], groups: [], titles: [:],
            verifiedChildren: [mixedCaseID: mixedProof, mixedCaseID.uppercased(): conflictProof])
        XCTAssertEqual(conflicting.tasks.map(\.id), [mixedCaseID])

        let parent = task(root, inode: 1)
        var retention = CodexAgentRetention()
        let restored = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let grouped = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: restored.groups,
                                                               titles: [:], verifiedChildren: [child: childProof])
        XCTAssertEqual(grouped.tasks.map(\.id), [root])
        XCTAssertEqual(grouped.displayIDBySourceID[child], root)
    }

    func testCarriedColdChildRequiresSameFileHeaderAndTurn() throws {
        let proof = identity(2, parent: root)
        var assistant = task(child, inode: 2)
        assistant.isActive = false
        assistant.isUnconfirmed = true
        assistant.lastActivityIdentityConfirmed = false
        assistant.verifiedTitleHeaderDigest = proof.headerDigest
        let binding = CodexProjectionChildBinding(identity: proof, startKey: assistant.startKey)
        let neighbor = task("30000000-0000-0000-0000-000000000001", inode: 4)
        func projection(_ candidate: MonitoredTask, roots: Set<String> = []) -> CodexTaskGrouping.Projection {
            CodexTaskGrouping.makeRetainedProjection([candidate, neighbor], groups: [], titles: [:],
                                                    carriedChildren: [child: binding], confirmedRoots: roots)
        }
        let carried = projection(assistant)
        XCTAssertFalse(carried.tasks.contains { $0.id == child })
        XCTAssertTrue(carried.tasks.contains { $0.id == neighbor.id }, "An independent task must remain visible")
        var changed = assistant
        changed.lastActivityFileIdentity = identity(6, root: true).file
        XCTAssertTrue(projection(changed).tasks.contains { $0.id == child }, "A different file cannot inherit a child binding")
        changed = assistant
        changed.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        XCTAssertTrue(projection(changed).tasks.contains { $0.id == child }, "A different header cannot inherit a child binding")
        changed = assistant
        changed.startKey = "different-turn"
        XCTAssertTrue(projection(changed).tasks.contains { $0.id == child }, "A different turn cannot inherit a child binding")
        changed = assistant
        changed.verifiedTitleHeaderDigest = nil
        XCTAssertTrue(projection(changed).tasks.contains { $0.id == child }, "Missing identity cannot prove a carried binding")
        changed = assistant
        changed.isActive = true
        changed.isUnconfirmed = false
        changed.lastActivityIdentityConfirmed = true
        XCTAssertTrue(projection(changed).tasks.contains { $0.id == child }, "An active replacement requires fresh classification")
        XCTAssertTrue(projection(assistant, roots: [child]).tasks.contains { $0.id == child },
                      "A confirmed root must override any prior child binding")
    }

    @MainActor
    func testTaskStoreUsesAndClearsColdChildProofForFullProjection() {
        let childProof = identity(2, parent: root)
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        let neighbor = task("30000000-0000-0000-0000-000000000001", inode: 4)
        let store = TaskStore(previewTasks: [])
        store.testSeedCodexTasks([assistant, neighbor])
        var snapshot = CodexTaskSnapshot()
        snapshot.tasks = [assistant, neighbor]
        snapshot.verifiedAgentIdentities = [child: childProof]
        store.testSetCompactSnapshot(snapshot)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child })
        XCTAssertTrue(store.tasks.contains { $0.id == neighbor.id && $0.isActive })

        var partial = snapshot
        partial.verifiedAgentIdentities = [:]
        partial.agentIdentityPartial = true
        store.testSetCompactSnapshot(partial)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child },
                       "The same verified child must not become a chat when a partial scan omits its proof")
        store.testSetCompactSnapshot(snapshot)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child }, "Fresh proof must recover without a duplicate")

        store.testClearCompactSnapshot()
        store.testSetCompactSnapshot(partial)
        store.testRefreshDisplayState()
        XCTAssertTrue(store.tasks.contains { $0.id == child }, "Cleared proof must not suppress an unclassified task")
    }

    @MainActor
    func testOmittedColdChildKeepsClassificationWhenPriorTaskIsCarried() {
        let proof = identity(2, parent: root)
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = proof.headerDigest
        let neighbor = task("30000000-0000-0000-0000-000000000001", inode: 4)
        let store = TaskStore(previewTasks: [])
        store.testSeedCodexTasks([assistant, neighbor])
        var first = CodexTaskSnapshot()
        first.tasks = [assistant, neighbor]
        first.verifiedAgentIdentities = [child: proof]
        store.testSetCompactSnapshot(first)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child })

        // TaskStore updates its evidence before merging an omitted prior task.
        var omitted = CodexTaskSnapshot()
        omitted.tasks = [neighbor]
        store.testSetCompactSnapshot(omitted)
        let merged = TaskSnapshotMerger.merge(previous: [assistant, neighbor], current: [neighbor], terminalIDs: [])
        store.testSeedCodexTasks(merged)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child }, "An omitted carried child must not become a chat")
        XCTAssertTrue(store.tasks.contains { $0.id == neighbor.id })

        store.testSetCompactSnapshot(omitted)
        let mergedAgain = TaskSnapshotMerger.merge(previous: merged, current: [neighbor], terminalIDs: [])
        store.testSeedCodexTasks(mergedAgain)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child }, "Repeated omissions must not lose the proven classification")

        var terminal = omitted
        terminal.terminalIDs = [child]
        terminal.terminalEvidence[child] = CodexTerminalEvidence(file: proof.file, startKey: assistant.startKey)
        store.testSetCompactSnapshot(terminal)
        let ended = TaskSnapshotMerger.merge(previous: mergedAgain, current: [neighbor], terminalIDs: [child])
        store.testSeedCodexTasks(ended)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child })
        XCTAssertTrue(store.tasks.contains { $0.id == neighbor.id })
    }

    @MainActor
    func testEarlyChildProofIsNotCarriedAcrossConflictingParentEvidence() {
        let proof = identity(2, parent: root)
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = proof.headerDigest
        let neighbor = task("30000000-0000-0000-0000-000000000001", inode: 4)
        let store = TaskStore(previewTasks: [])
        store.testSeedCodexTasks([assistant, neighbor])
        var initial = CodexTaskSnapshot()
        initial.tasks = [assistant, neighbor]
        initial.verifiedAgentIdentities = [child: proof]
        store.testSetCompactSnapshot(initial)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child })

        var conflicting = CodexTaskSnapshot()
        conflicting.tasks = [assistant, neighbor]
        conflicting.agentIdentityPartial = true
        conflicting.subagentParents = [child: "40000000-0000-0000-0000-000000000001"]
        store.testSetCompactSnapshot(conflicting)
        store.testRefreshDisplayState()
        XCTAssertTrue(store.tasks.contains { $0.id == child }, "A contradictory parent must not reuse the earlier binding")
        XCTAssertTrue(store.tasks.contains { $0.id == neighbor.id })
        XCTAssertNil(store.testGroupingParent(child))

        store.testSetCompactSnapshot(initial)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child }, "A fresh independent child proof can classify the session again")
    }

    @MainActor
    func testTaskStoreDropsColdChildProofOnReplacementOrCompleteOmission() {
        let childProof = identity(2, parent: root)
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        let neighbor = task("30000000-0000-0000-0000-000000000001", inode: 4)

        func isVisibleAfter(_ changed: MonitoredTask, proof: CodexVerifiedAgentIdentity? = nil,
                            partial: Bool = true) -> Bool {
            let store = TaskStore(previewTasks: [])
            store.testSeedCodexTasks([assistant, neighbor])
            var initial = CodexTaskSnapshot()
            initial.tasks = [assistant, neighbor]
            initial.verifiedAgentIdentities = [child: childProof]
            store.testSetCompactSnapshot(initial)
            store.testRefreshDisplayState()
            store.testSeedCodexTasks([changed, neighbor])
            var next = CodexTaskSnapshot()
            next.tasks = [changed, neighbor]
            next.agentIdentityPartial = partial
            if let proof { next.verifiedAgentIdentities = [child: proof] }
            store.testSetCompactSnapshot(next)
            store.testRefreshDisplayState()
            return store.tasks.contains { $0.id == child }
        }

        var changedFile = assistant
        changedFile.lastActivityFileIdentity = identity(6, root: true).file
        XCTAssertTrue(isVisibleAfter(changedFile), "A different file must not inherit a prior proof")
        var changedHeader = assistant
        changedHeader.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        XCTAssertTrue(isVisibleAfter(changedHeader), "A different header must not inherit a prior proof")
        var changedTurn = assistant
        changedTurn.startKey = "different-turn"
        XCTAssertTrue(isVisibleAfter(changedTurn), "A new turn without fresh proof must not inherit the old binding")
        XCTAssertTrue(isVisibleAfter(assistant, partial: false), "A complete snapshot without proof clears the binding")
        XCTAssertTrue(isVisibleAfter(assistant, proof: identity(2, root: true)),
                      "A conflicting root proof must clear the prior child binding")
        XCTAssertFalse(isVisibleAfter(changedTurn, proof: childProof), "Fresh proof may classify the new turn")
    }

    @MainActor
    func testTaskStoreDropsColdChildProofOnRootOrParentConflict() {
        let childProof = identity(2, parent: root)
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        let store = TaskStore(previewTasks: [])
        store.testSeedCodexTasks([assistant])
        var initial = CodexTaskSnapshot()
        initial.tasks = [assistant]
        initial.verifiedAgentIdentities = [child: childProof]
        initial.subagentParents = [child: root]
        store.testSetCompactSnapshot(initial)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child })

        var partial = initial
        partial.verifiedAgentIdentities = [:]
        partial.subagentParents = [:]
        partial.agentIdentityPartial = true
        partial.confirmedSubagentRoots = [child]
        store.testSetCompactSnapshot(partial)
        store.testRefreshDisplayState()
        XCTAssertTrue(store.tasks.contains { $0.id == child }, "A confirmed root must clear the old child proof")
        partial.confirmedSubagentRoots = []
        store.testSetCompactSnapshot(partial)
        store.testRefreshDisplayState()
        XCTAssertTrue(store.tasks.contains { $0.id == child }, "A cleared proof must not return without fresh evidence")

        store.testSetCompactSnapshot(initial)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child })
        partial.subagentParents = [child: "30000000-0000-0000-0000-000000000001"]
        store.testSetCompactSnapshot(partial)
        store.testRefreshDisplayState()
        XCTAssertTrue(store.tasks.contains { $0.id == child }, "A newly conflicting parent must clear the child proof")
        store.testSetCompactSnapshot(initial)
        store.testRefreshDisplayState()
        XCTAssertFalse(store.tasks.contains { $0.id == child },
                       "Fresh independent child proof can classify it without resolving the parent conflict")
        partial.subagentParents = [:]
        store.testSetCompactSnapshot(partial)
        store.testRefreshDisplayState()
        XCTAssertTrue(store.tasks.contains { $0.id == child }, "A parent conflict must prevent carrying old proof")
    }

    func testRootEvidenceOverridesPriorChildClassification() throws {
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var parent = task(root, inode: 1)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        var formerChild = task(child, inode: 2)
        formerChild.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        let group = retention.observe(tasks: [parent, formerChild], identities: [root: rootProof, child: childProof])
        let shown = CodexTaskGrouping.makeRetainedProjection([parent, formerChild], groups: group.groups, titles: [:],
                                                               verifiedChildren: [child: childProof], confirmedRoots: [child])
        XCTAssertEqual(Set(shown.tasks.map(\.id)), Set([root, child]))
        XCTAssertNil(shown.tasks.first { $0.id == root }?.codexAgentCount)
        XCTAssertNil(shown.displayIDBySourceID[child])

        let ending = CodexTerminalEvidence(file: rootProof.file, startKey: parent.startKey)
        let ended = retention.observe(tasks: [formerChild], identities: [root: rootProof, child: childProof],
                                      terminalEvidence: [root: ending])
        XCTAssertTrue(try XCTUnwrap(ended.groups.first).rootTurnEnded)
        let afterEnd = CodexTaskGrouping.makeRetainedProjection([formerChild], groups: ended.groups, titles: [:],
                                                                  verifiedChildren: [child: childProof], confirmedRoots: [child])
        XCTAssertEqual(afterEnd.tasks.map(\.id), [child], "Current root evidence must override a former child binding")
    }

    func testRootEvidenceExcludesOnlyReclassifiedMember() throws {
        let otherID = "30000000-0000-0000-0000-000000000001"
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        let otherProof = identity(3, parent: root)
        var parent = task(root, inode: 1)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        var formerChild = task(child, inode: 2)
        formerChild.verifiedTitleHeaderDigest = childProof.headerDigest
        var otherChild = task(otherID, inode: 3)
        otherChild.verifiedTitleHeaderDigest = otherProof.headerDigest
        var retention = CodexAgentRetention()
        let group = retention.observe(tasks: [parent, formerChild, otherChild],
            identities: [root: rootProof, child: childProof, otherID: otherProof])
        let shown = CodexTaskGrouping.makeRetainedProjection([parent, formerChild, otherChild],
            groups: group.groups, titles: [:], confirmedRoots: [child])
        XCTAssertEqual(Set(shown.tasks.map(\.id)), Set([root, child]))
        let projectedParent = try XCTUnwrap(shown.tasks.first { $0.id == root })
        XCTAssertEqual(projectedParent.codexAgentCount, 1)
        XCTAssertEqual(projectedParent.codexAgents?.map(\.id), [otherID])
        XCTAssertEqual(shown.displayIDBySourceID[otherID], root)
        XCTAssertNil(shown.displayIDBySourceID[child])
    }

    func testConflictedRootDoesNotTurnVerifiedChildIntoChat() throws {
        var parent = task(root, inode: 1)
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let conflicting = retention.observe(tasks: [parent, assistant],
            identities: [root: identity(3, root: true), child: childProof])
        let group = try XCTUnwrap(conflicting.groups.first)
        XCTAssertTrue(group.conflictIDs.contains(root))
        XCTAssertFalse(try XCTUnwrap(group.members.first { $0.id == child }).conflict)
        let neighbor = task("30000000-0000-0000-0000-000000000001", inode: 4)
        let shown = CodexTaskGrouping.makeRetainedProjection([parent, assistant, neighbor], groups: conflicting.groups,
                                                               titles: [root: "Real chat"], fallbackRoots: [root: parent])
        XCTAssertEqual(Set(shown.tasks.map(\.id)), Set([root, neighbor.id]))
        XCTAssertNil(shown.tasks.first { $0.id == root }?.codexAgentCount)
        XCTAssertFalse(shown.tasks.contains { $0.id.hasPrefix("codex-group:") || $0.id.hasPrefix("codex-retained:") })

        var changedHeader = assistant
        changedHeader.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([parent, changedHeader, neighbor],
            groups: conflicting.groups, titles: [:]).tasks.contains { $0.id == child },
            "A different header must not be hidden using an old child identity")
        var changedFile = task(child, inode: 5)
        changedFile.verifiedTitleHeaderDigest = identity(5, parent: root).headerDigest
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([parent, changedFile, neighbor],
            groups: conflicting.groups, titles: [:]).tasks.contains { $0.id == child },
            "A replacement file must remain independently visible")
    }

    func testConflictedFinishedRootDoesNotExposeVerifiedChild() throws {
        var parent = task(root, inode: 1)
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let end = CodexTerminalEvidence(file: rootProof.file, startKey: parent.startKey)
        let ended = retention.observe(tasks: [assistant], identities: [root: rootProof, child: childProof],
                                      terminalEvidence: [root: end])
        XCTAssertTrue(try XCTUnwrap(ended.groups.first).rootTurnEnded)
        let conflicting = retention.observe(tasks: [assistant],
            identities: [root: identity(3, root: true), child: childProof])
        let group = try XCTUnwrap(conflicting.groups.first)
        XCTAssertTrue(group.rootTurnEnded)
        XCTAssertTrue(group.conflictIDs.contains(root))
        let neighbor = task("30000000-0000-0000-0000-000000000001", inode: 4)
        let shown = CodexTaskGrouping.makeRetainedProjection([assistant, neighbor], groups: conflicting.groups,
                                                               titles: [root: "Real chat"], fallbackRoots: [root: parent])
        XCTAssertEqual(shown.tasks.map(\.id), [neighbor.id])
        var changedHeader = assistant
        changedHeader.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        let changed = CodexTaskGrouping.makeRetainedProjection([changedHeader, neighbor],
                                                                 groups: conflicting.groups, titles: [:])
        XCTAssertEqual(Set(changed.tasks.map(\.id)), Set([child, neighbor.id]))
    }

    func testConflictingChildHeaderNeverAttachesToVerifiedRoot() throws {
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var parent = task(root, inode: 1)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        var replacement = assistant
        replacement.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        replacement.lastKnownActivity = "Different session activity"
        let snapshot = retention.observe(tasks: [parent, replacement], identities: [root: rootProof, child: childProof])
        XCTAssertTrue(try XCTUnwrap(snapshot.groups.first?.members.first { $0.id == child }).current)
        let shown = CodexTaskGrouping.makeRetainedProjection([parent, replacement], groups: snapshot.groups, titles: [:])
        XCTAssertTrue(shown.tasks.contains { $0.id == child }, "A conflicting session must remain visible")
        XCTAssertNil(shown.displayIDBySourceID[child])
        let detail = try XCTUnwrap(shown.tasks.first { $0.id == root }?.codexAgents?.first)
        XCTAssertNotEqual(detail.activity, "Different session activity")
    }

    func testConflictingChildHeaderSurvivesVerifiedRootEnding() throws {
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var parent = task(root, inode: 1)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let end = CodexTerminalEvidence(file: rootProof.file, startKey: parent.startKey)
        let ended = retention.observe(tasks: [assistant], identities: [root: rootProof, child: childProof],
                                      terminalEvidence: [root: end])
        let member = try XCTUnwrap(ended.groups.first?.members.first { $0.id == child })
        XCTAssertTrue(member.current)
        var replacement = assistant
        replacement.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        replacement.startKey = "different-turn"
        let shown = CodexTaskGrouping.makeRetainedProjection([replacement], groups: ended.groups, titles: [:])
        XCTAssertEqual(shown.tasks.map(\.id), [child])

        replacement.isActive = false
        replacement.isUnconfirmed = true
        replacement.lastActivityIdentityConfirmed = false
        let binding = CodexRetainedAgentCard(file: childProof.file, startKey: replacement.startKey)
        let carried = CodexTaskGrouping.makeRetainedProjection([replacement], groups: ended.groups,
                                                                 titles: [:], retainedCards: [child: binding])
        XCTAssertEqual(carried.tasks.map(\.id), [child], "A carried binding must not override a conflicting header")
    }

    func testMissingFreshRootProofKeepsOnlyCurrentRootUntilRecovery() throws {
        let parent = task(root, inode: 1)
        var assistant = task(child, inode: 2)
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let missing = retention.observe(tasks: [parent, assistant], identities: [child: childProof], sourcePartial: true)
        XCTAssertFalse(try XCTUnwrap(missing.groups.first).canAttach)
        let shown = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: missing.groups,
                                                              titles: [:], fallbackRoots: [root: parent])
        XCTAssertEqual(shown.tasks.map(\.id), [root])
        XCTAssertNil(shown.tasks.first?.codexAgentCount, "Do not attach an unverified old group")
        XCTAssertFalse(shown.tasks.contains { $0.id == "codex-retained:" + root })
        XCTAssertTrue(shown.tasks.contains { $0.id == root }, "The newly unverified root remains separate")
        XCTAssertFalse(shown.tasks.contains { $0.id == child },
                       "The verified assistant must not become a separate chat while root proof is unavailable")

        let restored = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let recovered = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: restored.groups,
                                                                  titles: [:], fallbackRoots: [root: parent])
        XCTAssertEqual(recovered.tasks.count, 1)
        XCTAssertEqual(recovered.tasks.first?.id, root)
        XCTAssertEqual(recovered.tasks.first?.codexAgentCount, 1)
        XCTAssertEqual(recovered.displayIDBySourceID["codex-retained:" + root], root)
    }

    func testDifferentRootIdentityOrTurnDoesNotDuplicateCurrentChat() throws {
        var parent = task(root, inode: 1)
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let missing = retention.observe(tasks: [parent, assistant], identities: [child: childProof], sourcePartial: true)
        XCTAssertFalse(try XCTUnwrap(missing.groups.first).canAttach)
        let neighbor = task("30000000-0000-0000-0000-000000000001", inode: 4)

        var differentFile = task(root, inode: 3)
        differentFile.verifiedTitleHeaderDigest = identity(3, root: true).headerDigest
        differentFile.startKey = "new-turn"
        let changedFile = CodexTaskGrouping.makeRetainedProjection([differentFile, assistant, neighbor],
            groups: missing.groups, titles: [:], fallbackRoots: [root: parent])
        XCTAssertEqual(changedFile.tasks.filter { $0.id == root }.count, 1)
        XCTAssertFalse(changedFile.tasks.contains { $0.id == "codex-retained:" + root })
        XCTAssertNil(changedFile.tasks.first { $0.id == root }?.codexAgentCount)
        XCTAssertEqual(changedFile.tasks.first { $0.id == root }?.lastActivityFileIdentity,
                       differentFile.lastActivityFileIdentity)
        XCTAssertTrue(changedFile.tasks.contains { $0.id == neighbor.id && $0.isActive })

        var newTurn = parent
        newTurn.startKey = "new-turn"
        let changedTurn = CodexTaskGrouping.makeRetainedProjection([newTurn, assistant, neighbor],
            groups: missing.groups, titles: [:], fallbackRoots: [root: parent])
        XCTAssertEqual(changedTurn.tasks.filter { $0.id == root }.count, 1)
        XCTAssertFalse(changedTurn.tasks.contains { $0.id == "codex-retained:" + root })
        XCTAssertNil(changedTurn.tasks.first { $0.id == root }?.codexAgentCount)
        XCTAssertTrue(changedTurn.tasks.contains { $0.id == neighbor.id && $0.isActive })

        let restored = retention.observe(tasks: [newTurn, assistant], identities: [root: rootProof, child: childProof])
        let grouped = CodexTaskGrouping.makeRetainedProjection([newTurn, assistant], groups: restored.groups, titles: [:])
        XCTAssertEqual(grouped.tasks.map(\.id), [root])
        XCTAssertEqual(grouped.tasks.first?.codexAgentCount, 1)
    }

    func testSleepingChildAloneCannotRecreateFinishedParent() throws {
        let parent = task(root, inode: 1), assistant = task(child, inode: 2)
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        var sleeping = assistant
        sleeping.isActive = false
        sleeping.isUnconfirmed = true
        sleeping.lastActivityIdentityConfirmed = false
        let missing = retention.observe(tasks: [sleeping], identities: [:], sourceUnavailable: true)
        let binding = CodexRetainedAgentCard(file: childProof.file, startKey: assistant.startKey)
        let projection = CodexTaskGrouping.makeRetainedProjection([sleeping], groups: missing.groups,
            titles: [root: "Previous chat"], retainedCards: [child: binding], fallbackRoots: [root: parent])
        XCTAssertTrue(projection.tasks.isEmpty, "A retained open agent is not evidence of a running chat")

        let activeRoot = retention.observe(tasks: [parent], identities: [root: rootProof], sourcePartial: true)
        let visibleRoot = CodexTaskGrouping.makeRetainedProjection([parent], groups: activeRoot.groups, titles: [:])
        XCTAssertEqual(visibleRoot.tasks.map(\.id), [root])
        XCTAssertTrue(try XCTUnwrap(visibleRoot.tasks.first).isActive)
    }

    func testVerifiedActiveChildPreservesNamedParentDuringRootProofLoss() throws {
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [assistant], identities: [root: rootProof, child: childProof])
        let missing = retention.observe(tasks: [assistant], identities: [child: childProof], sourcePartial: true)
        XCTAssertFalse(try XCTUnwrap(missing.groups.first).canAttach)

        let named = CodexTaskGrouping.makeRetainedProjection([assistant], groups: missing.groups,
                                                             titles: [root: "Real chat"])
        let card = try XCTUnwrap(named.tasks.first)
        XCTAssertEqual(named.tasks.count, 1)
        XCTAssertEqual(card.id, "codex-group:" + root)
        XCTAssertEqual(card.title, "Real chat")
        XCTAssertFalse(card.isActive, "The child's activity does not establish parent activity")
        XCTAssertTrue(try XCTUnwrap(card.codexAgents?.first).isActive)
        XCTAssertEqual(named.displayIDBySourceID[child], card.id)
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([assistant], groups: missing.groups, titles: [:]).tasks.isEmpty)
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([assistant], groups: missing.groups,
                                                               titles: [root: "Codex task"]).tasks.isEmpty)

        var anotherTurn = assistant
        anotherTurn.startKey = "different-turn"
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([anotherTurn], groups: missing.groups,
                                                               titles: [root: "Real chat"]).tasks.isEmpty,
                      "The matching child header must not revive a different retained turn")

        var waiting = assistant
        waiting.isActive = false
        waiting.isWaiting = true
        let waitingProjection = CodexTaskGrouping.makeRetainedProjection([waiting], groups: missing.groups,
                                                                          titles: [root: "Real chat"])
        XCTAssertEqual(waitingProjection.tasks.map(\.id), ["codex-group:" + root])
        XCTAssertEqual(waitingProjection.tasks.first?.codexAgentCount, 0)
        waiting.isUnconfirmed = true
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([waiting], groups: missing.groups,
                                                               titles: [root: "Real chat"]).tasks.isEmpty,
                      "An unconfirmed waiting state must not recreate a parent")

        var changed = assistant
        changed.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        let replacement = CodexTaskGrouping.makeRetainedProjection([changed], groups: missing.groups,
                                                                    titles: [root: "Real chat"])
        XCTAssertEqual(replacement.tasks.map(\.id), [child], "A different identity must not inherit the old parent")
        let restored = retention.observe(tasks: [assistant], identities: [root: rootProof, child: childProof])
        let regrouped = CodexTaskGrouping.makeRetainedProjection([assistant], groups: restored.groups,
                                                                 titles: [root: "Real chat"])
        XCTAssertEqual(regrouped.tasks.map(\.id), ["codex-group:" + root])
        XCTAssertEqual(regrouped.displayIDBySourceID[child], "codex-group:" + root)
    }

    func testVerifiedActiveChildKeepsKnownRetainedParentWithoutClaimingRootIsActive() throws {
        var parent = task(root, inode: 1)
        parent.title = "Real chat"
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let missing = retention.observe(tasks: [assistant], identities: [child: childProof], sourcePartial: true)
        let projection = CodexTaskGrouping.makeRetainedProjection([assistant], groups: missing.groups,
            titles: [:], fallbackRoots: [root: parent])
        let card = try XCTUnwrap(projection.tasks.first)
        XCTAssertEqual(projection.tasks.count, 1)
        XCTAssertEqual(card.id, "codex-retained:" + root)
        XCTAssertEqual(card.title, "Real chat")
        XCTAssertFalse(card.isActive)
        XCTAssertTrue(try XCTUnwrap(card.codexAgents?.first).isActive)
        XCTAssertEqual(projection.displayIDBySourceID[child], card.id)
        XCTAssertEqual(projection.displayIDBySourceID[root], card.id)

        var anotherTurn = assistant
        anotherTurn.startKey = "different-turn"
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([anotherTurn], groups: missing.groups,
            titles: [:], fallbackRoots: [root: parent]).tasks.isEmpty,
                      "A different turn must not restore the retained parent")

        parent.title = "Задача Codex"
        parent.titleIsFallback = true
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([assistant], groups: missing.groups,
            titles: [:], fallbackRoots: [root: parent]).tasks.isEmpty)
    }

    func testKnownFallbackTitlePreservesActiveChildWithCurrentRootProof() throws {
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var parent = task(root, inode: 1)
        parent.title = "Saved chat title"
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let missing = retention.observe(tasks: [assistant], identities: [root: rootProof, child: childProof])
        XCTAssertTrue(try XCTUnwrap(missing.groups.first).canAttach)
        let shown = CodexTaskGrouping.makeRetainedProjection([assistant], groups: missing.groups,
                                                               titles: [:], fallbackRoots: [root: parent])
        let card = try XCTUnwrap(shown.tasks.first)
        XCTAssertEqual(shown.tasks.count, 1)
        XCTAssertEqual(card.id, "codex-group:" + root)
        XCTAssertEqual(card.title, "Saved chat title")
        XCTAssertFalse(card.isActive)
        XCTAssertTrue(try XCTUnwrap(card.codexAgents?.first).isActive)

        var changedHeader = parent
        changedHeader.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([assistant], groups: missing.groups,
            titles: [:], fallbackRoots: [root: changedHeader]).tasks.isEmpty)
        var changedFile = parent
        changedFile.lastActivityFileIdentity = identity(3, root: true).file
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([assistant], groups: missing.groups,
            titles: [:], fallbackRoots: [root: changedFile]).tasks.isEmpty)
    }

    func testDetachedChildNeedsItsOwnProofAndRestoresAfterNewTurn() throws {
        let parent = task(root, inode: 1)
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let missing = retention.observe(tasks: [parent, assistant], identities: [child: childProof], sourcePartial: true)
        XCTAssertFalse(try XCTUnwrap(missing.groups.first).canAttach)

        func projected(_ candidate: MonitoredTask, retained: [String: CodexRetainedAgentCard] = [:]) -> [MonitoredTask] {
            CodexTaskGrouping.makeRetainedProjection([parent, candidate], groups: missing.groups,
                titles: [:], retainedCards: retained, fallbackRoots: [root: parent]).tasks
        }
        XCTAssertFalse(projected(assistant).contains { $0.id == child })

        var newTurn = assistant
        newTurn.startKey = "new-turn"
        XCTAssertFalse(projected(newTurn).contains { $0.id == child },
                       "A new turn in the same verified assistant session is still a child")

        var changedFile = task(child, inode: 3)
        changedFile.verifiedTitleHeaderDigest = identity(3, parent: root).headerDigest
        XCTAssertTrue(projected(changedFile).contains { $0.id == child },
                      "A replacement file must not inherit the old child classification")
        var changedHeader = assistant
        changedHeader.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        XCTAssertTrue(projected(changedHeader).contains { $0.id == child },
                      "A changed header must not inherit the old child classification")
        let independent = task("30000000-0000-0000-0000-000000000001", inode: 4)
        XCTAssertTrue(projected(independent).contains { $0.id == independent.id },
                      "An independent task must remain visible")

        var carried = assistant
        carried.isActive = false
        carried.isUnconfirmed = true
        carried.lastActivityIdentityConfirmed = false
        carried.verifiedTitleHeaderDigest = nil
        let binding = CodexRetainedAgentCard(file: childProof.file, startKey: assistant.startKey)
        XCTAssertFalse(projected(carried, retained: [child: binding]).contains { $0.id == child })
        carried.startKey = "different-turn"
        XCTAssertTrue(projected(carried, retained: [child: binding]).contains { $0.id == child },
                      "A carried binding must not identify a different turn")
        carried.startKey = assistant.startKey
        carried.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        XCTAssertTrue(projected(carried, retained: [child: binding]).contains { $0.id == child },
                      "A carried binding must not override a conflicting header")

        let restored = retention.observe(tasks: [parent, newTurn], identities: [root: rootProof, child: childProof])
        let grouped = CodexTaskGrouping.makeRetainedProjection([parent, newTurn], groups: restored.groups, titles: [:])
        XCTAssertEqual(grouped.tasks.map(\.id), [root])
        XCTAssertEqual(grouped.tasks.first?.codexAgentCount, 1)
        XCTAssertEqual(grouped.displayIDBySourceID[child], root)
    }

    func testMatchingFreshHeadersAvoidDuplicateRootDuringAgentProofRotation() throws {
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var parent = task(root, inode: 1), assistant = task(child, inode: 2)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let missing = retention.observe(tasks: [parent, assistant], identities: [child: childProof], sourcePartial: true)
        XCTAssertFalse(try XCTUnwrap(missing.groups.first).canAttach)
        let projection = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: missing.groups,
                                                                    titles: [:], fallbackRoots: [root: parent])
        XCTAssertEqual(projection.tasks.count, 1)
        XCTAssertEqual(projection.tasks.first?.id, root)
        XCTAssertEqual(projection.tasks.first?.codexAgentCount, 1)
        XCTAssertEqual(projection.displayIDBySourceID[child], root)

        var changed = parent
        changed.verifiedTitleHeaderDigest = Data(repeating: 9, count: 32)
        let conflict = CodexTaskGrouping.makeRetainedProjection([changed, assistant], groups: missing.groups,
                                                                titles: [:], fallbackRoots: [root: parent])
        XCTAssertNil(conflict.tasks.first { $0.id == root }?.codexAgentCount)
        XCTAssertFalse(conflict.tasks.contains { $0.id == child },
                       "An independently verified child must not become a separate chat")
    }

    func testRunningCountTracksEndsRestartsAndRetainsNestedAncestry() throws {
        let intermediate = "30000000-0000-0000-0000-000000000001"
        let parent = task(root, inode: 1), middle = task(intermediate, inode: 3), leaf = task(child, inode: 2)
        let rootProof = identity(1, root: true), middleProof = identity(3, parent: root)
        let leafProof = identity(2, parent: intermediate)
        let proofs = [root: rootProof, intermediate: middleProof, child: leafProof]
        var retention = CodexAgentRetention()
        func projected(_ source: [MonitoredTask], _ snapshot: CodexAgentRetention.Snapshot) throws -> MonitoredTask {
            let projection = CodexTaskGrouping.makeRetainedProjection(source, groups: snapshot.groups, titles: [:])
            XCTAssertEqual(projection.tasks.map(\.id), [root])
            return try XCTUnwrap(projection.tasks.first)
        }
        let initial = retention.observe(tasks: [parent, middle, leaf], identities: proofs)
        XCTAssertEqual(try projected([parent, middle, leaf], initial).codexAgentCount, 2)

        let oldMiddleEnd = CodexTerminalEvidence(file: middleProof.file, startKey: middle.startKey)
        let wrongFile = CodexTerminalEvidence(file: leafProof.file, startKey: middle.startKey)
        let wrongTurn = CodexTerminalEvidence(file: middleProof.file, startKey: "other-turn")
        let missingHeader = retention.observe(tasks: [parent], identities: [root: rootProof], sourcePartial: true,
                                             terminalEvidence: [intermediate: oldMiddleEnd])
        XCTAssertEqual(try projected([parent], missingHeader).codexAgentCount, 2,
                       "A matching inode and turn without a fresh header proof cannot end an agent")
        for evidence in [wrongFile, wrongTurn] {
            let rejected = retention.observe(tasks: [parent, leaf], identities: proofs,
                                             terminalEvidence: [intermediate: evidence])
            XCTAssertEqual(try projected([parent, leaf], rejected).codexAgentCount, 2)
        }
        let wrongDigest = CodexTerminalActivity(file: middleProof.file, startKey: middle.startKey,
            headerDigest: Data(repeating: 0xFF, count: 32), activity: nil)
        let rejected = retention.observe(tasks: [parent, leaf], identities: proofs,
                                         terminalEvidence: [intermediate: oldMiddleEnd],
                                         terminalActivities: [intermediate: wrongDigest])
        XCTAssertEqual(try projected([parent, leaf], rejected).codexAgentCount, 2)

        let endedMiddle = retention.observe(tasks: [parent, leaf], identities: proofs,
                                             terminalEvidence: [intermediate: oldMiddleEnd])
        let afterMiddle = try projected([parent, leaf], endedMiddle)
        XCTAssertEqual(afterMiddle.codexAgentCount, 1)
        XCTAssertEqual(afterMiddle.codexAgents?.map(\.id), [child],
                       "A finished intermediate remains a link to its running descendant")
        XCTAssertEqual(try XCTUnwrap(endedMiddle.groups.first).knownCount, 2)

        let leafEnd = CodexTerminalEvidence(file: leafProof.file, startKey: leaf.startKey)
        let endedBoth = retention.observe(tasks: [parent], identities: proofs,
                                           terminalEvidence: [child: leafEnd])
        let noRunningAgents = try projected([parent], endedBoth)
        XCTAssertEqual(noRunningAgents.codexAgentCount, 0)
        XCTAssertEqual(noRunningAgents.codexAgents?.count, 0)

        var resumedMiddle = middle
        resumedMiddle.startKey = "turn-2"
        let resumed = retention.observe(tasks: [parent, resumedMiddle], identities: proofs)
        XCTAssertEqual(try projected([parent, resumedMiddle], resumed).codexAgents?.map(\.id), [intermediate])
        let staleEnd = retention.observe(tasks: [parent, resumedMiddle], identities: proofs,
                                         terminalEvidence: [intermediate: oldMiddleEnd])
        XCTAssertEqual(try projected([parent, resumedMiddle], staleEnd).codexAgentCount, 1)
        let missing = retention.observe(tasks: [parent], identities: [root: rootProof], sourcePartial: true)
        XCTAssertEqual(try projected([parent], missing).codexAgentCount, 1,
                       "An unavailable or quiet source is not a completion")
        let replayedOldStart = retention.observe(tasks: [parent, middle], identities: proofs)
        XCTAssertEqual(try projected([parent, middle], replayedOldStart).codexAgentCount, 1,
                       "A previously ended turn cannot replace the current open turn")
    }

    func testKnownStartRemainsCountedDuringLongSilence() throws {
        let parent = task(root, inode: 1), rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var assistant = task(child, inode: 2)
        assistant.updatedAt = Date(timeIntervalSinceNow: -7_201)
        assistant.isActive = false
        assistant.isUnconfirmed = true
        var retention = CodexAgentRetention()
        let snapshot = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let projection = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: snapshot.groups, titles: [:])
        XCTAssertEqual(projection.tasks.first?.codexAgentCount, 1,
                       "A recorded start without a matching terminal remains counted after 7,201 seconds")
    }

    func testElevenSecondsWithoutEventsDoesNotEndTurnButConfirmedWaitingDoes() throws {
        let parent = task(root, inode: 1), rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        let proofs = [root: rootProof, child: childProof]
        var assistant = task(child, inode: 2)
        assistant.updatedAt = Date(timeIntervalSinceNow: -11)
        var retention = CodexAgentRetention()
        let active = retention.observe(tasks: [parent, assistant], identities: proofs)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: active.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 1)
        let quiet = retention.observe(tasks: [parent], identities: [root: rootProof], sourcePartial: true)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent], groups: quiet.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 1,
                       "Eleven seconds of silence is not an ending")
        assistant.isActive = false
        assistant.isWaiting = true
        let waiting = retention.observe(tasks: [parent, assistant], identities: proofs)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: waiting.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 0)
        assistant.isWaiting = false
        assistant.isActive = true
        let resumed = retention.observe(tasks: [parent, assistant], identities: proofs)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: resumed.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 1)
    }

    func testAppendDuringUnfinishedFingerprintPreservesLastWorkingCount() throws {
        let parent = task(root, inode: 1), rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        let proofs = [root: rootProof, child: childProof]
        var assistant = task(child, inode: 2)
        assistant.startKey = "turn:A"
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: proofs)

        let cache = CodexAppendFingerprintCache()
        var baseline = Data(repeating: 0x61, count: 5_242_880)
        baseline.append(10)
        func stamp(_ bytes: Data, version: Int64) -> CodexAppendFingerprintCache.Stamp {
            CodexAppendFingerprintCache.Stamp(path: "/synthetic/agent.jsonl", file: childProof.file,
                size: UInt64(bytes.count), modifiedSeconds: version, modifiedNanoseconds: 0,
                changedSeconds: version, changedNanoseconds: 0, headerDigest: childProof.headerDigest)
        }
        func state(_ key: String, terminal: Bool) -> CodexLifecycleState {
            var value = CodexLifecycleState()
            value.turnID = key
            value.startKey = "turn:" + key
            value.running = !terminal
            value.terminal = terminal
            value.sawStart = true
            return value
        }
        func pass(_ bytes: Data, _ value: CodexLifecycleState, version: Int64) throws -> CodexAppendFingerprintCache.Proof? {
            var budget = 8_388_608
            return try cache.observe(id: child, stamp: stamp(bytes, version: version), state: value, budget: &budget) {
                offset, count in bytes.subdata(in: Int(offset)..<(Int(offset) + count))
            }
        }
        XCTAssertNil(try pass(baseline, state("A", terminal: false), version: 1))
        baseline.append(10)
        let absentProof = try pass(baseline, state("B", terminal: true), version: 2)
        XCTAssertNil(absentProof, "A changed file cannot create a retrospective baseline")
        let end = CodexTerminalEvidence(file: childProof.file, startKey: "turn:B")
        let activity = CodexTerminalActivity(file: childProof.file, startKey: "turn:B",
                                             headerDigest: childProof.headerDigest, activity: nil)
        let retained = retention.observe(tasks: [parent], identities: proofs,
                                          terminalEvidence: [child: end], terminalActivities: [child: activity])
        let card = CodexTaskGrouping.makeRetainedProjection([parent], groups: retained.groups, titles: [:])
        XCTAssertEqual(card.tasks.first?.codexAgentCount, 1,
                       "Without verified continuity the last known running turn must not be falsely ended")
    }

    func testMatchingTerminalDoesNotWaitForUnfinishedFingerprint() throws {
        let parent = task(root, inode: 1), rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        let proofs = [root: rootProof, child: childProof]
        var assistant = task(child, inode: 2)
        assistant.startKey = "turn:A"
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: proofs)
        let cache = CodexAppendFingerprintCache()
        var bytes = Data(repeating: 0x61, count: 5_242_880)
        bytes.append(10)
        var running = CodexLifecycleState()
        running.turnID = "A"; running.startKey = "turn:A"; running.running = true; running.sawStart = true
        func stamp(_ version: Int64) -> CodexAppendFingerprintCache.Stamp {
            CodexAppendFingerprintCache.Stamp(path: "/synthetic/agent.jsonl", file: childProof.file,
                size: UInt64(bytes.count), modifiedSeconds: version, modifiedNanoseconds: 0,
                changedSeconds: version, changedNanoseconds: 0, headerDigest: childProof.headerDigest)
        }
        var budget = 8_388_608
        XCTAssertNil(try cache.observe(id: child, stamp: stamp(1), state: running, budget: &budget) {
            offset, count in bytes.subdata(in: Int(offset)..<(Int(offset) + count))
        })
        bytes.append(10)
        var terminal = running
        terminal.running = false; terminal.terminal = true
        budget = 8_388_608
        XCTAssertNil(try cache.observe(id: child, stamp: stamp(2), state: terminal, budget: &budget) {
            offset, count in bytes.subdata(in: Int(offset)..<(Int(offset) + count))
        })
        let end = CodexTerminalEvidence(file: childProof.file, startKey: "turn:A")
        let activity = CodexTerminalActivity(file: childProof.file, startKey: "turn:A",
                                             headerDigest: childProof.headerDigest, activity: nil)
        let finished = retention.observe(tasks: [parent], identities: proofs,
                                         terminalEvidence: [child: end], terminalActivities: [child: activity])
        let card = CodexTaskGrouping.makeRetainedProjection([parent], groups: finished.groups, titles: [:])
        XCTAssertEqual(card.tasks.first?.codexAgentCount, 0,
                       "A matching verified end does not depend on the fingerprint cache")
    }

    func testConfirmedWaitingLeavesWorkingCountAndResumesWithoutLosingParent() throws {
        let parent = task(root, inode: 1), rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        let proofs = [root: rootProof, child: childProof]
        var assistant = task(child, inode: 2)
        var retention = CodexAgentRetention()
        let active = retention.observe(tasks: [parent, assistant], identities: proofs)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: active.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 1)
        assistant.isActive = false
        assistant.isWaiting = true
        let waiting = retention.observe(tasks: [parent, assistant], identities: proofs)
        let waitingCard = try XCTUnwrap(CodexTaskGrouping.makeRetainedProjection([parent, assistant],
                                                                  groups: waiting.groups, titles: [:]).tasks.first)
        XCTAssertEqual(waitingCard.codexAgentCount, 0)
        XCTAssertEqual(waitingCard.codexAgents?.count, 0)
        let parentFromWaiting = CodexTaskGrouping.makeRetainedProjection([assistant], groups: waiting.groups,
                                                                           titles: [root: "Parent"])
        XCTAssertEqual(parentFromWaiting.tasks.first?.id, "codex-group:" + root)

        assistant.isWaiting = false
        assistant.isUnconfirmed = true
        let lost = retention.observe(tasks: [parent, assistant], identities: proofs, sourcePartial: true)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: lost.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 0,
                       "A missing observation must not clear a confirmed waiting state")
        assistant.isUnconfirmed = false
        assistant.isActive = true
        let resumed = retention.observe(tasks: [parent, assistant], identities: proofs)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: resumed.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 1)
    }

    func testWaitingSurvivesRootProofRotationAndTemporaryChildLoss() throws {
        var parent = task(root, inode: 1), assistant = task(child, inode: 2)
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        assistant.isActive = false
        assistant.isWaiting = true
        let rotated = retention.observe(tasks: [parent, assistant], identities: [child: childProof], sourcePartial: true)
        let waitingCard = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: rotated.groups,
                                                                   titles: [:], fallbackRoots: [root: parent])
        XCTAssertEqual(waitingCard.tasks.first?.codexAgentCount, 0)
        let missing = retention.observe(tasks: [parent], identities: [root: rootProof], sourcePartial: true)
        let retained = CodexTaskGrouping.makeRetainedProjection([parent], groups: missing.groups, titles: [:])
        XCTAssertEqual(retained.tasks.first?.codexAgentCount, 0,
                       "A missing child must retain its last confirmed waiting state")
        assistant.isWaiting = false
        assistant.isActive = true
        let resumed = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: resumed.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 1)
    }

    func testOldTurnCannotReappearAfterMoreThanThirtyTwoCompletions() throws {
        let parent = task(root, inode: 1), rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        let proofs = [root: rootProof, child: childProof]
        var retention = CodexAgentRetention()
        var assistant = task(child, inode: 2)
        for number in 0..<33 {
            assistant.startKey = "turn-\(number)"
            _ = retention.observe(tasks: [parent, assistant], identities: proofs)
            let end = CodexTerminalEvidence(file: childProof.file, startKey: assistant.startKey)
            _ = retention.observe(tasks: [parent], identities: proofs, terminalEvidence: [child: end])
        }
        assistant.startKey = "turn-0"
        let replay = retention.observe(tasks: [parent, assistant], identities: proofs)
        let replayProjection = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: replay.groups, titles: [:])
        XCTAssertEqual(replayProjection.tasks.first?.codexAgentCount, 0,
                       "A historical start must not revive a finished agent")
    }

    func testFinishedHistoryOverflowDoesNotResurrectOldStarts() throws {
        let parent = task(root, inode: 1), rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        let proofs = [root: rootProof, child: childProof]
        var retention = CodexAgentRetention()
        var assistant = task(child, inode: 2)
        for number in 0..<129 {
            assistant.startKey = "turn-\(number)"
            let started = retention.observe(tasks: [parent, assistant], identities: proofs)
            XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: started.groups,
                                                                   titles: [:]).tasks.first?.codexAgentCount, 1)
            let end = CodexTerminalEvidence(file: childProof.file, startKey: assistant.startKey)
            let finished = retention.observe(tasks: [parent], identities: proofs, terminalEvidence: [child: end])
            XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent], groups: finished.groups,
                                                                   titles: [:]).tasks.first?.codexAgentCount, 0)
        }
        for key in ["turn-0", "turn-128", "turn-129"] {
            assistant.startKey = key
            let replay = retention.observe(tasks: [parent, assistant], identities: proofs)
            XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: replay.groups,
                                                                   titles: [:]).tasks.first?.codexAgentCount, 0,
                           "After overflow, even an unseen key needs continuity proof before it can restart")
        }
        let stamp = CodexAppendFingerprintCache.Stamp(path: "/synthetic/agent.jsonl", file: childProof.file,
            size: 1, modifiedSeconds: 1, modifiedNanoseconds: 0, changedSeconds: 1, changedNanoseconds: 0,
            headerDigest: childProof.headerDigest)
        let proof = CodexAppendFingerprintCache.Proof(stamp: stamp, file: childProof.file,
            headerDigest: childProof.headerDigest, precedingStartKey: "turn-128", currentStartKey: "turn-129",
            currentIsTerminal: false)
        assistant.startKey = "turn-129"
        let restarted = retention.observe(tasks: [parent, assistant], identities: proofs,
                                          continuityProofs: [child: proof])
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: restarted.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 1,
                       "A proven new turn can resume even after bounded history overflow")
        let final = CodexTerminalEvidence(file: childProof.file, startKey: assistant.startKey)
        let finished = retention.observe(tasks: [parent], identities: proofs, terminalEvidence: [child: final])
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent], groups: finished.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 0)
        assistant.startKey = "turn-0"
        let oldReplay = retention.observe(tasks: [parent, assistant], identities: proofs)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: oldReplay.groups,
                                                               titles: [:]).tasks.first?.codexAgentCount, 0)
    }

    func testFinishedAgentTurnKeepsItsVerifiedLastRecord() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        let parent = task(root, inode: 1)
        var assistant = task(child, inode: 2)
        assistant.verifiedTitleHeaderDigest = childProof.headerDigest
        assistant.lastKnownActivity = "Earlier observation"
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let wrong = CodexTerminalActivity(file: childProof.file, startKey: "turn",
                                         headerDigest: Data(repeating: 9, count: 32), activity: "Unrelated")
        let rejected = retention.observe(tasks: [parent], identities: [root: rootProof],
                                         terminalActivities: [child: wrong])
        let rejectedCard = try XCTUnwrap(CodexTaskGrouping.makeRetainedProjection([parent], groups: rejected.groups,
                                                                                    titles: [:]).tasks.first)
        XCTAssertEqual(rejectedCard.codexAgents?.first?.displayedActivity, "Last: Earlier observation")
        let final = CodexTerminalActivity(file: childProof.file, startKey: "turn",
                                         headerDigest: childProof.headerDigest, activity: "Completed action")
        let ended = retention.observe(tasks: [parent], identities: [root: rootProof],
                                      terminalActivities: [child: final])
        let card = try XCTUnwrap(CodexTaskGrouping.makeRetainedProjection([parent], groups: ended.groups,
                                                                            titles: [:]).tasks.first)
        XCTAssertEqual(card.codexAgentCount, 1)
        XCTAssertEqual(card.codexAgents?.first?.displayedActivity, "Last: Completed action")
        XCTAssertEqual(card.codexAgents?.first?.isActive, false)
        let opaque = CodexTerminalActivity(file: childProof.file, startKey: "turn",
                                          headerDigest: childProof.headerDigest, activity: nil)
        let unknown = retention.observe(tasks: [parent], identities: [root: rootProof],
                                        terminalActivities: [child: opaque])
        let unknownCard = try XCTUnwrap(CodexTaskGrouping.makeRetainedProjection([parent], groups: unknown.groups,
                                                                                   titles: [:]).tasks.first)
        XCTAssertEqual(unknownCard.codexAgents?.first?.displayedActivity, "",
                       "An opaque newer observation must not be replaced by a stale action")
    }

    func testFinishedParentCannotReappearUntilNewVerifiedTurn() throws {
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var parent = task(root, inode: 1)
        parent.verifiedTitleHeaderDigest = rootProof.headerDigest
        let assistant = task(child, inode: 2)
        let proofs = [root: rootProof, child: childProof]
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: proofs)
        let wrong = CodexTerminalEvidence(file: rootProof.file, startKey: "other-turn")
        let ignored = retention.observe(tasks: [assistant], identities: proofs, terminalEvidence: [root: wrong])
        XCTAssertFalse(try XCTUnwrap(ignored.groups.first).rootTurnEnded)
        let ended = CodexTerminalEvidence(file: rootProof.file, startKey: "turn")
        let snapshot = retention.observe(tasks: [assistant], identities: proofs, terminalEvidence: [root: ended])
        XCTAssertTrue(try XCTUnwrap(snapshot.groups.first).rootTurnEnded)
        let projection = CodexTaskGrouping.makeRetainedProjection([assistant], groups: snapshot.groups,
            titles: [root: "Parent"], fallbackRoots: [root: parent])
        XCTAssertFalse(projection.tasks.contains { $0.id == root || $0.id.hasSuffix(root) })
        XCTAssertTrue(projection.tasks.isEmpty, "The finished chat and its verified child must not reappear")
        let independent = task("30000000-0000-0000-0000-000000000001", inode: 3)
        let other = CodexTaskGrouping.makeRetainedProjection([assistant, independent], groups: snapshot.groups,
                                                               titles: [root: "Parent"])
        XCTAssertEqual(other.tasks.map(\.id), [independent.id], "Unrelated tasks remain visible")
        let differentFile = task(child, inode: 4)
        let unverified = CodexTaskGrouping.makeRetainedProjection([differentFile], groups: snapshot.groups, titles: [:])
        XCTAssertEqual(unverified.tasks.map(\.id), [child], "A different file must not inherit the finished chat")

        parent.startKey = "new-turn"
        let resumed = retention.observe(tasks: [parent, assistant], identities: proofs)
        XCTAssertFalse(try XCTUnwrap(resumed.groups.first).rootTurnEnded)
        let restarted = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: resumed.groups, titles: [:])
        XCTAssertEqual(restarted.tasks.map(\.id), [root])
    }

    func testFinishedRootBeforeFirstBindingDoesNotReappear() throws {
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        let assistant = task(child, inode: 2)
        let proofs = [root: rootProof, child: childProof]
        let end = CodexTerminalEvidence(file: rootProof.file, startKey: "turn")
        let verified = CodexTerminalActivity(file: rootProof.file, startKey: "turn",
                                             headerDigest: rootProof.headerDigest, activity: nil)
        var retention = CodexAgentRetention()
        let first = retention.observe(tasks: [assistant], identities: proofs,
                                      terminalEvidence: [root: end], terminalActivities: [root: verified])
        XCTAssertTrue(try XCTUnwrap(first.groups.first).rootTurnEnded)
        XCTAssertTrue(CodexTaskGrouping.makeRetainedProjection([assistant], groups: first.groups,
                                                                titles: [root: "Finished"]).tasks.isEmpty)

        var rootTask = task(root, inode: 1)
        rootTask.startKey = "new-turn"
        rootTask.verifiedTitleHeaderDigest = rootProof.headerDigest
        let next = retention.observe(tasks: [rootTask, assistant], identities: proofs)
        XCTAssertFalse(try XCTUnwrap(next.groups.first).rootTurnEnded)
        XCTAssertEqual(CodexTaskGrouping.makeRetainedProjection([rootTask, assistant], groups: next.groups,
                                                                  titles: [:]).tasks.map(\.id), [root])

        var noProof = CodexAgentRetention()
        let uncertain = noProof.observe(tasks: [assistant], identities: proofs, terminalEvidence: [root: end])
        XCTAssertFalse(try XCTUnwrap(uncertain.groups.first).rootTurnEnded,
                       "A terminal without the matching root header must not suppress a group")
        var wrongHeader = CodexAgentRetention()
        let wrong = CodexTerminalActivity(file: rootProof.file, startKey: "turn",
                                          headerDigest: Data(repeating: 9, count: 32), activity: nil)
        let mismatch = wrongHeader.observe(tasks: [assistant], identities: proofs,
                                           terminalEvidence: [root: end], terminalActivities: [root: wrong])
        XCTAssertFalse(try XCTUnwrap(mismatch.groups.first).rootTurnEnded)
    }
}
