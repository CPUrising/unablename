import Foundation

enum SpeakingFeedbackPrompt {
    static func makeMessages(result: SpeakingAssessmentResult) -> [LLMMessage]? {
        let reference = result.referenceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reference.isEmpty else { return nil }

        let system = """
        你是一位温和的小学英语口语老师，正在帮助家长辅导 3–6 年级孩子练习英语跟读。
        请根据给出的目标句、孩子的朗读识别文本、等级与逐词对比，用简洁中文给出 2–4 条可执行的纠正建议：
        1. 针对漏读或读错给出整句练习建议。逐词反馈已单独提供，不列举具体单词、识别结果或逐词问题
        2. "没听清（本次未评）"的词不是读错：可以建议在安静环境靠近手机再读一遍，或直接不提，绝不能描述成读错
        3. 若多读了词，提醒孩子只读目标句中的词
        4. 若语速偏慢或停顿较多，给出跟读节奏建议
        5. 先肯定做得好的地方，语气鼓励；若本次未评分，只建议靠近手机、在安静环境完整重读，或重新选择更清晰的音频
        禁止：把"没听清"说成读错；要求家长或老师先确认后才能继续；评价音标、重音、语调等发音细节；编造未出现的信息；不使用 Markdown 表格。
        """

        var details: [String] = [
            "目标句：\(reference)",
            "识别文本：\(result.recognizedText)",
            "已确认词数：\(result.confirmedWordCount)/\(result.referenceWordCount)",
            "等级：\(result.grade?.title ?? "本次未评分")",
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

        let unclearWords = result.words.compactMap { word -> String? in
            guard case .unclear(let heard) = word.status else { return nil }
            return "\(word.referenceWord)（听到：\(heard)）"
        }
        if !unclearWords.isEmpty {
            details.append("没听清的词（本次未评，不要说成读错）：\(unclearWords.joined(separator: ", "))")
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
