import Foundation
import Testing
@testable import EnglishCoach

struct ReviewSchedulerTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func makeItem(
        word: String,
        nextReviewDate: Date,
        stage: Int = 0,
        isMastered: Bool = false
    ) -> ReviewItem {
        ReviewItem(
            wordKey: word,
            displayWord: word,
            createdAt: date(2026, 1, 1),
            nextReviewDate: nextReviewDate,
            stage: stage,
            isMastered: isMastered
        )
    }

    @Test("首次复习日期为创建后 1 天")
    func initialNextReviewDateIsOneDayLater() {
        let createdAt = date(2026, 3, 1)
        let next = ReviewScheduler.initialNextReviewDate(from: createdAt, calendar: calendar)
        #expect(next == date(2026, 3, 2))
    }

    @Test("已复习后按 3 天、7 天顺延并封顶")
    func advanceRespectsIntervalsAndCapsAtSevenDays() {
        let now = date(2026, 3, 10)

        let first = ReviewScheduler.nextAfterReview(stage: 0, now: now, calendar: calendar)
        #expect(first.stage == 1)
        #expect(first.nextReviewDate == date(2026, 3, 13))

        let second = ReviewScheduler.nextAfterReview(stage: 1, now: now, calendar: calendar)
        #expect(second.stage == 2)
        #expect(second.nextReviewDate == date(2026, 3, 17))

        let third = ReviewScheduler.nextAfterReview(stage: 2, now: now, calendar: calendar)
        #expect(third.stage == 2)
        #expect(third.nextReviewDate == date(2026, 3, 17))
    }

    @Test("到期筛选排除未到期与已掌握项并按日期排序")
    func dueItemsFilterAndSort() {
        let now = date(2026, 3, 10)
        let dueLater = makeItem(word: "bike", nextReviewDate: date(2026, 3, 10))
        let dueEarlier = makeItem(word: "usually", nextReviewDate: date(2026, 3, 8))
        let future = makeItem(word: "go", nextReviewDate: date(2026, 3, 11))
        let mastered = makeItem(word: "to", nextReviewDate: date(2026, 3, 1), isMastered: true)

        let items = ReviewScheduler.dueItems(
            from: [dueLater, future, mastered, dueEarlier],
            now: now
        )

        #expect(items.map(\.wordKey) == ["usually", "bike"])
    }

    @Test("到期判定包含恰好到期的项")
    func isDueIncludesExactBoundary() {
        let now = date(2026, 3, 10)
        let item = makeItem(word: "usually", nextReviewDate: now)
        let future = makeItem(word: "go", nextReviewDate: date(2026, 3, 11))
        #expect(ReviewScheduler.isDue(item, now: now))
        #expect(!ReviewScheduler.isDue(future, now: now))
    }

    @Test("再次读错重置为首次间隔")
    func resetForRemistakeStartsFromFirstInterval() {
        let now = date(2026, 3, 10)
        let reset = ReviewScheduler.resetForRemistake(now: now, calendar: calendar)
        #expect(reset.stage == 0)
        #expect(reset.nextReviewDate == date(2026, 3, 11))
    }
}
