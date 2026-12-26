import Observation
import UIKit

@MainActor
@Observable
final class HomeworkExplainViewModel {
    enum Phase: Equatable {
        case idle
        case recognizing
        case editing
        case explaining
        case finished
    }

    var phase: Phase = .idle
    var selectedImage: UIImage?
    var questionText: String = ""
    var explanation: String = ""
    var errorMessage: String?

    let speaker = ExplanationSpeaker()
    private(set) var isSavedToMistakeBook = false

    private let textRecognizer: TextRecognizing
    private let llmProvider: () throws -> LLMStreaming
    private let mistakeBook: (any MistakeBookSaving)?
    private var recognizeTask: Task<Void, Never>?
    private var explainTask: Task<Void, Never>?

    init(
        textRecognizer: TextRecognizing = VisionTextRecognizer(),
        llmProvider: @escaping () throws -> LLMStreaming = {
            let configuration = try LLMConfiguration.loadFromBundle()
            return OpenAICompatibleLLMClient(configuration: configuration)
        },
        mistakeBook: (any MistakeBookSaving)? = nil
    ) {
        self.textRecognizer = textRecognizer
        self.llmProvider = llmProvider
        self.mistakeBook = mistakeBook
    }

    var trimmedQuestionText: String {
        questionText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canStartExplanation: Bool {
        (phase == .editing || phase == .finished) && !trimmedQuestionText.isEmpty
    }

    var canSaveToMistakeBook: Bool {
        guard mistakeBook != nil, phase == .finished, !trimmedQuestionText.isEmpty else { return false }
        return !explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func loadImage(_ image: UIImage) {
        recognizeTask?.cancel()
        explainTask?.cancel()
        speaker.stop()

        selectedImage = image
        questionText = ""
        explanation = ""
        errorMessage = nil
        isSavedToMistakeBook = false
        phase = .recognizing

        recognizeTask = Task { [weak self] in
            guard let self else { return }

            let prepared = await Task.detached(priority: .userInitiated) {
                ImagePreprocessor.prepare(image)
            }.value
            guard !Task.isCancelled else { return }

            guard let prepared else {
                self.phase = .editing
                self.errorMessage = "图片处理失败，请重新选择图片或手动输入题目。"
                return
            }

            do {
                let text = try await self.textRecognizer.recognizeText(in: prepared)
                guard !Task.isCancelled else { return }
                self.questionText = text
                self.phase = .editing
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.errorMessage = "未识别到题目文字，请重新拍照或手动输入题目。"
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self.questionText = ""
                self.phase = .editing
                self.errorMessage = "识别题目失败，请重试或手动输入题目。"
            }
        }
    }

    func startExplanation() {
        let trimmed = trimmedQuestionText
        guard !trimmed.isEmpty else {
            errorMessage = "请先输入或确认题目文本。"
            return
        }
        guard phase != .explaining, phase != .recognizing else { return }

        let client: LLMStreaming
        do {
            client = try llmProvider()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "尚未配置大模型接口，请先完成配置。"
            return
        }

        explainTask?.cancel()
        speaker.stop()
        explanation = ""
        errorMessage = nil
        isSavedToMistakeBook = false
        phase = .explaining

        explainTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await chunk in client.streamExplanation(for: trimmed) {
                    guard !Task.isCancelled else { break }
                    self.explanation += chunk
                }
                self.phase = .finished
            } catch is CancellationError {
                self.phase = .finished
            } catch {
                self.phase = .finished
                if !Task.isCancelled {
                    self.errorMessage = (error as? LocalizedError)?.errorDescription ?? "讲解生成失败，请稍后重试。"
                }
            }
        }
    }

    func stopExplanation() {
        explainTask?.cancel()
        if phase == .explaining {
            phase = .finished
        }
    }

    func speakExplanation() {
        let text = explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        speaker.speak(text)
    }

    func stopSpeaking() {
        speaker.stop()
    }

    /// 把当前题目与讲解加入错题本；成功后再点击不会重复保存
    func saveToMistakeBook() {
        let question = trimmedQuestionText
        let explanationText = explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isSavedToMistakeBook,
              let mistakeBook,
              phase == .finished,
              !question.isEmpty,
              !explanationText.isEmpty else {
            return
        }
        do {
            try mistakeBook.saveHomeworkResult(question: question, explanation: explanationText)
            isSavedToMistakeBook = true
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "保存到错题本失败，请重试。"
        }
    }

    func cancelAll() {
        recognizeTask?.cancel()
        explainTask?.cancel()
        speaker.stop()
        if phase == .explaining {
            phase = .finished
        } else if phase == .recognizing {
            phase = .editing
            errorMessage = "识别已取消，请重新选择图片或手动输入题目。"
        }
    }
}
