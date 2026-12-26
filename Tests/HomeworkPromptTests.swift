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
