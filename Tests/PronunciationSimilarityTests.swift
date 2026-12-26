import Testing
@testable import EnglishCoach

struct PronunciationSimilarityTests {
    @Test("发音相近的词判为相似")
    func similarPairs() {
        #expect(PronunciationSimilarity.isSimilar("apple", "apples"))
        #expect(PronunciationSimilarity.isSimilar("red", "read"))
        #expect(PronunciationSimilarity.isSimilar("like", "look"))
        #expect(PronunciationSimilarity.isSimilar("is", "it"))
        #expect(PronunciationSimilarity.isSimilar("this", "these"))
        #expect(PronunciationSimilarity.isSimilar("cat", "cut"))
        #expect(PronunciationSimilarity.isSimilar("to", "two"))
        #expect(PronunciationSimilarity.isSimilar("school", "skul"))
    }

    @Test("发音差异明显的词不判为相似")
    func dissimilarPairs() {
        #expect(!PronunciationSimilarity.isSimilar("red", "apple"))
        #expect(!PronunciationSimilarity.isSimilar("go", "kuru"))
        #expect(!PronunciationSimilarity.isSimilar("usually", "you"))
        #expect(!PronunciationSimilarity.isSimilar("bike", "like"))
        #expect(!PronunciationSimilarity.isSimilar("cat", "hat"))
        #expect(!PronunciationSimilarity.isSimilar("elephant", "apple"))
    }

    @Test("大小写、标点与撇号归一后比较")
    func normalizesCaseAndPunctuation() {
        #expect(PronunciationSimilarity.isSimilar("Apple!", "apple"))
        #expect(PronunciationSimilarity.isSimilar("Don't", "dont"))
        #expect(PronunciationSimilarity.isSimilar("I'm", "im"))
        #expect(!PronunciationSimilarity.isSimilar("", "apple"))
        #expect(!PronunciationSimilarity.isSimilar("123", "123"))
    }
}
