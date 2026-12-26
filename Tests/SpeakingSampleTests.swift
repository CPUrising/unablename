import Foundation
import Testing
@testable import EnglishCoach

struct SpeakingSampleTests {
    @Test("内置目标句不少于 3 条且示范音频可从 App bundle 加载")
    func samplesLoad() {
        #expect(SpeakingSamples.all.count >= 3)
        #expect(Set(SpeakingSamples.all.map(\.id)).count == SpeakingSamples.all.count)
        #expect(SpeakingSamples.all.prefix(3).map(\.fileName) == ["demo-01.m4a", "demo-02.m4a", "demo-03.m4a"])

        for sample in SpeakingSamples.all {
            #expect(!sample.text.isEmpty)
            #expect(sample.demoAudioURL() != nil)
            #expect(!sample.fileName.isEmpty)
            #expect(sample.duration != nil)
            #expect(!sample.isCustom)
            #expect(sample.customID == nil)
        }
    }

    @Test("自定义目标句的示范音频与文件名标签来自上传文件")
    func customSampleUsesUploadedAudioURL() {
        let customID = UUID()
        let audioURL = URL(fileURLWithPath: "/tmp/uploaded-demo-\(customID.uuidString).m4a")
        let sample = SpeakingSample(
            customID: customID,
            text: "Hello there.",
            audioURL: audioURL,
            fileName: "傲慢0.m4a",
            duration: 3.2
        )

        #expect(sample.id == "custom-\(customID.uuidString)")
        #expect(sample.text == "Hello there.")
        #expect(sample.isCustom)
        #expect(sample.customID == customID)
        #expect(sample.fileName == "傲慢0.m4a")
        #expect(sample.duration == 3.2)
        #expect(sample.demoAudioURL() == audioURL)
        #expect(sample.demoAudioURL(in: Bundle.main) == audioURL)
    }
}
