// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit

/// Converts between the editor's scroll view state and a crop of the source image, and renders the final wallpaper.
///
/// A crop is a rect normalized to the image: `(0, 0, 1, 1)` is the whole image, `(0.5, 0, 0.5, 1)` its right half.
/// Being resolution independent, the same crop can be applied to any viewport or output pixel size.
///
/// Scroll state assumes the image view's frame is `imageSize * zoomScale` inside the scroll view's content,
/// so `contentOffset` is the top-left corner of the visible area in zoomed image points.
struct WallpaperCropCalculator: Sendable {
    private static let fullImageCrop = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// The zoom at which the image aspect-fills the viewport, leaving no empty space on any side.
    func minimumZoomScale(imageSize: CGSize, viewportSize: CGSize) -> CGFloat {
        guard hasPositiveArea(imageSize) else { return 1 }
        return max(viewportSize.width / imageSize.width, viewportSize.height / imageSize.height)
    }

    /// The part of the image currently visible in the viewport, as a normalized crop clamped inside the image.
    func normalizedCrop(imageSize: CGSize,
                        viewportSize: CGSize,
                        zoomScale: CGFloat,
                        contentOffset: CGPoint) -> CGRect {
        guard hasPositiveArea(imageSize), hasPositiveArea(viewportSize), zoomScale > 0 else {
            return Self.fullImageCrop
        }
        let zoomedImageSize = CGSize(width: imageSize.width * zoomScale, height: imageSize.height * zoomScale)
        let width = min(viewportSize.width / zoomedImageSize.width, 1)
        let height = min(viewportSize.height / zoomedImageSize.height, 1)
        let x = clamp(contentOffset.x / zoomedImageSize.width, max: 1 - width)
        let y = clamp(contentOffset.y / zoomedImageSize.height, max: 1 - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// The inverse of `normalizedCrop`: the zoom and offset that show `crop` in the viewport.
    /// If `crop` and the viewport have different aspect ratios, the crop is filled and its overflowing side is cut.
    func scrollState(for crop: CGRect,
                     imageSize: CGSize,
                     viewportSize: CGSize) -> (zoomScale: CGFloat, contentOffset: CGPoint) {
        guard hasPositiveArea(crop.size), hasPositiveArea(imageSize) else {
            return (minimumZoomScale(imageSize: imageSize, viewportSize: viewportSize), .zero)
        }
        let cropSize = CGSize(width: crop.width * imageSize.width, height: crop.height * imageSize.height)
        let zoomScale = max(viewportSize.width / cropSize.width, viewportSize.height / cropSize.height)
        let contentOffset = CGPoint(x: crop.minX * imageSize.width * zoomScale,
                                    y: crop.minY * imageSize.height * zoomScale)
        return (zoomScale, contentOffset)
    }

    /// Builds the crop for the other orientation when the user only adjusted one.
    ///
    /// The derived crop has `targetAspectRatio` (width / height of the target viewport), keeps the centre of `crop`,
    /// and keeps how far the user zoomed in beyond aspect-fill. It's then shifted, if needed, to stay inside the image.
    func derivedCrop(from crop: CGRect, imageSize: CGSize, targetAspectRatio: CGFloat) -> CGRect {
        guard hasPositiveArea(imageSize), targetAspectRatio > 0, targetAspectRatio.isFinite else {
            return Self.fullImageCrop
        }
        let aspectFillCrop = aspectFillCropSize(imageAspectRatio: imageSize.width / imageSize.height,
                                                targetAspectRatio: targetAspectRatio)
        let zoomBeyondAspectFill = hasPositiveArea(crop.size)
            ? max(min(1 / crop.width, 1 / crop.height), 1)
            : 1
        let width = aspectFillCrop.width / zoomBeyondAspectFill
        let height = aspectFillCrop.height / zoomBeyondAspectFill
        let x = clamp(crop.midX - width / 2, max: 1 - width)
        let y = clamp(crop.midY - height / 2, max: 1 - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// Draws the `crop` area of `image` stretched to exactly `pixelSize` pixels, with `overlayColor` blended on top.
    /// `pixelSize` is in pixels, not points: the renderer uses a scale of 1.
    /// An empty `crop` falls back to the whole image; an empty `image` renders only the overlay.
    func render(image: UIImage, crop: CGRect, pixelSize: CGSize, overlayColor: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let crop = hasPositiveArea(crop.size) ? crop : Self.fullImageCrop
        let imageRect = hasPositiveArea(image.size)
            ? drawRect(imageSize: image.size, crop: crop, pixelSize: pixelSize)
            : .zero
        return UIGraphicsImageRenderer(size: pixelSize, format: format).image { context in
            image.draw(in: imageRect)
            overlayColor.setFill()
            context.fill(CGRect(origin: .zero, size: pixelSize), blendMode: .normal)
        }
    }

    /// The normalized size of the largest crop with `targetAspectRatio` that fits in the image.
    /// One side is always 1: the image is cut only on the side that overflows.
    private func aspectFillCropSize(imageAspectRatio: CGFloat, targetAspectRatio: CGFloat) -> CGSize {
        let isImageWiderThanTarget = imageAspectRatio > targetAspectRatio
        return isImageWiderThanTarget
            ? CGSize(width: targetAspectRatio / imageAspectRatio, height: 1)
            : CGSize(width: 1, height: imageAspectRatio / targetAspectRatio)
    }

    /// Where to draw an image of `imageSize` so that its `crop` area exactly covers `pixelSize`.
    private func drawRect(imageSize: CGSize, crop: CGRect, pixelSize: CGSize) -> CGRect {
        let scaleX = pixelSize.width / (crop.width * imageSize.width)
        let scaleY = pixelSize.height / (crop.height * imageSize.height)
        return CGRect(x: -crop.minX * imageSize.width * scaleX,
                      y: -crop.minY * imageSize.height * scaleY,
                      width: imageSize.width * scaleX,
                      height: imageSize.height * scaleY)
    }

    private func hasPositiveArea(_ size: CGSize) -> Bool {
        size.width > 0 && size.height > 0
    }

    private func clamp(_ value: CGFloat, max upperBound: CGFloat) -> CGFloat {
        min(max(value, 0), upperBound)
    }
}
