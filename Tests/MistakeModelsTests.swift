import Foundation
import Testing
@testable import EnglishCoach

struct MistakeModelsTests {
    @Test("逐词差异 JSON 编解码往返一致")
    func wordDiffsRoundTrip() throws {
        let diffs = [
            StoredWordDiff(referenceWord: "usually", outcome: .substituted, heard: "are"),
            StoredWordDiff(referenceWord: "i", outcome: .missing),
            StoredWordDiff(referenceWord: "to", outcome: .unclear, heard: "kuru"),
        ]

        let json = StoredWordDiff.encodeList(diffs)
        let decoded = StoredWordDiff.decodeList(from: json)

        #expect(decoded == diffs)
    }

    @Test("异常 JSON 解码为空列表")
    func invalidJSONDecodesToEmpty() {
        #expect(StoredWordDiff.decodeList(from: "not json").isEmpty)
        #expect(StoredWordDiff.decodeList(from: "").isEmpty)
        #expect(StoredWordDiff.decodeList(from: #"{"a":1}"#).isEmpty)
    }

    @Test("记录按 JSON 读取逐词差异与类别")
    func recordReadsDiffsAndKind() {
        let diffs = [StoredWordDiff(referenceWord: "go", outcome: .missing)]
        let record = MistakeRecord(
            id: UUID(),
            kindRaw: MistakeRecordKind.speaking.rawValue,
            createdAt: Date(timeIntervalSince1970: 1000),
            targetSentence: "I go to school",
            recognizedText: "I to school",
            isScored: true,
            gradeTitle: "不错",
            totalScore: 70,
            confirmedWordCount: 3,
            referenceWordCount: 4,
            confirmedCorrectCount: 3,
            wordDiffsJSON: StoredWordDiff.encodeList(diffs),
            questionText: "",
            explanationText: ""
        )

        #expect(record.kind == .speaking)
        #expect(record.wordDiffs == diffs)
    }
}
