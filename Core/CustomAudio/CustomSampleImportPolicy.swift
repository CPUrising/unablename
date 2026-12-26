import Foundation

enum CustomSampleImportPolicy {
    static let localMaxDuration: TimeInterval = 60
    static let localMaxWordCount = 30
    static let remoteMaxDuration: TimeInterval = 300
    static let remoteMaxWordCount = 120
    static let maxEvaluationHistory = CustomSampleStore.maxEvaluationHistory

    enum Route: Equatable {
        case localOnly
        case remoteOnly
        case overLimit
    }

    enum SaveTextIssue: Equatable {
        case empty
        case tooLong
    }

    static let overDurationHint = "音频超过 5 分钟，请上传更短的示范音频。"
    static let remoteNotConfiguredHint = "音频超过 60 秒，本机识别仅支持 60 秒内；请上传更短的音频，或先配置大模型语音识别。"

    static func route(forDuration duration: TimeInterval) -> Route {
        guard duration.isFinite, duration > 0 else { return .overLimit }
        if duration > remoteMaxDuration { return .overLimit }
        if duration > localMaxDuration { return .remoteOnly }
        return .localOnly
    }

    static func wordCount(in text: String) -> Int {
        WordAligner.normalizeWords(text).count
    }

    /// 校验确认文本能否保存为自定义目标句：
    /// 本机识别原文超过 30 词时须编辑精简或改用大模型结果；任何来源超过 120 词都不允许保存。
    static func validateSave(
        text: String,
        originalRecognizedText: String?,
        isRemoteResult: Bool
    ) -> SaveTextIssue? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }

        let count = wordCount(in: trimmed)
        if count > remoteMaxWordCount { return .tooLong }
        if !isRemoteResult, count > localMaxWordCount {
            let original = originalRecognizedText?.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed == original {
                return .tooLong
            }
        }
        return nil
    }

    static func qualityHint(for result: AudioQualityResult) -> String? {
        switch result {
        case .acceptable:
            nil
        case .tooShort:
            "音频太短，请上传包含完整英文句子的示范音频。"
        case .tooQuiet:
            "音频音量太低，请上传更清晰的示范音频。"
        case .mostlySilent:
            "音频中大段没有声音，请上传包含清晰英语朗读的示范音频。"
        }
    }
}
