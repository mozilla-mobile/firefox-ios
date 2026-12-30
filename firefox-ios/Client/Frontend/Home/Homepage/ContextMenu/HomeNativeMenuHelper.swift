// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import Storage

@MainActor
final class HomeNativeMenuHelper {
    private typealias TopSitesA11y = AccessibilityIdentifiers.FirefoxHomepage.TopSites.ContextMenu
    private typealias JumpBackInA11y = AccessibilityIdentifiers.FirefoxHomepage.JumpBackIn.ContextMenu
    private typealias BookmarksA11y = AccessibilityIdentifiers.FirefoxHomepage.Bookmarks.ContextMenu
    private typealias PocketA11y = AccessibilityIdentifiers.FirefoxHomepage.Pocket.ContextMenu

    private let windowUUID: WindowUUID
    private let toastContainer: UIView
    private let profile: Profile
    private let homepageTelemetry: HomepageTelemetry
    private weak var bookmarksHandlerDelegate: BookmarksHandlerDelegate?

    init(windowUUID: WindowUUID,
         toastContainer: UIView,
         profile: Profile = AppContainer.shared.resolve(),
         bookmarksHandlerDelegate: BookmarksHandlerDelegate? = nil,
         homepageTelemetry: HomepageTelemetry = HomepageTelemetry()) {
        self.windowUUID = windowUUID
        self.toastContainer = toastContainer
        self.profile = profile
        self.bookmarksHandlerDelegate = bookmarksHandlerDelegate
        self.homepageTelemetry = homepageTelemetry
    }

    func menu(for item: HomepageItem, sourceView: UIView?) -> UIMenu? {
        let items = menuItems(for: item, sourceView: sourceView)
        return items.isEmpty ? nil : UIMenu(children: items)
    }

    func shortcutsLibraryMenu(for item: ShortcutsLibraryItem, sourceView: UIView?) -> UIMenu? {
        switch item {
        case .shortcut(let config):
            let items = getTopSitesActions(for: config, menuType: .shortcut, sourceView: sourceView)
            return items.isEmpty ? nil : UIMenu(children: items)
        case .addShortcutTile:
            return nil
        }
    }

    func emptySpaceMenu() -> UIMenu {
        return UIMenu(children: [getChangeWallpaperAction()])
    }

    private func menuItems(for item: HomepageItem, sourceView: UIView?) -> [UIMenuElement] {
        switch item {
        case .topSite(let config, _):
            return getTopSitesActions(for: config, menuType: .topSite, sourceView: sourceView)
        case .jumpBackIn(let config):
            return getJumpBackInActions(for: config, sourceView: sourceView)
        case .bookmark(let config):
            return getBookmarksActions(for: config, sourceView: sourceView)
        case .merino(let config, _):
            return getPocketActions(for: config, sourceView: sourceView)
        default:
            return []
        }
    }

    // MARK: - Menus

    private func getTopSitesActions(for item: TopSiteConfiguration,
                                    menuType: MenuType,
                                    sourceView: UIView?) -> [UIMenuElement] {
        let site = item.site
        guard let siteURL = site.url.asURL else { return [] }

        let openInNewTab = getOpenInNewTabAction(url: siteURL,
                                                 accessibilityIdentifier: TopSitesA11y.openInNewTab)
        let openInPrivateTab = getOpenInPrivateTabAction(url: siteURL,
                                                         menuType: menuType,
                                                         accessibilityIdentifier: TopSitesA11y.openInPrivateTab)
        let share = getShareAction(url: siteURL,
                                   sourceView: sourceView,
                                   accessibilityIdentifier: TopSitesA11y.share)

        switch site.type {
        case .pinnedSite:
            return [
                getUnpinTopSiteAction(site: site),
                openInNewTab,
                openInPrivateTab,
                getRemoveTopSiteAction(site: site),
                share
            ]
        case .sponsoredSite:
            return [
                openInNewTab,
                openInPrivateTab,
                getTopSitesSettingsAction(),
                getSponsoredContentAction(),
                share
            ]
        default:
            return [
                getPinTopSiteAction(site: site),
                openInNewTab,
                openInPrivateTab,
                getRemoveTopSiteAction(site: site),
                share
            ]
        }
    }

    private func getJumpBackInActions(for config: JumpBackInTabConfiguration, sourceView: UIView?) -> [UIMenuElement] {
        guard let url = config.siteURL.asURL else { return [] }
        let site = Site.createBasicSite(url: config.siteURL, title: config.titleText)

        return [
            getOpenInNewTabAction(url: url, accessibilityIdentifier: JumpBackInA11y.openInNewTab),
            getOpenInPrivateTabAction(url: url,
                                      menuType: .jumpBackIn,
                                      accessibilityIdentifier: JumpBackInA11y.openInPrivateTab),
            getBookmarkAction(site: site,
                              addAccessibilityIdentifier: JumpBackInA11y.bookmark,
                              removeAccessibilityIdentifier: JumpBackInA11y.removeBookmark),
            getShareAction(url: url, sourceView: sourceView, accessibilityIdentifier: JumpBackInA11y.share)
        ]
    }

    private func getBookmarksActions(for config: BookmarkConfiguration, sourceView: UIView?) -> [UIMenuElement] {
        guard let url = config.site.url.asURL else { return [] }
        let site = Site.createBasicSite(url: config.site.url, title: config.site.title)

        return [
            getOpenInNewTabAction(url: url, accessibilityIdentifier: BookmarksA11y.openInNewTab),
            getOpenInPrivateTabAction(url: url,
                                      menuType: .bookmark,
                                      accessibilityIdentifier: BookmarksA11y.openInPrivateTab),
            getBookmarkAction(site: site,
                              addAccessibilityIdentifier: BookmarksA11y.bookmark,
                              removeAccessibilityIdentifier: BookmarksA11y.removeBookmark),
            getShareAction(url: url, sourceView: sourceView, accessibilityIdentifier: BookmarksA11y.share)
        ]
    }

    private func getPocketActions(for config: MerinoStoryConfiguration, sourceView: UIView?) -> [UIMenuElement] {
        guard let url = config.url else { return [] }
        let site = Site.createBasicSite(url: url.absoluteString, title: config.title)

        return [
            getOpenInNewTabAction(url: url, accessibilityIdentifier: PocketA11y.openInNewTab),
            getOpenInPrivateTabAction(url: url,
                                      menuType: .merino,
                                      accessibilityIdentifier: PocketA11y.openInPrivateTab),
            getBookmarkAction(site: site,
                              addAccessibilityIdentifier: PocketA11y.bookmark,
                              removeAccessibilityIdentifier: PocketA11y.removeBookmark),
            getShareAction(url: url, sourceView: sourceView, accessibilityIdentifier: PocketA11y.share)
        ]
    }

    // MARK: - Empty space actions

    private func getChangeWallpaperAction() -> UIAction {
        let action = UIAction(
            title: .FirefoxHomepage.ContextualMenu.ChangeWallpaper,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.image)
        ) { [windowUUID, homepageTelemetry] _ in
            homepageTelemetry.sendContextMenuOptionSelectedEvent(option: .changeWallpaper)
            store.dispatch(NavigationBrowserAction(
                navigationDestination: NavigationDestination(.settings(.wallpaper)),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.tapOnSettingsSection))
        }
        action.accessibilityIdentifier = AccessibilityIdentifiers.FirefoxHomepage.ContextMenu.changeWallpaper
        return action
    }

    // MARK: - Top sites actions

    private func getPinTopSiteAction(site: Site) -> UIAction {
        let action = UIAction(
            title: .PinTopsiteActionTitle2,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.pin)?
                .imageFlippedForRightToLeftLayoutDirection()
        ) { [windowUUID] _ in
            store.dispatch(ContextMenuAction(site: site,
                                             windowUUID: windowUUID,
                                             actionType: ContextMenuActionType.tappedOnPinTopSite))
        }
        action.accessibilityIdentifier = TopSitesA11y.pin
        return action
    }

    private func getUnpinTopSiteAction(site: Site) -> UIAction {
        let action = UIAction(
            title: .UnpinTopsiteActionTitle2,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.pinSlash)?
                .imageFlippedForRightToLeftLayoutDirection()
        ) { [windowUUID] _ in
            store.dispatch(ContextMenuAction(site: site,
                                             windowUUID: windowUUID,
                                             actionType: ContextMenuActionType.tappedOnUnpinTopSite))
        }
        action.accessibilityIdentifier = TopSitesA11y.unpin
        return action
    }

    private func getRemoveTopSiteAction(site: Site) -> UIAction {
        let action = UIAction(
            title: .RemoveContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.cross),
            attributes: .destructive
        ) { [windowUUID] _ in
            store.dispatch(ContextMenuAction(site: site,
                                             windowUUID: windowUUID,
                                             actionType: ContextMenuActionType.tappedOnRemoveTopSite))
        }
        action.accessibilityIdentifier = TopSitesA11y.remove
        return action
    }

    private func getTopSitesSettingsAction() -> UIAction {
        let action = UIAction(
            title: .FirefoxHomepage.ContextualMenu.Settings,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.settings)
        ) { [windowUUID] _ in
            store.dispatch(NavigationBrowserAction(
                navigationDestination: NavigationDestination(.settings(.topSites)),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.tapOnSettingsSection))
            store.dispatch(ContextMenuAction(windowUUID: windowUUID,
                                             actionType: ContextMenuActionType.tappedOnSettingsAction))
        }
        action.accessibilityIdentifier = TopSitesA11y.settings
        return action
    }

    private func getSponsoredContentAction() -> UIAction {
        let action = UIAction(
            title: .FirefoxHomepage.ContextualMenu.SponsoredContent,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.helpCircle)
        ) { [windowUUID] _ in
            guard let url = SupportUtils.URLForTopic("sponsor-privacy") else { return }
            store.dispatch(NavigationBrowserAction(
                navigationDestination: NavigationDestination(.newTab,
                                                             url: url,
                                                             isPrivate: false,
                                                             selectNewTab: true),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.tapOnOpenInNewTab))
            store.dispatch(ContextMenuAction(windowUUID: windowUUID,
                                             actionType: ContextMenuActionType.tappedOnSponsoredAction))
        }
        action.accessibilityIdentifier = TopSitesA11y.sponsoredContent
        return action
    }

    // MARK: - Shared actions

    private func getOpenInNewTabAction(url: URL, accessibilityIdentifier: String) -> UIAction {
        let action = UIAction(
            title: .OpenInNewTabContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.plus)
        ) { [windowUUID] _ in
            store.dispatch(NavigationBrowserAction(
                navigationDestination: NavigationDestination(.newTab,
                                                             url: url,
                                                             isPrivate: false,
                                                             selectNewTab: false),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.tapOnOpenInNewTab))
        }
        action.accessibilityIdentifier = accessibilityIdentifier
        return action
    }

    private func getOpenInPrivateTabAction(url: URL,
                                           menuType: MenuType,
                                           accessibilityIdentifier: String) -> UIAction {
        let action = UIAction(
            title: .OpenInNewPrivateTabContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.privateMode)
        ) { [windowUUID] _ in
            store.dispatch(NavigationBrowserAction(
                navigationDestination: NavigationDestination(.newTab,
                                                             url: url,
                                                             isPrivate: true,
                                                             selectNewTab: false),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.tapOnOpenInNewTab))
            store.dispatch(ContextMenuAction(menuType: menuType,
                                             windowUUID: windowUUID,
                                             actionType: ContextMenuActionType.tappedOnOpenNewPrivateTab))
        }
        action.accessibilityIdentifier = accessibilityIdentifier
        return action
    }

    private func getBookmarkAction(site: Site,
                                   addAccessibilityIdentifier: String,
                                   removeAccessibilityIdentifier: String) -> UIAction {
        // The menu is built synchronously on the main thread, so we cap the bookmark lookup with a
        // short timeout instead of blocking on a contended Places DB (which could trip the watchdog).
        // On timeout we default to "not bookmarked".
        let isBookmarked = profile.places.isBookmarked(url: site.url)
            .value(timeout: .milliseconds(100))?.successValue ?? false

        if isBookmarked {
            return getRemoveBookmarkAction(site: site, accessibilityIdentifier: removeAccessibilityIdentifier)
        }
        return getAddBookmarkAction(site: site, accessibilityIdentifier: addAccessibilityIdentifier)
    }

    private func getAddBookmarkAction(site: Site, accessibilityIdentifier: String) -> UIAction {
        let action = UIAction(
            title: .BookmarkContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.bookmark)
        ) { [weak delegate = bookmarksHandlerDelegate] _ in
            // The method in BVC also handles the toast for this use case
            delegate?.addBookmark(urlString: site.url, title: site.title, site: site)
        }
        action.accessibilityIdentifier = accessibilityIdentifier
        return action
    }

    private func getRemoveBookmarkAction(site: Site, accessibilityIdentifier: String) -> UIAction {
        let action = UIAction(
            title: .RemoveBookmarkContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.bookmarkSlash)
        ) { [weak delegate = bookmarksHandlerDelegate] _ in
            delegate?.removeBookmark(urlString: site.url, title: site.title, site: site)
        }
        action.accessibilityIdentifier = accessibilityIdentifier
        return action
    }

    private func getShareAction(url: URL, sourceView: UIView?, accessibilityIdentifier: String) -> UIAction {
        let action = UIAction(
            title: .ShareContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.shareApple)
        ) { [windowUUID, toastContainer] _ in
            let config = ShareSheetConfiguration(shareType: .site(url: url),
                                                 shareMessage: nil,
                                                 sourceView: sourceView ?? UIView(),
                                                 sourceRect: nil,
                                                 toastContainer: toastContainer,
                                                 popoverArrowDirection: [.up, .down, .left])
            store.dispatch(NavigationBrowserAction(
                navigationDestination: NavigationDestination(.shareSheet(config)),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.tapOnShareSheet))
        }
        action.accessibilityIdentifier = accessibilityIdentifier
        return action
    }
}
