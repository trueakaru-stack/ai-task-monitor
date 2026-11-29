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

    func testVerifiedGroupRemainsVisibleWithoutParentTitle() throws {
        AppLanguage.previewOverride = .en
        defer { AppLanguage.previewOverride = nil }
        let assistant = task(child, inode: 2)
        var retention = CodexAgentRetention()
        let snapshot = retention.observe(tasks: [assistant], identities: [
            root: identity(1, root: true), child: identity(2, parent: root)
        ])
        XCTAssertTrue(try XCTUnwrap(snapshot.groups.first).canAttach)

        let projection = CodexTaskGrouping.makeRetainedProjection([assistant], groups: snapshot.groups, titles: [:])
        let card = try XCTUnwrap(projection.tasks.first)
        XCTAssertEqual(projection.tasks.count, 1)
        XCTAssertEqual(card.id, "codex-group:" + root)
        XCTAssertEqual(card.title, "Codex task")
        XCTAssertEqual(card.titleIsFallback, true)
        XCTAssertEqual(card.codexAgentCount, 1)
        XCTAssertFalse(card.isActive, "An observed child does not prove the parent is running")
        XCTAssertEqual(card.displayedActivity, "")
        XCTAssertEqual(projection.displayIDBySourceID[child], card.id)
        XCTAssertEqual(CodexTaskGrouping.compactVisibleIndices(projection.tasks,
            confirmedChildren: [child: identity(2, parent: root).file]), [0])

        let named = CodexTaskGrouping.makeRetainedProjection([assistant], groups: snapshot.groups,
                                                              titles: [root: "Actual parent"])
        XCTAssertEqual(named.tasks.first?.title, "Actual parent")
        XCTAssertEqual(named.tasks.first?.titleIsFallback, false)
        let excluded = CodexTaskGrouping.makeRetainedProjection([assistant], groups: snapshot.groups,
                                                                 titles: [root: "Guardian review"])
        XCTAssertFalse(excluded.tasks.contains { $0.id == "codex-group:" + root })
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

    func testMissingFreshRootProofKeepsOldCountSeparatelyUntilRecovery() throws {
        let parent = task(root, inode: 1), assistant = task(child, inode: 2)
        let rootProof = identity(1, root: true), childProof = identity(2, parent: root)
        var retention = CodexAgentRetention()
        _ = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let missing = retention.observe(tasks: [parent, assistant], identities: [child: childProof], sourcePartial: true)
        XCTAssertFalse(try XCTUnwrap(missing.groups.first).canAttach)
        let shown = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: missing.groups,
                                                              titles: [:], fallbackRoots: [root: parent])
        let held = try XCTUnwrap(shown.tasks.first { $0.id == "codex-retained:" + root })
        XCTAssertTrue(held.isUnconfirmed)
        XCTAssertEqual(held.codexAgentCount, 1)
        XCTAssertEqual(held.codexAgentCountUnconfirmed, true)
        XCTAssertEqual(held.codexAgentsUnconfirmed, true)
        XCTAssertTrue(shown.tasks.contains { $0.id == root }, "The newly unverified root remains separate")

        let restored = retention.observe(tasks: [parent, assistant], identities: [root: rootProof, child: childProof])
        let recovered = CodexTaskGrouping.makeRetainedProjection([parent, assistant], groups: restored.groups,
                                                                  titles: [:], fallbackRoots: [root: parent])
        XCTAssertEqual(recovered.tasks.count, 1)
        XCTAssertEqual(recovered.tasks.first?.id, root)
        XCTAssertEqual(recovered.tasks.first?.codexAgentCount, 1)
        XCTAssertEqual(recovered.displayIDBySourceID["codex-retained:" + root], root)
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
        XCTAssertTrue(conflict.tasks.contains { $0.id == child }, "An unproven child must remain separate")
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
