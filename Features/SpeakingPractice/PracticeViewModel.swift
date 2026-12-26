import Foundation
import Observation

@MainActor @Observable
final class PracticeViewModel {
    let plan: PracticePlan
    private(set) var flow: PracticeFlow
    let audioPlayer: PracticeAudioPlaying
    let demoAudioURL: URL?
    var isParentScriptExpanded = false

    init(plan: PracticePlan, demoAudioURL: URL?, audioPlayer: PracticeAudioPlaying? = nil) {
        self.plan = plan
        self.demoAudioURL = demoAudioURL
        self.audioPlayer = audioPlayer ?? PracticeAudioPlayer()
        flow = PracticeFlow(plan: plan)
    }

    func playCurrentDemonstration() {
        switch flow.step {
        case .wordCard(let i): audioPlayer.playWord(plan.wordCards[i].word)
        case .chunk(let i):
            audioPlayer.playSentence(audioURL: nil, text: plan.chunks[i].text, slow: true, loop: false)
        case .finished:
            audioPlayer.playSentence(audioURL: demoAudioURL, text: plan.sentence, slow: true, loop: false)
        }
    }

    func stopDemonstration() { audioPlayer.stop() }
    func cancelAll() { stopDemonstration() }
    func toggleParentScript() { isParentScriptExpanded.toggle() }

    private func transition(_ change: (inout PracticeFlow) -> Void) {
        stopDemonstration()
        isParentScriptExpanded = false
        change(&flow)
    }

    func completeCurrentStep() { transition { $0.completeCurrent() } }
    func skipCurrentStep() { transition { $0.skipCurrent() } }
    func goToChunk(_ i: Int) { transition { $0.moveToChunk(i) } }
    func goToCard(_ i: Int) { transition { $0.moveToCard(i) } }
    func goToPreviousChunk() { transition { $0.backToPreviousChunk() } }
}
