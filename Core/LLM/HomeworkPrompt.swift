import Foundation

struct LLMMessage: Equatable {
    enum Role: String {
        case system
        case user
    }

    let role: Role
    let content: String
}

enum HomeworkPrompt {
    static let sectionTitles = ["题目大意", "知识点", "解题步骤", "参考答案", "辅导提示"]


    static func makeMessages(questionText: String) -> [LLMMessage]? {
        let trimmed = questionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let system = """
        你是一位耐心、专业的小学英语老师，正在帮助英语基础不自信的家长辅导 3–6 年级孩子的英语作业。
        请用简洁易懂的中文分步讲解这道题，必须覆盖：
        1. 题目大意与中文翻译
        2. 涉及的知识点
        3. 解题步骤
        4. 参考答案
        5. 给家长的辅导提示与易错点
        依次使用以下五个标题，每个标题独占一行，不加序号、冒号或 Markdown，正文从下一行开始：
        \(sectionTitles.joined(separator: "\n"))
        不要编造题目中没有的信息，只输出与这道题相关的讲解，不使用 Markdown 表格。
        """

        let user = "请讲解下面这道英语作业题：\n\n\(trimmed)"
        return [
            LLMMessage(role: .system, content: system),
            LLMMessage(role: .user, content: user),
        ]
    }
}
