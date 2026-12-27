import Foundation

enum RecognitionEngine: String, Codable, Equatable, Sendable {
    case local
    case remote
}

struct RecognitionAttemptRecord: Codable, Equatable, Sendable {
    let date: Date
    let engine: RecognitionEngine
    let rawText: String?
    let alternatives: [String]
    let failureReason: String?

    init(
        date: Date = Date(),
        engine: RecognitionEngine,
        rawText: String? = nil,
        alternatives: [String] = [],
        failureReason: String? = nil
    ) {
        self.date = date
        self.engine = engine
        self.rawText = rawText
        self.alternatives = alternatives
        self.failureReason = failureReason
    }
}

struct SampleAnalysisRecord: Codable, Equatable, Sendable {
    let qualityMetrics: AudioQualityMetrics?
    let qualityResult: AudioQualityResult
    let attempts: [RecognitionAttemptRecord]
    let manualEntry: Bool

    static let empty = SampleAnalysisRecord(
        qualityMetrics: nil,
        qualityResult: .acceptable,
        attempts: [],
        manualEntry: false
    )

    private enum CodingKeys: String, CodingKey {
        case qualityMetrics
        case qualityResult
        case attempts
        case manualEntry
    }

    init(
        qualityMetrics: AudioQualityMetrics?,
        qualityResult: AudioQualityResult,
        attempts: [RecognitionAttemptRecord] = [],
        manualEntry: Bool = false
    ) {
        self.qualityMetrics = qualityMetrics
        self.qualityResult = qualityResult
        self.attempts = attempts
        self.manualEntry = manualEntry
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        qualityMetrics = try container.decodeIfPresent(AudioQualityMetrics.self, forKey: .qualityMetrics)
        qualityResult = try container.decodeIfPresent(AudioQualityResult.self, forKey: .qualityResult) ?? .acceptable
        attempts = try container.decodeIfPresent([RecognitionAttemptRecord].self, forKey: .attempts) ?? []
        manualEntry = try container.decodeIfPresent(Bool.self, forKey: .manualEntry) ?? false
    }
}

enum EvaluationWordStatus: String, Codable, Equatable, Sendable {
    case correct
    case substituted
    case missing
    case unclear

    init(wordStatus: WordAssessment.Status) {
        switch wordStatus {
        case .correct:
            self = .correct
        case .substituted:
            self = .substituted
        case .missing:
            self = .missing
        case .unclear:
            self = .unclear
        }
    }
}

struct EvaluationWordSnapshot: Codable, Equatable, Sendable {
    let referenceWord: String
    let status: EvaluationWordStatus
    let heard: String?

    init(referenceWord: String, status: EvaluationWordStatus, heard: String? = nil) {
        self.referenceWord = referenceWord
        self.status = status
        self.heard = heard
    }

    init(word: WordAssessment) {
        let heard: String?
        switch word.status {
        case .substituted(let value), .unclear(let value):
            heard = value
        case .correct, .missing:
            heard = nil
        }
        self.init(
            referenceWord: word.referenceWord,
            status: EvaluationWordStatus(wordStatus: word.status),
            heard: heard
        )
    }
}

struct EvaluationSnapshot: Codable, Equatable, Sendable {
    let id: UUID
    let date: Date
    let gradeTitle: String?
    let isInsufficient: Bool
    let confirmedWordCount: Int
    let referenceWordCount: Int
    let unclearWordCount: Int
    let isHumanAdjusted: Bool
    let words: [EvaluationWordSnapshot]
    var sampleKey: String?
    var targetSentence: String?

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        gradeTitle: String?,
        isInsufficient: Bool,
        confirmedWordCount: Int,
        referenceWordCount: Int,
        unclearWordCount: Int,
        isHumanAdjusted: Bool,
        words: [EvaluationWordSnapshot]
    ) {
        self.id = id
        self.date = date
        self.gradeTitle = gradeTitle
        self.isInsufficient = isInsufficient
        self.confirmedWordCount = confirmedWordCount
        self.referenceWordCount = referenceWordCount
        self.unclearWordCount = unclearWordCount
        self.isHumanAdjusted = isHumanAdjusted
        self.words = words
    }

    init(id: UUID = UUID(), date: Date = Date(), result: SpeakingAssessmentResult) {
        self.init(
            id: id,
            date: date,
            gradeTitle: result.grade?.title,
            isInsufficient: result.isInsufficient,
            confirmedWordCount: result.confirmedWordCount,
            referenceWordCount: result.referenceWordCount,
            unclearWordCount: result.unclearWordCount,
            isHumanAdjusted: result.words.contains { $0.source == .human },
            words: result.words.map(EvaluationWordSnapshot.init(word:))
        )
        targetSentence = result.referenceText
    }
}

struct SentenceOrigin: Codable, Equatable, Sendable {
    let batch: UUID
    let number: Int
    let start: Double
    let end: Double

    func title(file: String) -> String {
        (file as NSString).deletingPathExtension + String(format: " · %03d", number)
    }
}

struct CustomSpeakingSampleRecord: Codable, Equatable, Sendable {
    static let fallbackDisplayFileName = "未命名音频"

    let id: UUID
    let confirmedText: String
    let originalRecognizedText: String?
    let originalFileName: String?
    let audioFileName: String
    let duration: TimeInterval
    let createdAt: Date
    let updatedAt: Date
    let analysis: SampleAnalysisRecord
    var origin: SentenceOrigin?
    var evaluationHistory: [EvaluationSnapshot]

    var displayFileName: String {
        let trimmed = originalFileName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? Self.fallbackDisplayFileName : trimmed
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case confirmedText
        case originalRecognizedText
        case originalFileName
        case audioFileName
        case duration
        case createdAt
        case updatedAt
        case analysis
        case origin
        case evaluationHistory
    }

    init(
        id: UUID = UUID(),
        confirmedText: String,
        originalRecognizedText: String?,
        originalFileName: String? = nil,
        audioFileName: String,
        duration: TimeInterval,
        createdAt: Date = Date(),
        updatedAt: Date? = nil,
        analysis: SampleAnalysisRecord = .empty,
        evaluationHistory: [EvaluationSnapshot] = []
    ) {
        self.id = id
        self.confirmedText = confirmedText
        self.originalRecognizedText = originalRecognizedText
        self.originalFileName = originalFileName
        self.audioFileName = audioFileName
        self.duration = duration
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.analysis = analysis
        self.evaluationHistory = evaluationHistory
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        confirmedText = try container.decode(String.self, forKey: .confirmedText)
        originalRecognizedText = try container.decodeIfPresent(String.self, forKey: .originalRecognizedText)
        originalFileName = try container.decodeIfPresent(String.self, forKey: .originalFileName)
        audioFileName = try container.decode(String.self, forKey: .audioFileName)
        duration = try container.decode(TimeInterval.self, forKey: .duration)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        analysis = try container.decodeIfPresent(SampleAnalysisRecord.self, forKey: .analysis) ?? .empty
        origin = try container.decodeIfPresent(SentenceOrigin.self, forKey: .origin)
        evaluationHistory = try container.decodeIfPresent([EvaluationSnapshot].self, forKey: .evaluationHistory) ?? []
    }
}
