import Foundation
import Testing
@testable import EnglishCoach

@MainActor
struct UserAudioPlayerTests {
    @Test("播放有效音频后进入播放态，停止后退出")
    func playsAndStops() throws {
        let url = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let player = UserAudioPlayer()

        player.play(url: url)
        #expect(player.isPlaying)

        player.stop()
        #expect(!player.isPlaying)
    }

    @Test("无效音频不进入播放态")
    func invalidAudioStaysStopped() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("invalid-user-audio-\(UUID().uuidString).m4a")
        let player = UserAudioPlayer()

        player.play(url: url)
        #expect(!player.isPlaying)
    }
}
