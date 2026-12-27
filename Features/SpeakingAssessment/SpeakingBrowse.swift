import Foundation

struct SpeakingBrowse {
    enum Scope: Equatable {
        case all, unfiled, folder(UUID)

        var id: UUID? {
            if case .folder(let id) = self { return id }
            return nil
        }

        func includes(_ sample: SpeakingSample, tree: FolderTree) -> Bool {
            let owner = tree.assignments[.reading(sample.id)]
            switch self {
            case .all: return true
            case .unfiled: return owner == nil
            case .folder(let id): return tree.path(to: owner).contains { $0.id == id }
            }
        }
    }

    enum Order: String, CaseIterable {
        case practiced = "练习时间", added = "添加时间", name = "名称"
    }

    var scope = Scope.all
    var favoritesOnly = false
    var search = ""
    var order = Order.practiced
    var keyword: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    func results(_ samples: [SpeakingSample], tree: FolderTree, dates: [String: Date],
                 added: [String: Date]) -> [SpeakingSample] {
        let term = keyword
        let rows = samples.filter {
            scope.includes($0, tree: tree) && (!favoritesOnly || tree.favorites.contains(.reading($0.id)))
                && (term.isEmpty || tree.titles[.reading($0.id)]?.localizedCaseInsensitiveContains(term) == true || $0.text.localizedCaseInsensitiveContains(term)
                || $0.fileName.localizedCaseInsensitiveContains(term))
        }
        return rows.sorted { lhs, rhs in
            if order == .name {
                let comparison = (tree.titles[.reading(lhs.id)] ?? lhs.fileName)
                    .localizedStandardCompare(tree.titles[.reading(rhs.id)] ?? rhs.fileName)
                return comparison == .orderedSame ? lhs.id < rhs.id : comparison == .orderedAscending
            }
            return Self.newer(lhs, rhs, dates: order == .added ? added : dates)
        }
    }

    private static func newer(_ lhs: SpeakingSample, _ rhs: SpeakingSample, dates: [String: Date]) -> Bool {
        let a = dates[lhs.id] ?? .distantPast
        let b = dates[rhs.id] ?? .distantPast
        return a == b ? lhs.id < rhs.id : a > b
    }

    func recent(_ samples: [SpeakingSample], dates: [String: Date]) -> [SpeakingSample] {
        guard !favoritesOnly && scope == .all && keyword.isEmpty else { return [] }
        var seen = Set<String>()
        let practiced = samples.filter { dates[$0.id] != nil && seen.insert($0.id).inserted }
        return Array(practiced.sorted { Self.newer($0, $1, dates: dates) }.prefix(3))
    }
}

extension SpeakingBrowse {
    @MainActor
    mutating func placeImport(_ id: UUID, destination: UUID?, store: LearningFolderStore) throws {
        favoritesOnly = false
        search = ""
        scope = .all
        if let destination {
            try store.update { try $0.assign(.reading(SpeakingSample.customKey(id)), to: destination) }
            scope = .folder(destination)
        }
    }
}
