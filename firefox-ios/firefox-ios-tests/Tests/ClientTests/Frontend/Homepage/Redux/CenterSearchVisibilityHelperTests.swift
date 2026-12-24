// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import XCTest

@testable import Client

final class CenterSearchEmbedBuilderTests: XCTestCase {
    // MARK: Test getShouldEmbedCenterSearch

    @MainActor
    func test_getShouldEmbedCenterSearch_returnsTrue_whenConditionsMet() {
        let result = CenterSearchEmbedBuilder.getShouldEmbedCenterSearch(
            isCenterSearchEnabled: true,
            addressBarIsEditing: false,
            toolbarPosition: .top,
            isPhone: true
        )

        XCTAssertTrue(result)
    }

    @MainActor
    func test_getShouldEmbedCenterSearch_returnsFalse_whenCenterSearchDisabled() {
        let result = CenterSearchEmbedBuilder.getShouldEmbedCenterSearch(
            isCenterSearchEnabled: false,
            addressBarIsEditing: true,
            toolbarPosition: .top,
            isPhone: true
        )

        XCTAssertFalse(result)
    }

    @MainActor
    func test_getShouldEmbedCenterSearch_returnsFalse_whenToolbarBottom() {
        let result = CenterSearchEmbedBuilder.getShouldEmbedCenterSearch(
            isCenterSearchEnabled: true,
            addressBarIsEditing: false,
            toolbarPosition: .bottom,
            isPhone: true
        )

        XCTAssertFalse(result)
    }

    @MainActor
    func test_getShouldEmbedCenterSearch_returnsFalse_whenNotPhone() {
        let result = CenterSearchEmbedBuilder.getShouldEmbedCenterSearch(
            isCenterSearchEnabled: true,
            addressBarIsEditing: false,
            toolbarPosition: .top,
            isPhone: false
        )

        XCTAssertFalse(result)
    }

    @MainActor
    func test_getShouldEmbedCenterSearch_returnsFalse_whenAddressBarEditing() {
        let result = CenterSearchEmbedBuilder.getShouldEmbedCenterSearch(
            isCenterSearchEnabled: true,
            addressBarIsEditing: true,
            toolbarPosition: .top,
            isPhone: true
        )

        XCTAssertFalse(result)
    }

    // MARK: Test isOrientationCompatibleWithCenterSearch

    @MainActor
    func test_isOrientationCompatibleWithCenterSearch_returnsTrue_forPortraitAspectRatio() {
        let result = CenterSearchEmbedBuilder.isOrientationCompatibleWithCenterSearch(
            givenSize: CGSize(width: 1, height: 2)
        )

        XCTAssertTrue(result)
    }

    @MainActor
    func test_isOrientationCompatibleWithCenterSearch_returnsFalse_forLandscapeAspectRatio() {
        let result = CenterSearchEmbedBuilder.isOrientationCompatibleWithCenterSearch(
            givenSize: CGSize(width: 2, height: 1)
        )

        XCTAssertFalse(result)
    }
}
