import Foundation

struct CodexRetainedAgentCard: Equatable {
    let file: CodexFileIdentity
    let startKey: String
}

struct CodexProjectionChildBinding: Equatable {
    let identity: CodexVerifiedAgentIdentity
    let startKey: String
}

extension CodexTaskGrouping {
    // Only the retention owner can decide whether its evidence still belongs
    // to this root. A retained count is not proof of current agent activity.
    static func makeRetainedProjection(_ source: [MonitoredTask], groups: [CodexAgentRetention.Group],
                                       titles: [String: String],
                                       retainedCards: [String: CodexRetainedAgentCard] = [:],
                                       fallbackRoots: [String: MonitoredTask] = [:],
                                       verifiedChildren: [String: CodexVerifiedAgentIdentity] = [:],
                                       carriedChildren: [String: CodexProjectionChildBinding] = [:],
                                       confirmedRoots: Set<String> = []) -> Projection {
        let visible = source.filter { $0.isActive || $0.isUnconfirmed || $0.isWaiting }
        let codex = visible.filter { $0.provider == .codex && UUID(uuidString: $0.id) != nil }
        guard codex.count <= 2_048, groups.count <= 256 else {
            return Projection(tasks: visible, displayIDBySourceID: [:])
        }
        let tasksByID = Dictionary(grouping: codex, by: { $0.id.lowercased() })
        let confirmedRootIDs = Set(confirmedRoots.compactMap { raw -> String? in
            guard raw.utf8.count == 36, let uuid = UUID(uuidString: raw) else { return nil }
            return uuid.uuidString.lowercased()
        })
        var individuallyVerifiedChildren: Set<String> = []
        if verifiedChildren.count <= 2_048 {
            var proofs: [String: CodexVerifiedAgentIdentity] = [:]
            var conflicts: Set<String> = []
            for (rawID, proof) in verifiedChildren {
                guard rawID.utf8.count == 36, let uuid = UUID(uuidString: rawID) else { continue }
                let id = uuid.uuidString.lowercased()
                guard !conflicts.contains(id) else { continue }
                if let previous = proofs[id], previous != proof {
                    proofs.removeValue(forKey: id)
                    conflicts.insert(id)
                } else {
                    proofs[id] = proof
                }
            }
            for (id, proof) in proofs {
                guard !confirmedRootIDs.contains(id), !proof.isRoot, proof.headerDigest.count == 32,
                      let rawParent = proof.parentID, rawParent.utf8.count == 36,
                      let parent = UUID(uuidString: rawParent), parent.uuidString.lowercased() != id,
                      let matches = tasksByID[id], matches.count == 1, let task = matches.first,
                      task.lastActivityIdentityConfirmed == true,
                      task.lastActivityFileIdentity == proof.file,
                      task.verifiedTitleHeaderDigest == proof.headerDigest else { continue }
                individuallyVerifiedChildren.insert(id)
            }
        }
        if carriedChildren.count <= 2_048 {
            var bindings: [String: CodexProjectionChildBinding] = [:]
            var conflicts: Set<String> = []
            for (rawID, binding) in carriedChildren {
                guard let uuid = UUID(uuidString: rawID), rawID.utf8.count == 36 else { continue }
                let id = uuid.uuidString.lowercased()
                guard !conflicts.contains(id) else { continue }
                if let old = bindings[id], old != binding {
                    bindings.removeValue(forKey: id)
                    conflicts.insert(id)
                } else {
                    bindings[id] = binding
                }
            }
            for (id, binding) in bindings {
                guard let uuid = UUID(uuidString: id) else { continue }
                let proof = binding.identity
                guard !confirmedRootIDs.contains(id), !proof.isRoot, proof.headerDigest.count == 32,
                      let rawParent = proof.parentID, let parent = UUID(uuidString: rawParent), parent != uuid,
                      let matches = tasksByID[id], matches.count == 1, let task = matches.first,
                      task.isUnconfirmed, !task.isActive, !task.isWaiting,
                      task.lastActivityIdentityConfirmed != true, task.lastActivityFileIdentity == proof.file,
                      task.verifiedTitleHeaderDigest == proof.headerDigest,
                      !binding.startKey.isEmpty, task.startKey == binding.startKey else { continue }
                individuallyVerifiedChildren.insert(id)
            }
        }
        let titleGroups = Dictionary(grouping: titles.map { ($0.key.lowercased(), $0.value) }, by: { $0.0 })
        var titleByID: [String: String] = [:]
        for (id, values) in titleGroups where Set(values.map { $0.1 }).count == 1 {
            titleByID[id] = values[0].1
        }
        func knownTitle(_ value: String?) -> String? {
            guard let value else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !["задача codex", "codex task", "guardian review"].contains(trimmed.lowercased()) else { return nil }
            return value
        }
        func confirmedChild(_ member: CodexAgentRetention.Member) -> MonitoredTask? {
            let matches = tasksByID[member.id] ?? []
            guard !confirmedRootIDs.contains(member.id), !member.conflict,
                  matches.count == 1, let task = matches.first,
                  task.lastActivityIdentityConfirmed == true,
                  task.lastActivityFileIdentity == member.identity.file,
                  task.verifiedTitleHeaderDigest == nil || task.verifiedTitleHeaderDigest == member.identity.headerDigest,
                  member.current || task.verifiedTitleHeaderDigest == member.identity.headerDigest else { return nil }
            return task
        }
        func hasLiveChild(_ group: CodexAgentRetention.Group) -> Bool {
            guard group.conflictIDs.isEmpty else { return false }
            return group.members.contains { member in
                guard member.hasOpenTurn, member.currentTurnMatches,
                      let task = confirmedChild(member), task.startKey == member.startKey,
                      !task.isUnconfirmed else { return false }
                return task.isActive || task.isWaiting
            }
        }
        func hasWorkingTurn(_ member: CodexAgentRetention.Member) -> Bool {
            guard member.hasOpenTurn else { return false }
            if member.currentTurnMatches, let task = confirmedChild(member), task.startKey == member.startKey,
               !task.isUnconfirmed {
                return !task.isWaiting
            }
            return !member.waiting
        }
        var roots: [String: MonitoredTask] = [:]
        var childTargets: [String: String] = [:]
        var displayIDs: [String: String] = [:]
        var finishedChildren: Set<String> = []
        for group in groups where group.rootTurnEnded && group.conflictIDs.isEmpty {
            for member in group.members where !member.conflict && !confirmedRootIDs.contains(member.id) {
                let matches = tasksByID[member.id] ?? []
                guard matches.count == 1, let task = matches.first,
                      task.lastActivityFileIdentity == member.identity.file else { continue }
                let verified = confirmedChild(member) != nil
                let carried = task.isUnconfirmed && !task.isActive && !task.isWaiting &&
                    retainedCards[member.id]?.file == member.identity.file &&
                    !task.startKey.isEmpty && retainedCards[member.id]?.startKey == task.startKey &&
                    (task.verifiedTitleHeaderDigest == nil || task.verifiedTitleHeaderDigest == member.identity.headerDigest)
                if verified || carried {
                    finishedChildren.insert(member.id)
                }
            }
        }
        for group in groups where group.knownCount > 0 && !group.rootTurnEnded {
            let rootID = group.rootID.lowercased()
            let members = group.members.filter { !confirmedRootIDs.contains($0.id) }
            guard !members.isEmpty else { continue }
            guard roots[rootID] == nil, (tasksByID[rootID]?.count ?? 0) <= 1 else { continue }
            let currentRoot = tasksByID[rootID]?.first
            let formerRoot = fallbackRoots[rootID]
            let matchingHeader = !group.canAttach && group.conflictIDs.isEmpty &&
                currentRoot?.lastActivityIdentityConfirmed == true &&
                currentRoot?.lastActivityFileIdentity == group.rootIdentity.file &&
                currentRoot?.verifiedTitleHeaderDigest == group.rootIdentity.headerDigest &&
                formerRoot?.lastActivityFileIdentity == group.rootIdentity.file &&
                formerRoot?.verifiedTitleHeaderDigest == group.rootIdentity.headerDigest &&
                !(currentRoot?.startKey ?? "").isEmpty && currentRoot?.startKey == formerRoot?.startKey
            let fallbackTitle: String? = formerRoot?.id.lowercased() == rootID &&
                formerRoot?.lastActivityFileIdentity == group.rootIdentity.file &&
                formerRoot?.verifiedTitleHeaderDigest == group.rootIdentity.headerDigest &&
                formerRoot?.titleIsFallback != true ? knownTitle(formerRoot?.title) : nil
            let usableFallback = fallbackTitle != nil
            let synthesizeKnownRoot = !group.canAttach && group.conflictIDs.isEmpty && currentRoot == nil &&
                !usableFallback && hasLiveChild(group) && knownTitle(titleByID[rootID]) != nil
            guard group.canAttach || matchingHeader || synthesizeKnownRoot else { continue }
            let parent: MonitoredTask
            if let current = currentRoot {
                guard current.lastActivityFileIdentity == group.rootIdentity.file else { continue }
                parent = current
            } else {
                guard hasLiveChild(group), let title = knownTitle(titleByID[rootID]) ?? fallbackTitle else { continue }
                let updated = members.compactMap { tasksByID[$0.id]?.first?.updatedAt }.max() ?? .distantPast
                parent = MonitoredTask(id: "codex-group:" + rootID, provider: .codex, title: title,
                                       activity: tr("Статус не подтверждён", "Status unconfirmed"),
                                       isActive: false, progress: nil, progressKind: .none, steps: [],
                                       updatedAt: updated, isUnconfirmed: true, planConfirmed: false,
                                       titleIsFallback: false)
            }
            var projected = parent
            let openMembers = members.filter(hasWorkingTurn)
            projected.codexAgentCount = openMembers.count
            projected.codexAgentCountUnconfirmed = group.countUnconfirmed
            projected.codexAgentsUnconfirmed = openMembers.contains(where: \.statusUnconfirmed)
            let targetID = projected.id
            projected.codexAgents = members.compactMap { member -> CodexAgentDetail? in
                let matches = tasksByID[member.id] ?? []
                let independentlyMatched = (matchingHeader || synthesizeKnownRoot) && matches.count == 1 &&
                    matches[0].verifiedTitleHeaderDigest == member.identity.headerDigest
                let current = member.current || independentlyMatched ? confirmedChild(member) : nil
                let carried = matches.count == 1 && retainedCards[member.id]?.file == member.identity.file &&
                    !matches[0].startKey.isEmpty && retainedCards[member.id]?.startKey == matches[0].startKey &&
                    matches[0].lastActivityFileIdentity == member.identity.file && matches[0].isUnconfirmed &&
                    !matches[0].isActive && !matches[0].isWaiting &&
                    (matches[0].verifiedTitleHeaderDigest == nil || matches[0].verifiedTitleHeaderDigest == member.identity.headerDigest)
                if current != nil || carried { childTargets[member.id] = targetID }
                guard hasWorkingTurn(member) else { return nil }
                let running = member.currentTurnMatches && current?.startKey == member.startKey ? current : nil
                let title = member.identity.nickname ?? running?.title ?? (member.title.isEmpty ? tr("Агент", "Agent") : member.title)
                let activity = running.map { task in
                    task.lastActivityIdentityConfirmed == true
                        ? (task.lastKnownActivity ?? (!task.isUnconfirmed ? task.activity : "")) : ""
                } ?? (member.conflict ? "" : (member.lastKnownActivity ?? ""))
                return CodexAgentDetail(id: member.id, title: title, activity: activity,
                                        isActive: running?.isActive == true && running?.isUnconfirmed != true,
                                        isUnconfirmed: member.statusUnconfirmed, loopWarning: running?.loopWarning)
            }
            roots[rootID] = projected
            displayIDs[rootID] = projected.id
            displayIDs["codex-group:" + rootID] = projected.id
            displayIDs["codex-retained:" + rootID] = projected.id
        }
        // Classify a known child even while its root cannot be projected; this
        // does not assert that the root is active or attach it to another root.
        var detachedChildren: Set<String> = []
        for group in groups {
            for member in group.members where childTargets[member.id] == nil && !confirmedRootIDs.contains(member.id) && !member.conflict && member.identity.headerDigest.count == 32 {
                let matches = tasksByID[member.id] ?? []
                guard matches.count == 1, let task = matches.first,
                      task.lastActivityFileIdentity == member.identity.file else { continue }
                let verifiedHeader = task.lastActivityIdentityConfirmed == true &&
                    task.verifiedTitleHeaderDigest == member.identity.headerDigest
                let verified = verifiedHeader || (group.conflictIDs.isEmpty && confirmedChild(member) != nil)
                let carried = group.conflictIDs.isEmpty && task.isUnconfirmed && !task.isActive && !task.isWaiting &&
                    !task.startKey.isEmpty && retainedCards[member.id]?.file == member.identity.file &&
                    retainedCards[member.id]?.startKey == task.startKey &&
                    (task.verifiedTitleHeaderDigest == nil || task.verifiedTitleHeaderDigest == member.identity.headerDigest)
                if verified || carried { detachedChildren.insert(member.id) }
            }
        }
        for (child, target) in childTargets { displayIDs[child] = target }
        var emitted: Set<String> = []
        var result: [MonitoredTask] = []
        for task in visible {
            guard task.provider == .codex, UUID(uuidString: task.id) != nil else {
                result.append(task)
                continue
            }
            let id = task.id.lowercased()
            if finishedChildren.contains(id) || detachedChildren.contains(id) || individuallyVerifiedChildren.contains(id) { continue }
            if childTargets[id] != nil { continue }
            guard let parent = roots[id] else { result.append(task); continue }
            if emitted.insert(id).inserted { result.append(parent) }
        }
        for (id, parent) in roots where tasksByID[id] == nil {
            if emitted.insert(id).inserted { result.append(parent) }
        }
        for group in groups where !group.canAttach && group.knownCount > 0 && !group.rootTurnEnded {
            let id = group.rootID.lowercased()
            let members = group.members.filter { !confirmedRootIDs.contains($0.id) }
            guard roots[id] == nil, tasksByID[id] == nil, hasLiveChild(group),
                  !members.isEmpty,
                  let old = fallbackRoots[id], old.id.lowercased() == id,
                  old.lastActivityFileIdentity == group.rootIdentity.file,
                  old.verifiedTitleHeaderDigest == group.rootIdentity.headerDigest,
                  old.titleIsFallback != true, knownTitle(old.title) != nil else { continue }
            let openMembers = members.filter(hasWorkingTurn)
            let details = openMembers.map { member in
                let match = confirmedChild(member)
                let current = member.currentTurnMatches && match?.startKey == member.startKey ? match : nil
                return CodexAgentDetail(id: member.id, title: member.title.isEmpty ? tr("Агент", "Agent") : member.title,
                                        activity: member.conflict ? "" : (current?.lastKnownActivity ?? member.lastKnownActivity ?? ""),
                                        isActive: current?.isActive == true && current?.isUnconfirmed != true,
                                        isUnconfirmed: current == nil || current?.isUnconfirmed == true, loopWarning: nil)
            }
            let retained = MonitoredTask(id: "codex-retained:" + id, provider: .codex, title: old.title,
                activity: tr("Статус не подтверждён", "Status unconfirmed"), isActive: false,
                progress: nil, progressKind: .none, steps: old.steps, updatedAt: old.updatedAt,
                isUnconfirmed: true, startedAt: old.startedAt, startKey: old.startKey, planConfirmed: false,
                codexAgentCount: openMembers.count, codexAgentCountUnconfirmed: true,
                codexAgentsUnconfirmed: true, codexAgents: details,
                lastActivityIdentityConfirmed: false, lastActivityFileIdentity: group.rootIdentity.file)
            displayIDs[id] = retained.id
            displayIDs["codex-group:" + id] = retained.id
            for member in members where confirmedChild(member) != nil {
                displayIDs[member.id] = retained.id
            }
            result.append(retained)
        }
        return Projection(tasks: result.sorted { $0.updatedAt > $1.updatedAt }, displayIDBySourceID: displayIDs)
    }
}
