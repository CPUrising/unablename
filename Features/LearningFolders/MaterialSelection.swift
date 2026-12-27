import Foundation

struct MaterialSelection {
    var active = false
    var keys: Set<MaterialKey> = []
    var deletionSummary: String?

    var protected: Bool {
        keys.contains { key in
            if case .reading(let id) = key { return !id.hasPrefix("custom-") }
            return false
        }
    }

    mutating func delete(available: Set<MaterialKey>, remove: (MaterialKey) -> Bool) {
        guard !protected, !keys.isEmpty, keys.isSubset(of: available) else { return }
        let total = keys.count
        keys = keys.filter { !remove($0) }
        if keys.isEmpty { self = MaterialSelection() }
        else { deletionSummary = "已删除 \(total - keys.count) 项，\(keys.count) 项失败，已保留失败项供重试。" }
    }

    mutating func toggle(_ key: MaterialKey) {
        if !keys.insert(key).inserted { keys.remove(key) }
    }

    mutating func selectAll(_ scope: Set<MaterialKey>) {
        keys = keys == scope ? [] : scope
    }

    mutating func clear() { keys.removeAll(); deletionSummary = nil }

    static func homework(_ entries: [HomeworkEntry], kind: HomeworkKind?) -> Set<MaterialKey> {
        Set(entries.filter { kind == nil || $0.kind == kind }.map { .homework($0.id) })
    }
}

extension MaterialSelection {
    @MainActor
    mutating func move(to folder: UUID?, available: Set<MaterialKey>, store: LearningFolderStore) throws {
        guard !keys.isEmpty, keys.isSubset(of: available) else { throw FolderIssue.staleSelection }
        try store.update { tree in
            for key in keys { try tree.assign(key, to: folder) }
        }
        self = MaterialSelection()
    }
}
