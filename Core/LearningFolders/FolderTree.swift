import Foundation

enum MaterialKey: Codable, Hashable {
    case homework(UUID)
    case reading(String)
}

struct LearningFolder: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var parent: UUID?
}

enum FolderIssue: String, LocalizedError {
    case empty = "请输入文件夹名称。"
    case duplicate = "同一层已有同名文件夹，请先改名。"
    case cycle = "不能移入自身或自己的子文件夹。"
    case missing = "文件夹不存在，请重新选择。"
    case unavailable = "文件夹暂时不可用，仍可使用原有资料。"
    case save = "文件夹未能保存，请重试。"

    var errorDescription: String? { rawValue }
}

struct FolderTree: Codable, Equatable {
    private(set) var folders: [UUID: LearningFolder] = [:]
    private(set) var assignments: [MaterialKey: UUID] = [:]

    func children(of parent: UUID?) -> [LearningFolder] {
        folders.values.filter { $0.parent == parent }.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    func path(to id: UUID?) -> [LearningFolder] {
        var current = id
        var path: [LearningFolder] = []
        var seen = Set<UUID>()
        while let key = current, seen.insert(key).inserted, let folder = folders[key] {
            path.append(folder)
            current = folder.parent
        }
        return path.reversed()
    }

    func title(for key: MaterialKey) -> String {
        let parts = path(to: assignments[key])
        return parts.isEmpty ? "未归类" : parts.map(\.name).joined(separator: " / ")
    }

    private func validate(_ folder: LearningFolder) throws {
        guard !folder.name.isEmpty else { throw FolderIssue.empty }
        if let parent = folder.parent {
            guard folders[parent] != nil else { throw FolderIssue.missing }
            guard !path(to: parent).contains(where: { $0.id == folder.id }) else { throw FolderIssue.cycle }
        }
        guard !folders.values.contains(where: {
            $0.parent == folder.parent && $0.id != folder.id &&
            $0.name.caseInsensitiveCompare(folder.name) == .orderedSame
        }) else { throw FolderIssue.duplicate }
    }

    @discardableResult
    mutating func create(_ name: String, in parent: UUID? = nil) throws -> UUID {
        let folder = LearningFolder(id: UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines), parent: parent)
        try validate(folder)
        folders[folder.id] = folder
        return folder.id
    }

    mutating func rename(_ id: UUID, to name: String) throws {
        guard var folder = folders[id] else { throw FolderIssue.missing }
        folder.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try validate(folder)
        folders[id] = folder
    }

    mutating func move(_ id: UUID, to parent: UUID?) throws {
        guard var folder = folders[id] else { throw FolderIssue.missing }
        folder.parent = parent
        try validate(folder)
        folders[id] = folder
    }
}

extension FolderTree {
    mutating func assign(_ key: MaterialKey, to folder: UUID?) throws {
        if let folder, folders[folder] == nil { throw FolderIssue.missing }
        assignments[key] = folder
    }
}

extension FolderTree {
    mutating func delete(_ id: UUID) throws {
        guard let folder = folders[id] else { throw FolderIssue.missing }
        var next = self
        next.folders[id] = nil
        for child in children(of: id) {
            try next.move(child.id, to: folder.parent)
        }
        next.assignments = assignments.filter { $0.value != id }
        self = next
    }
}

extension FolderTree {
    mutating func mergeHomework(from source: UUID, into target: UUID) {
        guard source != target else { return }
        let previous = assignments.removeValue(forKey: .homework(source))
        if assignments[.homework(target)] == nil { assignments[.homework(target)] = previous }
    }

    mutating func reconcile(homework: Set<UUID>? = nil, customAudio: Set<String>? = nil) {
        assignments = assignments.filter { key, _ in
            switch key {
            case .homework(let id): return homework?.contains(id) ?? true
            case .reading(let id): return !id.hasPrefix("custom-") || (customAudio?.contains(id) ?? true)
            }
        }
    }
}
