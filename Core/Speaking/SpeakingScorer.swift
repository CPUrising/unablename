import Foundation

enum WordDecisionSource: Equatable {
    case system
    case human
}

struct WordAssessment: Identifiable, Equatable {
    enum Status: Equatable {
        case correct
        case substituted(heard: String)
        case unclear(heard: String)
        case missing
    }

    let id: Int
    let referenceWord: String
    let status: Status
    let source: WordDecisionSource

    init(
        id: Int,
        referenceWord: String,
        status: Status,
        source: WordDecisionSource = .system
    ) {
        self.id = id
        self.referenceWord = referenceWord
        self.status = status
        self.source = source
    }

    var isUnclear: Bool {
        if case .unclear = status { return true }
        return false
    }
}

enum SpeakingGrade: Equatable {
    case great
    case good
    case needsWork

    var title: String {
        switch self {
        case .great:
            "很棒"
        case .good:
            "不错"
        case .needsWork:
            "待加强"
        }
    }
}

struct SpeakingAssessmentResult: Equatable {
    let referenceText: String
    let recognizedText: String
    let referenceWordCount: Int
    let recognizedWordCount: Int
    let duration: TimeInterval
    let averagePauseDuration: TimeInterval?
    let completeness: Double
    let accuracy: Double
    let fluency: Double
    let totalScore: Int
    let words: [WordAssessment]
    let extraWords: [String]
    let substitutions: Int
    let deletions: Int
    let insertions: Int
    let wordsPerMinute: Double

    var completenessPercent: Int { Int((completeness * 100).rounded()) }
    var accuracyPercent: Int { Int((accuracy * 100).rounded()) }
    var fluencyPercent: Int { Int((fluency * 100).rounded()) }

    /// 已确认词（正确 / 读错 / 漏读），不含"没听清（本次未评）"
    var confirmedWordCount: Int { words.filter { !$0.isUnclear }.count }
    var unclearWordCount: Int { words.filter(\.isUnclear).count }
    var confirmedCorrectCount: Int { words.filter { $0.status == .correct }.count }

    var isInsufficient: Bool {
        guard referenceWordCount > 0 else { return true }
        guard confirmedWordCount > 0 else { return true }
        return Double(confirmedWordCount) / Double(referenceWordCount) < SpeakingScorer.minimumConfirmedRatio
    }

    var grade: SpeakingGrade? {
        guard !isInsufficient else { return nil }
        if totalScore >= SpeakingScorer.greatThreshold { return .great }
        if totalScore >= SpeakingScorer.goodThreshold { return .good }
        return .needsWork
    }
}

enum SpeakingScorer {
    static let minIdealWordsPerMinute: Double = 80
    static let maxIdealWordsPerMinute: Double = 140
    static let maxPauseDuration: TimeInterval = 2.0
    static let minimumDuration: TimeInterval = 0.5
    static let minimumConfirmedRatio: Double = 0.5
    static let greatThreshold: Int = 85
    static let goodThreshold: Int = 60

    /// 对齐 + 不确定性判定：产出逐词状态（含 `.unclear`）与多读词
    static func resolveStatuses(
        reference: String,
        recognized: String,
        alternativeTexts: [String] = []
    ) -> ResolvedWordAlignment {
        UncertaintyResolver.resolve(
            reference: reference,
            recognized: recognized,
            alternativeTexts: alternativeTexts
        )
    }

    static func score(
        reference: String,
        recognized: String,
        duration: TimeInterval,
        averagePauseDuration: TimeInterval? = nil,
        alternativeTexts: [String] = []
    ) -> SpeakingAssessmentResult {
        let resolved = resolveStatuses(
            reference: reference,
            recognized: recognized,
            alternativeTexts: alternativeTexts
        )
        return score(
            resolved: resolved,
            referenceText: reference,
            recognizedText: recognized,
            duration: duration,
            averagePauseDuration: averagePauseDuration
        )
    }

    /// 按逐词状态计分：只有已确认词计入完整度与准确度；已确认词为 0 或不足目标句一半时不评分。
    static func score(
        resolved: ResolvedWordAlignment,
        referenceText: String,
        recognizedText: String,
        duration: TimeInterval,
        averagePauseDuration: TimeInterval? = nil
    ) -> SpeakingAssessmentResult {
        let words = resolved.words
        let referenceWordCount = resolved.referenceWordCount
        let recognizedWordCount = resolved.recognizedWordCount
        let deletions = words.filter { $0.status == .missing }.count
        let substitutions = words.filter {
            if case .substituted = $0.status { return true }
            return false
        }.count
        let insertions = resolved.extraWords.count
        let confirmedWordCount = words.filter { !$0.isUnclear }.count

        let isSufficient = referenceWordCount > 0
            && confirmedWordCount > 0
            && Double(confirmedWordCount) / Double(referenceWordCount) >= minimumConfirmedRatio

        let completeness: Double
        let accuracy: Double
        if isSufficient {
            let confirmed = Double(confirmedWordCount)
            completeness = Double(confirmedWordCount - deletions) / confirmed
            accuracy = max(0, 1 - Double(substitutions + deletions + insertions) / confirmed)
        } else {
            completeness = 0
            accuracy = 0
        }

        let wordsPerMinute: Double
        if recognizedWordCount > 0 {
            wordsPerMinute = Double(recognizedWordCount) / max(duration, minimumDuration) * 60
        } else {
            wordsPerMinute = 0
        }

        let fluency: Double
        if !isSufficient || recognizedWordCount == 0 {
            fluency = 0
        } else {
            let rate = rateScore(forWordsPerMinute: wordsPerMinute)
            if let averagePauseDuration {
                let pause = max(0, 1 - max(0, averagePauseDuration) / maxPauseDuration)
                fluency = 0.7 * rate + 0.3 * pause
            } else {
                fluency = rate
            }
        }

        let totalScore: Int
        if isSufficient {
            let weighted = 0.4 * completeness + 0.4 * accuracy + 0.2 * fluency
            totalScore = min(100, max(0, Int((weighted * 100).rounded())))
        } else {
            totalScore = 0
        }

        return SpeakingAssessmentResult(
            referenceText: referenceText,
            recognizedText: recognizedText,
            referenceWordCount: referenceWordCount,
            recognizedWordCount: recognizedWordCount,
            duration: duration,
            averagePauseDuration: averagePauseDuration,
            completeness: completeness,
            accuracy: accuracy,
            fluency: fluency,
            totalScore: totalScore,
            words: words,
            extraWords: resolved.extraWords,
            substitutions: substitutions,
            deletions: deletions,
            insertions: insertions,
            wordsPerMinute: wordsPerMinute
        )
    }

    static func rateScore(forWordsPerMinute wordsPerMinute: Double) -> Double {
        if wordsPerMinute >= minIdealWordsPerMinute && wordsPerMinute <= maxIdealWordsPerMinute {
            return 1
        }
        if wordsPerMinute < minIdealWordsPerMinute {
            return max(0, wordsPerMinute / minIdealWordsPerMinute)
        }
        return max(0, 1 - (wordsPerMinute - maxIdealWordsPerMinute) / 160)
    }
}
