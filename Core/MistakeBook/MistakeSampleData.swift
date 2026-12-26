import Foundation

private struct MistakeSamplePayload: Decodable {
    struct WordDiff: Decodable {
        let referenceWord: String
        let outcome: String
        let heard: String?
    }

    struct Record: Decodable {
        let id: String
        let kind: String
        let daysAgo: Int
        let targetSentence: String?
        let recognizedText: String?
        let isScored: Bool?
        let gradeTitle: String?
        let totalScore: Int?
        let confirmedWordCount: Int?
        let referenceWordCount: Int?
        let confirmedCorrectCount: Int?
        let wordDiffs: [WordDiff]?
        let questionText: String?
        let explanationText: String?
    }

    let records: [Record]
}

/// 内置文本示例错题（口语 + 讲题），固定 id 便于重复载入幂等。
enum MistakeSampleData {
    static let resourceName = "sample-mistakes"

    static func loadRecords(from bundle: Bundle = .main, now: Date = Date()) -> [MistakeRecord]? {
        guard let url = bundle.url(forResource: resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return decode(data: data, now: now)
    }

    static func decode(data: Data, now: Date = Date()) -> [MistakeRecord]? {
        guard let payload = try? JSONDecoder().decode(MistakeSamplePayload.self, from: data) else {
            return nil
        }
        return buildRecords(from: payload, now: now)
    }

    private static func buildRecords(from payload: MistakeSamplePayload, now: Date) -> [MistakeRecord]? {
        let calendar = Calendar.current
        var records: [MistakeRecord] = []
        for record in payload.records {
            guard let id = UUID(uuidString: record.id),
                  let kind = MistakeRecordKind(rawValue: record.kind) else {
                return nil
            }
            let createdAt = calendar.date(byAdding: .day, value: -record.daysAgo, to: now) ?? now
            let diffs: [StoredWordDiff] = (record.wordDiffs ?? []).compactMap { diff in
                guard let outcome = StoredWordDiff.Outcome(rawValue: diff.outcome) else { return nil }
                return StoredWordDiff(referenceWord: diff.referenceWord, outcome: outcome, heard: diff.heard)
            }
            records.append(
                MistakeRecord(
                    id: id,
                    kindRaw: kind.rawValue,
                    createdAt: createdAt,
                    targetSentence: record.targetSentence ?? "",
                    recognizedText: record.recognizedText ?? "",
                    isScored: record.isScored ?? false,
                    gradeTitle: record.gradeTitle ?? "",
                    totalScore: record.totalScore ?? 0,
                    confirmedWordCount: record.confirmedWordCount ?? 0,
                    referenceWordCount: record.referenceWordCount ?? 0,
                    confirmedCorrectCount: record.confirmedCorrectCount ?? 0,
                    wordDiffsJSON: StoredWordDiff.encodeList(diffs),
                    questionText: record.questionText ?? "",
                    explanationText: record.explanationText ?? ""
                )
            )
        }
        return records
    }
}
