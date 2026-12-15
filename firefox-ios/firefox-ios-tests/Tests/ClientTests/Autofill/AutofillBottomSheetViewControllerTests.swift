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

    func testIconColumnWidth_withLogo_isWiderThanWithSymbolsOnly() {
        let symbolsOnly = [makeItem(icon: .symbol("symbol"))]
        let withLogo = [makeItem(icon: .symbol("symbol")), makeItem(icon: .logo("logo"))]

        XCTAssertEqual(AutofillList.iconColumnWidth(for: symbolsOnly), 40)
        XCTAssertEqual(AutofillList.iconColumnWidth(for: withLogo), 56)
    }

    private func makeItem(icon: AutofillListIcon) -> AutofillListItem {
        AutofillListItem(icon: icon,
                         title: "Title",
                         description: nil,
                         a11yLabel: AttributedString("Title"),
                         a11yIdentifier: "item",
                         action: nil)
    }
}
