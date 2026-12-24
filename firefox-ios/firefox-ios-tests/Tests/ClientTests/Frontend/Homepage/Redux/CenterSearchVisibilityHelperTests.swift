// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import XCTest

@testable import Client

final class CenterSearchVisibilityHelperTests: XCTestCase {
    // MARK: Test areFeatureRequirementsMet

    @MainActor
    func test_areFeatureRequirementsMet_returnsTrue_whenConditionsMet() {
        let result = CenterSearchVisibilityHelper.areFeatureRequirementsMet(
            isCenterSearchEnabled: true,
            isHomepage: true,
            isAddressBarTop: true,
            frameSize: CGSize(width: 1, height: 2)
        )

        XCTAssertTrue(result)
    }

    @MainActor
    func test_areFeatureRequirementsMet_returnsFalse_whenCenterSearchDisabled() {
        let result = CenterSearchVisibilityHelper.areFeatureRequirementsMet(
            isCenterSearchEnabled: false,
            isHomepage: true,
            isAddressBarTop: true,
            isPhone: true,
            frameSize: CGSize(width: 1, height: 2)
        )

        XCTAssertFalse(result)
    }

    @MainActor
    func test_areFeatureRequirementsMet_returnsFalse_whenNotHomepage() {
        let result = CenterSearchVisibilityHelper.areFeatureRequirementsMet(
            isCenterSearchEnabled: true,
            isHomepage: false,
            isAddressBarTop: true,
            isPhone: true,
            frameSize: CGSize(width: 1, height: 2)
        )

        XCTAssertFalse(result)
    }

    @MainActor
    func test_areFeatureRequirementsMet_returnsFalse_whenToolbarBottom() {
        let result = CenterSearchVisibilityHelper.areFeatureRequirementsMet(
            isCenterSearchEnabled: true,
            isHomepage: true,
            isAddressBarTop: false,
            isPhone: true,
            frameSize: CGSize(width: 1, height: 2)
        )

        XCTAssertFalse(result)
    }

    @MainActor
    func test_areFeatureRequirementsMet_returnsFalse_whenNotPhone() {
        let result = CenterSearchVisibilityHelper.areFeatureRequirementsMet(
            isCenterSearchEnabled: true,
            isHomepage: true,
            isAddressBarTop: true,
            isPhone: false,
            frameSize: CGSize(width: 1, height: 2)
        )

        XCTAssertFalse(result)
    }

    @MainActor
    func test_areFeatureRequirementsMet_returnsFalse_whenNotPortrait() {
        let result = CenterSearchVisibilityHelper.areFeatureRequirementsMet(
            isCenterSearchEnabled: true,
            isHomepage: true,
            isAddressBarTop: true,
            isPhone: true,
            frameSize: CGSize(width: 2, height: 1)
        )

        XCTAssertFalse(result)
    }

    // MARK: Test shouldShowRealAddressBar

    @MainActor
    func test_shouldShowRealAddressBar_returnsTrue_whenAddressBarEditing() {
        let result = CenterSearchVisibilityHelper.shouldShowRealAddressBar(
            areFeatureRequirementsMet: true,
            isAddressBarEditing: true,
            animationStep: nil
        )

        XCTAssertTrue(result)
    }

    @MainActor
    func test_shouldShowRealAddressBar_returnsFalse_whenNowAddressBarEditing_andNotAnimating() {
        let result = CenterSearchVisibilityHelper.shouldShowRealAddressBar(
            areFeatureRequirementsMet: true,
            isAddressBarEditing: false,
            animationStep: nil
        )

        XCTAssertFalse(result)
    }

    func test_shouldShowRealAddressBar_returnsTrue_whenAnimatingTranslateUp() {
        let result = CenterSearchVisibilityHelper.shouldShowRealAddressBar(
            areFeatureRequirementsMet: true,
            isAddressBarEditing: false,
            animationStep: .translateUp
        )

        XCTAssertTrue(result)
    }

    func test_shouldShowRealAddressBar_returnsTrue_whenAnimatingCrossfadeToRealBar() {
        let result = CenterSearchVisibilityHelper.shouldShowRealAddressBar(
            areFeatureRequirementsMet: true,
            isAddressBarEditing: false,
            animationStep: .crossfadeToRealBar
        )

        XCTAssertTrue(result)
    }

    func test_shouldShowRealAddressBar_returnsTrue_whenAnimatingCrossfadeToProxyBar() {
        let result = CenterSearchVisibilityHelper.shouldShowRealAddressBar(
            areFeatureRequirementsMet: true,
            isAddressBarEditing: false,
            animationStep: .crossfadeToProxyBar
        )

        XCTAssertTrue(result)
    }

    func test_shouldShowRealAddressBar_returnsFalse_whenAnimatingTranslateDown() {
        let result = CenterSearchVisibilityHelper.shouldShowRealAddressBar(
            areFeatureRequirementsMet: true,
            isAddressBarEditing: false,
            animationStep: .translateDown
        )

        XCTAssertTrue(result)
    }

    // MARK: Test shouldShowProxyBar

    func test_shouldShowRealAddressBar_returnsFalse_whenFeatureDisabled_andAddressBarEditing() {
        let result = CenterSearchVisibilityHelper.shouldShowProxyBar(
            areFeatureRequirementsMet: false,
            isAddressBarEditing: true
        )

        XCTAssertFalse(result)
    }

    func test_shouldShowRealAddressBar_returnsFalse_whenFeatureDisabled_andAddressBarNotEditing() {
        let result = CenterSearchVisibilityHelper.shouldShowProxyBar(
            areFeatureRequirementsMet: true,
            isAddressBarEditing: false
        )

        XCTAssertTrue(result)
    }

    func test_shouldShowRealAddressBar_returnsFalse_whenFeatureEnabled_andAddressBarEditing() {
        let result = CenterSearchVisibilityHelper.shouldShowProxyBar(
            areFeatureRequirementsMet: true,
            isAddressBarEditing: true
        )

        XCTAssertFalse(result)
    }

    func test_shouldShowRealAddressBar_returnsTrue_whenFeatureEnabled_andAddressBarNotEditing() {
        let result = CenterSearchVisibilityHelper.shouldShowProxyBar(
            areFeatureRequirementsMet: true,
            isAddressBarEditing: false
        )

        XCTAssertTrue(result)
    }

    // MARK: Test isOrientationCompatibleWithCenterSearch

    @MainActor
    func test_isOrientationCompatibleWithCenterSearch_returnsTrue_forPortraitAspectRatio() {
        let result = CenterSearchVisibilityHelper.isOrientationCompatibleWithCenterSearch(
            givenSize: CGSize(width: 1, height: 2)
        )

        XCTAssertTrue(result)
    }

    @MainActor
    func test_isOrientationCompatibleWithCenterSearch_returnsFalse_forLandscapeAspectRatio() {
        let result = CenterSearchVisibilityHelper.isOrientationCompatibleWithCenterSearch(
            givenSize: CGSize(width: 2, height: 1)
        )

        XCTAssertFalse(result)
    }
}
