// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit
import XCTest

@testable import Client

@MainActor
final class PhotonActionSheetViewTests: XCTestCase {
    func test_configure_whenIsIconFlippedForRTLIsTrue_flipsPinIconForRTL() throws {
        let subject = createSubject()
        let item = SingleActionViewModel(
            title: .PinTopsiteActionTitle2,
            iconString: StandardImageIdentifiers.Large.pin,
            isIconFlippedForRTL: true
        )

        subject.configure(with: item, theme: LightTheme())

        let image = try XCTUnwrap(subject.statusIcon.image)
        XCTAssertTrue(image.flipsForRightToLeftLayoutDirection)
        XCTAssertEqual(image.renderingMode, .alwaysTemplate)
    }

    func test_configure_whenIsIconFlippedForRTLIsFalse_doesNotFlipIconForRTL() throws {
        let subject = createSubject()
        let item = SingleActionViewModel(
            title: .RemoveContextMenuTitle,
            iconString: StandardImageIdentifiers.Large.cross
        )

        subject.configure(with: item, theme: LightTheme())

        let image = try XCTUnwrap(subject.statusIcon.image)
        XCTAssertFalse(image.flipsForRightToLeftLayoutDirection)
        XCTAssertEqual(image.renderingMode, .alwaysTemplate)
    }

    func test_singleActionViewModel_copy_preservesIsIconFlippedForRTL() {
        let original = SingleActionViewModel(
            title: .PinTopsiteActionTitle2,
            iconString: StandardImageIdentifiers.Large.pin,
            isIconFlippedForRTL: true
        )

        let copied = SingleActionViewModel.copy(original, isEnabled: true)

        XCTAssertTrue(copied.isIconFlippedForRTL)
        XCTAssertTrue(copied.isEnabled)
    }

    private func createSubject(
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> PhotonActionSheetView {
        let subject = PhotonActionSheetView(frame: .zero)
        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }
}
