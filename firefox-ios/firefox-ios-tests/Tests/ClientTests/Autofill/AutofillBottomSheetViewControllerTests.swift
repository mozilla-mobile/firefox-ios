// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Client

@MainActor
final class AutofillBottomSheetViewControllerTests: XCTestCase {
    func testOffersLargeDetent_whenContentFitsDefaultHeight_returnsFalse() {
        XCTAssertFalse(AutofillBottomSheetViewController.offersLargeDetent(
            isResizable: true,
            contentHeight: 300,
            maximumDetentValue: 800
        ))
    }

    func testOffersLargeDetent_whenContentIsTallerThanDefaultHeight_returnsTrue() {
        XCTAssertTrue(AutofillBottomSheetViewController.offersLargeDetent(
            isResizable: true,
            contentHeight: 600,
            maximumDetentValue: 800
        ))
    }

    func testOffersLargeDetent_whenNotResizable_returnsFalse() {
        XCTAssertFalse(AutofillBottomSheetViewController.offersLargeDetent(
            isResizable: false,
            contentHeight: 600,
            maximumDetentValue: 800
        ))
    }

    func testOffersLargeDetent_whenMaximumHeightIsUnknown_returnsFalse() {
        XCTAssertFalse(AutofillBottomSheetViewController.offersLargeDetent(
            isResizable: true,
            contentHeight: 600,
            maximumDetentValue: 0
        ))
    }
}
