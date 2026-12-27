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
                || $0.fileName.localizedCaseInsensitiveContains(term) || $0.defaultTitle.localizedCaseInsensitiveContains(term))
        }
        return rows.sorted { lhs, rhs in
            if order == .name {
                let comparison = (tree.titles[.reading(lhs.id)] ?? lhs.defaultTitle)
                    .localizedStandardCompare(tree.titles[.reading(rhs.id)] ?? rhs.defaultTitle)
                return comparison == .orderedSame ? lhs.id < rhs.id : comparison == .orderedAscending
            }
            return Self.newer(lhs, rhs, dates: order == .added ? added : dates)
        }
    }

    private static func newer(_ lhs: SpeakingSample, _ rhs: SpeakingSample, dates: [String: Date]) -> Bool {
        let a = dates[lhs.id] ?? .distantPast
        let b = dates[rhs.id] ?? .distantPast
        if a != b { return a > b }
        let left = lhs.origin.map { $0.batch.uuidString } ?? lhs.id
        let right = rhs.origin.map { $0.batch.uuidString } ?? rhs.id
        if left != right { return left < right }
        return (lhs.origin?.number ?? 0) < (rhs.origin?.number ?? 0)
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

extension SentenceSplit {
    func duplicates(in samples: [SpeakingSample], file: String) -> Set<UUID> {
        // 转写可能省略标点或改变大小写，按跟读评分使用的词序比较。
        let existing = Set(samples.map { WordAligner.normalizeWords($0.text) })
        return Set(clips.filter { clip in
            guard clip.selected else { return false }
            let words = WordAligner.normalizeWords(clip.text)
            if !words.isEmpty && existing.contains(words) { return true }
            return samples.contains { sample in
                guard let origin = sample.origin, sample.fileName == file else { return false }
                return abs(origin.start - clip.start) < 0.05 && abs(origin.end - clip.end) < 0.05
            }
        }.map(\.id))
    }
}

extension LearningFolderStore {
    func placeBatch(_ records: [CustomSpeakingSampleRecord], in folder: UUID?) throws {
        guard let folder else { return }
        try update { tree in
            for record in records {
                try tree.assign(.reading(SpeakingSample.customKey(record.id)), to: folder)
            }
        }
    }
}

struct SplitFolder {
    var parent: UUID?
    var name: String

    init(parent: UUID?, file: String) {
        self.parent = parent
        name = (file as NSString).deletingPathExtension
    }

    var title: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    func existing(in tree: FolderTree) -> LearningFolder? {
        tree.folders.values.first {
            $0.parent == parent && $0.name.caseInsensitiveCompare(title) == .orderedSame
        }
    }

    func contents(_ samples: [SpeakingSample], in tree: FolderTree) -> [SpeakingSample] {
        guard let folder = existing(in: tree) else { return [] }
        return samples.filter { tree.assignments[.reading($0.id)] == folder.id }
    }

    @MainActor
    func place(_ records: [CustomSpeakingSampleRecord], in store: LearningFolderStore) throws -> UUID {
        guard !records.isEmpty else { throw FolderIssue.staleSelection }
        var target: UUID?
        try store.update { tree in
            let id = try existing(in: tree)?.id ?? tree.create(title, in: parent)
            for item in records {
                try tree.assign(.reading(SpeakingSample.customKey(item.id)), to: id)
            }
            target = id
        }
        guard let target else { throw FolderIssue.save }
        return target
    }
}
