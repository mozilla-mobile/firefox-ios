// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import MozillaAppServices
import Storage
import XCTest

@testable import Client

@MainActor
final class HomeNativeMenuHelperTests: XCTestCase {
    private let bookmarksHandlerDelegate = MockBookmarksHandlerDelegate()

    // MARK: - Top sites

    func test_menu_forRegularTopSite_returnsExpectedActions() {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "https://www.mozilla.org", title: "Mozilla")

        let menu = subject.menu(for: topSiteItem(site), sourceView: nil)

        XCTAssertEqual(titles(of: menu), [
            .PinTopsiteActionTitle2,
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .RemoveContextMenuTitle,
            .ShareContextMenuTitle
        ])
    }

    func test_menu_forPinnedTopSite_returnsExpectedActions() throws {
        let subject = createSubject()
        let site = try XCTUnwrap(MockTopSiteHistoryManager.defaultSuccessData.first)

        let menu = subject.menu(for: topSiteItem(site), sourceView: nil)

        XCTAssertEqual(titles(of: menu), [
            .UnpinTopsiteActionTitle2,
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .RemoveContextMenuTitle,
            .ShareContextMenuTitle
        ])
    }

    func test_menu_forSponsoredTopSite_returnsExpectedActions() {
        let subject = createSubject()
        let site = MockSponsoredTileData.makeSponsoredSite(
            url: "https://www.mozilla.org",
            title: "Mozilla",
            clickURL: "https://www.mozilla.org/click",
            impressionURL: "https://www.mozilla.org/impression",
            imageURL: "https://www.mozilla.org/image.jpg"
        )

        let menu = subject.menu(for: topSiteItem(site), sourceView: nil)

        XCTAssertEqual(titles(of: menu), [
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .FirefoxHomepage.ContextualMenu.Settings,
            .FirefoxHomepage.ContextualMenu.SponsoredContent,
            .ShareContextMenuTitle
        ])
    }

    func test_menu_forTopSiteWithInvalidURL_returnsNil() {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "", title: "Empty")

        XCTAssertNil(subject.menu(for: topSiteItem(site), sourceView: nil))
    }

    func test_menu_forRemoveAction_isDestructive() throws {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "https://www.mozilla.org", title: "Mozilla")

        let menu = try XCTUnwrap(subject.menu(for: topSiteItem(site), sourceView: nil))
        let remove = try XCTUnwrap(
            menu.children.compactMap { $0 as? UIAction }.first { $0.title == .RemoveContextMenuTitle }
        )

        XCTAssertTrue(remove.attributes.contains(.destructive))
    }

    func test_menu_forRegularTopSite_pinActionIconFlipsForRTL() throws {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "https://www.mozilla.org", title: "Mozilla")

        let menu = try XCTUnwrap(subject.menu(for: topSiteItem(site), sourceView: nil))
        let actions = menu.children.compactMap { $0 as? UIAction }
        let pinAction = try XCTUnwrap(actions.first { $0.title == .PinTopsiteActionTitle2 })
        let removeAction = try XCTUnwrap(actions.first { $0.title == .RemoveContextMenuTitle })

        let pinImage = try XCTUnwrap(pinAction.image)
        XCTAssertTrue(pinImage.flipsForRightToLeftLayoutDirection)
        XCTAssertEqual(pinImage.renderingMode, .alwaysTemplate)
        XCTAssertFalse(try XCTUnwrap(removeAction.image).flipsForRightToLeftLayoutDirection)
    }

    func test_menu_forPinnedTopSite_unpinActionIconFlipsForRTL() throws {
        let subject = createSubject()
        let site = try XCTUnwrap(MockTopSiteHistoryManager.defaultSuccessData.first)

        let menu = try XCTUnwrap(subject.menu(for: topSiteItem(site), sourceView: nil))
        let unpinAction = try XCTUnwrap(
            menu.children.compactMap { $0 as? UIAction }.first { $0.title == .UnpinTopsiteActionTitle2 }
        )

        let unpinImage = try XCTUnwrap(unpinAction.image)
        XCTAssertTrue(unpinImage.flipsForRightToLeftLayoutDirection)
        XCTAssertEqual(unpinImage.renderingMode, .alwaysTemplate)
    }

    // MARK: - Jump Back In

    func test_menu_forJumpBackInItem_returnsExpectedActions() {
        let subject = createSubject()

        let menu = subject.menu(for: jumpBackInItem(url: "https://www.mozilla.org"), sourceView: nil)

        XCTAssertEqual(titles(of: menu), [
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .BookmarkContextMenuTitle,
            .ShareContextMenuTitle
        ])
    }

    func test_menu_forBookmarkedJumpBackInItem_showsRemoveBookmark() throws {
        let profile = makeProfile()
        let url = "https://www.mozilla.org"
        let bookmarkGUID = profile.places.createBookmark(parentGUID: BookmarkRoots.MobileFolderGUID,
                                                         url: url,
                                                         title: "Mozilla",
                                                         position: 0).value.successValue
        XCTAssertNotNil(bookmarkGUID)
        let subject = createSubject(profile: profile)

        let menu = subject.menu(for: jumpBackInItem(url: url), sourceView: nil)

        XCTAssertEqual(titles(of: menu), [
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .RemoveBookmarkContextMenuTitle,
            .ShareContextMenuTitle
        ])
    }

    func test_menu_forJumpBackInItemWithInvalidURL_returnsNil() {
        let subject = createSubject()

        XCTAssertNil(subject.menu(for: jumpBackInItem(url: ""), sourceView: nil))
    }

    // MARK: - Bookmarks

    func test_menu_forBookmarkItem_returnsExpectedActions() {
        let subject = createSubject()

        let menu = subject.menu(for: bookmarkItem(url: "https://www.mozilla.org"), sourceView: nil)

        XCTAssertEqual(titles(of: menu), [
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .BookmarkContextMenuTitle,
            .ShareContextMenuTitle
        ])
    }

    func test_menu_forBookmarkedBookmarkItem_showsRemoveBookmark() {
        let profile = makeProfile()
        let url = "https://www.mozilla.org"
        let bookmarkGUID = profile.places.createBookmark(parentGUID: BookmarkRoots.MobileFolderGUID,
                                                         url: url,
                                                         title: "Mozilla",
                                                         position: 0).value.successValue
        XCTAssertNotNil(bookmarkGUID)
        let subject = createSubject(profile: profile)

        let menu = subject.menu(for: bookmarkItem(url: url), sourceView: nil)

        XCTAssertEqual(titles(of: menu), [
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .RemoveBookmarkContextMenuTitle,
            .ShareContextMenuTitle
        ])
    }

    func test_menu_forBookmarkItemWithInvalidURL_returnsNil() {
        let subject = createSubject()

        XCTAssertNil(subject.menu(for: bookmarkItem(url: ""), sourceView: nil))
    }

    // MARK: - Stories

    func test_menu_forMerinoItem_returnsExpectedActions() throws {
        let subject = createSubject()
        let url = try XCTUnwrap(URL(string: "https://www.mozilla.org"))

        let menu = subject.menu(for: merinoItem(url: url), sourceView: nil)

        XCTAssertEqual(titles(of: menu), [
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .BookmarkContextMenuTitle,
            .ShareContextMenuTitle
        ])
    }

    func test_menu_forBookmarkedMerinoItem_showsRemoveBookmark() throws {
        let profile = makeProfile()
        let url = try XCTUnwrap(URL(string: "https://www.mozilla.org"))
        let bookmarkGUID = profile.places.createBookmark(parentGUID: BookmarkRoots.MobileFolderGUID,
                                                         url: url.absoluteString,
                                                         title: "Mozilla",
                                                         position: 0).value.successValue
        XCTAssertNotNil(bookmarkGUID)
        let subject = createSubject(profile: profile)

        let menu = subject.menu(for: merinoItem(url: url), sourceView: nil)

        XCTAssertEqual(titles(of: menu), [
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .RemoveBookmarkContextMenuTitle,
            .ShareContextMenuTitle
        ])
    }

    func test_menu_forMerinoItemWithoutURL_returnsNil() {
        let subject = createSubject()

        XCTAssertNil(subject.menu(for: merinoItem(url: nil), sourceView: nil))
    }

    // MARK: - Shortcuts Library

    func test_shortcutsLibraryMenu_forShortcut_returnsTopSiteActions() {
        let subject = createSubject()
        let site = Site.createBasicSite(url: "https://www.mozilla.org", title: "Mozilla")

        let menu = subject.shortcutsLibraryMenu(for: .shortcut(TopSiteConfiguration(site: site)), sourceView: nil)

        XCTAssertEqual(titles(of: menu), [
            .PinTopsiteActionTitle2,
            .OpenInNewTabContextMenuTitle,
            .OpenInNewPrivateTabContextMenuTitle,
            .RemoveContextMenuTitle,
            .ShareContextMenuTitle
        ])
    }

    func test_shortcutsLibraryMenu_forAddShortcutTile_returnsNil() {
        let subject = createSubject()

        XCTAssertNil(subject.shortcutsLibraryMenu(for: .addShortcutTile, sourceView: nil))
    }

    // MARK: - Other items

    func test_menu_forItemWithoutMenu_returnsNil() {
        let subject = createSubject()

        XCTAssertNil(subject.menu(for: .searchBar, sourceView: nil))
        XCTAssertNil(subject.menu(for: .addShortcutTile(nil), sourceView: nil))
    }

    // MARK: - Empty space

    func test_emptySpaceMenu_returnsChangeWallpaperAction() {
        let subject = createSubject()

        let menu = subject.emptySpaceMenu()

        XCTAssertEqual(titles(of: menu), [.FirefoxHomepage.ContextualMenu.ChangeWallpaper])
    }

    // MARK: - Helpers

    private func createSubject(profile: MockProfile? = nil) -> HomeNativeMenuHelper {
        let subject = HomeNativeMenuHelper(windowUUID: .XCTestDefaultUUID,
                                           toastContainer: UIView(),
                                           profile: profile ?? makeProfile(),
                                           bookmarksHandlerDelegate: bookmarksHandlerDelegate)
        trackForMemoryLeaks(subject)
        return subject
    }

    private func topSiteItem(_ site: Site) -> HomepageItem {
        .topSite(TopSiteConfiguration(site: site), nil)
    }

    private func jumpBackInItem(url: String) -> HomepageItem {
        .jumpBackIn(JumpBackInTabConfiguration(tabUUID: "tab-uuid",
                                               titleText: "Mozilla",
                                               descriptionText: "mozilla.org",
                                               siteURL: url))
    }

    private func bookmarkItem(url: String) -> HomepageItem {
        .bookmark(BookmarkConfiguration(site: Site.createBasicSite(url: url, title: "Mozilla")))
    }

    private func merinoItem(url: URL?) -> HomepageItem {
        let story = MerinoStory(
            corpusItemId: "id",
            scheduledCorpusItemId: "id",
            url: url,
            title: "Mozilla",
            excerpt: "Excerpt",
            topic: nil,
            publisher: "Publisher",
            isTimeSensitive: false,
            imageURL: nil,
            iconURL: nil,
            tileId: nil,
            receivedRank: 0
        )
        return .merino(MerinoStoryConfiguration(story: story), nil)
    }

    private func titles(of menu: UIMenu?) -> [String] {
        menu?.children.map(\.title) ?? []
    }
}
