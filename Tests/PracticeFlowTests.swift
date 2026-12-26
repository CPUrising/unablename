import Testing
@testable import EnglishCoach

struct PracticeFlowTests {
    @Test func navigation() {
        let sentence = "I like green apples and my brother likes red ones"
        let chunks = SentenceChunker.chunk(sentence: sentence)
        var flow = PracticeFlow(plan: .init(sentence: sentence, chunks: chunks, wordCards: [
            .init(word: "green", kind: .weak), .init(word: "red", kind: .unclear)
        ]))
        #expect(flow.step == .wordCard(0))
        flow.skipCurrent()
        #expect(flow.step == .wordCard(1))
        flow.completeCurrent()
        #expect(flow.step == .chunk(0))
        flow.moveToCard(1)
        flow.completeCurrent()
        flow.moveToChunk(1)
        flow.backToPreviousChunk()
        #expect(flow.step == .chunk(0))
        flow.completeCurrent()
        flow.skipCurrent()
        #expect(flow.step == .finished)
        #expect(flow.summary.practicedCardCount == 1)
        #expect(flow.summary.practicedChunkCount == 1)
        let plain = PracticeFlow(plan: .init(sentence: sentence, chunks: chunks, wordCards: []))
        #expect(plain.step == .chunk(0))
    }
}
