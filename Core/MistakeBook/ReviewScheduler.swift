import Foundation

/// 简单间隔复习：首次 1 天后，之后 3 天、7 天，封顶 7 天；只在应用内判定是否到期。
enum ReviewScheduler {
    static let intervalsDays = [1, 3, 7]
    static let maxStage = intervalsDays.count - 1

    static func initialNextReviewDate(
        from createdAt: Date,
        calendar: Calendar = .current
    ) -> Date {
        calendar.date(byAdding: .day, value: intervalsDays[0], to: createdAt) ?? createdAt
    }

    static func nextAfterReview(
        stage: Int,
        now: Date,
        calendar: Calendar = .current
    ) -> (stage: Int, nextReviewDate: Date) {
        let nextStage = min(stage + 1, maxStage)
        let days = intervalsDays[nextStage]
        return (nextStage, calendar.date(byAdding: .day, value: days, to: now) ?? now)
    }

    static func resetForRemistake(
        now: Date,
        calendar: Calendar = .current
    ) -> (stage: Int, nextReviewDate: Date) {
        (0, calendar.date(byAdding: .day, value: intervalsDays[0], to: now) ?? now)
    }

    static func isDue(_ item: ReviewItem, now: Date) -> Bool {
        !item.isMastered && item.nextReviewDate <= now
    }

    static func dueItems(from items: [ReviewItem], now: Date) -> [ReviewItem] {
        items
            .filter { isDue($0, now: now) }
            .sorted { lhs, rhs in
                if lhs.nextReviewDate != rhs.nextReviewDate {
                    return lhs.nextReviewDate < rhs.nextReviewDate
                }
                return lhs.wordKey < rhs.wordKey
            }
    }
}
