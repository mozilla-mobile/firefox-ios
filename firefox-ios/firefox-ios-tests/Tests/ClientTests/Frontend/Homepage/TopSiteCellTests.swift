// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Storage
import UIKit
import XCTest

@testable import Client

@MainActor
final class TopSiteCellTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func test_configure_pinnedSite_showsFlippedTemplatePinImage() throws {
        let subject = createSubject()
        let site = try XCTUnwrap(MockTopSiteHistoryManager.defaultSuccessData.first)
        let config = TopSiteConfiguration(site: site)

        subject.configure(config, position: 0, theme: LightTheme(), textColor: nil)

        XCTAssertFalse(subject.pinImageView.isHidden)
        let pinImage = try XCTUnwrap(subject.pinImageView.image)
        XCTAssertTrue(pinImage.flipsForRightToLeftLayoutDirection)
        XCTAssertEqual(pinImage.renderingMode, .alwaysTemplate)
    }

    func test_configure_unpinnedSite_hidesPinImage() {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "https://www.mozilla.org", title: "Mozilla")
        let config = TopSiteConfiguration(site: site)

        subject.configure(config, position: 0, theme: LightTheme(), textColor: nil)

        XCTAssertTrue(subject.pinImageView.isHidden)
    }

    private func createSubject(
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> TopSiteCell {
        let subject = TopSiteCell(frame: CGRect(x: 0, y: 0, width: 80, height: 100))
        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }
}
