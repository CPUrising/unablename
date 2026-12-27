import Foundation
import SwiftData
import Testing
import UIKit
@testable import EnglishCoach

private struct StubRecognizer: TextRecognizing {
    let result: Result<String, Error>

    func recognizeText(in image: CGImage) async throws -> String {
        try result.get()
    }
}

private struct TestRecognitionError: Error {}

private final class StubLLMClient: LLMStreaming {
    let stream: AsyncThrowingStream<String, Error>

    init(stream: AsyncThrowingStream<String, Error>) {
        self.stream = stream
    }

    func streamExplanation(for questionText: String) -> AsyncThrowingStream<String, Error> {
        stream
    }
}

private final class ProviderBox {
    private var handlers: [() throws -> LLMStreaming]
    private(set) var callCount = 0

    init(handlers: [() throws -> LLMStreaming]) {
        self.handlers = handlers
    }

    func next() throws -> LLMStreaming {
        guard !handlers.isEmpty else {
            throw LLMError.network("没有更多预设响应")
        }
        callCount += 1
        let handler = handlers.removeFirst()
        return try handler()
    }
}

@MainActor
struct HomeworkExplainViewModelTests {
    private func makeImage() -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30))
        return renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
    }

    private func waitUntil(
        timeout: TimeInterval = 2,
        _ condition: @escaping () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    private func makeViewModel(
        recognition: Result<String, Error> = .success("She goes to school."),
        provider: @escaping () throws -> LLMStreaming
    ) -> HomeworkExplainViewModel {
        HomeworkExplainViewModel(
            textRecognizer: StubRecognizer(result: recognition),
            llmProvider: provider
        )
    }

    @Test("选图识别成功后进入编辑态")
    func recognizesTextIntoEditingState() async {
        let viewModel = makeViewModel { throw LLMError.missingConfiguration }

        viewModel.loadImage(makeImage())
        #expect(viewModel.phase == .recognizing)

        await waitUntil { viewModel.phase == .editing }
        #expect(viewModel.phase == .editing)
        #expect(viewModel.questionText == "She goes to school.")
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.canStartExplanation)
    }

    @Test("空草稿不创建题目")
    func emptyDraftDoesNotCreateEntry() throws {
        let viewModel = makeViewModel { throw LLMError.missingConfiguration }
        let db = try HomeworkLibrary.container(configuration: .init(isStoredInMemoryOnly: true))
        let library = HomeworkLibrary(folders: LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true)), provider: { db })
        let before = library.entries.count

        let key = viewModel.prepareAssignment(in: library)

        #expect(key == nil)
        #expect(viewModel.errorMessage?.contains("请先输入或确认识别到的题目文字") == true)
        #expect(library.entries.count == before)
    }

    @Test("新草稿讲解前保存并归类")
    func newDraftIsSavedBeforeExplanation() throws {
        let viewModel = makeViewModel { throw LLMError.missingConfiguration }
        viewModel.questionText = "I read books."
        let store = LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true))
        try store.update { try $0.create("Unit") }
        let folder = try #require(store.tree.folders.keys.first)
        let db = try HomeworkLibrary.container(configuration: .init(isStoredInMemoryOnly: true))
        let library = HomeworkLibrary(folders: store, provider: { db })
        viewModel.destination = .chosen(folder)

        let key = try #require(viewModel.prepareAssignment(in: library))
        let entryID = try #require(viewModel.entryID)

        #expect(key == .homework(entryID))
        #expect(library.entries.contains { $0.id == entryID && $0.question == "I read books." })
        #expect(store.tree.assignments[.homework(entryID)] == folder)
        #expect(viewModel.explanation.isEmpty)
    }

    @Test("已入库且未显式选目录时不重复提交")
    func existingEntryIsNotResubmitted() throws {
        let viewModel = makeViewModel { throw LLMError.missingConfiguration }
        let db = try HomeworkLibrary.container(configuration: .init(isStoredInMemoryOnly: true))
        let library = HomeworkLibrary(folders: LearningFolderStore(configuration: .init(isStoredInMemoryOnly: true)), provider: { db })
        let id = try #require(library.submit("I read books."))
        viewModel.open(try #require(library.entries.first { $0.id == id }))
        let submitted = try #require(library.entries.first { $0.id == id }).submitted
        let before = library.entries.count

        let key = try #require(viewModel.prepareAssignment(in: library))

        #expect(key == .homework(id))
        #expect(library.entries.count == before)
        #expect(library.entries.first { $0.id == id }?.submitted == submitted)
    }

    @Test("识别为空时提示且禁止开始讲解")
    func emptyRecognitionBlocksExplanation() async {
        let provider = ProviderBox(handlers: [{ throw LLMError.missingConfiguration }])
        let viewModel = makeViewModel(recognition: .success("   ")) { try provider.next() }

        viewModel.loadImage(makeImage())
        await waitUntil { viewModel.phase == .editing }

        #expect(viewModel.errorMessage?.contains("未识别到题目文字") == true)
        #expect(!viewModel.canStartExplanation)

        viewModel.startExplanation()
        #expect(provider.callCount == 0)
        #expect(viewModel.explanation.isEmpty)
    }

    @Test("识别失败时回到编辑态并提示")
    func recognitionFailureShowsError() async {
        let viewModel = makeViewModel(recognition: .failure(TestRecognitionError())) {
            throw LLMError.missingConfiguration
        }

        viewModel.loadImage(makeImage())
        await waitUntil { viewModel.phase == .editing }

        #expect(viewModel.questionText.isEmpty)
        #expect(viewModel.errorMessage?.contains("识别题目失败") == true)
        #expect(!viewModel.canStartExplanation)
    }

    @Test("流式讲解逐段追加并进入完成态")
    func streamsExplanation() async {
        let stream = AsyncThrowingStream<String, Error> { continuation in
            continuation.yield("题目大意：")
            continuation.yield("她去上学。")
            continuation.finish()
        }
        let viewModel = makeViewModel { StubLLMClient(stream: stream) }

        viewModel.loadImage(makeImage())
        await waitUntil { viewModel.phase == .editing }

        viewModel.startExplanation()
        #expect(viewModel.phase == .explaining)

        await waitUntil { viewModel.phase == .finished }
        #expect(viewModel.phase == .finished)
        #expect(viewModel.explanation == "题目大意：她去上学。")
        #expect(viewModel.errorMessage == nil)
    }

    @Test("停止生成后保留已生成内容且不再追加")
    func stopExplanationKeepsPartialContent() async {
        let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()
        let viewModel = makeViewModel { StubLLMClient(stream: stream) }

        viewModel.loadImage(makeImage())
        await waitUntil { viewModel.phase == .editing }

        viewModel.startExplanation()
        continuation.yield("第一段")
        await waitUntil { viewModel.explanation == "第一段" }

        viewModel.stopExplanation()
        #expect(viewModel.phase == .finished)
        #expect(viewModel.explanation == "第一段")

        continuation.yield("第二段")
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(viewModel.explanation == "第一段")
    }

    @Test("讲解失败后展示错误并可在重试后成功")
    func retriesAfterFailure() async {
        let provider = ProviderBox(handlers: [
            {
                let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()
                continuation.finish(throwing: LLMError.network("连接失败"))
                return StubLLMClient(stream: stream)
            },
            {
                let stream = AsyncThrowingStream<String, Error> { continuation in
                    continuation.yield("重试成功")
                    continuation.finish()
                }
                return StubLLMClient(stream: stream)
            },
        ])
        let viewModel = makeViewModel { try provider.next() }

        viewModel.loadImage(makeImage())
        await waitUntil { viewModel.phase == .editing }

        viewModel.startExplanation()
        await waitUntil { viewModel.phase == .finished && viewModel.errorMessage != nil }
        #expect(viewModel.explanation.isEmpty)
        #expect(viewModel.errorMessage?.contains("网络请求失败") == true)

        viewModel.startExplanation()
        await waitUntil { viewModel.phase == .finished && viewModel.errorMessage == nil }
        #expect(viewModel.explanation == "重试成功")
        #expect(viewModel.errorMessage == nil)
        #expect(provider.callCount == 2)
    }

    @Test("未配置密钥时提示配置且不产生讲解内容")
    func missingConfigurationShowsGuidance() async {
        let viewModel = makeViewModel { throw LLMError.missingConfiguration }

        viewModel.loadImage(makeImage())
        await waitUntil { viewModel.phase == .editing }

        viewModel.startExplanation()
        #expect(viewModel.phase == .editing)
        #expect(viewModel.explanation.isEmpty)
        #expect(viewModel.errorMessage?.contains("尚未配置大模型接口") == true)
    }

    @Test("离开页面会取消进行中的讲解并保留部分内容")
    func cancelAllKeepsPartialExplanation() async {
        let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()
        let viewModel = makeViewModel { StubLLMClient(stream: stream) }

        viewModel.loadImage(makeImage())
        await waitUntil { viewModel.phase == .editing }

        viewModel.startExplanation()
        continuation.yield("部分内容")
        await waitUntil { viewModel.explanation == "部分内容" }

        viewModel.cancelAll()
        #expect(viewModel.phase == .finished)
        #expect(viewModel.explanation == "部分内容")

        continuation.yield("不应追加")
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(viewModel.explanation == "部分内容")
    }

    @Test("生成讲解后可加入错题本并防重复")
    func savesToMistakeBookOnce() async {
        let stream = AsyncThrowingStream<String, Error> { continuation in
            continuation.yield("讲解内容")
            continuation.finish()
        }
        let saver = MockMistakeBookSaver()
        let viewModel = HomeworkExplainViewModel(
            textRecognizer: StubRecognizer(result: .success("She goes to school.")),
            llmProvider: { StubLLMClient(stream: stream) },
            mistakeBook: saver
        )

        viewModel.loadImage(makeImage())
        await waitUntil { viewModel.phase == .editing }
        #expect(!viewModel.canSaveToMistakeBook)

        viewModel.startExplanation()
        await waitUntil { viewModel.phase == .finished }

        #expect(viewModel.canSaveToMistakeBook)
        viewModel.saveToMistakeBook()
        #expect(viewModel.isSavedToMistakeBook)
        #expect(saver.savedHomework.count == 1)
        #expect(saver.savedHomework.first?.question == "She goes to school.")
        #expect(saver.savedHomework.first?.explanation == "讲解内容")

        viewModel.saveToMistakeBook()
        #expect(saver.savedHomework.count == 1)

        viewModel.startExplanation()
        #expect(!viewModel.isSavedToMistakeBook)
    }

    @Test("错题保存当前题图且不受读图开关影响")
    func savesQuestionImageRegardlessOfVisionOptIn() async throws {
        for includeImage in [false, true] {
            let saver = MockMistakeBookSaver()
            let spy = ImageRequestSpy()
            let viewModel = HomeworkExplainViewModel(
                textRecognizer: StubRecognizer(result: .success("She goes to school.")),
                llmProvider: { spy },
                mistakeBook: saver
            )
            viewModel.loadImage(makeImage())
            await waitUntil { viewModel.phase == .editing }
            viewModel.includeImage = includeImage
            viewModel.startExplanation()
            await waitUntil { viewModel.phase == .finished }

            viewModel.saveToMistakeBook()

            let data = try #require(saver.savedQuestionImageData)
            #expect(UIImage(data: data) != nil)
            #expect(viewModel.isSavedToMistakeBook)
            #expect(saver.savedHomework.count == 1)
        }
    }

    @Test("题图编码失败时不写入或标记成功")
    func invalidQuestionImageDoesNotSave() async {
        let saver = MockMistakeBookSaver()
        let viewModel = HomeworkExplainViewModel(
            llmProvider: {
                StubLLMClient(stream: AsyncThrowingStream { continuation in
                    continuation.yield("讲解内容")
                    continuation.finish()
                })
            },
            mistakeBook: saver
        )
        viewModel.questionText = "Question"
        viewModel.selectedImage = UIImage()
        viewModel.startExplanation()
        await waitUntil { viewModel.phase == .finished }

        viewModel.saveToMistakeBook()

        #expect(saver.savedHomework.isEmpty)
        #expect(saver.callCount == 0)
        #expect(!viewModel.isSavedToMistakeBook)
        #expect(viewModel.errorMessage?.contains("题目图片处理失败") == true)
    }

    @Test("加入错题本失败时提示且不标记已保存")
    func saveToMistakeBookFailureShowsError() async {
        let stream = AsyncThrowingStream<String, Error> { continuation in
            continuation.yield("讲解内容")
            continuation.finish()
        }
        let saver = MockMistakeBookSaver()
        saver.error = MistakeBookError.saveFailed
        let viewModel = HomeworkExplainViewModel(
            textRecognizer: StubRecognizer(result: .success("She goes to school.")),
            llmProvider: { StubLLMClient(stream: stream) },
            mistakeBook: saver
        )

        viewModel.loadImage(makeImage())
        await waitUntil { viewModel.phase == .editing }
        viewModel.startExplanation()
        await waitUntil { viewModel.phase == .finished }

        viewModel.saveToMistakeBook()
        #expect(!viewModel.isSavedToMistakeBook)
        #expect(viewModel.errorMessage?.contains("保存到错题本失败") == true)
        #expect(saver.savedHomework.isEmpty)

        saver.error = nil
        viewModel.saveToMistakeBook()
        #expect(viewModel.isSavedToMistakeBook)
        #expect(viewModel.errorMessage == nil)
        #expect(saver.savedHomework.count == 1)
    }
}

extension HomeworkExplainViewModelTests {
    @Test("改题后不能把旧解保存到新题")
    func editInvalidatesResult() async throws {
        let saver = MockMistakeBookSaver()
        let vm = HomeworkExplainViewModel(llmProvider: {
            StubLLMClient(stream: AsyncThrowingStream { stream in
                stream.yield("解 A")
                stream.finish()
            })
        }, mistakeBook: saver)
        vm.questionText = "A"
        vm.startExplanation()
        await waitUntil { vm.phase == .finished }
        try #require(vm.canSaveToMistakeBook)
        vm.questionText = "B"
        vm.saveToMistakeBook()
        #expect(saver.savedHomework.isEmpty)
        #expect(vm.explanation.isEmpty)
        #expect(!vm.canSaveToMistakeBook)
    }

    @Test("旧流结束不能中断同题重试或换图")
    func isolateOldStream() async throws {
        for replaceImage in [false, true] {
            let old = AsyncThrowingStream<String, Error>.makeStream()
            let new = AsyncThrowingStream<String, Error>.makeStream()
            let box = ProviderBox(handlers: [
                { StubLLMClient(stream: old.stream) }, { StubLLMClient(stream: new.stream) }
            ])
            let vm = makeViewModel { try box.next() }
            vm.questionText = "A"
            vm.startExplanation()
            old.continuation.yield("部分")
            await waitUntil { vm.explanation == "部分" }
            try #require(vm.explanation == "部分")
            vm.stopExplanation()
            #expect(vm.explanation == "部分")
            if replaceImage {
                vm.loadImage(makeImage())
            } else {
                vm.startExplanation()
                new.continuation.yield("新解")
            }
            old.continuation.yield("迟到")
            if replaceImage { old.continuation.finish() }
            else { old.continuation.finish(throwing: TestRecognitionError()) }
            await waitUntil { replaceImage ? vm.phase == .editing : vm.explanation == "新解" }
            #expect(vm.phase == (replaceImage ? .editing : .explaining))
            #expect(vm.explanation == (replaceImage ? "" : "新解"))
            #expect(vm.errorMessage == nil)
            new.continuation.finish()
        }
    }
}

extension HomeworkExplainViewModelTests {
    @Test("空白编辑保留结果，清空再改回不恢复，重新生成后只保存一次")
    func editAndRegenerate() async {
        let saver = MockMistakeBookSaver()
        let box = ProviderBox(handlers: ["解 A", "解 B"].map { text in
            { StubLLMClient(stream: AsyncThrowingStream { stream in
                stream.yield(text)
                stream.finish()
            }) }
        })
        let vm = HomeworkExplainViewModel(llmProvider: { try box.next() }, mistakeBook: saver)
        vm.questionText = "A"
        vm.startExplanation()
        await waitUntil { vm.phase == .finished }
        vm.saveToMistakeBook()
        vm.questionText = " A\n"
        #expect(vm.isSavedToMistakeBook && vm.hasCurrentExplanation)
        vm.questionText = ""
        #expect(!vm.isSavedToMistakeBook && !vm.canStartExplanation && vm.needsNewExplanation)
        vm.questionText = "A"
        vm.speakExplanation()
        #expect(!vm.speaker.isSpeaking && vm.explanation.isEmpty)
        vm.questionText = "B"
        #expect(box.callCount == 1 && vm.canStartExplanation)
        vm.startExplanation()
        await waitUntil { vm.phase == .finished }
        #expect(!vm.needsNewExplanation)
        vm.saveToMistakeBook()
        vm.saveToMistakeBook()
        #expect(saver.savedHomework.map(\.question) == ["A", "B"])
        #expect(saver.savedHomework.map(\.explanation) == ["解 A", "解 B"])
    }
}

extension HomeworkExplainViewModelTests {
    @Test func unavailableLibraryStillExplains() async {
        let library = HomeworkLibrary(provider: { throw TestRecognitionError() })
        let vm = makeViewModel {
            StubLLMClient(stream: AsyncThrowingStream { stream in
                stream.yield("本次讲解")
                stream.finish()
            })
        }
        vm.questionText = "Hello"
        vm.startExplanation(in: library)
        await waitUntil { vm.phase == .finished }
        #expect(vm.saveWarning != nil)
        #expect(vm.explanation == "本次讲解")
    }
}

extension HomeworkExplainViewModelTests {
    @Test func firstOpenUsesOCRThenReusesConfirmedQuestion() async throws {
        let entry = HomeworkEntry(question: "一般现在时填空", sampleID: "sample-01")
        let vm = makeViewModel { throw LLMError.missingConfiguration }
        vm.open(entry)
        await waitUntil { vm.phase == .editing }
        #expect(vm.questionText == "She goes to school.")
        #expect(vm.selectedImage != nil)
        let stored = HomeworkEntry(question: "Confirmed text")
        vm.open(stored)
        #expect(vm.questionText == stored.question && vm.selectedImage == nil)
    }
}

extension HomeworkExplainViewModelTests {
    @Test func editCategoryBeforeSubmission() async throws {
        let library = HomeworkLibrary(provider: {
            try HomeworkLibrary.container(configuration: .init(isStoredInMemoryOnly: true))
        })
        let vm = makeViewModel(recognition: .success("Fill in the blank.")) { throw LLMError.missingConfiguration }
        _ = try #require(library.submit("She ___ there."))
        let entry = try #require(library.entries.first)
        vm.open(entry)
        await waitUntil { vm.phase == .editing }
        #expect(vm.displayedKind == .fill)
        vm.chooseKind(.choice)
        vm.questionText = "Translate into English."
        #expect(vm.displayedKind == .choice)
        vm.cancelAll()
        #expect(entry.manualKind == nil)
        vm.loadImage(makeImage())
        await waitUntil { vm.phase == .editing }
        #expect(vm.manualKind == nil && vm.displayedKind == .fill)
        vm.chooseKind(.other)
        vm.chooseKind(nil)
        vm.questionText = "What?"
        #expect(vm.displayedKind == .unknown)
        vm.startExplanation(in: library)
        #expect(library.entries.first?.kind == .unknown)
        #expect(vm.errorMessage == LLMError.missingConfiguration.errorDescription)
        vm.chooseKind(.reading)
        vm.startExplanation(in: library)
        #expect(library.entries.first?.manualKind == .reading)
        #expect(library.entries.count == 2)
    }
}

extension HomeworkExplainViewModelTests {
    @Test("讲题仅完整成功才计数，部分失败与取消不计数")
    func learningCounts() async {
        let history = LearningHistory(samples: CustomSampleStore(), configuration: .init(isStoredInMemoryOnly: true))
        for index in 0...2 {
            let stream = AsyncThrowingStream<String, Error> { continuation in
                continuation.yield("讲解")
                if index == 0 { continuation.finish() }
                if index == 1 { continuation.finish(throwing: TestRecognitionError()) }
            }
            let vm = HomeworkExplainViewModel(textRecognizer: StubRecognizer(result: .success("Hello")),
                llmProvider: { StubLLMClient(stream: stream) }, history: history)
            vm.loadImage(makeImage())
            await waitUntil { vm.phase == .editing }
            vm.startExplanation()
            if index == 2 {
                await waitUntil { !vm.explanation.isEmpty }
                vm.stopExplanation()
            }
            await waitUntil { vm.phase == .finished }
            #expect(history.report.homeworkCount == 1)
        }
    }
}

private final class ImageRequestSpy: LLMStreaming, LLMChatStreaming {
    var sent: [LLMMessage] = []
    func streamChat(messages: [LLMMessage]) -> AsyncThrowingStream<String, Error> {
        sent = messages
        return AsyncThrowingStream { continuation in
            continuation.yield("讲解结果")
            continuation.finish()
        }
    }
}

extension HomeworkExplainViewModelTests {
    @Test("读图需主动开启，切换后旧结果失效，文字请求不含图片")
    func optInImageRequest() async throws {
        let spy = ImageRequestSpy()
        let vm = HomeworkExplainViewModel(textRecognizer: StubRecognizer(result: .success("OCR")),
                                         llmProvider: { spy })
        vm.loadImage(makeImage())
        await waitUntil { vm.phase == .editing }
        #expect(!vm.includeImage && spy.sent.isEmpty)
        vm.questionText = "Look and choose."
        vm.includeImage = true
        vm.startExplanation()
        await waitUntil { vm.phase == .finished }
        let data = try #require(spy.sent.last?.jpeg)
        #expect(UIImage(data: data) != nil)
        #expect(vm.hasCurrentExplanation)
        let config = LLMConfiguration(baseURL: URL(string: "https://example.com/v1")!, model: "test", apiKey: "test")
        let body = try #require(OpenAICompatibleLLMClient.makeRequest(configuration: config, messages: spy.sent)?.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try #require(json["messages"] as? [[String: Any]])
        let parts = try #require(messages.last?["content"] as? [[String: Any]])
        #expect((parts.first?["text"] as? String)?.contains("Look and choose.") == true)
        #expect(parts.last?["type"] as? String == "image_url")
        let image = try #require(parts.last?["image_url"] as? [String: String])
        #expect(image["url"] == "data:image/jpeg;base64," + data.base64EncodedString())
        vm.includeImage = false
        #expect(!vm.hasCurrentExplanation && vm.explanation.isEmpty)
        vm.startExplanation()
        await waitUntil { vm.phase == .finished }
        #expect(spy.sent.allSatisfy { $0.jpeg == nil })
    }
}

extension HomeworkExplainViewModelTests {
    @Test("本地写入失败只重试保存，停止和失败保留旧讲解")
    func localVersionRetryAndInterruption() async throws {
        let db = try HomeworkLibraryTests().memory()
        var saves = 0
        let library = HomeworkLibrary(provider: { db }, commit: {
            saves += 1
            if saves == 2 { throw TestRecognitionError() }
            try $0.save()
        })
        let stopped = AsyncThrowingStream<String, Error>.makeStream()
        let box = ProviderBox(handlers: [
            { StubLLMClient(stream: AsyncThrowingStream { $0.yield("完整"); $0.finish() }) },
            { StubLLMClient(stream: stopped.stream) },
            { StubLLMClient(stream: AsyncThrowingStream { $0.yield("断开"); $0.finish(throwing: TestRecognitionError()) }) }
        ])
        let vm = makeViewModel { try box.next() }
        vm.questionText = "Test"
        vm.startExplanation(in: library)
        await waitUntil { vm.phase == .finished }
        #expect(vm.pendingVersion != nil && vm.versions.isEmpty)
        vm.retryVersion(in: library)
        #expect(vm.pendingVersion == nil && box.callCount == 1)
        vm.startExplanation(in: library)
        stopped.continuation.yield("部分")
        await waitUntil { vm.explanation == "部分" }
        vm.stopExplanation()
        stopped.continuation.finish()
        vm.startExplanation(in: library)
        await waitUntil { vm.phase == .finished }
        #expect(vm.errorMessage != nil)
        #expect(vm.versions.map(\.text) == ["完整"])
        #expect(try library.entries.first?.versions().count == 1)
    }
}

extension HomeworkExplainViewModelTests {
    @Test("离线回看不重新请求、不重复统计，改题后仅保留旧快照")
    func offlineVersions() async throws {
        let db = try HomeworkLibraryTests().memory()
        let library = HomeworkLibrary(provider: { db })
        let history = LearningHistory(samples: CustomSampleStore(), configuration: .init(isStoredInMemoryOnly: true))
        let box = ProviderBox(handlers: ["第一次", "第二次"].map { text in
            { StubLLMClient(stream: AsyncThrowingStream { $0.yield(text); $0.finish() }) }
        })
        let vm = HomeworkExplainViewModel(llmProvider: { try box.next() }, history: history)
        vm.questionText = "Test"
        for _ in 1...2 {
            vm.startExplanation(in: library)
            await waitUntil { vm.phase == .finished }
        }
        let row = try #require(library.entries.first)
        let date = row.submitted
        let offline = HomeworkExplainViewModel(llmProvider: { try box.next() }, history: history)
        offline.open(row)
        #expect(offline.lastVersion?.text == "第二次")
        #expect(offline.versions.map(\.text) == ["第二次", "第一次"])
        #expect(history.report.homeworkCount == 2 && box.callCount == 2 && row.submitted == date)
        offline.questionText = "Another"
        #expect(offline.lastVersion == nil && !offline.hasCurrentExplanation)
        #expect(offline.versions.first?.question == "Test")
    }
}

extension HomeworkExplainViewModelTests {
    @Test("照片讲解可离线回看，补选原图不自动上传，删除题目保留独立收藏")
    func reopenPhotoVersion() async throws {
        let db = try HomeworkLibraryTests().memory()
        let library = HomeworkLibrary(provider: { db })
        let spy = ImageRequestSpy()
        let saver = MockMistakeBookSaver()
        let vm = HomeworkExplainViewModel(textRecognizer: StubRecognizer(result: .success("Look")),
                                         llmProvider: { spy }, mistakeBook: saver)
        vm.loadImage(makeImage())
        await waitUntil { vm.phase == .editing }
        vm.includeImage = true
        vm.startExplanation(in: library)
        await waitUntil { vm.phase == .finished }
        vm.saveToMistakeBook()
        let entry = try #require(library.entries.first)
        let id = entry.id
        #expect(saver.savedEntryID == id)
        #expect(entry.worksheetImage == nil)
        spy.sent = []
        vm.open(entry)
        #expect(vm.lastVersion?.usedImage == true && vm.needsOriginalImage)
        #expect(vm.generationTitle == "仅按文字重新生成")
        vm.reattachOriginal(makeImage())
        #expect(vm.includeImage && !vm.needsOriginalImage && spy.sent.isEmpty)
        #expect(vm.questionText == "Look" && vm.explanation.isEmpty)
        vm.startExplanation(in: library)
        await waitUntil { vm.phase == .finished }
        #expect(vm.versions.count == 2 && library.entries.first?.id == id)
        vm.loadImage(makeImage())
        #expect(vm.versions.isEmpty && vm.lastVersion == nil && !vm.speaker.isSpeaking)
        vm.cancelAll()
        library.delete(id: id)
        #expect(saver.savedHomework.count == 1 && saver.savedHomework.first?.question == "Look")
    }
}

extension HomeworkExplainViewModelTests {
    @Test("拆图错题各自保存小题图片并在源题删除后保留")
    func splitQuestionImagesSurviveReopenAndSourceDeletion() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let configuration = ModelConfiguration(url: root.appendingPathComponent("Mistakes.store"), cloudKitDatabase: .none)
        func openStore() -> MistakeBookStore {
            MistakeBookStore(containerProvider: {
                try ModelContainer(for: MistakeRecord.self, ReviewItem.self, configurations: configuration)
            })
        }
        func imageData(size: CGSize, color: UIColor) throws -> Data {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                color.setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
            return try #require(image.jpegData(compressionQuality: 0.9))
        }

        let library = HomeworkLibrary(provider: { try HomeworkLibraryTests().memory() })
        try library.saveWorksheet([
            WorksheetItem(text: "First crop", kind: nil, data: imageData(size: CGSize(width: 40, height: 20), color: .red)),
            WorksheetItem(text: "Second crop", kind: nil, data: imageData(size: CGSize(width: 60, height: 30), color: .blue)),
        ], destination: nil)
        let entries = Array(library.entries.prefix(2))
        let store = openStore()

        for entry in entries {
            let viewModel = HomeworkExplainViewModel(llmProvider: {
                StubLLMClient(stream: AsyncThrowingStream { continuation in
                    continuation.yield("讲解内容")
                    continuation.finish()
                })
            }, mistakeBook: store)
            viewModel.open(entry)
            viewModel.startExplanation()
            await waitUntil { viewModel.phase == .finished }
            viewModel.saveToMistakeBook()
            #expect(viewModel.isSavedToMistakeBook)
        }
        for entry in entries {
            #expect(library.delete(id: entry.id))
        }

        let reopened = openStore()
        #expect(reopened.records.count == 2)
        for (question, expectedSize) in [
            ("First crop", CGSize(width: 40, height: 20)),
            ("Second crop", CGSize(width: 60, height: 30)),
        ] {
            let data = try #require(reopened.records.first { $0.questionText == question }?.questionImageData)
            let image = try #require(UIImage(data: data))
            #expect(image.size == expectedSize)
        }
    }
}
