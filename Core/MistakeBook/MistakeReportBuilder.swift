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
