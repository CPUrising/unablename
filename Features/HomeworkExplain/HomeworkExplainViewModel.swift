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

    private let textRecognizer: TextRecognizing
    private let llmProvider: () throws -> LLMStreaming
    private var recognizeTask: Task<Void, Never>?
    private var explainTask: Task<Void, Never>?

    init(
        textRecognizer: TextRecognizing = VisionTextRecognizer(),
        llmProvider: @escaping () throws -> LLMStreaming = {
            let configuration = try LLMConfiguration.loadFromBundle()
            return OpenAICompatibleLLMClient(configuration: configuration)
        }
    ) {
        self.textRecognizer = textRecognizer
        self.llmProvider = llmProvider
    }

    var trimmedQuestionText: String {
        questionText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canStartExplanation: Bool {
        (phase == .editing || phase == .finished) && !trimmedQuestionText.isEmpty
    }

    func loadImage(_ image: UIImage) {
        recognizeTask?.cancel()
        explainTask?.cancel()
        speaker.stop()

        selectedImage = image
        questionText = ""
        explanation = ""
        errorMessage = nil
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
