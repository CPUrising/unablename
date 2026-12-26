import CoreImage
import UIKit

enum ImagePreprocessor {
    static let maxDimension: CGFloat = 2048

    static func scaledSize(for size: CGSize, maxDimension: CGFloat = maxDimension) -> CGSize {
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return size }
        let scale = maxDimension / longest
        return CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )
    }

    static func prepare(_ image: UIImage, maxDimension: CGFloat = maxDimension) -> CGImage? {
        let pixelSize = CGSize(
            width: image.size.width * image.scale,
            height: image.size.height * image.scale
        )
        let targetSize = scaledSize(for: pixelSize, maxDimension: maxDimension)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let redrawn = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }

        guard let ciImage = CIImage(image: redrawn),
              let filter = CIFilter(name: "CIColorControls") else {
            return redrawn.cgImage
        }
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(1.15, forKey: kCIInputContrastKey)
        filter.setValue(0.02, forKey: kCIInputBrightnessKey)

        guard let output = filter.outputImage else { return redrawn.cgImage }
        let context = CIContext()
        return context.createCGImage(output, from: output.extent) ?? redrawn.cgImage
    }
}
