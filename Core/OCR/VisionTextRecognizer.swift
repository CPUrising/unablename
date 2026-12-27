import CoreGraphics
import Vision

struct VisionTextRecognizer: TextRecognizing {
    func recognizeText(in image: CGImage) async throws -> String {
        try await recognizePage(in: image).text
    }

    func recognizePage(in image: CGImage) async throws -> WorksheetPage {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
            try handler.perform([request])

            let observations = (request.results ?? []).sorted { lhs, rhs in
                let verticalDifference = lhs.boundingBox.midY - rhs.boundingBox.midY
                if abs(verticalDifference) > 0.02 {
                    return verticalDifference > 0
                }
                return lhs.boundingBox.minX < rhs.boundingBox.minX
            }
            let lines = observations.compactMap { observation in
                observation.topCandidates(1).first.map {
                    WorksheetLine($0.string, visionBox: observation.boundingBox)
                }
            }
            return WorksheetPage(image: image, lines: lines)
        }.value
    }
}
