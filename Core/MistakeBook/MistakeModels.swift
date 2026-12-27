import Foundation
import SwiftData

enum MistakeRecordKind: String, Codable {
    case speaking
    case homework
}

struct StoredWordDiff: Codable, Equatable {
    enum Outcome: String, Codable {
        case substituted
        case missing
        case unclear
    }

    let referenceWord: String
    let outcome: Outcome
    let heard: String?

    init(referenceWord: String, outcome: Outcome, heard: String? = nil) {
        self.referenceWord = referenceWord
        self.outcome = outcome
        self.heard = heard
    }

    static func encodeList(_ diffs: [StoredWordDiff]) -> String {
        guard let data = try? JSONEncoder().encode(diffs) else { return "[]" }
        return String(data: data, encoding: .utf8) ?? "[]"
    }

    static func decodeList(from json: String) -> [StoredWordDiff] {
        guard let data = json.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([StoredWordDiff].self, from: data)) ?? []
    }
}

@Model
final class MistakeRecord {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    var createdAt: Date
    var targetSentence: String
    var recognizedText: String
    var isScored: Bool
    var gradeTitle: String
    var totalScore: Int
    var confirmedWordCount: Int
    var referenceWordCount: Int
    var confirmedCorrectCount: Int
    var wordDiffsJSON: String
    var questionText: String
    var explanationText: String
    @Attribute(.externalStorage) var questionImageData: Data?
    // 来源类型沿用 kindRaw，标题与路径只记录加入时的状态。
    var sourceID: String?
    var sourceTitle: String?
    var sourcePath: String?

    init(
        id: UUID,
        kindRaw: String,
        createdAt: Date,
        targetSentence: String,
        recognizedText: String,
        isScored: Bool,
        gradeTitle: String,
        totalScore: Int,
        confirmedWordCount: Int,
        referenceWordCount: Int,
        confirmedCorrectCount: Int,
        wordDiffsJSON: String,
        questionText: String,
        explanationText: String,
        questionImageData: Data? = nil
    ) {
        self.id = id
        self.kindRaw = kindRaw
        self.createdAt = createdAt
        self.targetSentence = targetSentence
        self.recognizedText = recognizedText
        self.isScored = isScored
        self.gradeTitle = gradeTitle
        self.totalScore = totalScore
        self.confirmedWordCount = confirmedWordCount
        self.referenceWordCount = referenceWordCount
        self.confirmedCorrectCount = confirmedCorrectCount
        self.wordDiffsJSON = wordDiffsJSON
        self.questionText = questionText
        self.explanationText = explanationText
        self.questionImageData = questionImageData
    }

    var kind: MistakeRecordKind {
        MistakeRecordKind(rawValue: kindRaw) ?? .speaking
    }

    var wordDiffs: [StoredWordDiff] {
        StoredWordDiff.decodeList(from: wordDiffsJSON)
    }
}

@Model
final class ReviewItem {
    @Attribute(.unique) var wordKey: String
    var displayWord: String
    var createdAt: Date
    var nextReviewDate: Date
    var stage: Int
    var isMastered: Bool

    init(
        wordKey: String,
        displayWord: String,
        createdAt: Date,
        nextReviewDate: Date,
        stage: Int = 0,
        isMastered: Bool = false
    ) {
        self.wordKey = wordKey
        self.displayWord = displayWord
        self.createdAt = createdAt
        self.nextReviewDate = nextReviewDate
        self.stage = stage
        self.isMastered = isMastered
    }
}
