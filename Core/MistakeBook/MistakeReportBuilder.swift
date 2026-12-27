import Foundation

struct WeakWordStat: Equatable, Identifiable {
    let word: String
    let count: Int

    var id: String { word.lowercased() }
}

struct WeakWordAggregate: Equatable {
    let word: String
    let count: Int
    let firstDate: Date
}

struct TrendPoint: Equatable, Identifiable {
    let date: Date
    let totalScore: Int

    var id: Date { date }
}

/// 学习报告的纯计算：只从已保存记录派生，不接触存储与界面。
/// 薄弱词只统计口语记录中的读错/漏读；未确认词只进观察项。
enum MistakeReportBuilder {
    static func weakWords(from records: [MistakeRecord]) -> [WeakWordStat] {
        weakWordAggregates(from: records).map { WeakWordStat(word: $0.word, count: $0.count) }
    }

    static func weakWordAggregates(from records: [MistakeRecord]) -> [WeakWordAggregate] {
        var aggregates: [String: WeakWordAggregate] = [:]
        let sortedRecords = records
            .filter { $0.kind == .speaking }
            .sorted { $0.createdAt < $1.createdAt }

        for record in sortedRecords {
            for diff in record.wordDiffs where diff.outcome == .substituted || diff.outcome == .missing {
                let key = diff.referenceWord.lowercased()
                if let existing = aggregates[key] {
                    aggregates[key] = WeakWordAggregate(
                        word: existing.word,
                        count: existing.count + 1,
                        firstDate: min(existing.firstDate, record.createdAt)
                    )
                } else {
                    aggregates[key] = WeakWordAggregate(
                        word: diff.referenceWord,
                        count: 1,
                        firstDate: record.createdAt
                    )
                }
            }
        }

        return aggregates.values.sorted { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            return lhs.word.lowercased() < rhs.word.lowercased()
        }
    }

    static func observations(from records: [MistakeRecord]) -> [WeakWordStat] {
        var counts: [String: (word: String, count: Int)] = [:]
        for record in records where record.kind == .speaking {
            for diff in record.wordDiffs where diff.outcome == .unclear {
                let key = diff.referenceWord.lowercased()
                if let existing = counts[key] {
                    counts[key] = (existing.word, existing.count + 1)
                } else {
                    counts[key] = (diff.referenceWord, 1)
                }
            }
        }
        return counts.map { WeakWordStat(word: $0.value.word, count: $0.value.count) }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.word.lowercased() < rhs.word.lowercased()
            }
    }

    static func trendPoints(from records: [MistakeRecord]) -> [TrendPoint] {
        records
            .filter { $0.kind == .speaking && $0.isScored }
            .sorted { $0.createdAt < $1.createdAt }
            .map { TrendPoint(date: $0.createdAt, totalScore: $0.totalScore) }
    }

    static func targetSentences(forWord word: String, from records: [MistakeRecord]) -> [String] {
        let key = word.lowercased()
        var sentences: [String] = []
        for record in records.sorted(by: { $0.createdAt < $1.createdAt }) where record.kind == .speaking {
            let contains = record.wordDiffs.contains { diff in
                (diff.outcome == .substituted || diff.outcome == .missing)
                    && diff.referenceWord.lowercased() == key
            }
            if contains, !record.targetSentence.isEmpty, !sentences.contains(record.targetSentence) {
                sentences.append(record.targetSentence)
            }
        }
        return sentences
    }
}

enum WeakWordPeriod: Int, CaseIterable {
    case three = 3, week = 7, month = 30

    var title: String { self == .month ? "最近一个月" : "最近\(rawValue)天" }

    func dates(through now: Date, calendar: Calendar = .current) -> Range<Date> {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: 1 - rawValue, to: today)!
        let end = calendar.date(byAdding: .day, value: 1, to: today)!
        return start..<end
    }
}

struct SavedLearningSummary {
    let periodCount: Int
    let homeworkCount: Int
    let entries: [ReadingHistoryEntry]
    var speakingCount: Int { entries.count }
    let weakWords: [WeakWordStat]
    let observations: [WeakWordStat]
    struct ReadingPoint: Identifiable {
        let id: UUID
        let date: Date
        let correct: Int
        let total: Int
        var correctShare: Double { Double(correct) / Double(total) }

        init?(id: UUID, date: Date, correct: Int, total: Int) {
            guard total > 0, (0...total).contains(correct) else { return nil }
            self.id = id
            self.date = date
            self.correct = correct
            self.total = total
        }
    }
    let points: [ReadingPoint]

    init(homework: Int, readings: [EvaluationSnapshot], wordDates: Range<Date>? = nil) {
        homeworkCount = homework
        entries = readings.map(ReadingHistoryEntry.init(snapshot:))
        var weak: [String: Int] = [:]
        var unclear: [String: Int] = [:]
        var trend: [ReadingPoint] = []
        var count = 0
        for reading in readings {
            let scored = !reading.isInsufficient && reading.gradeTitle != nil
            if scored, let point = ReadingPoint(id: reading.id, date: reading.date,
                correct: reading.words.filter { $0.status == .correct }.count,
                total: reading.referenceWordCount) {
                trend.append(point)
            }
            guard wordDates?.contains(reading.date) ?? true else { continue }
            count += 1
            for word in reading.words {
                let key = word.referenceWord.lowercased()
                switch word.status {
                case .unclear: unclear[key, default: 0] += 1
                case .missing, .substituted:
                    if scored { weak[key, default: 0] += 1 }
                case .correct: break
                }
            }
        }
        periodCount = count
        func ranked(_ counts: [String: Int]) -> [WeakWordStat] {
            counts.map { WeakWordStat(word: $0.key, count: $0.value) }
                .sorted { $0.count == $1.count ? $0.word < $1.word : $0.count > $1.count }
        }
        weakWords = ranked(weak)
        observations = ranked(unclear)
        points = trend.sorted { $0.date < $1.date }
    }

    init(records: [MistakeRecord], wordDates: Range<Date>? = nil) {
        homeworkCount = records.filter { $0.kind == .homework }.count
        entries = records.filter { $0.kind == .speaking }.map(ReadingHistoryEntry.init(record:))
        let recent = records.filter { $0.kind == .speaking && (wordDates?.contains($0.createdAt) ?? true) }
        periodCount = recent.count
        weakWords = MistakeReportBuilder.weakWords(from: recent.filter(\.isScored))
        observations = MistakeReportBuilder.observations(from: recent)
        points = records.filter { $0.kind == .speaking && $0.isScored }
            .sorted { $0.createdAt < $1.createdAt }
            .compactMap { ReadingPoint(id: $0.id, date: $0.createdAt, correct: $0.confirmedCorrectCount,
                                total: $0.referenceWordCount) }
    }

    var suggestion: String? {
        if let first = weakWords.first {
            return "一起听一遍 \(first.word)，再请孩子把原句读一遍。"
        }
        if !observations.isEmpty {
            return "有些词没听清，可以找个安静的地方再读一次。"
        }
        return nil
    }
}

struct DailyReading: Identifiable {
    let date: Date
    var id: Date { date }
    let correct: Int
    let total: Int
    var correctShare: Double { Double(correct) / Double(total) }

    static func group(_ points: [SavedLearningSummary.ReadingPoint], within dates: Range<Date>? = nil,
                      calendar: Calendar = .current) -> [Self] {
        let included = dates.map { range in points.filter { range.contains($0.date) } } ?? points
        return Dictionary(grouping: included) { calendar.startOfDay(for: $0.date) }
            .map { day, readings in
                Self(date: day, correct: readings.reduce(0) { $0 + $1.correct },
                     total: readings.reduce(0) { $0 + $1.total })
            }
            .sorted { $0.date < $1.date }
    }
}
