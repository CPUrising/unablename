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
