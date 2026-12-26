import AVFoundation
import Observation

@MainActor
protocol PracticeAudioPlaying: AnyObject {
    var isPlaying: Bool { get }
    func playSentence(audioURL: URL?, text: String, slow: Bool, loop: Bool)
    func playWord(_ word: String)
    func stop()
}

@MainActor @Observable
final class PracticeAudioPlayer: NSObject, PracticeAudioPlaying, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    private(set) var isPlaying = false
    private let voice = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var current: AVSpeechUtterance?
    private var loopEnabled = false

    func playWord(_ word: String) {
        playSentence(audioURL: nil, text: word, slow: true, loop: false)
    }

    func playSentence(audioURL: URL?, text: String, slow: Bool, loop: Bool) {
        stop()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
        try? session.setActive(true)
        if let audioURL, audioURL.isFileURL, let file = try? AVAudioPlayer(contentsOf: audioURL) {
            file.delegate = self
            file.enableRate = true
            file.rate = slow ? 0.75 : 1
            file.numberOfLoops = loop ? -1 : 0
            if file.play() {
                player = file
                isPlaying = true
                return
            }
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        voice.delegate = self
        loopEnabled = loop
        speak(text, rate: slow ? 0.35 : AVSpeechUtteranceDefaultSpeechRate)
    }

    private func speak(_ text: String, rate: Float) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = rate
        current = utterance
        isPlaying = true
        voice.speak(utterance)
    }

    func stop() {
        loopEnabled = false
        current = nil
        player?.stop()
        player = nil
        voice.stopSpeaking(at: .immediate)
        isPlaying = false
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, let active = self.current, ObjectIdentifier(active) == id else { return }
            if self.loopEnabled {
                self.speak(active.speechString, rate: active.rate)
            } else {
                self.stop()
            }
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let active = self.player, ObjectIdentifier(active) == id else { return }
            self.stop()
        }
    }
}
