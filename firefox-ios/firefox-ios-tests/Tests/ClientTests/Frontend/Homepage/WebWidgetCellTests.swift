// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common
import UIKit

@testable import Client

@MainActor
final class WebWidgetCellTests: XCTestCase {
    private let theme = DarkTheme()
    private let cellSize = CGSize(width: 320, height: WebWidgetCell.UX.defaultHeight)

    func test_contentContainerView_isInsetByContentPadding() {
        let subject = createSubject()

        subject.layoutIfNeeded()

        let padding = WebWidgetCell.UX.contentPadding
        let frame = subject.contentContainerView.convert(subject.contentContainerView.bounds, to: subject.contentView)
        XCTAssertEqual(frame, subject.contentView.bounds.insetBy(dx: padding, dy: padding))
    }

    func test_applyTheme_setsCardBackgroundColor() throws {
        let subject = createSubject()

        subject.applyTheme(theme: theme)

        let cardView = try XCTUnwrap(subject.contentContainerView.superview)
        XCTAssertEqual(cardView.backgroundColor, theme.colors.layer5)
    }

    func test_applyTheme_setsShadow() {
        let subject = createSubject()

        subject.applyTheme(theme: theme)

        let layer = subject.contentView.layer
        XCTAssertEqual(layer.shadowColor, theme.colors.shadowDefault.cgColor)
        XCTAssertEqual(layer.shadowRadius, HomepageUX.shadowRadius)
        XCTAssertEqual(layer.shadowOffset, HomepageUX.shadowOffset)
        XCTAssertEqual(layer.shadowOpacity, HomepageUX.shadowOpacity)
    }

    func test_layoutSubviews_setsShadowPathToContentBounds() {
        let subject = createSubject()

        subject.layoutIfNeeded()

        XCTAssertEqual(subject.contentView.layer.shadowPath?.boundingBox, subject.contentView.bounds)
    }

    private func createSubject() -> WebWidgetCell {
        let subject = WebWidgetCell(frame: CGRect(origin: .zero, size: cellSize))
        trackForMemoryLeaks(subject)
        return subject
    }
}
