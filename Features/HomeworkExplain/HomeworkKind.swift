import Foundation

enum HomeworkKind: String, CaseIterable {
    case choice = "选择题"
    case fill = "填空题"
    case reading = "阅读理解"
    case order = "连词成句"
    case translation = "翻译题"
    case writing = "写作题"
    case other = "其他"
    case unknown = "待分类"

    static func suggest(_ question: String) -> Self {
        let text = question.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        func has(_ cues: String...) -> Bool { cues.contains { text.contains($0) } }
        func matches(_ pattern: String) -> Bool {
            text.range(of: pattern, options: .regularExpression) != nil
        }
        var kinds = Set<Self>()
        if has("阅读理解", "阅读短文", "read the passage", "read and answer", "read the story",
               "read the text", "read and choose", "read the following passage") { kinds.insert(.reading) }
        if has("连词成句", "排列成句", "rearrange the words", "put the words in", "unscramble", "make a sentence with") {
            kinds.insert(.order)
        }
        if has("翻译", "译成", "英译汉", "汉译英", "translate ") { kinds.insert(.translation) }
        if has("作文", "写作", "看图写话", "write a short", "write about", "write an essay", "write a paragraph") {
            kinds.insert(.writing)
        }
        if has("填空题", "选择题") && !kinds.isEmpty { return .unknown }
        if kinds.count > 1 { return .unknown }
        if let specific = kinds.first { return specific }
        // 只有缺少明确指令时才根据短文和紧随其后的提问推断。
        if matches(#"[a-z]{2,}[.!]\s+[a-z].*?[a-z]{2,}[.!]\s+(?:question:\s*)?(?:who|what|where|when|why|how|which)\b[^?]*\?"#) {
            return .reading
        }
        if has("选择题", "单项选择", "选词填空", "choose the", "choose one", "multiple choice") ||
            matches(#"(?:^|\s|[(（])a[.、:：)）].*?(?:\s|[(（])b[.、:：)）]"#) { return .choice }
        if has("填空", "填入", "fill in", "fill the blank", "complete the sentences", "__", "＿＿") {
            return .fill
        }
        return .unknown
    }
}
