// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit

/// Crops are normalized (0...1) rects in image space. Scroll state assumes the image view's
/// frame is `imageSize * zoomScale` inside the scroll view's content.
struct WallpaperCropCalculator: Sendable {
    func minimumZoomScale(imageSize: CGSize, viewportSize: CGSize) -> CGFloat {
        guard imageSize.width > 0, imageSize.height > 0 else { return 1 }
        return max(viewportSize.width / imageSize.width, viewportSize.height / imageSize.height)
    }

    func normalizedCrop(imageSize: CGSize,
                        viewportSize: CGSize,
                        zoomScale: CGFloat,
                        contentOffset: CGPoint) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, zoomScale > 0 else {
            return CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        let width = min(viewportSize.width / (imageSize.width * zoomScale), 1)
        let height = min(viewportSize.height / (imageSize.height * zoomScale), 1)
        let x = min(max(contentOffset.x / (imageSize.width * zoomScale), 0), 1 - width)
        let y = min(max(contentOffset.y / (imageSize.height * zoomScale), 0), 1 - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    func scrollState(for crop: CGRect,
                     imageSize: CGSize,
                     viewportSize: CGSize) -> (zoomScale: CGFloat, contentOffset: CGPoint) {
        guard crop.width > 0, crop.height > 0 else {
            return (minimumZoomScale(imageSize: imageSize, viewportSize: viewportSize), .zero)
        }
        let zoomScale = max(viewportSize.width / (crop.width * imageSize.width),
                            viewportSize.height / (crop.height * imageSize.height))
        let offset = CGPoint(x: crop.minX * imageSize.width * zoomScale,
                             y: crop.minY * imageSize.height * zoomScale)
        return (zoomScale, offset)
    }

    /// Keeps the crop's centre and its zoom relative to aspect-fill, for a viewport with a different aspect ratio.
    func derivedCrop(from crop: CGRect, imageSize: CGSize, targetAspectRatio: CGFloat) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, targetAspectRatio > 0 else {
            return CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        let imageAspectRatio = imageSize.width / imageSize.height
        let fillWidth = imageAspectRatio > targetAspectRatio ? targetAspectRatio / imageAspectRatio : 1
        let fillHeight = imageAspectRatio > targetAspectRatio ? 1 : imageAspectRatio / targetAspectRatio

        let relativeZoom = crop.width > 0 && crop.height > 0 ? max(min(1 / crop.width, 1 / crop.height), 1) : 1
        let width = fillWidth / relativeZoom
        let height = fillHeight / relativeZoom
        let x = min(max(crop.midX - width / 2, 0), 1 - width)
        let y = min(max(crop.midY - height / 2, 0), 1 - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    func render(image: UIImage, crop: CGRect, pixelSize: CGSize, overlayColor: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let scaleX = pixelSize.width / (crop.width * image.size.width)
        let scaleY = pixelSize.height / (crop.height * image.size.height)
        let drawRect = CGRect(x: -crop.minX * image.size.width * scaleX,
                              y: -crop.minY * image.size.height * scaleY,
                              width: image.size.width * scaleX,
                              height: image.size.height * scaleY)
        return UIGraphicsImageRenderer(size: pixelSize, format: format).image { context in
            image.draw(in: drawRect)
            overlayColor.setFill()
            context.fill(CGRect(origin: .zero, size: pixelSize), blendMode: .normal)
        }
    }
}
