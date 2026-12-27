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
    private(set) var worksheet: WorksheetPage?
    var selectedImage: UIImage?
    var includeImage = false {
        didSet {
            guard includeImage != oldValue, explainedQuestion != nil else { return }
            resetExplanation()
            phase = .editing
            needsNewExplanation = true
        }
    }
    private(set) var entryID: UUID?
    var destination = HomeworkDestination.automatic(nil)
    private(set) var placementError: String?

    func retryPlacement(in library: HomeworkLibrary) {
        guard let entryID, placementError != nil else { return }
        library.place(entryID, in: destination.id)
        placementError = library.placementError
        if placementError == nil { destination = .automatic(nil) }
    }

    /// 讲解前即可保存并归类：空草稿不建题；已入库且未显式选目录时不重复提交。
    func prepareAssignment(in library: HomeworkLibrary) -> MaterialKey? {
        guard !trimmedQuestionText.isEmpty else {
            errorMessage = "请先输入或确认识别到的题目文字。"
            return nil
        }
        if let entryID {
            if case .automatic = destination {
                errorMessage = nil
                return .homework(entryID)
            }
        }
        guard let id = submitQuestion(in: library) else { return nil }
        errorMessage = nil
        return .homework(id)
    }

    /// 目录归属已在 FolderBrowser 中写入后，清理待归类状态，避免后续提交覆盖新归属。
    func syncDestinationAfterAssignment() {
        destination = .automatic(nil)
        placementError = nil
    }

    private(set) var versions: [ExplanationVersion] = []
    private(set) var pendingVersion: ExplanationVersion?
    private var pendingEntryID: UUID?

    var lastVersion: ExplanationVersion? {
        versions.first { $0.question == trimmedQuestionText }
    }

    private func readVersions(_ entry: HomeworkEntry) {
        do {
            versions = try entry.versions()
        } catch {
            versions = []
            saveWarning = "暂时无法打开历史讲解，原记录已保留。"
        }
    }

    var needsOriginalImage: Bool {
        selectedImage == nil && versions.contains { $0.usedImage && $0.question == trimmedQuestionText }
    }

    var generationTitle: String {
        if !includeImage && lastVersion?.usedImage == true { return "仅按文字重新生成" }
        return lastVersion != nil || !explanation.isEmpty ? "重新生成" : "开始讲解"
    }

    func reattachOriginal(_ image: UIImage) {
        guard needsOriginalImage, phase == .editing || phase == .finished else { return }
        resetExplanation()
        worksheet = nil
        selectedImage = image
        includeImage = true
        phase = .editing
    }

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
            let configuration = try ModelSettings.shared.chatConfiguration()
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
        pendingVersion = nil
        pendingEntryID = nil
        cancelRequest()
        speaker.stop()
        explainedQuestion = nil
        explanation = ""
        needsNewExplanation = false
        errorMessage = nil
        isSavedToMistakeBook = false
    }

    func open(_ entry: HomeworkEntry) {
        destination = .automatic(nil)
        placementError = nil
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
        readVersions(entry)
        includeImage = false
        worksheet = nil
        selectedImage = entry.worksheetImage.flatMap { UIImage(data: $0) }
        questionText = entry.sampleID == nil || entry.worksheetImage != nil ? entry.question : ""
        phase = .editing
        if entry.sampleID != nil && selectedImage == nil { errorMessage = "图片无法打开，请手动输入题目。" }
    }

    func loadImage(_ image: UIImage, entryID: UUID? = nil, folder: UUID? = nil) {
        destination = .automatic(folder)
        placementError = nil
        self.entryID = entryID
        versions = []
        priorManualKind = nil
        choice = .unchanged
        saveWarning = nil
        recognizeTask?.cancel()
        resetExplanation()
        includeImage = false
        worksheet = nil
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
                let page = try await self.textRecognizer.recognizePage(in: prepared)
                let text = page.text
                guard !Task.isCancelled else { return }
                self.worksheet = page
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

    private func submitQuestion(in library: HomeworkLibrary) -> UUID? {
        guard let id = library.submit(trimmedQuestionText, editing: entryID, choice: choice, usingImage: includeImage, destination: destination),
              let row = library.entries.first(where: { $0.id == id }) else {
            saveWarning = "题目未保存到本机，本次仍可讲解。"
            return nil
        }
        entryID = id
        placementError = library.placementError
        if placementError == nil { destination = .automatic(nil) }
        else { destination = .chosen(destination.id) }
        priorManualKind = row.manualKind
        choice = .unchanged
        saveWarning = nil
        readVersions(row)
        return id
    }

    func retryVersion(in library: HomeworkLibrary) {
        guard let version = pendingVersion, version.question == trimmedQuestionText else { return }
        if pendingEntryID == nil { pendingEntryID = submitQuestion(in: library) }
        guard let id = pendingEntryID, library.saveVersion(version, for: id),
              let row = library.entries.first(where: { $0.id == id }) else { return }
        readVersions(row)
        pendingVersion = nil
    }

    func startExplanation(in library: HomeworkLibrary? = nil) {
        let trimmed = trimmedQuestionText
        guard !trimmed.isEmpty else {
            errorMessage = "请先输入或确认题目文本。"
            return
        }
        guard phase != .explaining, phase != .recognizing else { return }

        let savedID = library.flatMap { submitQuestion(in: $0) }

        let client: LLMStreaming
        do {
            client = try llmProvider()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "尚未配置大模型接口，请先完成配置。"
            return
        }

        let photo = includeImage ? selectedImage : nil
        if includeImage && (photo == nil || !(client is LLMChatStreaming)) {
            errorMessage = "当前无法发送题图，请重新选择图片或关闭读图。"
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
                let stream: AsyncThrowingStream<String, Error>
                if let photo, let chat = client as? LLMChatStreaming {
                    let data = await Task.detached(priority: .userInitiated) {
                        Self.prepareForVision(photo)
                    }.value
                    guard self.requestID == id, !Task.isCancelled else { return }
                    guard let data, let messages = HomeworkPrompt.makeMessages(questionText: trimmed, jpeg: data) else {
                        self.errorMessage = "题图处理失败，请重新选择清晰的题图。"
                        return
                    }
                    stream = chat.streamChat(messages: messages)
                } else {
                    stream = client.streamExplanation(for: trimmed)
                }
                for try await chunk in stream {
                    guard self.requestID == id else { return }
                    self.explanation += chunk
                }
                guard self.requestID == id, !Task.isCancelled else { return }
                guard !self.explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    self.errorMessage = "没有收到讲解，请重试。"
                    return
                }
                if let library {
                    self.pendingEntryID = savedID
                    self.pendingVersion = ExplanationVersion(id: id, completedAt: .now, question: trimmed,
                                                             usedImage: photo != nil, text: self.explanation)
                    if savedID != nil { self.retryVersion(in: library) }
                }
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

    nonisolated static func prepareForVision(_ image: UIImage) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(image.scale, 2048 / max(size.width, size.height))
        let target = CGSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).jpegData(withCompressionQuality: 0.88) { context in
            let rect = CGRect(origin: .zero, size: target)
            UIColor.white.setFill()
            context.fill(rect)
            image.draw(in: rect)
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

    /// 把当前题目、可用题图与讲解加入错题本；成功后再点击不会重复保存
    func saveToMistakeBook() {
        guard canSaveToMistakeBook, !isSavedToMistakeBook,
              let mistakeBook, let question = explainedQuestion else { return }
        let explanationText = explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        let questionImageData: Data?
        if let selectedImage {
            guard let data = Self.prepareForVision(selectedImage) else {
                errorMessage = "题目图片处理失败，请重试。"
                return
            }
            questionImageData = data
        } else {
            questionImageData = nil
        }
        do {
            try mistakeBook.saveHomeworkResult(question: question, explanation: explanationText,
                                               questionImageData: questionImageData,
                                               entryID: saveWarning == nil ? entryID : nil)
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
