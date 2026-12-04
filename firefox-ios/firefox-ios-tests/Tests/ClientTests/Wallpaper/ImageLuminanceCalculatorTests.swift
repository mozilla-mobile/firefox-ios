// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Client

final class ImageLuminanceCalculatorTests: XCTestCase {
    func test_averageLuminance_whiteImage_returnsOne() {
        let subject = createSubject()

        XCTAssertEqual(subject.averageLuminance(of: makeImage(color: .white)), 1, accuracy: 0.01)
    }

    func test_averageLuminance_blackImage_returnsZero() {
        let subject = createSubject()

        XCTAssertEqual(subject.averageLuminance(of: makeImage(color: .black)), 0, accuracy: 0.01)
    }

    func test_averageLuminance_halfWhiteHalfBlackImage_returnsHalf() {
        let subject = createSubject()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 64))
            UIColor.black.setFill()
            context.fill(CGRect(x: 32, y: 0, width: 32, height: 64))
        }

        XCTAssertEqual(subject.averageLuminance(of: image), 0.5, accuracy: 0.05)
    }

    func test_averageLuminance_greenImage_weighsGreenMoreThanBlue() {
        let subject = createSubject()

        let green = subject.averageLuminance(of: makeImage(color: UIColor(red: 0, green: 1, blue: 0, alpha: 1)))
        let blue = subject.averageLuminance(of: makeImage(color: UIColor(red: 0, green: 0, blue: 1, alpha: 1)))

        XCTAssertGreaterThan(green, blue)
    }

    // MARK: - Helpers

    private func createSubject() -> ImageLuminanceCalculator {
        return ImageLuminanceCalculator()
    }

    private func makeImage(color: UIColor) -> UIImage {
        return UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
    }
}
