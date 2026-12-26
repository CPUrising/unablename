import Foundation
import Testing
@testable import EnglishCoach

@MainActor
struct HomeworkTimelineTests {
    @Test func calendarAndFilter() throws {
        let formatter = ISO8601DateFormatter()
        let now = try #require(formatter.date(from: "2026-03-01T00:30:00Z"))
        let old = try #require(formatter.date(from: "2025-12-31T23:30:00Z"))
        let previous = now.addingTimeInterval(-3600)
        let early = HomeworkEntry(question: "A ___", submitted: now.addingTimeInterval(-60))
        let latest = HomeworkEntry(question: "B ___", submitted: now)
        let feb = HomeworkEntry(question: "C ___", submitted: previous)
        let dec = HomeworkEntry(question: "阅读理解", submitted: old)
        let seed = HomeworkEntry(question: "连词成句", sampleID: "sample-03", submitted: Date(timeIntervalSince1970: 0))
        let entries = [seed, early, feb, dec, latest]
        let utc = try #require(TimeZone(secondsFromGMT: 0))
        let normal = HomeworkTimeline(entries: entries, filter: nil, expanded: [], now: now, timeZone: utc)
        #expect(normal.sections.map(\.title) == ["今天", "2月", "2025年", "未练习"])
        #expect(normal.sections[0].entries.map(\.id) == [latest.id, early.id])
        let history = HomeworkTimeline(entries: entries, filter: nil,
            expanded: [.month(2026, 2), .year(2025), .month(2025, 12)], now: now, timeZone: utc)
        #expect(history.sections.map(\.title) == ["今天", "2月", "2月28日", "2025年", "12月", "12月31日", "未练习"])
        let east = try #require(TimeZone(secondsFromGMT: 28800))
        let filtered = HomeworkTimeline(entries: entries, filter: .fill, expanded: [], now: now, timeZone: east)
        #expect(filtered.counts[.fill] == 3)
        #expect(filtered.sections.map(\.title) == ["今天"])
        let next = HomeworkTimeline(entries: entries, filter: .fill, expanded: [], now: now.addingTimeInterval(86400), timeZone: utc)
        #expect(next.sections.map(\.title) == ["昨天", "2月"])
        let jan = HomeworkTimeline(entries: [dec], filter: nil, expanded: [], now: old.addingTimeInterval(3600), timeZone: utc)
        #expect(jan.sections.map(\.title) == ["2025年"])
    }
}
