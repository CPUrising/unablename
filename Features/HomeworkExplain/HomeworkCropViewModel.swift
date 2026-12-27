import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class HomeworkCropViewModel {
    let originalImage: UIImage
    /// 归一化角点，顺序固定：左上、右上、右下、左下。
    var points: [CGPoint] = HomeworkQuad.defaultPoints
    private(set) var detectionConfidence: Float?
    private(set) var errorMessage: String?
    private(set) var isProcessing = false

    private var didDetect = false
    private let detector: QuadDetecting
    private let corrector: PerspectiveCorrecting

    init(
        originalImage: UIImage,
        detector: QuadDetecting = VisionQuadDetector(),
        corrector: PerspectiveCorrecting = CoreImagePerspectiveCorrector()
    ) {
        self.originalImage = Self.normalizedUp(originalImage)
        self.detector = detector
        self.corrector = corrector
    }

    /// 拍平 EXIF 方向，保证归一化角点与 `cgImage` 像素坐标一致。
    static func normalizedUp(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let pixelSize = CGSize(
            width: image.size.width * image.scale,
            height: image.size.height * image.scale
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: pixelSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: pixelSize))
        }
    }

    /// 自动检测一次四边形；用户已手动调整或未检测到时保留当前角点。
    func detectIfNeeded() async {
        guard !didDetect else { return }
        didDetect = true
        guard let cgImage = originalImage.cgImage else { return }
        let detector = self.detector
        let quad = await Task.detached(priority: .userInitiated) {
            detector.detectQuad(in: cgImage)
        }.value
        guard let quad, points == HomeworkQuad.defaultPoints else { return }
        points = quad.points.map { clamp($0) }
        detectionConfidence = quad.confidence
    }

    func movePoint(at index: Int, to normalizedPoint: CGPoint) {
        guard points.indices.contains(index) else { return }
        points[index] = clamp(normalizedPoint)
    }

    func resetToWholePage() {
        points = HomeworkQuad.wholePagePoints
        detectionConfidence = nil
    }

    var coversWholePage: Bool {
        points.allSatisfy { point in
            (point.x <= 0.001 || point.x >= 0.999) && (point.y <= 0.001 || point.y >= 0.999)
        }
    }

    /// 透视校正得到裁剪后的题目图；整页时直接返回原图。
    func process() async -> UIImage? {
        guard !isProcessing else { return nil }
        errorMessage = nil
        guard let cgImage = originalImage.cgImage else {
            errorMessage = "无法读取图片，请重新选择。"
            return nil
        }
        if coversWholePage { return originalImage }
        guard let quad = HomeworkQuad(points: points) else {
            errorMessage = "题图范围无效，请重新框选。"
            return nil
        }
        isProcessing = true
        defer { isProcessing = false }
        let corrector = self.corrector
        let corrected = await Task.detached(priority: .userInitiated) {
            corrector.correct(image: cgImage, quad: quad)
        }.value
        guard let corrected else {
            errorMessage = "题图校正失败，请重试或选择整页。"
            return nil
        }
        return UIImage(cgImage: corrected)
    }

    private func clamp(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(point.x, 0), 1), y: min(max(point.y, 0), 1))
    }
}
