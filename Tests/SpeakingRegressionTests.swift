import Foundation
import Testing
@testable import EnglishCoach

private final class RegressionFixtureBundleToken {}

private struct SpeakingRegressionFixture: Decodable {
    struct Case: Decodable {
        let id: String
        let target: String
        let recognized: String
        let alternatives: [String]
        let duration: Double
        let trueSpoken: [String]
        let expectedStatuses: [String]
    }

    let cases: [Case]
}

struct SpeakingRegressionTests {
    private static let maxFalseErrorRate = 0.2
    private static let maxUnclearRate = 0.25

    private func loadFixture() throws -> SpeakingRegressionFixture {
        let bundle = Bundle(for: RegressionFixtureBundleToken.self)
        let url = try #require(
            bundle.url(forResource: "speaking-regression", withExtension: "json"),
            "缺少 Tests/Fixtures/speaking-regression.json 测试夹具"
        )
        return try JSONDecoder().decode(SpeakingRegressionFixture.self, from: Data(contentsOf: url))
    }

    private func statusKey(_ status: WordAssessment.Status) -> String {
        switch status {
        case .correct:
            "correct"
        case .substituted:
            "substituted"
        case .unclear:
            "unclear"
        case .missing:
            "missing"
        }
    }

    @Test("回归夹具：逐词状态符合预期，且假错率、漏检率、未确认率不越过护栏")
    func regressionMetricsStayWithinGuards() throws {
        let fixture = try loadFixture()
        #expect(!fixture.cases.isEmpty)

        var readCorrectCount = 0
        var falseErrorCount = 0
        var readWrongCount = 0
        var missedCount = 0
        var unclearCount = 0
        var totalWordCount = 0

        for testCase in fixture.cases {
            let result = SpeakingScorer.score(
                reference: testCase.target,
                recognized: testCase.recognized,
                duration: testCase.duration,
                alternativeTexts: testCase.alternatives
            )

            #expect(
                result.words.map { statusKey($0.status) } == testCase.expectedStatuses,
                "用例 \(testCase.id) 的逐词状态与预期不符"
            )
            #expect(
                result.words.count == testCase.trueSpoken.count,
                "用例 \(testCase.id) 的 trueSpoken 数量与逐词数量不一致"
            )

            for (word, truth) in zip(result.words, testCase.trueSpoken) {
                totalWordCount += 1
                if word.isUnclear {
                    unclearCount += 1
                }
                if truth == "correct" {
                    readCorrectCount += 1
                    switch word.status {
                    case .substituted, .missing:
                        falseErrorCount += 1
                    default:
                        break
                    }
                } else {
                    readWrongCount += 1
                    switch word.status {
                    case .correct, .unclear:
                        missedCount += 1
                    default:
                        break
                    }
                }
            }
        }

        let falseErrorRate = Double(falseErrorCount) / Double(max(readCorrectCount, 1))
        let missRate = readWrongCount > 0 ? Double(missedCount) / Double(readWrongCount) : 0
        let unclearRate = Double(unclearCount) / Double(max(totalWordCount, 1))

        print(
            String(
                format: "REGRESSION falseErrorRate=%.4f (%d/%d) missRate=%.4f (%d/%d) unclearRate=%.4f (%d/%d)",
                falseErrorRate,
                falseErrorCount,
                readCorrectCount,
                missRate,
                missedCount,
                readWrongCount,
                unclearRate,
                unclearCount,
                totalWordCount
            )
        )

        #expect(readWrongCount > 0, "夹具需要包含真实读错样本以检验漏检率")
        #expect(missRate == 0, "实际读错的词不得被判为正确或未确认")
        #expect(
            falseErrorRate <= Self.maxFalseErrorRate,
            "假错率 \(falseErrorRate) 超过护栏 \(Self.maxFalseErrorRate)"
        )
        #expect(
            unclearRate <= Self.maxUnclearRate,
            "未确认率 \(unclearRate) 超过护栏 \(Self.maxUnclearRate)"
        )
    }
}
