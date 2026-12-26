import Foundation
import Testing
@testable import EnglishCoach

@MainActor
private final class PracticeSpy: PracticeAudioPlaying {
    var isPlaying = false
    var text = ""
    var url: URL?
    var playsOnceSlowly = false
    var playCount = 0
    func playSentence(audioURL: URL?, text: String, slow: Bool, loop: Bool) {
        isPlaying = true
        self.text = text
        playCount += 1
        url = audioURL
        playsOnceSlowly = slow && !loop
    }
    func playWord(_ word: String) { text = word; isPlaying = true }
    func stop() { isPlaying = false }
}

@MainActor
struct PracticeViewModelTests {
    @Test func transitions() throws {
        let spy = PracticeSpy()
        let plan = try #require(PracticePlanBuilder.makePlan(sentence: "I like green apples and my brother likes red ones",
            words: [.init(id: 0, referenceWord: "green", status: .missing)]))
        let vm = PracticeViewModel(plan: plan, demoAudioURL: nil, audioPlayer: spy)
        vm.playCurrentDemonstration()
        #expect(spy.text == "green")
        vm.toggleParentScript()
        vm.completeCurrentStep()
        #expect(!spy.isPlaying && !vm.isParentScriptExpanded)
        vm.goToChunk(1)
        vm.playCurrentDemonstration()
        #expect(spy.playsOnceSlowly && spy.text == plan.chunks[1].text)
        vm.goToPreviousChunk()
        #expect(!spy.isPlaying && vm.flow.step == .chunk(0))
        vm.goToCard(0)
        #expect(vm.flow.step == .wordCard(0))
        vm.skipCurrentStep()
        vm.skipCurrentStep()
        vm.completeCurrentStep()
        #expect(vm.flow.step == .finished)
        #expect(vm.flow.summary.practicedChunkCount == 1)
        #expect(vm.flow.summary.practicedCardCount == 1)
    }
}

extension PracticeViewModelTests {
    @Test func perfectRoundNeedsOnlyPlayback() throws {
        let spy = PracticeSpy()
        let url = URL(fileURLWithPath: "/custom.m4a")
        let plan = try #require(PracticePlanBuilder.makePlan(sentence: "Hello", words: [
            .init(id: 0, referenceWord: "Hello", status: .correct)
        ]))
        let vm = PracticeViewModel(plan: plan, demoAudioURL: url, audioPlayer: spy)
        #expect(vm.flow.step == .chunk(0))
        vm.playCurrentDemonstration()
        #expect(spy.url == nil && spy.playsOnceSlowly)
        vm.completeCurrentStep()
        vm.playCurrentDemonstration()
        #expect(spy.url == url && spy.playsOnceSlowly && spy.text == "Hello")
        #expect(spy.playCount == 2)
        spy.stop()
        vm.playCurrentDemonstration()
        #expect(spy.playCount == 3 && spy.playsOnceSlowly)
        vm.cancelAll()
        #expect(!spy.isPlaying)
    }
}
