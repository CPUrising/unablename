import Foundation

enum MistakeRecordFactory {
    static func speakingRecord(
        from result: SpeakingAssessmentResult,
        createdAt: Date = Date()
    ) -> MistakeRecord {
        let diffs: [StoredWordDiff] = result.words.compactMap { word in
            switch word.status {
            case .correct:
                nil
            case .substituted(let heard):
                StoredWordDiff(referenceWord: word.referenceWord, outcome: .substituted, heard: heard)
            case .unclear(let heard):
                StoredWordDiff(referenceWord: word.referenceWord, outcome: .unclear, heard: heard)
            case .missing:
                StoredWordDiff(referenceWord: word.referenceWord, outcome: .missing, heard: nil)
            }
        }

        return MistakeRecord(
            id: UUID(),
            kindRaw: MistakeRecordKind.speaking.rawValue,
            createdAt: createdAt,
            targetSentence: result.referenceText,
            recognizedText: result.recognizedText,
            isScored: result.grade != nil,
            gradeTitle: result.grade?.title ?? "",
            totalScore: result.totalScore,
            confirmedWordCount: result.confirmedWordCount,
            referenceWordCount: result.referenceWordCount,
            confirmedCorrectCount: result.confirmedCorrectCount,
            wordDiffsJSON: StoredWordDiff.encodeList(diffs),
            questionText: "",
            explanationText: ""
        )
    }

    static func homeworkRecord(
        question: String,
        explanation: String,
        questionImageData: Data? = nil,
        createdAt: Date = Date()
    ) -> MistakeRecord {
        MistakeRecord(
            id: UUID(),
            kindRaw: MistakeRecordKind.homework.rawValue,
            createdAt: createdAt,
            targetSentence: "",
            recognizedText: "",
            isScored: false,
            gradeTitle: "",
            totalScore: 0,
            confirmedWordCount: 0,
            referenceWordCount: 0,
            confirmedCorrectCount: 0,
            wordDiffsJSON: "[]",
            questionText: question.trimmingCharacters(in: .whitespacesAndNewlines),
            explanationText: explanation.trimmingCharacters(in: .whitespacesAndNewlines),
            questionImageData: questionImageData
        )
    }
}
