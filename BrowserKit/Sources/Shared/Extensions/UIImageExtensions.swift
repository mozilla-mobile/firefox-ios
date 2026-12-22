// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit

extension Data {
    public var isGIF: Bool {
        return [0x47, 0x49, 0x46].elementsEqual(prefix(3))
    }
}

public struct ImagePixelAnalysis: Equatable {
    /// Percentage (0 to 100) of pixels that are completely transparent
    public let percentTransparent: CGFloat
    /// Average luminance (0 = black, 1 = white) of the visible pixels, weighted by alpha. Nil when nothing is visible
    public let averageVisibleLuminance: CGFloat?
}

extension UIImage {
    public static func createWithColor(_ size: CGSize, color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { (ctx) in
            color.setFill()
            ctx.fill(CGRect(size: size))
        }
    }

    public func createScaled(_ size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { (ctx) in
            draw(in: CGRect(size: size))
        }
    }

    public static func templateImageNamed(_ name: String) -> UIImage? {
        return UIImage(named: name)?.withRenderingMode(.alwaysTemplate)
    }

    // Uses compositor blending to apply color to an image.
    public func tinted(withColor: UIColor) -> UIImage {
        let img2 = UIImage.createWithColor(size, color: withColor)
        let rect = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            img2.draw(in: rect, blendMode: .normal, alpha: 1)
            draw(in: rect, blendMode: .destinationIn, alpha: 1)
        }
    }

    // Percentage of pixels in an image that are completely transparent
    public var percentTransparent: CGFloat? {
        return pixelAnalysis?.percentTransparent
    }

    // Transparency and brightness of the image, measured in a single pass over a downscaled copy
    public var pixelAnalysis: ImagePixelAnalysis? {
        guard let cgImage, cgImage.width > 0, cgImage.height > 0 else { return nil }

        // Sample a downscaled copy so large images don't require allocating
        // a full-resolution pixel buffer, which can fail and abort the app.
        let maxSampleDimension = 64
        let scale = min(1, CGFloat(maxSampleDimension) / CGFloat(max(cgImage.width, cgImage.height)))
        let imageWidth = max(1, Int((CGFloat(cgImage.width) * scale).rounded()))
        let imageHeight = max(1, Int((CGFloat(cgImage.height) * scale).rounded()))
        let imageSize = CGSize(width: imageWidth, height: imageHeight)

        let bytesPerPixel = 4 // 1 byte for each channel in a pixel
        let bitsPerChannel = 8 // 8 bits (1 byte) for each channel in RGBA which represents the 0-255 (2^8) value
        let bytesPerRow = imageWidth * bytesPerPixel

        let pixelCount = imageWidth * imageHeight
        var pixelData = [UInt8](repeating: 0, count: pixelCount * bytesPerPixel)

        guard let context = CGContext(
            data: &pixelData,
            width: imageWidth,
            height: imageHeight,
            bitsPerComponent: bitsPerChannel,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        // Nearest-neighbor sampling keeps fully transparent pixels at alpha 0 instead of blending them.
        context.interpolationQuality = .none
        context.draw(cgImage, in: CGRect(origin: .zero, size: imageSize))

        // Nearly transparent edge pixels are skipped for brightness, since un-premultiplying them amplifies noise
        let minimumVisibleAlpha: UInt8 = 16
        var transparentPixelCount = 0
        var luminanceSum: CGFloat = 0
        var alphaWeightSum: CGFloat = 0

        // Step by 4 since each pixel is 4 bytes
        for i in stride(from: 0, to: pixelData.count, by: bytesPerPixel) {
            let alphaByte = pixelData[i + 3] // Alpha channel is the last byte since we are using CGContext
            if alphaByte == 0 { // 0 = transparent, 255 = opaque
                transparentPixelCount += 1
            }
            guard alphaByte >= minimumVisibleAlpha else { continue }

            // Colors are premultiplied by alpha, so divide it back out to get the real color
            let alpha = CGFloat(alphaByte) / 255
            let red = min(1, CGFloat(pixelData[i]) / 255 / alpha)
            let green = min(1, CGFloat(pixelData[i + 1]) / 255 / alpha)
            let blue = min(1, CGFloat(pixelData[i + 2]) / 255 / alpha)

            // Rec. 709 luma weights: how bright each color channel looks to the human eye
            luminanceSum += (0.2126 * red + 0.7152 * green + 0.0722 * blue) * alpha
            alphaWeightSum += alpha
        }

        return ImagePixelAnalysis(
            percentTransparent: CGFloat(transparentPixelCount) / CGFloat(pixelCount) * 100,
            averageVisibleLuminance: alphaWeightSum > 0 ? luminanceSum / alphaWeightSum : nil
        )
    }
}
