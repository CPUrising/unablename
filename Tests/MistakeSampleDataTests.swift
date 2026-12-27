import Foundation
import Testing
@testable import EnglishCoach

struct MistakeSampleDataTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("内置示例数据至少 3 条且覆盖口语与讲题")
    func bundledSampleDataCoversBothKinds() throws {
        let records = try #require(MistakeSampleData.loadRecords(now: now))

        #expect(records.count >= 3)
        #expect(records.contains { $0.kind == .speaking })
        #expect(records.contains { $0.kind == .homework })
        #expect(Set(records.map(\.id)).count == records.count)
        #expect(records.allSatisfy { $0.createdAt <= now })
        #expect(records.allSatisfy { $0.questionImageData == nil })
    }

    @Test("示例数据可生成薄弱词、观察项与趋势")
    func sampleDataProducesReport() throws {
        let records = try #require(MistakeSampleData.loadRecords(now: now))

        let weakWords = MistakeReportBuilder.weakWords(from: records)
        let observations = MistakeReportBuilder.observations(from: records)
        let trend = MistakeReportBuilder.trendPoints(from: records)

        #expect(weakWords.first?.word == "usually")
        #expect(weakWords.first?.count == 2)
        #expect(observations.map(\.word).sorted() == ["to", "under"])
        #expect(!weakWords.contains { $0.word == "to" || $0.word == "under" })
        #expect(trend.count >= 2)
    }

    @Test("固定 id 保证重复解码得到相同记录标识")
    func sampleIDsAreStable() throws {
        let first = try #require(MistakeSampleData.loadRecords(now: now))
        let second = try #require(MistakeSampleData.loadRecords(now: now.addingTimeInterval(3600)))

        #expect(first.map(\.id) == second.map(\.id))
    }

    @Test("畸形或缺失示例 JSON 返回 nil")
    func malformedSampleDataReturnsNil() {
        #expect(MistakeSampleData.decode(data: Data("not json".utf8), now: now) == nil)
        #expect(MistakeSampleData.decode(data: Data(#"{"records":[{"id":"bad","kind":"speaking","daysAgo":1}]}"#.utf8), now: now) == nil)
        #expect(MistakeSampleData.decode(data: Data(#"{"records":[{"id":"A1111111-1111-4111-8111-111111111111","kind":"unknown","daysAgo":1}]}"#.utf8), now: now) == nil)
    }
}
