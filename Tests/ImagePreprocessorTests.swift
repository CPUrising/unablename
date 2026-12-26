import Testing
import UIKit
@testable import EnglishCoach

struct ImagePreprocessorTests {
    @Test("最长边超过上限时按比例缩放")
    func scalesDownOversizedImage() {
        let landscape = ImagePreprocessor.scaledSize(for: CGSize(width: 4000, height: 3000))
        #expect(landscape == CGSize(width: 2048, height: 1536))

        let portrait = ImagePreprocessor.scaledSize(for: CGSize(width: 3000, height: 4000), maxDimension: 1000)
        #expect(portrait == CGSize(width: 750, height: 1000))
    }

    @Test("最长边未超过上限时保持原尺寸")
    func keepsSizeWithinLimit() {
        let size = CGSize(width: 1200, height: 900)
        #expect(ImagePreprocessor.scaledSize(for: size) == size)
        #expect(ImagePreprocessor.scaledSize(for: size, maxDimension: 1200) == size)
    }

    @Test("预处理返回非空 CGImage 且尺寸不超过上限")
    @MainActor
    func preparesImageWithinLimit() {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200))
        let image = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
        }

        let prepared = ImagePreprocessor.prepare(image, maxDimension: 100)
        #expect(prepared != nil)
        #expect(prepared?.width == 100)
        #expect(prepared?.height == 67)
    }
}
