import Foundation

enum HomeworkScope: Equatable {
    case all, unfiled, folder(UUID)

    var id: UUID? {
        if case .folder(let id) = self { return id }
        return nil
    }

    func contains(_ entry: HomeworkEntry, in tree: FolderTree) -> Bool {
        let owner = tree.assignments[.homework(entry.id)]
        switch self {
        case .all: return true
        case .unfiled: return owner == nil
        case .folder(let id): return tree.path(to: owner).contains { $0.id == id }
        }
    }

    static func recent(_ entries: [HomeworkEntry]) -> [HomeworkEntry] {
        var seen = Set<UUID>()
        return Array(entries.filter { $0.sampleID == nil && seen.insert($0.id).inserted }
            .sorted { $0.submitted > $1.submitted }.prefix(3))
    }
}

struct HomeworkQuery: Equatable {
    enum Period: String, CaseIterable {
        case all = "全部日期", month = "本月", range = "自选日期", pending = "未练习"
    }
    var favoritesOnly = false
    var text = ""
    var period = Period.all
    var start = Date()
    var end = Date()
    var keyword: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var active: Bool { favoritesOnly || !keyword.isEmpty || period != .all }

    func matches(_ entry: HomeworkEntry, now: Date, calendar: Calendar = .current, tree: FolderTree = FolderTree()) -> Bool {
        let key = MaterialKey.homework(entry.id)
        if favoritesOnly && !tree.favorites.contains(key) { return false }
        guard keyword.isEmpty || tree.titles[key]?.localizedCaseInsensitiveContains(keyword) == true || entry.question.localizedCaseInsensitiveContains(keyword) else { return false }
        if period == .all { return true }
        if period == .pending { return entry.sampleID != nil }
        guard entry.sampleID == nil else { return false }
        if period == .month { return calendar.isDate(entry.submitted, equalTo: now, toGranularity: .month) }
        let day = calendar.startOfDay(for: entry.submitted)
        return day >= calendar.startOfDay(for: start) && day <= calendar.startOfDay(for: end)
    }
}

enum HomeworkDestination: Equatable {
    case automatic(UUID?)
    case chosen(UUID?)

    var id: UUID? {
        switch self {
        case .automatic(let id), .chosen(let id): return id
        }
    }

    func applies(toNewEntry isNew: Bool) -> Bool {
        if case .chosen = self { return true }
        return isNew && id != nil
    }
}
