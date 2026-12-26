import Foundation
import Observation
import SwiftData

/// 独立目录索引，只保存路径关系与稳定资料标识。
@Model
final class FolderIndex {
    @Attribute(.unique) var key: String
    var payload: Data

    init(payload: Data) {
        key = "materials"
        self.payload = payload
    }
}

@MainActor @Observable
final class LearningFolderStore {
    private(set) var tree = FolderTree()
    private(set) var warning: String?
    private let container: ModelContainer?
    private let commit: (ModelContext) throws -> Void
    var available: Bool { container != nil }

    init(configuration: ModelConfiguration = .init("LearningFolders", cloudKitDatabase: .none),
         commit: @escaping (ModelContext) throws -> Void = { try $0.save() }) {
        self.commit = commit
        do {
            let db = try ModelContainer(for: FolderIndex.self, configurations: configuration)
            let context = ModelContext(db)
            if let row = try context.fetch(FetchDescriptor<FolderIndex>()).first {
                tree = try JSONDecoder().decode(FolderTree.self, from: row.payload)
            }
            container = db
        } catch {
            container = nil
            warning = FolderIssue.unavailable.rawValue
        }
    }

    /// 先改副本，写入成功后两个入口才同时显示新状态。
    func update(_ change: (inout FolderTree) throws -> Void) throws {
        guard let container else { throw FolderIssue.unavailable }
        var next = tree
        try change(&next)
        guard next != tree else { return }
        let context = ModelContext(container)
        context.autosaveEnabled = false
        do {
            let data = try JSONEncoder().encode(next)
            if let row = try context.fetch(FetchDescriptor<FolderIndex>()).first {
                row.payload = data
            } else {
                context.insert(FolderIndex(payload: data))
            }
            try commit(context)
            tree = next
        } catch {
            context.rollback()
            throw FolderIssue.save
        }
    }
}

extension LearningFolderStore {
    func synchronize(_ change: (inout FolderTree) -> Void) {
        guard available else { return }
        do {
            try update(change)
        } catch {
            warning = "资料已更新，但文件夹归属同步失败，请重新打开应用并核对归属。"
        }
    }

    func reconcileAudio(_ samples: CustomSampleStore) {
        guard samples.storageWarning == nil else { return }
        // 使用索引中的全部记录，不因文件暂时不可用而丢失归属。
        let valid = Set(samples.records.map { SpeakingSample.customKey($0.id) })
        synchronize { $0.reconcile(customAudio: valid) }
    }
}
