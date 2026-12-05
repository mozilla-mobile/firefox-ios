// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Storage
import XCTest

@testable import Client

@MainActor
final class ContextMenuStateTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func test_actions_forRegularShortcut_pinActionFlipsForRTL() throws {
        let site = Site.createBasicSite(url: "https://www.mozilla.org", title: "Mozilla")
        let state = createSubject(site: site, menuType: .shortcut)

        let actions = state.actions.flatMap { $0 }.flatMap(\.items)
        let pinAction = try XCTUnwrap(actions.first { $0.title == .PinTopsiteActionTitle2 })
        let removeAction = try XCTUnwrap(actions.first { $0.title == .RemoveContextMenuTitle })

        XCTAssertEqual(pinAction.iconString, StandardImageIdentifiers.Large.pin)
        XCTAssertTrue(pinAction.isIconFlippedForRTL)
        XCTAssertFalse(removeAction.isIconFlippedForRTL)
    }

    func test_actions_forPinnedShortcut_unpinActionFlipsForRTL() throws {
        let site = try XCTUnwrap(MockTopSiteHistoryManager.defaultSuccessData.first)
        let state = createSubject(site: site, menuType: .shortcut)

        let actions = state.actions.flatMap { $0 }.flatMap(\.items)
        let unpinAction = try XCTUnwrap(actions.first { $0.title == .UnpinTopsiteActionTitle2 })

        XCTAssertEqual(unpinAction.iconString, StandardImageIdentifiers.Large.pinSlash)
        XCTAssertTrue(unpinAction.isIconFlippedForRTL)
    }

    private func createSubject(site: Site, menuType: MenuType) -> ContextMenuState {
        let configuration = ContextMenuConfiguration(
            site: site,
            menuType: menuType,
            toastContainer: UIView()
        )
        return ContextMenuState(
            bookmarkDelegate: MockBookmarksHandlerDelegate(),
            configuration: configuration,
            windowUUID: .XCTestDefaultUUID
        )
    }
}
