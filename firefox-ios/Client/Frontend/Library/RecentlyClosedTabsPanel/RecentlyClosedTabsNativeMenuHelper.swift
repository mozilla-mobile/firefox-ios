// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import Storage

@MainActor
final class RecentlyClosedTabsNativeMenuHelper {
    private typealias A11y = AccessibilityIdentifiers.LibraryPanels.RecentlyClosedTabsPanel.ContextMenu

    private weak var libraryPanelDelegate: LibraryPanelDelegate?
    private weak var recentlyClosedTabsDelegate: RecentlyClosedPanelDelegate?

    init(libraryPanelDelegate: LibraryPanelDelegate?,
         recentlyClosedTabsDelegate: RecentlyClosedPanelDelegate?) {
        self.libraryPanelDelegate = libraryPanelDelegate
        self.recentlyClosedTabsDelegate = recentlyClosedTabsDelegate
    }

    func menu(for site: Site) -> UIMenu? {
        guard let siteURL = URL(string: site.url) else { return nil }

        return UIMenu(children: [
            getOpenInNewTabAction(url: siteURL),
            getOpenInPrivateTabAction(url: siteURL)
        ])
    }

    private func getOpenInNewTabAction(url: URL) -> UIAction {
        let action = UIAction(
            title: .OpenInNewTabContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.plus)
        ) { [weak self] _ in
            self?.openInNewTab(url: url, isPrivate: false)
        }
        action.accessibilityIdentifier = A11y.openInNewTab
        return action
    }

    private func getOpenInPrivateTabAction(url: URL) -> UIAction {
        let action = UIAction(
            title: .OpenInNewPrivateTabContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.privateMode)
        ) { [weak self] _ in
            self?.openInNewTab(url: url, isPrivate: true)
        }
        action.accessibilityIdentifier = A11y.openInPrivateTab
        return action
    }

    private func openInNewTab(url: URL, isPrivate: Bool) {
        if let libraryPanelDelegate {
            libraryPanelDelegate.libraryPanelDidRequestToOpenInNewTab(url, isPrivate: isPrivate)
        } else {
            recentlyClosedTabsDelegate?.openRecentlyClosedSiteInNewTab(url, isPrivate: isPrivate)
        }
    }
}
