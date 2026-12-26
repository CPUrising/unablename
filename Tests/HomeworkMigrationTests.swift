import Foundation
import SwiftData
import Testing
@testable import EnglishCoach

// 与 UI-04 的磁盘模型一致，保留旧字段以验证 SwiftData 迁移。
private enum LegacyLibrary {
    @Model final class HomeworkEntry {
        @Attribute(.unique) var id: UUID
        var question: String
        var sampleID: String?
        var submitted: Date
        init(id: UUID, question: String, submitted: Date) {
            self.id = id
            self.question = question
            self.submitted = submitted
        }
    }
}

extension HomeworkLibraryTests {
    @Test func upgradeWithoutReseeding() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("legacy.store")
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1700000000)
        do {
            let db = try ModelContainer(for: LegacyLibrary.HomeworkEntry.self, HomeworkInitialization.self,
                                        configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            let context = ModelContext(db)
            context.insert(HomeworkInitialization())
            context.insert(LegacyLibrary.HomeworkEntry(id: id, question: "Fill in the blank", submitted: date))
            try context.save()
        }
        let library = HomeworkLibrary(provider: {
            try HomeworkLibrary.container(configuration: ModelConfiguration(url: url, cloudKitDatabase: .none))
        })
        #expect(library.warning == nil)
        #expect(library.entries.map(\.id) == [id])
        let entry = try #require(library.entries.first)
        #expect(entry.question == "Fill in the blank" && entry.submitted == date)
        #expect(try entry.versions().isEmpty)
        #expect(entry.kind == .fill && entry.manualKind == nil)
    }
}
