import Foundation
import Testing
@testable import EnglishCoach

struct MistakeRecordFactoryTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("口语记录保留未确认词并丢弃正确词")
    func speakingRecordKeepsUnclearAndDropsCorrect() {
        let result = SpeakingScorer.score(
            reference: "I like apples",
            recognized: "I like apple",
            duration: 1.5
        )

        let record = MistakeRecordFactory.speakingRecord(from: result, createdAt: fixedDate)

        #expect(record.kind == .speaking)
        #expect(record.createdAt == fixedDate)
        #expect(record.targetSentence == "I like apples")
        #expect(record.recognizedText == "I like apple")
        #expect(record.isScored)
        #expect(record.gradeTitle == "很棒")
        #expect(record.totalScore == result.totalScore)
        #expect(record.confirmedWordCount == 2)
        #expect(record.referenceWordCount == 3)
        #expect(record.confirmedCorrectCount == 2)
        #expect(record.wordDiffs == [
            StoredWordDiff(referenceWord: "apples", outcome: .unclear, heard: "apple"),
        ])
        #expect(record.questionText.isEmpty)
        #expect(record.explanationText.isEmpty)
        #expect(record.questionImageData == nil)
    }

    @Test("口语记录保留读错与漏读词")
    func speakingRecordKeepsWrongAndMissing() {
        let result = SpeakingScorer.score(
            reference: "I like red apples",
            recognized: "I like apples",
            duration: 2.0
        )

        let record = MistakeRecordFactory.speakingRecord(from: result, createdAt: fixedDate)

        #expect(record.wordDiffs == [
            StoredWordDiff(referenceWord: "red", outcome: .missing),
        ])
    }

    @Test("未评分口语结果标记为未评分且 gradeTitle 为空")
    func unscoredSpeakingRecordMarksUnscored() {
        let result = SpeakingScorer.score(
            reference: "I like red apples",
            recognized: "are look red apple",
            duration: 2.0,
            alternativeTexts: ["I like red apples"]
        )

        let record = MistakeRecordFactory.speakingRecord(from: result, createdAt: fixedDate)

        #expect(result.grade == nil)
        #expect(!record.isScored)
        #expect(record.gradeTitle.isEmpty)
        #expect(record.totalScore == 0)
        #expect(record.wordDiffs.allSatisfy { $0.outcome == .unclear })
        #expect(record.wordDiffs.count == 3)
    }

    @Test("讲题记录裁剪文本并写入题目、讲解与图片")
    func homeworkRecordTrimsText() {
        let imageData = Data([1, 2, 3])
        let record = MistakeRecordFactory.homeworkRecord(
            question: "  I ___ to school.  ",
            explanation: "\n用 go。\n",
            questionImageData: imageData,
            createdAt: fixedDate
        )

        #expect(record.kind == .homework)
        #expect(record.createdAt == fixedDate)
        #expect(record.questionText == "I ___ to school.")
        #expect(record.explanationText == "用 go。")
        #expect(record.questionImageData == imageData)
        #expect(record.targetSentence.isEmpty)
        #expect(!record.isScored)
        #expect(record.wordDiffs.isEmpty)
    }
}
