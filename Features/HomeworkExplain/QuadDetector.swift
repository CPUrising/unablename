import CoreGraphics
import CoreImage
import Foundation
import Vision

protocol QuadDetecting: Sendable {
    /// 返回归一化、左上原点的四边形；未检测到返回 nil。
    func detectQuad(in image: CGImage) -> HomeworkQuad?
}

/// Vision `VNDetectRectanglesRequest` 自动检测题目外框；参数与 BizScan 参考实现一致。
struct VisionQuadDetector: QuadDetecting {
    func detectQuad(in image: CGImage) -> HomeworkQuad? {
        let request = VNDetectRectanglesRequest()
        request.maximumObservations = 1
        request.minimumConfidence = 0.4
        request.minimumAspectRatio = 0.35
        request.maximumAspectRatio = 2.2
        request.minimumSize = 0.2
        request.quadratureTolerance = 30

        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let observation = request.results?.first else { return nil }

        // Vision 使用归一化左下原点；统一翻为左上原点。
        func flip(_ point: CGPoint) -> CGPoint {
            CGPoint(x: min(max(point.x, 0), 1), y: min(max(1 - point.y, 0), 1))
        }
        return HomeworkQuad(
            topLeft: flip(observation.topLeft),
            topRight: flip(observation.topRight),
            bottomRight: flip(observation.bottomRight),
            bottomLeft: flip(observation.bottomLeft),
            confidence: observation.confidence
        )
    }
}

protocol PerspectiveCorrecting: Sendable {
    /// 按四边形透视校正输出矩形图；失败返回 nil。
    func correct(image: CGImage, quad: HomeworkQuad) -> CGImage?
}

/// `CIPerspectiveCorrection` 实现；CI 使用左下原点，入参为归一化左上原点。
struct CoreImagePerspectiveCorrector: PerspectiveCorrecting {
    func correct(image: CGImage, quad: HomeworkQuad) -> CGImage? {
        let size = CGSize(width: image.width, height: image.height)
        let pixels = quad.pixelPoints(in: size)
        guard pixels.count == 4 else { return nil }

        let ciImage = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIPerspectiveCorrection") else { return nil }
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(vector(for: pixels[0], height: size.height), forKey: "inputTopLeft")
        filter.setValue(vector(for: pixels[1], height: size.height), forKey: "inputTopRight")
        filter.setValue(vector(for: pixels[2], height: size.height), forKey: "inputBottomRight")
        filter.setValue(vector(for: pixels[3], height: size.height), forKey: "inputBottomLeft")

        guard let output = filter.outputImage else { return nil }
        let context = CIContext()
        let extent = output.extent.integral
        guard !extent.isEmpty else { return nil }
        return context.createCGImage(output, from: extent)
    }

    private func vector(for point: CGPoint, height: CGFloat) -> CIVector {
        CIVector(x: point.x, y: height - point.y)
    }
}
