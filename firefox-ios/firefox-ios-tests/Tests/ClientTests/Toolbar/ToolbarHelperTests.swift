// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

@testable import Client

@MainActor
final class ToolbarHelperTests: XCTestCase {
    private func traitCollection(vertical: UIUserInterfaceSizeClass,
                                 horizontal: UIUserInterfaceSizeClass,
                                 idiom: UIUserInterfaceIdiom = .phone) -> UITraitCollection {
        UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceIdiom: idiom),
            UITraitCollection(verticalSizeClass: vertical),
            UITraitCollection(horizontalSizeClass: horizontal)
        ])
    }

    func test_isSwipingTabsEnabled_onPad_returnsFalse() {
        let subject = ToolbarHelper(userInterfaceIdiom: .pad)
        XCTAssertFalse(subject.isSwipingTabsEnabled)
    }

    func test_isSwipingTabsEnabled_onPhone_returnsTrue() {
        let subject = ToolbarHelper(userInterfaceIdiom: .phone)
        XCTAssertTrue(subject.isSwipingTabsEnabled)
    }

    func test_shouldShowNavigationToolbar_regularVerticalCompactHorizontal_returnsTrue() {
        let subject = ToolbarHelper(userInterfaceIdiom: .phone)
        let traits = traitCollection(vertical: .regular, horizontal: .compact)
        XCTAssertTrue(subject.shouldShowNavigationToolbar(for: traits))
    }

    func test_shouldShowNavigationToolbar_regularVerticalRegularHorizontal_returnsFalse() {
        let subject = ToolbarHelper(userInterfaceIdiom: .pad)
        let traits = traitCollection(vertical: .regular, horizontal: .regular)
        XCTAssertFalse(subject.shouldShowNavigationToolbar(for: traits))
    }

    func test_shouldShowNavigationToolbar_compactVerticalRegularHorizontal_returnsFalse() {
        let subject = ToolbarHelper(userInterfaceIdiom: .phone)
        let traits = traitCollection(vertical: .compact, horizontal: .regular)
        XCTAssertFalse(subject.shouldShowNavigationToolbar(for: traits))
    }

    func test_effectiveSearchBarPosition_iPhonePortraitWithBottomPosition_returnsBottom() {
        let subject = ToolbarHelper(userInterfaceIdiom: .phone)
        let traits = traitCollection(vertical: .regular, horizontal: .compact)
        let result = subject.effectiveSearchBarPosition(for: .bottom, traitCollection: traits)
        XCTAssertEqual(result, .bottom)
    }

    func test_effectiveSearchBarPosition_iPhonePortraitWithTopPosition_returnsTop() {
        let subject = ToolbarHelper(userInterfaceIdiom: .phone)
        let traits = traitCollection(vertical: .regular, horizontal: .compact)
        let result = subject.effectiveSearchBarPosition(for: .top, traitCollection: traits)
        XCTAssertEqual(result, .top)
    }

    func test_effectiveSearchBarPosition_iPhoneLandscapeWithBottomPosition_returnsTop() {
        let subject = ToolbarHelper(userInterfaceIdiom: .phone)
        let traits = traitCollection(vertical: .compact, horizontal: .compact)
        let result = subject.effectiveSearchBarPosition(for: .bottom, traitCollection: traits)
        XCTAssertEqual(result, .top)
    }

    func test_effectiveSearchBarPosition_iPhoneMaxLandscapeWithBottomPosition_returnsTop() {
        let subject = ToolbarHelper(userInterfaceIdiom: .phone)
        let traits = traitCollection(vertical: .compact, horizontal: .regular)
        let result = subject.effectiveSearchBarPosition(for: .bottom, traitCollection: traits)
        XCTAssertEqual(result, .top)
    }

    func test_effectiveSearchBarPosition_iPhoneDuoExpandedWithBottomPosition_returnsTop() {
        let subject = ToolbarHelper(userInterfaceIdiom: .phone)
        let traits = traitCollection(vertical: .regular, horizontal: .regular, idiom: .phone)
        let result = subject.effectiveSearchBarPosition(for: .bottom, traitCollection: traits)

        XCTAssertTrue(traits.duoExpanded)
        XCTAssertEqual(result, .top)
    }

    func test_effectiveSearchBarPosition_iPhoneDuoFoldedWithBottomPosition_returnsBottom() {
        let subject = ToolbarHelper(userInterfaceIdiom: .phone)
        let traits = traitCollection(vertical: .regular, horizontal: .compact, idiom: .phone)
        let result = subject.effectiveSearchBarPosition(for: .bottom, traitCollection: traits)

        XCTAssertFalse(traits.duoExpanded)
        XCTAssertEqual(result, .bottom)
    }

    func test_effectiveSearchBarPosition_iPadWithBottomPosition_returnsTop() {
        let subject = ToolbarHelper(userInterfaceIdiom: .pad)
        let traits = traitCollection(vertical: .regular, horizontal: .regular, idiom: .pad)
        let result = subject.effectiveSearchBarPosition(for: .bottom, traitCollection: traits)
        XCTAssertEqual(result, .top)
    }

    func test_lockIconState_secureWebsiteMode_returnsExpectedValues() {
        let state = LockIconState(hasOnlySecureContent: true, isWebsiteMode: true)

        XCTAssertEqual(state.imageName, StandardImageIdentifiers.Small.shieldCheckmarkFill)
        XCTAssertEqual(state.a11yId, AccessibilityIdentifiers.Browser.AddressToolbar.lockIcon)
        XCTAssertTrue(state.needsTheming)
    }

    func test_lockIconState_insecureWebsiteMode_returnsExpectedValues() {
        let state = LockIconState(hasOnlySecureContent: false, isWebsiteMode: true)

        XCTAssertEqual(state.imageName, StandardImageIdentifiers.Small.shieldSlashFillMulticolor)
        XCTAssertEqual(state.a11yId, AccessibilityIdentifiers.Browser.AddressToolbar.lockIconOff)
        XCTAssertFalse(state.needsTheming)
    }

    func test_lockIconState_notWebsiteMode_hidesIconButKeepsA11yId() {
        let state = LockIconState(hasOnlySecureContent: true, isWebsiteMode: false)

        XCTAssertNil(state.imageName)
        XCTAssertEqual(state.a11yId, AccessibilityIdentifiers.Browser.AddressToolbar.lockIcon)
        XCTAssertTrue(state.needsTheming)
    }

    func test_lockIconState_unknownSecureContent_returnsNone() {
        let state = LockIconState(hasOnlySecureContent: nil, isWebsiteMode: true)

        XCTAssertEqual(state, .none)
    }
}
