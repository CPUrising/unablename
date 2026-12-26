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
    private var entryID: UUID?
    private var priorManualKind: HomeworkKind?
    private var choice: HomeworkLibrary.Choice = .unchanged

    var manualKind: HomeworkKind? {
        switch choice {
        case .unchanged: priorManualKind
        case .manual(let value): value
        case .automatic: nil
        }
    }

    var displayedKind: HomeworkKind { manualKind ?? HomeworkKind.suggest(questionText) }

    func chooseKind(_ kind: HomeworkKind?) {
        choice = kind.map(HomeworkLibrary.Choice.manual) ?? .automatic
    }

    private(set) var saveWarning: String?
    var questionText: String = "" {
        didSet {
            guard let explainedQuestion, trimmedQuestionText != explainedQuestion else { return }
            resetExplanation()
            phase = .editing
            needsNewExplanation = true
        }
    }
    private(set) var explanation = ""
    private(set) var needsNewExplanation = false
    private var explainedQuestion: String?
    private var requestID: UUID?
    var errorMessage: String?

    let speaker = ExplanationSpeaker()
    private(set) var isSavedToMistakeBook = false

    private let textRecognizer: TextRecognizing
    private let llmProvider: () throws -> LLMStreaming
    private let history: LearningHistory?
    private(set) var pendingHistoryID: UUID?
    private let mistakeBook: (any MistakeBookSaving)?
    private var recognizeTask: Task<Void, Never>?
    private var explainTask: Task<Void, Never>?

    init(
        textRecognizer: TextRecognizing = VisionTextRecognizer(),
        llmProvider: @escaping () throws -> LLMStreaming = {
            let configuration = try LLMConfiguration.loadFromBundle()
            return OpenAICompatibleLLMClient(configuration: configuration)
        },
        mistakeBook: (any MistakeBookSaving)? = nil,
        history: LearningHistory? = nil
    ) {
        self.textRecognizer = textRecognizer
        self.llmProvider = llmProvider
        self.mistakeBook = mistakeBook
        self.history = history
    }

    var trimmedQuestionText: String {
        questionText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canStartExplanation: Bool {
        (phase == .editing || phase == .finished) && !trimmedQuestionText.isEmpty
    }

    var hasCurrentExplanation: Bool {
        explainedQuestion == trimmedQuestionText && !explanation.isEmpty
    }

    var canSaveToMistakeBook: Bool {
        mistakeBook != nil && phase == .finished && hasCurrentExplanation
            && !explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func cancelRequest() {
        requestID = nil
        explainTask?.cancel()
        explainTask = nil
    }

    private func resetExplanation() {
        pendingHistoryID = nil
        cancelRequest()
        speaker.stop()
        explainedQuestion = nil
        explanation = ""
        needsNewExplanation = false
        errorMessage = nil
        isSavedToMistakeBook = false
    }

    func open(_ entry: HomeworkEntry) {
        if let sampleID = entry.sampleID,
           let sample = HomeworkSamples.all.first(where: { $0.id == sampleID }),
           let image = HomeworkSamples.image(for: sample) {
            loadImage(image, entryID: entry.id)
            priorManualKind = entry.manualKind
            return
        }
        recognizeTask?.cancel()
        resetExplanation()
        entryID = entry.id
        priorManualKind = entry.manualKind
        choice = .unchanged
        saveWarning = nil
        selectedImage = nil
        questionText = entry.sampleID == nil ? entry.question : ""
        phase = .editing
        if entry.sampleID != nil { errorMessage = "图片无法打开，请手动输入题目。" }
    }

    func loadImage(_ image: UIImage, entryID: UUID? = nil) {
        self.entryID = entryID
        priorManualKind = nil
        choice = .unchanged
        saveWarning = nil
        recognizeTask?.cancel()
        resetExplanation()
        selectedImage = image
        questionText = ""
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

    func startExplanation(in library: HomeworkLibrary? = nil) {
        let trimmed = trimmedQuestionText
        guard !trimmed.isEmpty else {
            errorMessage = "请先输入或确认题目文本。"
            return
        }
        guard phase != .explaining, phase != .recognizing else { return }

        if let library {
            if let savedID = library.submit(trimmed, editing: entryID, choice: choice) {
                entryID = savedID
                priorManualKind = library.entries.first { $0.id == savedID }?.manualKind
                choice = .unchanged
                saveWarning = nil
            } else {
                saveWarning = "题目未保存到本机，本次仍可讲解。"
            }
        }

        let client: LLMStreaming
        do {
            client = try llmProvider()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "尚未配置大模型接口，请先完成配置。"
            return
        }

        resetExplanation()
        explainedQuestion = trimmed
        let id = UUID()
        requestID = id
        phase = .explaining

        explainTask = Task { [weak self] in
            guard let self, self.requestID == id else { return }
            defer {
                if self.requestID == id {
                    self.requestID = nil
                    self.phase = .finished
                }
            }
            do {
                for try await chunk in client.streamExplanation(for: trimmed) {
                    guard self.requestID == id else { return }
                    self.explanation += chunk
                }
                guard self.requestID == id, !Task.isCancelled,
                      !self.explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                self.pendingHistoryID = id
                self.retryHistory()
            } catch is CancellationError {
                return
            } catch {
                guard self.requestID == id else { return }
                self.errorMessage = (error as? LocalizedError)?.errorDescription ?? "讲解生成失败，请稍后重试。"
            }
        }
    }

    func retryHistory() {
        guard let id = pendingHistoryID else { return }
        do {
            try history?.recordHomework(id: id)
            pendingHistoryID = nil
        } catch {
            // 保留请求标识，界面可重试，无需重新请求讲解。
        }
    }

    func stopExplanation() {
        cancelRequest()
        if phase == .explaining {
            phase = .finished
        }
    }

    func speakExplanation() {
        guard phase == .finished, hasCurrentExplanation else { return }
        let text = explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        speaker.speak(text)
    }

    func stopSpeaking() {
        speaker.stop()
    }

    /// 把当前题目与讲解加入错题本；成功后再点击不会重复保存
    func saveToMistakeBook() {
        guard canSaveToMistakeBook, !isSavedToMistakeBook,
              let mistakeBook, let question = explainedQuestion else { return }
        let explanationText = explanation.trimmingCharacters(in: .whitespacesAndNewlines)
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
        cancelRequest()
        speaker.stop()
        if phase == .explaining {
            phase = .finished
        } else if phase == .recognizing {
            phase = .editing
            errorMessage = "识别已取消，请重新选择图片或手动输入题目。"
        }
    }
}
