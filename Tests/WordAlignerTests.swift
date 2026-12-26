import Testing
@testable import EnglishCoach

struct WordAlignerTests {
    @Test("归一化处理大小写、标点与弯引号")
    func normalizesText() {
        #expect(WordAligner.normalizeWords("  Hello, WORLD! Don’t stop.  ") == ["hello", "world", "don't", "stop"])
        #expect(WordAligner.normalizeWords("I like apples.") == ["i", "like", "apples"])
        #expect(WordAligner.normalizeWords("   ") == [])
    }

    @Test("完全匹配不产生编辑操作")
    func alignsExactMatch() {
        let alignment = WordAligner.align(reference: "The cat is sleeping.", recognized: "the cat is sleeping")

        #expect(alignment.matches == 4)
        #expect(alignment.editDistance == 0)
        #expect(alignment.referenceWords == ["the", "cat", "is", "sleeping"])
    }

    @Test("漏读词标记为 deletion")
    func alignsDeletion() {
        let alignment = WordAligner.align(reference: "I like red apples", recognized: "I like apples")

        #expect(alignment.deletions == 1)
        #expect(alignment.substitutions == 0)
        #expect(alignment.insertions == 0)
        #expect(alignment.operations.contains(.deletion(reference: "red")))
    }

    @Test("替换词标记为 substitution")
    func alignsSubstitution() {
        let alignment = WordAligner.align(reference: "I like apples", recognized: "I like apple")

        #expect(alignment.substitutions == 1)
        #expect(alignment.deletions == 0)
        #expect(alignment.insertions == 0)
        #expect(alignment.operations.contains(.substitution(reference: "apples", recognized: "apple")))
    }

    @Test("多读词标记为 insertion")
    func alignsInsertion() {
        let alignment = WordAligner.align(reference: "I like apples", recognized: "I really like apples")

        #expect(alignment.insertions == 1)
        #expect(alignment.substitutions == 0)
        #expect(alignment.deletions == 0)
        #expect(alignment.operations.contains(.insertion(recognized: "really")))
    }

    @Test("相同输入对齐结果确定")
    func alignmentIsDeterministic() {
        let first = WordAligner.align(reference: "a b c d", recognized: "a x c")
        let second = WordAligner.align(reference: "a b c d", recognized: "a x c")

        #expect(first == second)
        #expect(first.substitutions == 1)
        #expect(first.deletions == 1)
        #expect(first.insertions == 0)
    }
}
