import CoreGraphics
import Testing
import UIKit
@testable import EnglishCoach

private struct StubQuadDetector: QuadDetecting {
    let quad: HomeworkQuad?
    func detectQuad(in image: CGImage) -> HomeworkQuad? { quad }
}

private struct PassthroughCorrector: PerspectiveCorrecting {
    func correct(image: CGImage, quad: HomeworkQuad) -> CGImage? { image }
}

private struct FailingCorrector: PerspectiveCorrecting {
    func correct(image: CGImage, quad: HomeworkQuad) -> CGImage? { nil }
}

@MainActor
struct HomeworkCropTests {
    private func makeImage(width: Int = 120, height: Int = 80) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    @Test("默认内缩 6% 与整页四点")
    func defaultAndWholePagePoints() {
        let points = HomeworkQuad.defaultPoints
        #expect(points == [
            CGPoint(x: 0.06, y: 0.06),
            CGPoint(x: 0.94, y: 0.06),
            CGPoint(x: 0.94, y: 0.94),
            CGPoint(x: 0.06, y: 0.94),
        ])
        let whole = HomeworkQuad(points: HomeworkQuad.wholePagePoints)
        #expect(whole?.coversWholePage == true)
        let inset = HomeworkQuad(points: points)
        #expect(inset?.coversWholePage == false)
        #expect(HomeworkQuad(points: [.zero]) == nil)
    }

    @Test("像素换算与点级显示坐标互逆")
    func pixelAndDisplayMapping() {
        let quad = HomeworkQuad(points: HomeworkQuad.defaultPoints)!
        let pixels = quad.pixelPoints(in: CGSize(width: 200, height: 100))
        #expect(pixels[0] == CGPoint(x: 12, y: 6))
        #expect(pixels[2] == CGPoint(x: 188, y: 94))

        let imageRect = WorksheetRegionMapper.imageRect(
            container: CGSize(width: 200, height: 300),
            imageSize: CGSize(width: 100, height: 50)
        )
        #expect(imageRect == CGRect(x: 0, y: 100, width: 200, height: 100))
        let viewPoint = WorksheetRegionMapper.point(from: CGPoint(x: 0.25, y: 0.5), in: imageRect)
        #expect(viewPoint == CGPoint(x: 50, y: 150))
        #expect(WorksheetRegionMapper.normalized(viewPoint, in: imageRect) == CGPoint(x: 0.25, y: 0.5))
        #expect(WorksheetRegionMapper.normalized(CGPoint(x: 999, y: -50), in: imageRect) == CGPoint(x: 1, y: 0))
    }

    @Test("自动检测成功时替换角点，失败回退默认框")
    func detectionAndFallback() async {
        let image = makeImage()
        let detected = HomeworkQuad(
            topLeft: CGPoint(x: 0.1, y: 0.2),
            topRight: CGPoint(x: 0.9, y: 0.2),
            bottomRight: CGPoint(x: 0.9, y: 0.8),
            bottomLeft: CGPoint(x: 0.1, y: 0.8),
            confidence: 0.88
        )
        let found = HomeworkCropViewModel(originalImage: image, detector: StubQuadDetector(quad: detected))
        await found.detectIfNeeded()
        #expect(found.points == detected.points)
        #expect(found.detectionConfidence == 0.88)

        let missed = HomeworkCropViewModel(originalImage: image, detector: StubQuadDetector(quad: nil))
        await missed.detectIfNeeded()
        #expect(missed.points == HomeworkQuad.defaultPoints)
        #expect(missed.detectionConfidence == nil)
    }

    @Test("拖拽角点裁剪到 0...1，整页与默认切换")
    func movePointAndReset() {
        let viewModel = HomeworkCropViewModel(originalImage: makeImage(), detector: StubQuadDetector(quad: nil))
        viewModel.movePoint(at: 0, to: CGPoint(x: -0.5, y: 1.5))
        #expect(viewModel.points[0] == CGPoint(x: 0, y: 1))
        viewModel.movePoint(at: 9, to: CGPoint(x: 0.2, y: 0.2))
        #expect(viewModel.points.count == 4)

        viewModel.resetToWholePage()
        #expect(viewModel.coversWholePage)
        #expect(viewModel.points == HomeworkQuad.wholePagePoints)
    }

    @Test("整页直接返回原图，框选走透视校正，校正失败给出提示")
    func processPaths() async {
        let image = makeImage()
        let whole = HomeworkCropViewModel(originalImage: image, detector: StubQuadDetector(quad: nil))
        whole.resetToWholePage()
        let wholeOutput = await whole.process()
        #expect(wholeOutput === image)

        let cropped = HomeworkCropViewModel(originalImage: image, detector: StubQuadDetector(quad: nil), corrector: PassthroughCorrector())
        let output = await cropped.process()
        #expect(output != nil)
        #expect(cropped.errorMessage == nil)

        let failing = HomeworkCropViewModel(originalImage: image, detector: StubQuadDetector(quad: nil), corrector: FailingCorrector())
        let failed = await failing.process()
        #expect(failed == nil)
        #expect(failing.errorMessage?.contains("题图校正失败") == true)
    }

    @Test("Vision 检测在空白图返回 nil，Core Image 透视校正可输出图像")
    func systemDetectorAndCorrector() throws {
        let image = makeImage(width: 200, height: 200)
        let cgImage = try #require(image.cgImage)
        #expect(VisionQuadDetector().detectQuad(in: cgImage) == nil)

        let whole = try #require(HomeworkQuad(points: HomeworkQuad.wholePagePoints))
        let corrected = try #require(CoreImagePerspectiveCorrector().correct(image: cgImage, quad: whole))
        #expect(corrected.width > 0 && corrected.height > 0)

        let inset = try #require(HomeworkQuad(points: HomeworkQuad.insetRectPoints(inset: 0.25)))
        let cropped = try #require(CoreImagePerspectiveCorrector().correct(image: cgImage, quad: inset))
        #expect(cropped.width < corrected.width)
        #expect(cropped.height < corrected.height)
    }
}
