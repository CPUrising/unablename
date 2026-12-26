import Foundation
import Testing
@testable import EnglishCoach

struct SpeakingSampleTests {
    @Test("内置目标句不少于 3 条且示范音频可从 App bundle 加载")
    func samplesLoad() {
        #expect(SpeakingSamples.all.count >= 3)
        #expect(Set(SpeakingSamples.all.map(\.id)).count == SpeakingSamples.all.count)

        for sample in SpeakingSamples.all {
            #expect(!sample.text.isEmpty)
            #expect(sample.demoAudioURL() != nil)
        }
    }
}
