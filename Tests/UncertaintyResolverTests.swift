import Testing
@testable import EnglishCoach

struct UncertaintyResolverTests {
    private let sentence = "I usually go to school by bike."

    @Test("多候选命中目标词时降级为未确认")
    func multiCandidateHitDowngradesSubstitution() {
        let resolved = UncertaintyResolver.resolve(
            reference: sentence,
            recognized: "Are you kuru school by bike",
            alternativeTexts: ["I usually go to school by bike."]
        )

        #expect(resolved.words.map(\.status) == [
            .missing,
            .unclear(heard: "are"),
            .unclear(heard: "you"),
            .unclear(heard: "kuru"),
            .correct,
            .correct,
            .correct,
        ])
        #expect(resolved.extraWords.isEmpty)
        #expect(resolved.referenceWordCount == 7)
        #expect(resolved.recognizedWordCount == 6)
    }

    @Test("单候选且替换词发音相近时降级为未确认")
    func pronunciationSimilarSubstitutionDowngrades() {
        let resolved = UncertaintyResolver.resolve(
            reference: "I like apples",
            recognized: "I like apple"
        )

        #expect(resolved.words.map(\.status) == [
            .correct,
            .correct,
            .unclear(heard: "apple"),
        ])
    }

    @Test("差异明显的替换词保留为读错")
    func clearlyDifferentSubstitutionStaysWrong() {
        let resolved = UncertaintyResolver.resolve(
            reference: "I like apples",
            recognized: "I like bananas"
        )

        #expect(resolved.words.map(\.status) == [
            .correct,
            .correct,
            .substituted(heard: "bananas"),
        ])
    }

    @Test("单候选退化时仅依赖发音近似规则")
    func singleCandidateFallsBackToRulesOnly() {
        let resolved = UncertaintyResolver.resolve(
            reference: sentence,
            recognized: "Are you kuru school by bike",
            alternativeTexts: []
        )

        #expect(resolved.words.map(\.status) == [
            .missing,
            .substituted(heard: "are"),
            .substituted(heard: "you"),
            .substituted(heard: "kuru"),
            .correct,
            .correct,
            .correct,
        ])
    }

    @Test("漏读不因候选命中而降级")
    func deletionIsNotDowngraded() {
        let resolved = UncertaintyResolver.resolve(
            reference: "I like red apples",
            recognized: "I like apples",
            alternativeTexts: ["I like red apples"]
        )

        #expect(resolved.words.map(\.status) == [
            .correct,
            .correct,
            .missing,
            .correct,
        ])
    }

    @Test("多读不因候选命中而降级")
    func insertionIsNotDowngraded() {
        let resolved = UncertaintyResolver.resolve(
            reference: "I like apples",
            recognized: "I really like apples",
            alternativeTexts: ["I like apples"]
        )

        #expect(resolved.words.map(\.status) == [
            .correct,
            .correct,
            .correct,
        ])
        #expect(resolved.extraWords == ["really"])
    }
}
