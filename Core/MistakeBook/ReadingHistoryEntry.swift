import Foundation

struct ReadingHistoryEntry: Identifiable {
    let id: UUID
    let date: Date
    let sentence: String
    let grade: String
    let correct: Int
    let total: Int
    let words: [EvaluationWordSnapshot]
    let differencesOnly: Bool
    let reconstructed: Bool

    init(snapshot: EvaluationSnapshot) {
        id = snapshot.id
        date = snapshot.date
        let original = snapshot.targetSentence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        reconstructed = original.isEmpty
        sentence = reconstructed ? snapshot.words.map(\.referenceWord).joined(separator: " ") : original
        grade = snapshot.isInsufficient ? "未评分" : snapshot.gradeTitle ?? "未评分"
        correct = snapshot.words.filter { $0.status == .correct }.count
        total = snapshot.referenceWordCount
        words = snapshot.words
        differencesOnly = false
    }

    init(record: MistakeRecord) {
        id = record.id
        date = record.createdAt
        sentence = record.targetSentence
        reconstructed = false
        grade = record.isScored ? record.gradeTitle : "未评分"
        correct = record.confirmedCorrectCount
        total = record.referenceWordCount
        differencesOnly = true
        words = record.wordDiffs.compactMap { diff in
            guard let status = EvaluationWordStatus(rawValue: diff.outcome.rawValue) else { return nil }
            return EvaluationWordSnapshot(referenceWord: diff.referenceWord, status: status, heard: diff.heard)
        }
    }

    struct Day: Identifiable {
        let id: Date
        let entries: [ReadingHistoryEntry]
    }

    static func days(_ entries: [Self], calendar: Calendar = .current) -> [Day] {
        Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
            .map { date, items in
                Day(id: date, entries: items.sorted {
                    $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date
                })
            }
            .sorted { $0.id > $1.id }
    }
}
