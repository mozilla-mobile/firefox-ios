// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit

/// Computes how bright an image is overall, used to choose readable text and card colors on top of it.
struct ImageLuminanceCalculator: Sendable {
    /// Side, in pixels, of the square bitmap the image is downscaled to before sampling.
    /// Each sampled pixel is the average of an area of the original image, so 16x16 = 256 pixels are enough
    /// to estimate the overall brightness without iterating over every pixel of a full size photo.
    private let sampleSide = 16

    /// Average relative luminance of the image, from 0 (black) to 1 (white).
    func averageLuminance(of image: UIImage) -> CGFloat {
        guard let cgImage = image.cgImage else { return 0 }
        // Downscale the image into a small RGBA buffer (4 bytes per pixel, alpha ignored).
        let bytesPerRow = sampleSide * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * sampleSide)
        let didDraw = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress,
                                          width: sampleSide,
                                          height: sampleSide,
                                          bitsPerComponent: 8,
                                          bytesPerRow: bytesPerRow,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleSide, height: sampleSide))
            return true
        }
        guard didDraw else { return 0 }

        // Sum each pixel's relative luminance using the Rec. 709 weights, since the eye is
        // more sensitive to green than red, and least sensitive to blue.
        var total: CGFloat = 0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            total += 0.2126 * CGFloat(pixels[index])
                   + 0.7152 * CGFloat(pixels[index + 1])
                   + 0.0722 * CGFloat(pixels[index + 2])
        }
        // Average over all pixels and normalize from 0...255 to 0...1.
        return total / CGFloat(sampleSide * sampleSide) / 255
    }
}
