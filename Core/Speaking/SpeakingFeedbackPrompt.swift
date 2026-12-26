import Foundation

enum SpeakingFeedbackPrompt {
    static func makeMessages(result: SpeakingAssessmentResult) -> [LLMMessage]? {
        let reference = result.referenceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reference.isEmpty else { return nil }

        let system = """
        你是一位温和的小学英语口语老师，正在帮助家长辅导 3–6 年级孩子练习英语跟读。
        请根据给出的目标句、孩子的朗读识别文本、评分与逐词对比，用简洁中文给出 2–4 条可执行的纠正建议：
        1. 指出漏读或读错的词，并说明可以怎么练习
        2. 若多读了词，提醒孩子只读目标句中的词
        3. 若语速偏慢或停顿较多，给出跟读节奏建议
        4. 先肯定做得好的地方，语气鼓励
        只依据提供的数据，不要编造未出现的发音细节，不使用 Markdown 表格。
        """

        var details: [String] = [
            "目标句：\(reference)",
            "识别文本：\(result.recognizedText)",
            String(
                format: "完整度：%d%%，准确度：%d%%，流利度：%d%%，总分：%d",
                result.completenessPercent,
                result.accuracyPercent,
                result.fluencyPercent,
                result.totalScore
            ),
            String(format: "语速：%.0f 词/分钟，录音时长：%.1f 秒", result.wordsPerMinute, result.duration),
        ]

        if let averagePauseDuration = result.averagePauseDuration {
            details.append(String(format: "平均停顿：%.2f 秒", averagePauseDuration))
        }

        let missingWords = result.words.filter { $0.status == .missing }.map(\.referenceWord)
        if !missingWords.isEmpty {
            details.append("漏读词：\(missingWords.joined(separator: ", "))")
        }

        let substitutedWords = result.words.compactMap { word -> String? in
            guard case .substituted(let heard) = word.status else { return nil }
            return "\(word.referenceWord) -> \(heard)"
        }
        if !substitutedWords.isEmpty {
            details.append("读错词（目标 -> 听到）：\(substitutedWords.joined(separator: ", "))")
        }

        if !result.extraWords.isEmpty {
            details.append("多读词：\(result.extraWords.joined(separator: ", "))")
        }

        return [
            LLMMessage(role: .system, content: system),
            LLMMessage(role: .user, content: details.joined(separator: "\n")),
        ]
    }
}
