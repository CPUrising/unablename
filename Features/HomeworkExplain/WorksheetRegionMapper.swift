import CoreGraphics

/// 框选与归一化题图范围之间的纯函数换算，坐标与 `WorksheetLine.rect` 同为左上角原点。
enum WorksheetRegionMapper {
    static let minimumSide: CGFloat = 0.02

    /// 图片在 aspectFit 容器中的实际显示矩形（不含留白）。
    static func imageRect(container: CGSize, imageSize: CGSize) -> CGRect {
        guard container.width > 0, container.height > 0, imageSize.width > 0, imageSize.height > 0 else {
            return .zero
        }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (container.width - size.width) / 2,
            y: (container.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }

    /// 拖拽得到的视图矩形 → 原图归一化框（已裁剪到 0...1 并保证最小尺寸）。
    static func normalizedBox(from rect: CGRect, in imageRect: CGRect) -> CGRect {
        guard imageRect.width > 0, imageRect.height > 0 else { return .zero }
        let standardized = rect.standardized
        let clipped = standardized.intersection(imageRect)
        guard !clipped.isNull, !clipped.isEmpty else { return .zero }
        var box = CGRect(
            x: (clipped.minX - imageRect.minX) / imageRect.width,
            y: (clipped.minY - imageRect.minY) / imageRect.height,
            width: clipped.width / imageRect.width,
            height: clipped.height / imageRect.height
        )
        box = box.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        if box.width < minimumSide {
            box.size.width = minimumSide
            box.origin.x = min(max(0, box.origin.x), 1 - minimumSide)
        }
        if box.height < minimumSide {
            box.size.height = minimumSide
            box.origin.y = min(max(0, box.origin.y), 1 - minimumSide)
        }
        return box
    }

    /// 原图归一化框 → 用于显示的视图矩形。
    static func viewRect(for box: CGRect, in imageRect: CGRect) -> CGRect {
        CGRect(
            x: imageRect.minX + box.origin.x * imageRect.width,
            y: imageRect.minY + box.origin.y * imageRect.height,
            width: box.width * imageRect.width,
            height: box.height * imageRect.height
        )
    }

    /// 归一化点（左上原点）→ 视图坐标。
    static func point(from normalized: CGPoint, in imageRect: CGRect) -> CGPoint {
        CGPoint(
            x: imageRect.minX + normalized.x * imageRect.width,
            y: imageRect.minY + normalized.y * imageRect.height
        )
    }

    /// 视图坐标 → 归一化点（裁剪到 0...1）。
    static func normalized(_ point: CGPoint, in imageRect: CGRect) -> CGPoint {
        guard imageRect.width > 0, imageRect.height > 0 else { return .zero }
        return CGPoint(
            x: min(max((point.x - imageRect.minX) / imageRect.width, 0), 1),
            y: min(max((point.y - imageRect.minY) / imageRect.height, 0), 1)
        )
    }

    /// 中心点落在框内的识别行文字（保持原有顺序）。
    static func text(in box: CGRect, lines: [WorksheetLine]) -> String {
        let covered = lines.filter { line in
            box.contains(CGPoint(x: line.rect.midX, y: line.rect.midY))
        }.map(\.text)
        return OCRTextNormalizer.normalize(lines: covered)
    }
}
