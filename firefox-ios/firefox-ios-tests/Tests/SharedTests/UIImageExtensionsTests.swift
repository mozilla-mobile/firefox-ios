// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import UIKit
import XCTest

final class UIImageExtensionsTests: XCTestCase {
    // MARK: - percentTransparent

    func testPercentTransparent_fullyTransparentImage_returns100() throws {
        let image = try makeImage(width: 32, height: 32, opaqueRect: nil)

        XCTAssertEqual(image.percentTransparent, 100)
    }

    func testPercentTransparent_fullyOpaqueImage_returns0() throws {
        let image = try makeImage(width: 32, height: 32, opaqueRect: CGRect(x: 0, y: 0, width: 32, height: 32))

        XCTAssertEqual(image.percentTransparent, 0)
    }

    func testPercentTransparent_smallImage_isExact() throws {
        // 16x16 opaque square centered in a 32x32 image: 768 of 1024 pixels are transparent
        let image = try makeImage(width: 32, height: 32, opaqueRect: CGRect(x: 8, y: 8, width: 16, height: 16))

        XCTAssertEqual(image.percentTransparent, 75)
    }

    func testPercentTransparent_semiTransparentPixels_areNotCountedAsTransparent() throws {
        let image = try makeImage(width: 32,
                                  height: 32,
                                  opaqueRect: CGRect(x: 0, y: 0, width: 32, height: 32),
                                  alpha: 0.5)

        XCTAssertEqual(image.percentTransparent, 0)
    }

    func testPercentTransparent_largeImage_isAccurate() throws {
        let image = try makeImage(width: 3000,
                                  height: 3000,
                                  opaqueRect: CGRect(x: 600, y: 600, width: 1800, height: 1800))

        let percentTransparent = try XCTUnwrap(image.percentTransparent)
        XCTAssertEqual(percentTransparent, 64, accuracy: 2)
    }

    func testPercentTransparent_largeFullyOpaqueImage_returns0() throws {
        let image = try makeImage(width: 4000,
                                  height: 4000,
                                  opaqueRect: CGRect(x: 0, y: 0, width: 4000, height: 4000))

        XCTAssertEqual(image.percentTransparent, 0)
    }

    func testPercentTransparent_largeFullyTransparentImage_returns100() throws {
        let image = try makeImage(width: 4000, height: 4000, opaqueRect: nil)

        XCTAssertEqual(image.percentTransparent, 100)
    }

    func testPercentTransparent_largeImageAroundTopSiteThreshold_staysOnCorrectSide() throws {
        // TopSiteCell insets favicons that are more than 15% transparent
        let threshold: CGFloat = 15
        // 150 px border on a 2000 px image: 1 - (1700/2000)^2 = 27.75% transparent
        let aboveThreshold = try makeImage(width: 2000,
                                           height: 2000,
                                           opaqueRect: CGRect(x: 150, y: 150, width: 1700, height: 1700))
        // 30 px border on a 2000 px image: 1 - (1940/2000)^2 = 5.91% transparent
        let belowThreshold = try makeImage(width: 2000,
                                           height: 2000,
                                           opaqueRect: CGRect(x: 30, y: 30, width: 1940, height: 1940))

        XCTAssertGreaterThan(try XCTUnwrap(aboveThreshold.percentTransparent), threshold)
        XCTAssertLessThan(try XCTUnwrap(belowThreshold.percentTransparent), threshold)
    }

    func testPercentTransparent_veryWideImage_doesNotCollapseToZeroHeight() throws {
        // Left half opaque, right half transparent
        let image = try makeImage(width: 5000, height: 1, opaqueRect: CGRect(x: 0, y: 0, width: 2500, height: 1))

        let percentTransparent = try XCTUnwrap(image.percentTransparent)
        XCTAssertEqual(percentTransparent, 50, accuracy: 2)
    }

    func testPercentTransparent_imageWithoutCGImage_returnsNil() {
        let image = UIImage(ciImage: CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 10, height: 10)))

        XCTAssertNil(image.percentTransparent)
    }

    // MARK: - averageVisibleLuminance

    func testAverageVisibleLuminance_blackLogoOnTransparent_returnsLowLuminance() throws {
        let image = try makeImage(width: 32, height: 32, opaqueRect: CGRect(x: 8, y: 8, width: 16, height: 16), white: 0)

        let luminance = try XCTUnwrap(image.pixelAnalysis?.averageVisibleLuminance)
        XCTAssertEqual(luminance, 0, accuracy: 0.01)
    }

    func testAverageVisibleLuminance_whiteLogoOnTransparent_returnsHighLuminance() throws {
        let image = try makeImage(width: 32, height: 32, opaqueRect: CGRect(x: 8, y: 8, width: 16, height: 16), white: 1)

        let luminance = try XCTUnwrap(image.pixelAnalysis?.averageVisibleLuminance)
        XCTAssertEqual(luminance, 1, accuracy: 0.01)
    }

    func testAverageVisibleLuminance_semiTransparentWhite_isNotDarkened() throws {
        let image = try makeImage(width: 32,
                                  height: 32,
                                  opaqueRect: CGRect(x: 0, y: 0, width: 32, height: 32),
                                  alpha: 0.5,
                                  white: 1)

        let luminance = try XCTUnwrap(image.pixelAnalysis?.averageVisibleLuminance)
        XCTAssertEqual(luminance, 1, accuracy: 0.02)
    }

    func testAverageVisibleLuminance_fullyTransparentImage_returnsNil() throws {
        let image = try makeImage(width: 32, height: 32, opaqueRect: nil)

        XCTAssertNil(image.pixelAnalysis?.averageVisibleLuminance)
    }

    // MARK: - Helpers

    /// Creates a scale 1 image of the given pixel size that is fully transparent except for `opaqueRect`,
    /// which is filled with red at the given alpha.
    private func makeImage(width: Int,
                           height: Int,
                           opaqueRect: CGRect?,
                           alpha: CGFloat = 1,
                           white: CGFloat? = nil) throws -> UIImage {
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        if let opaqueRect {
            if let white {
                context.setFillColor(red: white, green: white, blue: white, alpha: alpha)
            } else {
                context.setFillColor(red: 1, green: 0, blue: 0, alpha: alpha)
            }
            context.fill(opaqueRect)
        }
        let cgImage = try XCTUnwrap(context.makeImage())
        return UIImage(cgImage: cgImage)
    }
}
