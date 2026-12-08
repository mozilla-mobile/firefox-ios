// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI
import XCTest

@testable import Client

final class VPNHelpersTests: XCTestCase {
    private let theme = LightTheme()

    // MARK: - progressColor
    func test_progressColor_changesWithUsage() {
        let colors = theme.colors.faviconLetterColorSet

        XCTAssertEqual(VPNHelpers.progressColor(usageFraction: 0.5, theme: theme), Color(colors.iconAccentGreen4))
        XCTAssertEqual(
            VPNHelpers.progressColor(usageFraction: VPNHelpers.UX.warningUsageThreshold, theme: theme),
            Color(colors.iconAccentOrange4)
        )
        XCTAssertEqual(
            VPNHelpers.progressColor(usageFraction: 1, theme: theme),
            Color(colors.iconAccentRed4).opacity(VPNHelpers.UX.fullUsageOpacity)
        )
    }

    // MARK: - displayedUsageFraction
    func test_displayedUsageFraction_usageThatRoundsToZero_isEmpty() {
        XCTAssertEqual(VPNHelpers.displayedUsageFraction(usedDataInGB: 0.04, dataLimitInGB: 5), 0)
    }

    func test_displayedUsageFraction_usesRoundedUsage() {
        XCTAssertEqual(VPNHelpers.displayedUsageFraction(usedDataInGB: 2.46, dataLimitInGB: 5), 0.5, accuracy: 0.0001)
    }

    func test_displayedUsageFraction_clampsToFull() {
        XCTAssertEqual(VPNHelpers.displayedUsageFraction(usedDataInGB: 6, dataLimitInGB: 5), 1)
    }

    func test_displayedUsageFraction_noLimit_isEmpty() {
        XCTAssertEqual(VPNHelpers.displayedUsageFraction(usedDataInGB: 1, dataLimitInGB: 0), 0)
    }

    // MARK: - formatted
    func test_formatted_wholeNumber_addsOneDecimalPlace() {
        XCTAssertEqual(VPNHelpers.formatted(gigabytes: 5), "5.0")
    }

    func test_formatted_roundsToOneDecimalPlace() {
        XCTAssertEqual(VPNHelpers.formatted(gigabytes: 2.36), "2.4")
    }
}
