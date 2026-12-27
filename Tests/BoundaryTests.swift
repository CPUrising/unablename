import Foundation
import Testing
@testable import EnglishCoach

struct BoundaryTests {
    let times = [SpeechTiming(text: "that a", start: 0, end: 1),
                 SpeechTiming(text: "cat", start: 2, end: 3)]
    @Test func groupedWords() {
        let words = ["that","a","cat"]
        #expect(SpeechTiming.mapped(times, words: words, duration: 3)?.count == 3)
        #expect(SpeechTiming.mapped(times, words: ["that","a","dog"], duration: 3) == nil)
        #expect(SpeechTiming.mapped(times, words: words, duration: 2) == nil)
        let draft = SentenceSplit.suggest(text: "that\na cat", duration: 3, pauses: [], timings: times)
        #expect(draft.clips.map(\.end) == [1.5, 3])
    }
}

extension BoundaryTests {
    @Test func retryCleanup() async throws {
        let source = try #require(SpeakingSamples.all.first?.demoAudioURL())
        var calls: [URL] = []
        let value = try await LocalImportRetry.recognize(source) { url in
            calls.append(url)
            if url == source { throw SpeakingError.emptyTranscript }
            let a = try #require(AudioFileValidator.duration(of: source))
            let b = try #require(AudioFileValidator.duration(of: url))
            #expect(abs(a - b) < 0.05)
            return SpeechTranscript(text: "Hi")
        }
        #expect(value.text == "Hi" && calls.count == 2)
        #expect(!FileManager.default.fileExists(atPath: calls[1].path))
        for error in [SpeakingError.speechPermissionDenied, .speechRecognitionUnavailable] {
            calls = []
            do {
                _ = try await LocalImportRetry.recognize(source) { url in calls.append(url); throw error }
                Issue.record("不应重试")
            } catch { #expect(calls == [source]) }
        }
        do {
            _ = try await LocalImportRetry.recognize(source) { _ in throw CancellationError() }
            Issue.record("未取消")
        } catch is CancellationError {}
    }
}

extension BoundaryTests {
    @Test func onlyIndices() throws {
        let plan = SemanticCuts("Hello there. Come here!")
        #expect(try plan.parse("[2]") == [2])
        #expect(plan.messages.last?.content == "1 Hello\n2 there.\n3 Come\n4 here!")
        for value in ["[0]", "[2,2]", "[4]", "[2,1]", "[2.0]", "[1,]", "[true]", "{\"cuts\":[2]}", "Hello"] {
            #expect(throws: BoundaryError.self) { try plan.parse(value) }
        }
    }
}

extension BoundaryTests {
    @Test func keepManualBoundaries() throws {
        let draft = SentenceSplit(duration: 5, clips: [
            SentenceClip(start: 0, end: 1, text: "First."),
            SentenceClip(start: 1, end: 5, text: "Hello,  Sam! Welcome home.")])
        let changed = try draft.subdividing(1, after: [2], timings: [])
        #expect(changed.clips.map(\.text) == ["First.", "Hello,  Sam!", "Welcome home."])
        #expect(changed.clips.first == draft.clips.first)
        #expect(changed.clips.map(\.end) == [1,3,5])
        #expect(SemanticCuts("Look at New York").protected(3))
        let grouped = SentenceSplit(duration: 3, clips: [SentenceClip(start: 0, end: 3, text: "that a cat")])
        #expect(throws: BoundaryError.blocked) { try grouped.subdividing(0, after: [1], timings: times) }
    }
}

extension BoundaryTests {
    @Test func energyCorrection() {
        var levels = [Float](repeating: 0.1, count: 200)
        levels[100] = 0.099
        levels[115] = 0
        #expect(SentenceSplit.refined(left: 0.8, right: 1.2, levels: levels) == 1)
        levels[106] = 0.01
        #expect(SentenceSplit.refined(left: 0.8, right: 1.2, levels: levels) == 1.065)
        #expect(SentenceSplit.refined(left: 0.99, right: 1.01, levels: levels) == 1)
        #expect(SentenceSplit.refined(left: 0.94, right: 1.06, levels: levels) == 1)
        #expect(SentenceSplit.refined(left: 0.8, right: 1.2, levels: [Float](repeating: 0, count: 200)) == 1)
    }
}

extension BoundaryTests {
    @Test(arguments: ["When I was six years old, I saw a magnificent picture.",
                      "We went home. It was late.", "we went home it was late", "Come here."])
    func modeChangesOnlyInstructions(text: String) throws {
        let sentence = SemanticCuts(text)
        let phrase = SemanticCuts(text, mode: .phrase)
        #expect(sentence.mode == .sentence)
        #expect(sentence.messages.first?.content.contains("只在两个独立完整句子之间切分") == true)
        #expect(phrase.messages.first?.content.contains("自然意群") == true)
        #expect(sentence.messages.last?.content == phrase.messages.last?.content)
        #expect(try sentence.parse("[]").isEmpty)
        #expect(try phrase.parse("[]").isEmpty)
    }
}

extension BoundaryTests {
    @Test(arguments: SemanticCuts.Mode.allCases)
    func preserveDraft(mode: SemanticCuts.Mode) throws {
        let text = "When I was six years old, I saw a magnificent picture."
        let original = SentenceSplit(duration: 8, clips: [
            SentenceClip(start: 0, end: 1, text: "Before."),
            SentenceClip(start: 1, end: 7, text: text, selected: false),
            SentenceClip(start: 7, end: 8, text: "After.")])
        let plan = SemanticCuts(text, mode: mode)
        let unchanged = try original.subdividing(1, after: plan.parse("[]"), timings: [])
        #expect(unchanged.clips == original.clips)
        #expect(throws: BoundaryError.invalid) { try plan.parse("[6,6]") }
        let result = try original.subdividing(1, after: plan.parse("[6]"), timings: [])
        #expect(result.clips[1].start == 1 && result.clips[2].end == 7)
        #expect(result.clips[1].text == "When I was six years old,")
        #expect(!result.clips[1].selected && !result.clips[2].selected)
        #expect(original.clips.count == 3 && original.clips[1].text == text)
    }
}
