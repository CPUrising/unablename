import Testing
@testable import EnglishCoach

struct SentenceChunkerTests {
    @Test func boundaries() {
        #expect(SentenceChunker.chunk(sentence: "  ").isEmpty)
        for n in 1...80 {
            let sentence = (1...n).map { "Word\($0)" }.joined(separator: " ")
            let parts = SentenceChunker.chunk(sentence: sentence)
            #expect(parts.count == min(3, (n + 7) / 8))
            #expect(parts.allSatisfy { !$0.text.isEmpty })
            #expect(parts.map(\.text).joined(separator: " ") == sentence)
        }
        #expect(SentenceChunker.chunk(sentence: "I like green apples and my brother likes red ones").last?.text == "and my brother likes red ones")
    }
}

extension SentenceChunkerTests {
    @Test func unpunctuatedNarration() {
        let expected = [
            "Once when I was six years old",
            "I saw a magnificent picture in a book",
            "called true stories from nature about the prime Eva forest"
        ]
        let parts = SentenceChunker.chunk(sentence: expected.joined(separator: " "))
        #expect(parts.map(\.text) == expected)
        let other = SentenceChunker.chunk(sentence: "After the school concert she walked home with her friends")
        #expect(other.last?.text == "she walked home with her friends")
    }
}
