import Testing
@testable import EnglishCoach

struct ReadingFeedbackTests {
    private func result(_ statuses: [WordAssessment.Status], extra: [String] = []) -> SpeakingAssessmentResult {
        let words = statuses.enumerated().map { WordAssessment(id: $0.offset, referenceWord: "go", status: $0.element) }
        return SpeakingScorer.score(
            resolved: .init(words: words, extraWords: extra, referenceWordCount: words.count,
                            recognizedWordCount: words.count - statuses.filter { $0 == .missing }.count + extra.count),
            referenceText: words.map(\.referenceWord).joined(separator: " "),
            recognizedText: "go", duration: 3)
    }

    @Test func nextAction() {
        let uncertain = WordAssessment.Status.unclear(heard: "so")
        let mixed = result(Array(repeating: .correct, count: 8) + [.missing, uncertain], extra: ["and"])
        let summary = ReadingFeedback(mixed, retryPending: false)
        #expect([summary.correct, summary.practice, summary.unclear] == [8, 1, 1])
        #expect(summary.next == .practice)
        #expect(ReadingFeedback(mixed, retryPending: true).next == .retry)
        #expect(ReadingFeedback(result([.correct]), retryPending: false).next == .chooseSentence)
        #expect(ReadingFeedback(result([.correct], extra: ["a"]), retryPending: false).next == .listen)
        #expect(ReadingFeedback(result([uncertain]), retryPending: true).next == .insufficient)
        #expect(ReadingFeedback(result([.correct, uncertain]), retryPending: false).next == .listen)
    }
}

extension ReadingFeedbackTests {
    @Test func preservesPositions() throws {
        let text = "“Go, go!” Don’t stop — it's 2 o’clock."
        let words = WordAligner.normalizeWords(text).enumerated().map {
            WordAssessment(id: $0.offset, referenceWord: $0.element, status: .correct)
        }
        let ranges = try #require(ReadingFeedback.ranges(in: text, words: words))
        #expect(ranges.map { String(text[$0]) } == ["Go", "go", "Don’t", "stop", "it's", "2", "o’clock"])
        #expect(ReadingFeedback.ranges(in: text + " now", words: words) == nil)
        #expect(ReadingFeedback.ranges(in: "No, go! Don’t stop — it's 2 o’clock.", words: words) == nil)
    }

    @Test func overrideSecondOccurrence() throws {
        let original = result([.correct, .unclear(heard: "no")])
        let changed = try #require(WordOverride.override(result: original, wordID: 1, decision: .incorrect(heard: "no")))
        #expect(changed.words[0] == original.words[0])
        let summary = ReadingFeedback(changed, retryPending: false)
        #expect([summary.correct, summary.practice, summary.unclear] == [1, 1, 0])
        #expect(summary.next == .practice)
    }
}
