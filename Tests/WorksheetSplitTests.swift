import Testing
import UIKit
@testable import EnglishCoach

struct WorksheetSplitTests {
    func line(_ text: String, _ top: CGFloat) -> WorksheetLine {
        WorksheetLine(text, visionBox: CGRect(x: 0.1, y: 0.95 - top, width: 0.4, height: 0.05))
    }

    @Test func orientationAndBounds() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 40))
        let raw = try #require(renderer.image { _ in }.cgImage)
        let rotated = UIImage(cgImage: raw, scale: 1, orientation: .right)
        let image = try #require(ImagePreprocessor.prepare(rotated))
        let page = WorksheetPage(image: image, lines: [])
        #expect(image.height == image.width * 2)
        #expect(abs(line("top", 0.1).rect.minY - 0.1) < 0.001)
        #expect(page.crop(CGRect(x: 0, y: 0, width: 1, height: 0.5))?.height == image.width)
        #expect(!WorksheetLine.singleColumn([line("1. a", 0.1), line("2. b", 0.1)]))
        #expect(!WorksheetLine.singleColumn([]))
    }
}

extension WorksheetSplitTests {
    func parts(_ rows: [String], edit: String? = nil) -> [WorksheetPart] {
        let lines = rows.enumerated().map { line($0.element, CGFloat($0.offset + 1) / 10) }
        return WorksheetPart.suggest(lines, text: edit ?? rows.joined(separator: "\n"), kind: nil)
    }

    @Test func grouping() {
        let rows = ["1. Hello", "2. Bye", "3. Read the passage", "Tom is ten.", "1. How old?", "2. Who?"]
        let result = parts(rows)
        #expect(result.count == 3)
        #expect(result.last?.text.hasSuffix("2. Who?") == true)
        #expect(result.map(\.text).joined(separator: "\n") == rows.joined(separator: "\n"))
        #expect(parts(rows, edit: "改过的文字").map(\.text) == ["改过的文字"])
        #expect(parts(["Word bank", "1. a", "2. b"]).count == 1)
        #expect(parts(["一、选词", "1. A", "2. B", "二、阅读", "1. A"]).count == 2)
        #expect(parts(["Hello", "World"]).count == 1)
    }
}

extension WorksheetSplitTests {
    @Test func editCopy() {
        let original = parts(["Header", "Body"])
        var copy = original
        copy.dividePart(0)
        copy[0].selected = false
        copy[1].kind = .reading
        #expect(copy.filter(\.selected).map(\.kind) == [.reading])
        #expect(copy[0].box.maxY == copy[1].box.minY)
        copy.mergePart(0)
        #expect(copy.first?.text == original.first?.text)
        #expect(copy.first?.box == original.first?.box)
        #expect(original.count == 1 && original.first?.kind == nil)
    }
}

extension WorksheetSplitTests {
    @Test func regionMapping() throws {
        let container = CGSize(width: 200, height: 300)
        let imageRect = WorksheetRegionMapper.imageRect(container: container, imageSize: CGSize(width: 100, height: 100))
        #expect(imageRect == CGRect(x: 0, y: 50, width: 200, height: 200))

        let box = WorksheetRegionMapper.normalizedBox(
            from: CGRect(x: 50, y: 100, width: 100, height: 80),
            in: imageRect
        )
        #expect(abs(box.origin.x - 0.25) < 0.001)
        #expect(abs(box.origin.y - 0.25) < 0.001)
        #expect(abs(box.width - 0.5) < 0.001)
        #expect(abs(box.height - 0.4) < 0.001)
        let viewRect = WorksheetRegionMapper.viewRect(for: box, in: imageRect)
        #expect(viewRect == CGRect(x: 50, y: 100, width: 100, height: 80))

        let clipped = WorksheetRegionMapper.normalizedBox(
            from: CGRect(x: -30, y: 40, width: 20, height: 10),
            in: imageRect
        )
        #expect(clipped == .zero)
        let tiny = WorksheetRegionMapper.normalizedBox(
            from: CGRect(x: 100, y: 100, width: 0.1, height: 0.1),
            in: imageRect
        )
        #expect(tiny.width >= WorksheetRegionMapper.minimumSide && tiny.height >= WorksheetRegionMapper.minimumSide)
    }

    @Test func textFromRegion() {
        let rows = ["1. Hello", "2. Bye", "3. Read the passage", "Tom is ten."]
        let lines = rows.enumerated().map { line($0.element, CGFloat($0.offset + 1) / 10) }
        let box = CGRect(x: 0, y: 0, width: 1, height: 0.25)
        #expect(WorksheetRegionMapper.text(in: box, lines: lines) == "1. Hello\n2. Bye")
        #expect(WorksheetRegionMapper.text(in: CGRect(x: 0.9, y: 0.9, width: 0.05, height: 0.05), lines: lines).isEmpty)
    }
}

extension HomeworkLibraryTests {
    @Test func batchRecovery() async throws {
        let db = try memory()
        let folders = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        try folders.update { _ = try $0.create("Unit 1") }
        let folder = try #require(folders.tree.folders.keys.first)
        var fail = true
        let library = HomeworkLibrary(folders: folders, provider: { db }) { context in
            if fail { throw FolderIssue.save }
            try context.save()
        }
        let initial = library.entries.count
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        }
        let page = WorksheetPage(image: try #require(image.cgImage), lines: [])
        var parts = WorksheetSplitTests().parts(["1. Test", "2. Next", "3. Skip"])
        parts[2].selected = false
        parts[0].kind = .translation
        let batch = try await page.prepareBatch(parts)
        #expect(batch.count == 2)
        #expect(throws: FolderIssue.self) { try library.saveWorksheet(batch, destination: UUID()) }
        #expect(throws: CocoaError.self) { try library.saveWorksheet(batch, destination: folder) }
        #expect(library.entries.count == initial && folders.tree.assignments.isEmpty)
        fail = false
        try library.saveWorksheet(batch, destination: folder)
        try library.saveWorksheet(batch, destination: folder)
        #expect(library.entries.count == initial + 2 && folders.tree.assignments.count == 2)
        let first = library.entries[0]
        #expect(first.kind == .translation)
        let vm = HomeworkExplainViewModel()
        vm.open(first)
        #expect(!vm.includeImage && vm.selectedImage != nil && vm.phase == .editing)
        let version = ExplanationVersion(id: UUID(), completedAt: .now, question: first.question,
                                         usedImage: true, text: "test")
        #expect(library.saveVersion(version, for: first.id))
        let reopened = HomeworkLibrary(provider: { db })
        #expect(try reopened.entries[0].versions().count == 1)
        #expect(try reopened.entries[1].versions().isEmpty)
    }
}
