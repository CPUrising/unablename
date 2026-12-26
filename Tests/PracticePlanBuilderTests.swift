import Testing
@testable import EnglishCoach

struct PracticePlanBuilderTests {
    @Test func mixed() throws {
        let words: [WordAssessment] = [
            .init(id: 0, referenceWord: "I", status: .correct),
            .init(id: 1, referenceWord: "See", status: .unclear(heard: "sea")),
            .init(id: 2, referenceWord: "see", status: .missing),
            .init(id: 3, referenceWord: "a", status: .missing),
            .init(id: 4, referenceWord: "cat", status: .substituted(heard: "dog"))
        ]
        let plan = try #require(PracticePlanBuilder.makePlan(sentence: "I See see a cat", words: words))
        #expect(plan.wordCards.map(\.word) == ["See", "a", "cat"])
        #expect(plan.wordCards.map(\.kind) == [.unclear, .weak, .weak])
        #expect(PracticePlanBuilder.makePlan(sentence: " ", words: words) == nil)
        #expect(PracticePlanBuilder.makePlan(sentence: "I", words: [words[0]])?.wordCards.isEmpty == true)
    }
}
