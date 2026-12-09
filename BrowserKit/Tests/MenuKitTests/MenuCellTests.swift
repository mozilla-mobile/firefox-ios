// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest
@testable import MenuKit

@MainActor
final class MenuCellTests: XCTestCase {
    private let descriptionText = "Sync bookmarks, passwords, tabs, and more"

    func testDescription_atDefaultTextSize_isShown() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("traitOverrides requires iOS 17+")
        }
        let cell = createCell(contentSizeCategory: .large)

        let descriptionLabel = try XCTUnwrap(findLabel(withText: descriptionText, in: cell))
        XCTAssertFalse(descriptionLabel.isHidden)
    }

    func testDescription_atAccessibilityTextSize_isHidden() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("traitOverrides requires iOS 17+")
        }
        let cell = createCell(contentSizeCategory: .accessibilityExtraLarge)

        let descriptionLabel = try XCTUnwrap(findLabel(withText: descriptionText, in: cell))
        XCTAssertTrue(descriptionLabel.isHidden)
    }

    func testDescription_whenTextSizeChangesToAccessibility_isHidden() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("traitOverrides requires iOS 17+")
        }
        let cell = createCell(contentSizeCategory: .large)

        cell.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        cell.updateTraitsIfNeeded()

        let descriptionLabel = try XCTUnwrap(findLabel(withText: descriptionText, in: cell))
        XCTAssertTrue(descriptionLabel.isHidden)
    }

    func testDescription_whenTextSizeChangesBackToDefault_isShown() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("traitOverrides requires iOS 17+")
        }
        let cell = createCell(contentSizeCategory: .accessibilityExtraLarge)

        cell.traitOverrides.preferredContentSizeCategory = .large
        cell.updateTraitsIfNeeded()

        let descriptionLabel = try XCTUnwrap(findLabel(withText: descriptionText, in: cell))
        XCTAssertFalse(descriptionLabel.isHidden)
    }

    func testAccessibilityLabel_atAccessibilityTextSize_keepsDescription() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("traitOverrides requires iOS 17+")
        }
        let cell = createCell(contentSizeCategory: .accessibilityExtraLarge)

        XCTAssertEqual(cell.accessibilityLabel, "Sign in \(descriptionText)")
    }

    // MARK: - Helpers

    @available(iOS 17.0, *)
    private func createCell(contentSizeCategory: UIContentSizeCategory) -> MenuCell {
        let cell = MenuCell(style: .default, reuseIdentifier: MenuCell.cellIdentifier)
        cell.traitOverrides.preferredContentSizeCategory = contentSizeCategory
        cell.updateTraitsIfNeeded()
        cell.configureCellWith(
            model: MenuElement(
                title: "Sign in",
                description: descriptionText,
                iconName: "",
                isEnabled: true,
                isActive: false,
                a11yLabel: "Sign in \(descriptionText)",
                a11yHint: "",
                a11yId: "signIn",
                action: nil
            ),
            theme: LightTheme(),
            isFirstCell: true,
            isLastCell: false
        )
        return cell
    }

    private func findLabel(withText text: String, in view: UIView) -> UILabel? {
        if let label = view as? UILabel, label.text == text {
            return label
        }
        for subview in view.subviews {
            if let label = findLabel(withText: text, in: subview) {
                return label
            }
        }
        return nil
    }
}
