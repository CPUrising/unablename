import Foundation
import Testing
@testable import EnglishCoach

struct AudioFileValidatorTests {
    @Test("可读取内置示范音频时长")
    func readsDurationOfValidAudio() throws {
        let url = try #require(SpeakingSamples.all.first?.demoAudioURL())
        let duration = AudioFileValidator.duration(of: url)
        #expect(duration != nil)
        #expect((duration ?? 0) > 1.0)
    }

    @Test("非音频或不存在文件返回 nil")
    func rejectsInvalidAudio() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("invalid-audio-\(UUID().uuidString).m4a")
        try Data("not audio".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(AudioFileValidator.duration(of: url) == nil)
        let missingURL = URL(fileURLWithPath: "/tmp/nonexistent-\(UUID().uuidString).m4a")
        #expect(AudioFileValidator.duration(of: missingURL) == nil)
    }
}
