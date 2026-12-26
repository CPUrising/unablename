import Testing
import UIKit
@testable import EnglishCoach

@MainActor
struct HomeworkSampleTests {
    @Test("内置示例题目不少于 3 条且图片可从 App bundle 加载")
    func samplesLoad() {
        #expect(HomeworkSamples.all.count >= 3)
        #expect(Set(HomeworkSamples.all.map(\.id)).count == HomeworkSamples.all.count)

        for sample in HomeworkSamples.all {
            #expect(!sample.title.isEmpty)
            #expect(HomeworkSamples.image(for: sample) != nil)
        }
    }
}
