import CoreGraphics
import Foundation

protocol TextRecognizing {
    func recognizeText(in image: CGImage) async throws -> String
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
