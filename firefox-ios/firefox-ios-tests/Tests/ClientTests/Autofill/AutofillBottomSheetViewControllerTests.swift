// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ComponentLibrary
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

    func testConfigureSheet_attachesSheetToBottomWithoutGrabber() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Page sizing needs iOS 17") }
        let subject = AutofillBottomSheetViewController(
            windowUUID: .XCTestDefaultUUID,
            title: "Title",
            closeButtonA11yIdentifier: "closeButton",
            child: MockBottomSheetChild(),
            themeManager: MockThemeManager(),
            notificationCenter: MockNotificationCenter()
        )
        let navigationController = UINavigationController(rootViewController: subject)
        let sheet = try XCTUnwrap(navigationController.sheetPresentationController)

        subject.configure(sheet: sheet)

        XCTAssertFalse(sheet.prefersPageSizing)
        XCTAssertEqual(navigationController.preferredContentSize.width, UIView.layoutFittingExpandedSize.width)
        XCTAssertFalse(sheet.prefersGrabberVisible)
    }

    func testLayout_whenSheetIsWide_capsAndCentersContent() {
        let child = MockBottomSheetChild()
        let subject = AutofillBottomSheetViewController(
            windowUUID: .XCTestDefaultUUID,
            title: "Title",
            closeButtonA11yIdentifier: "closeButton",
            child: child,
            themeManager: MockThemeManager(),
            notificationCenter: MockNotificationCenter()
        )

        subject.view.frame = CGRect(x: 0, y: 0, width: 1000, height: 400)
        subject.view.layoutIfNeeded()

        XCTAssertEqual(child.view.frame.width, 600)
        XCTAssertEqual(child.view.frame.midX, 500)
    }
}

private final class MockBottomSheetChild: UIViewController, BottomSheetChild {
    func willDismiss() {}
}
