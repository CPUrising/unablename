import CoreGraphics
import Foundation

/// 拍照框选四边形：四点顺序固定 TL/TR/BR/BL，归一化坐标，左上角为原点，与 `WorksheetLine.rect` 一致。
struct HomeworkQuad: Equatable, Sendable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint
    var confidence: Float

    var points: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }

    init(topLeft: CGPoint, topRight: CGPoint, bottomRight: CGPoint, bottomLeft: CGPoint, confidence: Float = 0) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
        self.confidence = confidence
    }

    init?(points: [CGPoint], confidence: Float = 0) {
        guard points.count == 4 else { return nil }
        self.init(
            topLeft: points[0],
            topRight: points[1],
            bottomRight: points[2],
            bottomLeft: points[3],
            confidence: confidence
        )
    }

    static let defaultInset: CGFloat = 0.06

    static var defaultPoints: [CGPoint] {
        insetRectPoints(inset: defaultInset)
    }

    static var wholePagePoints: [CGPoint] {
        insetRectPoints(inset: 0)
    }

    static func insetRectPoints(inset: CGFloat) -> [CGPoint] {
        let low = inset
        let high = 1 - inset
        return [
            CGPoint(x: low, y: low),
            CGPoint(x: high, y: low),
            CGPoint(x: high, y: high),
            CGPoint(x: low, y: high),
        ]
    }

    /// 归一化点 → 像素点。
    func pixelPoints(in size: CGSize) -> [CGPoint] {
        points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
    }

    static func normalized(fromPixels pixels: [CGPoint], size: CGSize) -> [CGPoint] {
        guard size.width > 0, size.height > 0 else { return pixels }
        return pixels.map { CGPoint(x: $0.x / size.width, y: $0.y / size.height) }
    }

    /// 四点都落在图像四角（容差 1‰）时视为整页。
    var coversWholePage: Bool {
        points.allSatisfy { point in
            (point.x <= 0.001 || point.x >= 0.999) && (point.y <= 0.001 || point.y >= 0.999)
        }
    }
}
