// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Client

final class WallpaperCropCalculatorTests: XCTestCase {
    private let accuracy: CGFloat = 0.0001
    private let imageSize = CGSize(width: 4000, height: 3000)
    private let portraitViewport = CGSize(width: 400, height: 800)
    private let landscapeViewport = CGSize(width: 800, height: 400)

    // MARK: - minimumZoomScale

    func test_minimumZoomScale_landscapeImageInPortraitViewport_fillsHeight() {
        let subject = createSubject()

        let result = subject.minimumZoomScale(imageSize: imageSize, viewportSize: portraitViewport)

        XCTAssertEqual(result, 800.0 / 3000.0, accuracy: accuracy)
    }

    func test_minimumZoomScale_portraitImageInLandscapeViewport_fillsWidth() {
        let subject = createSubject()

        let result = subject.minimumZoomScale(imageSize: CGSize(width: 1000, height: 2000),
                                              viewportSize: landscapeViewport)

        XCTAssertEqual(result, 0.8, accuracy: accuracy)
    }

    // MARK: - normalizedCrop

    func test_normalizedCrop_atMinimumZoomWithZeroOffset_coversFullHeight() {
        let subject = createSubject()
        let zoom = subject.minimumZoomScale(imageSize: imageSize, viewportSize: portraitViewport)

        let result = subject.normalizedCrop(imageSize: imageSize,
                                            viewportSize: portraitViewport,
                                            zoomScale: zoom,
                                            contentOffset: .zero)

        XCTAssertEqual(result.minX, 0, accuracy: accuracy)
        XCTAssertEqual(result.minY, 0, accuracy: accuracy)
        XCTAssertEqual(result.height, 1, accuracy: accuracy)
        XCTAssertEqual(result.width, 0.375, accuracy: accuracy)
    }

    func test_normalizedCrop_zoomedAndOffset_returnsExpectedRect() {
        let subject = createSubject()

        let result = subject.normalizedCrop(imageSize: imageSize,
                                            viewportSize: portraitViewport,
                                            zoomScale: 0.5,
                                            contentOffset: CGPoint(x: 500, y: 300))

        XCTAssertEqual(result.minX, 0.25, accuracy: accuracy)
        XCTAssertEqual(result.minY, 0.2, accuracy: accuracy)
        XCTAssertEqual(result.width, 0.2, accuracy: accuracy)
        XCTAssertEqual(result.height, 800.0 / 1500.0, accuracy: accuracy)
    }

    func test_normalizedCrop_offsetBeyondContent_clampsInsideImage() {
        let subject = createSubject()

        let result = subject.normalizedCrop(imageSize: imageSize,
                                            viewportSize: portraitViewport,
                                            zoomScale: 0.5,
                                            contentOffset: CGPoint(x: 5000, y: -50))

        XCTAssertEqual(result.maxX, 1, accuracy: accuracy)
        XCTAssertEqual(result.minY, 0, accuracy: accuracy)
    }

    func test_normalizedCrop_zeroViewport_returnsFullImageCrop() {
        let subject = createSubject()

        let result = subject.normalizedCrop(imageSize: imageSize,
                                            viewportSize: .zero,
                                            zoomScale: 0.5,
                                            contentOffset: .zero)

        XCTAssertEqual(result, CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    // MARK: - scrollState

    func test_scrollState_roundTripFromNormalizedCrop_restoresScrollState() {
        let subject = createSubject()
        let zoom: CGFloat = 0.6
        let offset = CGPoint(x: 700, y: 200)
        let crop = subject.normalizedCrop(imageSize: imageSize,
                                          viewportSize: portraitViewport,
                                          zoomScale: zoom,
                                          contentOffset: offset)

        let result = subject.scrollState(for: crop, imageSize: imageSize, viewportSize: portraitViewport)

        XCTAssertEqual(result.zoomScale, zoom, accuracy: accuracy)
        XCTAssertEqual(result.contentOffset.x, offset.x, accuracy: 0.01)
        XCTAssertEqual(result.contentOffset.y, offset.y, accuracy: 0.01)
    }

    func test_scrollState_cropFromOtherOrientation_zoomsToFillViewport() {
        let subject = createSubject()
        let crop = CGRect(x: 0.1, y: 0.2, width: 0.4, height: 0.4)

        let result = subject.scrollState(for: crop, imageSize: imageSize, viewportSize: landscapeViewport)

        XCTAssertEqual(result.zoomScale, 800.0 / 1600.0, accuracy: accuracy)
        XCTAssertEqual(result.contentOffset.x, 200, accuracy: 0.01)
        XCTAssertEqual(result.contentOffset.y, 300, accuracy: 0.01)
    }

    func test_scrollState_zeroImageSize_returnsFiniteState() {
        let subject = createSubject()

        let result = subject.scrollState(for: CGRect(x: 0.1, y: 0.2, width: 0.4, height: 0.4),
                                         imageSize: .zero,
                                         viewportSize: portraitViewport)

        XCTAssertTrue(result.zoomScale.isFinite)
        XCTAssertEqual(result.contentOffset, .zero)
    }

    // MARK: - derivedCrop

    func test_derivedCrop_fromMinimumZoomPortraitCrop_returnsFullWidthLandscapeCrop() {
        let subject = createSubject()
        let portraitCrop = CGRect(x: 0.35, y: 0, width: 0.3, height: 1)

        let result = subject.derivedCrop(from: portraitCrop, imageSize: imageSize, targetAspectRatio: 2)

        XCTAssertEqual(result.width, 1, accuracy: accuracy)
        XCTAssertEqual(result.height, 4000.0 / 2 / 3000.0, accuracy: accuracy)
        XCTAssertEqual(result.midY, 0.5, accuracy: accuracy)
    }

    func test_derivedCrop_fromZoomedCrop_keepsCentreAndRelativeZoom() {
        let subject = createSubject()
        let portraitCrop = CGRect(x: 0.4, y: 0.3, width: 0.15, height: 0.5)

        let result = subject.derivedCrop(from: portraitCrop, imageSize: imageSize, targetAspectRatio: 2)

        XCTAssertEqual(result.midX, portraitCrop.midX, accuracy: accuracy)
        XCTAssertEqual(result.midY, portraitCrop.midY, accuracy: accuracy)
        XCTAssertEqual(result.width, 0.5, accuracy: accuracy)
        XCTAssertEqual(result.height, 1.0 / 3.0, accuracy: accuracy)
    }

    func test_derivedCrop_centreNearEdge_clampsInsideImage() {
        let subject = createSubject()
        let portraitCrop = CGRect(x: 0.85, y: 0, width: 0.15, height: 0.5)

        let result = subject.derivedCrop(from: portraitCrop, imageSize: imageSize, targetAspectRatio: 2)

        XCTAssertGreaterThanOrEqual(result.minX, 0)
        XCTAssertLessThanOrEqual(result.maxX, 1 + accuracy)
        XCTAssertGreaterThanOrEqual(result.minY, 0)
        XCTAssertLessThanOrEqual(result.maxY, 1 + accuracy)
    }

    func test_derivedCrop_infiniteAspectRatio_returnsFullImageCrop() {
        let subject = createSubject()

        let result = subject.derivedCrop(from: CGRect(x: 0.35, y: 0, width: 0.3, height: 1),
                                         imageSize: imageSize,
                                         targetAspectRatio: .infinity)

        XCTAssertEqual(result, CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    // MARK: - render

    func test_render_anyCrop_returnsImageAtRequestedPixelSize() {
        let subject = createSubject()
        let image = makeImage(size: CGSize(width: 200, height: 100))
        let pixelSize = CGSize(width: 90, height: 160)

        let result = subject.render(image: image,
                                    crop: CGRect(x: 0.25, y: 0, width: 0.3, height: 1),
                                    pixelSize: pixelSize,
                                    overlayColor: .clear)

        XCTAssertEqual(result.size, pixelSize)
        XCTAssertEqual(result.scale, 1)
    }

    func test_render_rotatedImage_returnsImageAtRequestedPixelSize() {
        let subject = createSubject()
        let cgImage = makeImage(size: CGSize(width: 200, height: 100)).cgImage!
        let image = UIImage(cgImage: cgImage, scale: 1, orientation: .right)
        let pixelSize = CGSize(width: 160, height: 90)

        let result = subject.render(image: image,
                                    crop: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    pixelSize: pixelSize,
                                    overlayColor: .clear)

        XCTAssertEqual(result.size, pixelSize)
    }

    func test_render_withOverlayColor_blendsOverlayOverImage() {
        let subject = createSubject()
        let image = makeImage(size: CGSize(width: 10, height: 10), color: .white)

        let result = subject.render(image: image,
                                    crop: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    pixelSize: CGSize(width: 10, height: 10),
                                    overlayColor: UIColor.black.withAlphaComponent(0.3))

        XCTAssertEqual(redComponent(of: result), 178, accuracy: 2)
    }

    func test_render_zeroSizeCrop_drawsFullImage() {
        let subject = createSubject()
        let image = makeImage(size: CGSize(width: 10, height: 10))

        let result = subject.render(image: image,
                                    crop: .zero,
                                    pixelSize: CGSize(width: 10, height: 10),
                                    overlayColor: .clear)

        XCTAssertEqual(redComponent(of: result), 255, accuracy: 2)
    }

    func test_render_zeroSizeImage_returnsImageAtRequestedPixelSize() {
        let subject = createSubject()
        let pixelSize = CGSize(width: 90, height: 160)

        let result = subject.render(image: UIImage(),
                                    crop: CGRect(x: 0, y: 0, width: 1, height: 1),
                                    pixelSize: pixelSize,
                                    overlayColor: .clear)

        XCTAssertEqual(result.size, pixelSize)
    }

    // MARK: - Helpers

    private func createSubject() -> WallpaperCropCalculator {
        return WallpaperCropCalculator()
    }

    private func makeImage(size: CGSize, color: UIColor = .red) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    private func redComponent(of image: UIImage) -> Int {
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel,
                                width: 1,
                                height: 1,
                                bitsPerComponent: 8,
                                bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image.cgImage!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Int(pixel[0])
    }
}
