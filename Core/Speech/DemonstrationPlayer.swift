import AVFoundation
import Foundation
import Observation

@MainActor
protocol DemonstrationPlaying: AnyObject {
    var isPlaying: Bool { get }
    func play(audioURL: URL?, fallbackText: String)
    func stop()
}

@MainActor
@Observable
final class DemonstrationPlayer: NSObject, DemonstrationPlaying, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    private(set) var isPlaying = false

    private var audioPlayer: AVAudioPlayer?
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func play(audioURL: URL?, fallbackText: String) {
        stop()

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // 音频会话配置失败时仍尝试播放，让系统默认行为决定结果
        }

        if let audioURL, let player = try? AVAudioPlayer(contentsOf: audioURL) {
            audioPlayer = player
            player.delegate = self
            player.prepareToPlay()
            isPlaying = player.play()
            if isPlaying { return }
        }

        let utterance = AVSpeechUtterance(string: fallbackText)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        isPlaying = true
        synthesizer.speak(utterance)
    }

    func stop() {
        audioPlayer?.stop()
        audioPlayer = nil
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isPlaying = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.handlePlaybackEnded()
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor [weak self] in
            self?.handlePlaybackEnded()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.handlePlaybackEnded()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.handlePlaybackEnded()
        }
    }

    private func handlePlaybackEnded() {
        if synthesizer.isSpeaking { return }
        if let audioPlayer, audioPlayer.isPlaying { return }
        audioPlayer = nil
        isPlaying = false
    }
}
