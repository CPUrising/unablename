import Foundation

enum MistakeSource: Equatable {
    case current(title: String, path: String, folder: UUID?)
    case unlinked
    case deleted
    case unavailable
}

struct MistakeSources {
    let tree: FolderTree?
    private var merged: [UUID: UUID] = [:]
    private var titles: [MaterialKey: String] = [:]
    private let homeworkAvailable: Bool
    private let audioAvailable: Bool

    // nil 表示无法读取；空数组表示读取成功且没有资料。
    init(tree: FolderTree?, homework: [HomeworkEntry]?, audio: [CustomSpeakingSampleRecord]?,
         bundled: [SpeakingSample] = SpeakingSamples.all) {
        self.tree = tree
        homeworkAvailable = homework != nil
        audioAvailable = audio != nil
        for entry in homework ?? [] {
            titles[.homework(entry.id)] = entry.question
            for old in entry.mergedSourceIDs ?? [] { merged[old] = entry.id }
        }
        for sample in bundled { titles[.reading(sample.id)] = sample.fileName }
        for item in audio ?? [] {
            titles[.reading(SpeakingSample.customKey(item.id))] = item.origin?.title(file: item.displayFileName) ?? item.displayFileName
        }
    }

    func resolve(_ record: MistakeRecord) -> MistakeSource {
        guard let id = record.sourceID, !id.isEmpty else { return .unlinked }
        guard let tree else { return .unavailable }
        let key: MaterialKey
        switch record.kind {
        case .homework:
            guard let uuid = UUID(uuidString: id) else { return .unlinked }
            guard homeworkAvailable else { return .unavailable }
            key = .homework(merged[uuid] ?? uuid)
        case .speaking:
            if id.hasPrefix("custom-") && !audioAvailable { return .unavailable }
            key = .reading(id)
        }
        guard let original = titles[key] else { return .deleted }
        return .current(title: tree.titles[key] ?? original, path: tree.title(for: key), folder: tree.assignments[key])
    }
}

enum MistakeScope: Hashable {
    case all, folder(UUID), unfiled, unlinked, deleted, unavailable

    func title(in tree: FolderTree) -> String {
        switch self {
        case .all: return "全部来源"
        case .folder(let id): return tree.path(to: id).map(\.name).joined(separator: " / ")
        case .unfiled: return "未归类"
        case .unlinked: return "来源未关联"
        case .deleted: return "原资料已删除"
        case .unavailable: return "来源暂不可用"
        }
    }

    func matches(_ source: MistakeSource, tree: FolderTree?) -> Bool {
        switch (self, source) {
        case (.all, _), (.unfiled, .current(_, _, nil)), (.unlinked, .unlinked),
             (.deleted, .deleted), (.unavailable, .unavailable): return true
        case let (.folder(id), .current(_, _, folder)):
            return tree?.path(to: folder).contains { $0.id == id } == true
        default: return false
        }
    }
}

struct SourcedMistake: Identifiable {
    let record: MistakeRecord
    let source: MistakeSource
    var id: UUID { record.id }
}

extension MistakeSources {
    // 保留错题库已有的保存时间倒序，不改动复习计划和报告的数据源。
    func rows(_ records: [MistakeRecord], scope: MistakeScope) -> [SourcedMistake] {
        records.compactMap { record in
            let source = resolve(record)
            return scope.matches(source, tree: tree) ? SourcedMistake(record: record, source: source) : nil
        }
    }
}
