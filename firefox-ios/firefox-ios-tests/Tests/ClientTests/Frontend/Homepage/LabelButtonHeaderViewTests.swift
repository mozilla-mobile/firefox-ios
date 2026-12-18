// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common

@testable import Client

@MainActor
final class LabelButtonHeaderViewTests: XCTestCase {
    let theme = DarkTheme()
    let sectionHeaderConfiguration = SectionHeaderConfiguration(title: "test title", a11yIdentifier: "test a11y identifier")

    func test_configure_withStateColor_appliesStateColorOverThemeColors() {
        let view = createSubject()
        view.configure(sectionHeaderConfiguration: sectionHeaderConfiguration, textColor: .systemPink, theme: theme)

        XCTAssertEqual(view.titleLabel.textColor, .systemPink)
        XCTAssertEqual(view.moreButton.foregroundColorNormal, .systemPink)
    }

    func test_configure_withNoStateColor_appliesThemeColors() {
        let view = createSubject()
        view.configure(sectionHeaderConfiguration: sectionHeaderConfiguration, textColor: nil, theme: theme)

        XCTAssertEqual(view.titleLabel.textColor, .adaptiveTextPrimary)
        XCTAssertEqual(view.moreButton.foregroundColorNormal, theme.colors.textAccent)
    }

    func test_applyTheme_afterConfigureWithStateColor_keepsStateColor() {
        let view = createSubject()
        view.configure(sectionHeaderConfiguration: sectionHeaderConfiguration, textColor: .systemPink, theme: theme)

        view.applyTheme(theme: theme)

        XCTAssertEqual(view.titleLabel.textColor, .systemPink)
        XCTAssertEqual(view.moreButton.foregroundColorNormal, .systemPink)
    }

    func test_applyTheme_afterPrepareForReuse_appliesThemeColors() {
        let view = createSubject()
        view.configure(sectionHeaderConfiguration: sectionHeaderConfiguration, textColor: .systemPink, theme: theme)

        view.prepareForReuse()
        view.applyTheme(theme: theme)

        XCTAssertEqual(view.titleLabel.textColor, .adaptiveTextPrimary)
        XCTAssertEqual(view.moreButton.foregroundColorNormal, theme.colors.textAccent)
    }

    private func createSubject() -> LabelButtonHeaderView {
        let view = LabelButtonHeaderView()
        trackForMemoryLeaks(view)
        return view
    }
}
