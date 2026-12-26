import Foundation
import Testing
@testable import EnglishCoach

struct HomeworkPromptTests {
    @Test("提示词包含题目文本与五个讲解要点")
    func buildsMessages() throws {
        let messages = try #require(HomeworkPrompt.makeMessages(questionText: "  She goes to school.  "))

        #expect(messages.count == 2)
        #expect(messages[0].role == .system)
        #expect(messages[1].role == .user)
        #expect(messages[1].content.contains("She goes to school."))

        for keyword in ["中文翻译", "知识点", "解题步骤", "参考答案", "辅导提示"] {
            #expect(messages[0].content.contains(keyword))
        }
    }

    @Test("空白题目文本被拒绝")
    func rejectsBlankText() {
        #expect(HomeworkPrompt.makeMessages(questionText: " \n\t ") == nil)
        #expect(HomeworkPrompt.makeMessages(questionText: "") == nil)
    }
}

extension HomeworkPromptTests {
    @Test func parseOnlyExplicitSections() throws {
        let body = "题目大意\n她每天去上学。\n知识点\n一般现在时\n解题步骤\n找到主语。\n检查动词。\n参考答案\nB. goes\n辅导提示\n换主语试试。"
        let parts = try #require(ExplanationSection.parse(body))
        #expect(parts.map(\.title) == HomeworkPrompt.sectionTitles)
        #expect(parts[2].content == "找到主语。\n检查动词。")
        #expect(parts[3].content == "B. goes")
        #expect(ExplanationSection.parse("A. go\nB. goes") == nil)
        #expect(ExplanationSection.parse("前言\n" + body) == nil)
        #expect(ExplanationSection.parse(body + "\n参考答案\nA") == nil)
        #expect(ExplanationSection.parse(body.replacingOccurrences(of: "B. goes", with: " ")) == nil)
    }
}
