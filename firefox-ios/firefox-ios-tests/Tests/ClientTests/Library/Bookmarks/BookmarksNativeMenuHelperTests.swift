// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Storage
import XCTest

@testable import Client

@MainActor
final class BookmarksNativeMenuHelperTests: XCTestCase {
    func test_menu_forBookmark_returnsExpectedActions() {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "https://www.mozilla.org", title: "Mozilla")

        let menu = subject.menu(for: site, sourceView: UIView(), onEdit: {}, onPin: {}, onRemove: {})

        XCTAssertEqual(titles(of: menu), [
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .Bookmarks.Menu.EditBookmark,
            .AddToShortcutsActionTitle,
            .RemoveBookmarkContextMenuTitle,
            .ShareContextMenuTitle
        ])
    }

    func test_menu_forPinnedBookmark_showsRemoveFromShortcuts() {
        let subject = createSubject()
        let site = Site.createPinnedSite(url: "https://www.mozilla.org", title: "Mozilla", isGooglePinnedTile: false)

        let menu = subject.menu(for: site, sourceView: UIView(), onEdit: {}, onPin: {}, onRemove: {})

        XCTAssertTrue(titles(of: menu).contains(.Bookmarks.Menu.RemoveFromShortcutsTitle))
        XCTAssertFalse(titles(of: menu).contains(.AddToShortcutsActionTitle))
    }

    func test_menu_forBookmarkWithInvalidURL_returnsNil() {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "", title: "Empty")

        XCTAssertNil(subject.menu(for: site, sourceView: UIView(), onEdit: {}, onPin: {}, onRemove: {}))
    }

    func test_menu_forRemoveAction_isDestructive() throws {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "https://www.mozilla.org", title: "Mozilla")

        let menu = try XCTUnwrap(subject.menu(for: site, sourceView: UIView(), onEdit: {}, onPin: {}, onRemove: {}))
        let remove = try XCTUnwrap(
            menu.children.compactMap { $0 as? UIAction }.first { $0.title == .RemoveBookmarkContextMenuTitle }
        )

        XCTAssertTrue(remove.attributes.contains(.destructive))
    }

    func test_menu_forBookmark_pinActionIconFlipsForRTL() throws {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "https://www.mozilla.org", title: "Mozilla")

        let menu = try XCTUnwrap(subject.menu(for: site, sourceView: UIView(), onEdit: {}, onPin: {}, onRemove: {}))
        let actions = menu.children.compactMap { $0 as? UIAction }
        let pinAction = try XCTUnwrap(actions.first { $0.title == .AddToShortcutsActionTitle })
        let removeAction = try XCTUnwrap(actions.first { $0.title == .RemoveBookmarkContextMenuTitle })

        let pinImage = try XCTUnwrap(pinAction.image)
        XCTAssertTrue(pinImage.flipsForRightToLeftLayoutDirection)
        XCTAssertEqual(pinImage.renderingMode, .alwaysTemplate)
        XCTAssertFalse(try XCTUnwrap(removeAction.image).flipsForRightToLeftLayoutDirection)
    }

    func test_menu_forPinnedBookmark_unpinActionIconFlipsForRTL() throws {
        let subject = createSubject()
        let site = Site.createPinnedSite(url: "https://www.mozilla.org", title: "Mozilla", isGooglePinnedTile: false)

        let menu = try XCTUnwrap(subject.menu(for: site, sourceView: UIView(), onEdit: {}, onPin: {}, onRemove: {}))
        let unpinAction = try XCTUnwrap(
            menu.children.compactMap { $0 as? UIAction }.first { $0.title == .Bookmarks.Menu.RemoveFromShortcutsTitle }
        )

        let unpinImage = try XCTUnwrap(unpinAction.image)
        XCTAssertTrue(unpinImage.flipsForRightToLeftLayoutDirection)
        XCTAssertEqual(unpinImage.renderingMode, .alwaysTemplate)
    }

    func test_folderMenu_returnsExpectedActions() {
        let subject = createSubject()

        let menu = subject.folderMenu(onEdit: {}, onDelete: {})

        XCTAssertEqual(titles(of: menu), [
            .Bookmarks.Menu.EditFolder,
            .Bookmarks.Menu.DeleteFolder
        ])
    }

    func test_folderMenu_forDeleteAction_isDestructive() throws {
        let subject = createSubject()

        let menu = subject.folderMenu(onEdit: {}, onDelete: {})
        let delete = try XCTUnwrap(
            menu.children.compactMap { $0 as? UIAction }.first { $0.title == .Bookmarks.Menu.DeleteFolder }
        )

        XCTAssertTrue(delete.attributes.contains(.destructive))
    }

    private func createSubject() -> BookmarksNativeMenuHelper {
        let subject = BookmarksNativeMenuHelper(libraryPanelDelegate: nil, bookmarkCoordinatorDelegate: nil)
        trackForMemoryLeaks(subject)
        return subject
    }

    private func titles(of menu: UIMenu?) -> [String] {
        menu?.children.map(\.title) ?? []
    }
}
