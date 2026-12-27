import CoreGraphics
import Foundation

protocol TextRecognizing {
    func recognizeText(in image: CGImage) async throws -> String
    func recognizePage(in image: CGImage) async throws -> WorksheetPage
}

extension TextRecognizing {
    func recognizePage(in image: CGImage) async throws -> WorksheetPage {
        let text = try await recognizeText(in: image)
        return WorksheetPage(image: image, lines: [], text: text)
    }
}

enum OCRTextNormalizer {
    static func normalize(lines: [String]) -> String {
        lines
            .map { line in
                line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

struct WorksheetLine {
    let text: String
    // 与校正方向后的原图一致，左上角为原点。
    let rect: CGRect

    init(_ text: String, visionBox: CGRect) {
        self.text = text
        rect = CGRect(x: visionBox.minX, y: 1 - visionBox.maxY,
                      width: visionBox.width, height: visionBox.height)
    }

    static func singleColumn(_ lines: [Self]) -> Bool {
        guard lines.count > 1 else { return false }
        return zip(lines, lines.dropFirst()).allSatisfy { a, b in
            a.rect.maxY <= b.rect.minY
        }
    }
}

struct WorksheetPage {
    let image: CGImage
    let lines: [WorksheetLine]
    let text: String

    init(image: CGImage, lines: [WorksheetLine], text: String? = nil) {
        self.image = image
        self.lines = lines
        self.text = text ?? OCRTextNormalizer.normalize(lines: lines.map(\.text))
    }

    func crop(_ box: CGRect) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let region = box.applying(.init(scaleX: bounds.width, y: bounds.height)).integral.intersection(bounds)
        guard !region.isEmpty else { return nil }
        return image.cropping(to: region)
    }
}
