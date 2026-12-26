import Foundation
import Testing
@testable import EnglishCoach

@MainActor
struct PracticeAudioPlayerTests {
    @Test func repeatedStop() async {
        let audio = PracticeAudioPlayer()
        for _ in 0..<2 {
            audio.playWord("cat")
            audio.playSentence(audioURL: URL(fileURLWithPath: "/missing.m4a"), text: "A cat", slow: true, loop: false)
            #expect(audio.isPlaying)
            audio.stop()
            audio.stop()
            await Task.yield()
            #expect(!audio.isPlaying)
        }
    }
}
