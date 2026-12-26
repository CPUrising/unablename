import Foundation
import Testing
@testable import EnglishCoach

struct CustomSpeakingSampleTests {
    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    @Test("自定义样本记录 JSON 往返保持一致")
    func recordRoundTrip() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = EvaluationSnapshot(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            date: date,
            gradeTitle: "不错",
            isInsufficient: false,
            confirmedWordCount: 4,
            referenceWordCount: 5,
            unclearWordCount: 1,
            isHumanAdjusted: true,
            words: [
                EvaluationWordSnapshot(referenceWord: "Hello", status: .correct),
                EvaluationWordSnapshot(referenceWord: "there", status: .substituted, heard: "their"),
                EvaluationWordSnapshot(referenceWord: "friend", status: .unclear, heard: "friends"),
                EvaluationWordSnapshot(referenceWord: "my", status: .missing),
            ]
        )
        let record = CustomSpeakingSampleRecord(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            confirmedText: "Hello there, my friend.",
            originalRecognizedText: "Hello their my friends",
            originalFileName: "傲慢0.m4a",
            audioFileName: "sample.m4a",
            duration: 3.5,
            createdAt: date,
            updatedAt: date,
            analysis: SampleAnalysisRecord(
                qualityMetrics: AudioQualityMetrics(duration: 3.5, rmsDBFS: -22, silenceRatio: 0.1),
                qualityResult: .acceptable,
                attempts: [
                    RecognitionAttemptRecord(
                        date: date,
                        engine: .local,
                        rawText: "Hello their my friends",
                        alternatives: ["Hello there my friend"]
                    ),
                    RecognitionAttemptRecord(
                        date: date,
                        engine: .remote,
                        failureReason: "网络失败"
                    ),
                ],
                manualEntry: false
            ),
            evaluationHistory: [snapshot]
        )

        let data = try makeEncoder().encode(record)
        let decoded = try makeDecoder().decode(CustomSpeakingSampleRecord.self, from: data)

        #expect(decoded == record)
    }

    @Test("缺少可选字段的旧记录可解码为默认值")
    func decodesMissingOptionalFields() throws {
        let json = """
        {
          "id": "22222222-2222-2222-2222-222222222222",
          "confirmedText": "Hello there.",
          "audioFileName": "sample.m4a",
          "duration": 2.0,
          "createdAt": "2026-12-26T00:00:00Z"
        }
        """
        let decoder = makeDecoder()
        let record = try decoder.decode(CustomSpeakingSampleRecord.self, from: Data(json.utf8))

        #expect(record.confirmedText == "Hello there.")
        #expect(record.originalRecognizedText == nil)
        #expect(record.originalFileName == nil)
        #expect(record.displayFileName == "未命名音频")
        #expect(record.updatedAt == record.createdAt)
        #expect(record.analysis == .empty)
        #expect(record.evaluationHistory.isEmpty)
    }

    @Test("文件名标签优先使用原始文件名并去除空白")
    func displayFileNameUsesOriginalName() {
        let record = CustomSpeakingSampleRecord(
            confirmedText: "Hello there.",
            originalRecognizedText: nil,
            originalFileName: "  傲慢0.m4a  ",
            audioFileName: "uuid.m4a",
            duration: 2.0
        )
        let blank = CustomSpeakingSampleRecord(
            confirmedText: "Hello there.",
            originalRecognizedText: nil,
            originalFileName: "   ",
            audioFileName: "uuid.m4a",
            duration: 2.0
        )

        #expect(record.displayFileName == "傲慢0.m4a")
        #expect(blank.displayFileName == "未命名音频")
    }

    @Test("评测快照按结果映射等级、逐词状态与人工改判标记")
    func snapshotFromResult() {
        let result = SpeakingScorer.score(
            reference: "I usually go to school.",
            recognized: "I usually go to school.",
            duration: 2.5
        )
        let snapshot = EvaluationSnapshot(
            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            date: Date(timeIntervalSince1970: 1_700_000_000),
            result: result
        )

        #expect(snapshot.gradeTitle == result.grade?.title)
        #expect(snapshot.isInsufficient == result.isInsufficient)
        #expect(snapshot.confirmedWordCount == result.confirmedWordCount)
        #expect(snapshot.referenceWordCount == result.referenceWordCount)
        #expect(snapshot.unclearWordCount == result.unclearWordCount)
        #expect(snapshot.isHumanAdjusted == false)
        #expect(snapshot.words.map(\.status) == [.correct, .correct, .correct, .correct, .correct])
    }
}
