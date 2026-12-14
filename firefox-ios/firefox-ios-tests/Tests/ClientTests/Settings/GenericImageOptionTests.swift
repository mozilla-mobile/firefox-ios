// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI
import XCTest

@testable import Client

@MainActor
final class GenericImageOptionTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testSelectionTraitsWhenSelected() {
        let subject = createSubject(isSelected: true)

        XCTAssertEqual(subject.selectionTraits, .isSelected)
    }

    func testSelectionTraitsWhenNotSelected() {
        let subject = createSubject(isSelected: false)

        XCTAssertTrue(subject.selectionTraits.isEmpty)
    }

    func testRenders() {
        let subject = createSubject(isSelected: true)

        XCTAssertNotNil(render(subject))
    }

    private func createSubject(isSelected: Bool) -> GenericImageOption {
        return GenericImageOption(theme: LightTheme(),
                                  isSelected: isSelected,
                                  onSelected: {},
                                  label: "Light",
                                  imageName: "light",
                                  a11yIdentifier: "LightButton")
    }
}
