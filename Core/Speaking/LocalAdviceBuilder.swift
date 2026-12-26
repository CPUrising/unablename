import Foundation

enum LocalAdviceBuilder {
    static func build(from result: SpeakingAssessmentResult) -> String {
        var suggestions: [String] = []

        let missingWords = result.words
            .filter { $0.status == .missing }
            .map(\.referenceWord)
        if !missingWords.isEmpty {
            suggestions.append(
                "漏读了 \(missingWords.count) 个词：\(missingWords.joined(separator: "、"))。可以先听示范，再逐词跟读，注意不要跳词。"
            )
        }

        let substitutedWords = result.words.compactMap { word -> String? in
            guard case .substituted(let heard) = word.status else { return nil }
            return "\(word.referenceWord)（听到：\(heard)）"
        }
        if !substitutedWords.isEmpty {
            suggestions.append(
                "这些词可能读得不够准确：\(substitutedWords.joined(separator: "、"))。放慢一点速度，模仿示范的发音多读几遍。"
            )
        }

        if !result.extraWords.isEmpty {
            suggestions.append(
                "多读了：\(result.extraWords.joined(separator: "、"))。跟读时只读出目标句中的词。"
            )
        }

        if result.fluency < 0.7, result.recognizedWordCount > 0 {
            if let averagePause = result.averagePauseDuration, averagePause >= 0.8 {
                suggestions.append(
                    "朗读中的停顿较多（平均停顿约 \(String(format: "%.1f", averagePause)) 秒）。可以按意群断开练习，再尝试连贯读出整句。"
                )
            } else {
                suggestions.append(
                    "整体语速偏慢（约 \(Int(result.wordsPerMinute.rounded())) 词/分钟）。熟悉句子后，试着稍微加快一点，让朗读更连贯。"
                )
            }
        }

        if suggestions.isEmpty {
            if result.totalScore >= 90 {
                suggestions.append("朗读完整、准确又流利，表现很棒！可以尝试换一句新的目标句继续练习。")
            } else {
                suggestions.append("整体完成得不错，可以再听一遍示范并跟读一次，让发音更稳定。")
            }
        } else if result.totalScore >= 85 {
            suggestions.append("整体表现不错，改正上面几点后会更棒。")
        }

        return suggestions.joined(separator: "\n")
    }
}
