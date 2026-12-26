import AVFoundation
import Foundation
import Observation

@MainActor
protocol UserAudioPlaying: AnyObject {
    var isPlaying: Bool { get }
    func play(url: URL, completion: @escaping (Bool) -> Void)
    func stop()
}

@MainActor
@Observable
final class UserAudioPlayer: NSObject, UserAudioPlaying, AVAudioPlayerDelegate {
    private(set) var isPlaying = false

    private var player: AVAudioPlayer?

    private var completion: ((Bool) -> Void)?

    func play(url: URL, completion: @escaping (Bool) -> Void = { _ in }) {
        stop()

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // 音频会话配置失败时仍尝试播放
        }

        guard let player = try? AVAudioPlayer(contentsOf: url) else {
            completion(false)
            return
        }

        self.completion = completion
        self.player = player
        player.delegate = self
        player.prepareToPlay()
        isPlaying = player.play()
        if !isPlaying { finish(ObjectIdentifier(player), success: false) }
    }

    func stop() {
        completion = nil
        player?.delegate = nil
        player?.stop()
        player = nil
        isPlaying = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.finish(id, success: flag) }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.finish(id, success: false) }
    }

    nonisolated func audioPlayerBeginInterruption(_ player: AVAudioPlayer) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.finish(id, success: false) }
    }

    private func finish(_ id: ObjectIdentifier, success: Bool) {
        guard let player, ObjectIdentifier(player) == id else { return }
        let callback = completion
        stop()
        callback?(success)
    }
}
