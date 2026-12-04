// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Storage
import XCTest

@testable import Client

@MainActor
final class RecentlyClosedNativeMenuHelperTests: XCTestCase {
    func test_menu_forRecentlyClosedItem_returnsExpectedActions() {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "https://www.mozilla.org", title: "Mozilla")

        let menu = subject.menu(for: site)

        XCTAssertEqual(titles(of: menu), [
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle
        ])
    }

    func test_menu_forItemWithInvalidURL_returnsNil() {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "", title: "Empty")

        XCTAssertNil(subject.menu(for: site))
    }

    private func createSubject() -> RecentlyClosedTabsNativeMenuHelper {
        let subject = RecentlyClosedTabsNativeMenuHelper(libraryPanelDelegate: nil, recentlyClosedTabsDelegate: nil)
        trackForMemoryLeaks(subject)
        return subject
    }

    private func titles(of menu: UIMenu?) -> [String] {
        menu?.children.map(\.title) ?? []
    }
}
