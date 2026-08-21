import AppKit
import CoreImage

/// Pixelates a crop of a source image, for the Blur/redact annotation tool.
enum Pixelator {
    private static let context = CIContext()

    /// `pixelRect` is in the source image's own pixel coordinates.
    static func pixelatedImage(from source: CGImage, pixelRect: CGRect, blockSize: CGFloat) -> CGImage? {
        guard pixelRect.width >= 1, pixelRect.height >= 1, let cropped = source.cropping(to: pixelRect) else { return nil }

        let ciImage = CIImage(cgImage: cropped)
        guard let filter = CIFilter(name: "CIPixellate") else { return nil }
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(max(4, blockSize), forKey: kCIInputScaleKey)
        filter.setValue(CIVector(x: ciImage.extent.midX, y: ciImage.extent.midY), forKey: kCIInputCenterKey)

        guard let output = filter.outputImage else { return nil }
        let cropped2 = output.cropped(to: ciImage.extent)
        return context.createCGImage(cropped2, from: ciImage.extent)
    }
}
