import AVFoundation
import Foundation
import Observation

@MainActor
protocol UserAudioPlaying: AnyObject {
    var isPlaying: Bool { get }
    func play(url: URL)
    func stop()
}

@MainActor
@Observable
final class UserAudioPlayer: NSObject, UserAudioPlaying, AVAudioPlayerDelegate {
    private(set) var isPlaying = false

    private var player: AVAudioPlayer?

    func play(url: URL) {
        stop()

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // 音频会话配置失败时仍尝试播放
        }

        guard let player = try? AVAudioPlayer(contentsOf: url) else {
            isPlaying = false
            return
        }

        self.player = player
        player.delegate = self
        player.prepareToPlay()
        isPlaying = player.play()
    }

    func stop() {
        player?.delegate = nil
        player?.stop()
        player = nil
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

    private func handlePlaybackEnded() {
        if let player, player.isPlaying { return }
        player = nil
        isPlaying = false
    }
}
