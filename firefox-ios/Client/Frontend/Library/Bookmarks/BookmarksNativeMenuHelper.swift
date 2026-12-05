// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import Storage

@MainActor
final class BookmarksNativeMenuHelper {
    private typealias A11y = AccessibilityIdentifiers.LibraryPanels.BookmarksPanel.ContextMenu

    private weak var libraryPanelDelegate: LibraryPanelDelegate?
    private weak var bookmarkCoordinatorDelegate: BookmarksCoordinatorDelegate?

    init(libraryPanelDelegate: LibraryPanelDelegate?,
         bookmarkCoordinatorDelegate: BookmarksCoordinatorDelegate?) {
        self.libraryPanelDelegate = libraryPanelDelegate
        self.bookmarkCoordinatorDelegate = bookmarkCoordinatorDelegate
    }

    func menu(for site: Site,
              sourceView: UIView,
              onEdit: @escaping () -> Void,
              onPin: @escaping () -> Void,
              onRemove: @escaping () -> Void) -> UIMenu? {
        guard let siteURL = URL(string: site.url) else { return nil }

        return UIMenu(children: [
            getOpenInNewTabAction(url: siteURL),
            getOpenInPrivateTabAction(url: siteURL),
            getEditBookmarkAction(onEdit: onEdit),
            getPinAction(isPinned: site.isPinnedSite, onPin: onPin),
            getRemoveBookmarkAction(onRemove: onRemove),
            getShareAction(url: siteURL, sourceView: sourceView)
        ])
    }

    func folderMenu(onEdit: @escaping () -> Void,
                    onDelete: @escaping () -> Void) -> UIMenu {
        return UIMenu(children: [
            getEditFolderAction(onEdit: onEdit),
            getDeleteFolderAction(onDelete: onDelete)
        ])
    }

    private func getOpenInNewTabAction(url: URL) -> UIAction {
        let action = UIAction(
            title: .OpenInNewTabContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.plus)
        ) { [weak libraryPanelDelegate] _ in
            libraryPanelDelegate?.libraryPanelDidRequestToOpenInNewTab(url, isPrivate: false)
        }
        action.accessibilityIdentifier = A11y.openInNewTab
        return action
    }

    private func getOpenInPrivateTabAction(url: URL) -> UIAction {
        let action = UIAction(
            title: .OpenInNewPrivateTabContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.privateMode)
        ) { [weak libraryPanelDelegate] _ in
            libraryPanelDelegate?.libraryPanelDidRequestToOpenInNewTab(url, isPrivate: true)
        }
        action.accessibilityIdentifier = A11y.openInPrivateTab
        return action
    }

    private func getEditBookmarkAction(onEdit: @escaping () -> Void) -> UIAction {
        let action = UIAction(
            title: .Bookmarks.Menu.EditBookmark,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.edit)
        ) { _ in
            onEdit()
        }
        action.accessibilityIdentifier = A11y.editBookmark
        return action
    }

    private func getPinAction(isPinned: Bool, onPin: @escaping () -> Void) -> UIAction {
        let action = UIAction(
            title: isPinned ? .Bookmarks.Menu.RemoveFromShortcutsTitle : .AddToShortcutsActionTitle,
            image: UIImage.templateImageNamed(
                isPinned ? StandardImageIdentifiers.Large.pinSlash : StandardImageIdentifiers.Large.pin
            )?.imageFlippedForRightToLeftLayoutDirection()
        ) { _ in
            onPin()
        }
        action.accessibilityIdentifier = isPinned ? A11y.removeFromShortcuts : A11y.addToShortcuts
        return action
    }

    private func getRemoveBookmarkAction(onRemove: @escaping () -> Void) -> UIAction {
        let action = UIAction(
            title: .RemoveBookmarkContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.bookmarkSlash),
            attributes: .destructive
        ) { _ in
            onRemove()
        }
        action.accessibilityIdentifier = A11y.removeBookmark
        return action
    }

    private func getShareAction(url: URL, sourceView: UIView) -> UIAction {
        let action = UIAction(
            title: .ShareContextMenuTitle,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.shareApple)
        ) { [weak bookmarkCoordinatorDelegate, weak sourceView] _ in
            guard let sourceView else { return }
            bookmarkCoordinatorDelegate?.shareLibraryItem(url: url, sourceView: sourceView)
        }
        action.accessibilityIdentifier = A11y.share
        return action
    }

    private func getEditFolderAction(onEdit: @escaping () -> Void) -> UIAction {
        let action = UIAction(
            title: .Bookmarks.Menu.EditFolder,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.edit)
        ) { _ in
            onEdit()
        }
        action.accessibilityIdentifier = A11y.editFolder
        return action
    }

    private func getDeleteFolderAction(onDelete: @escaping () -> Void) -> UIAction {
        let action = UIAction(
            title: .Bookmarks.Menu.DeleteFolder,
            image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.delete),
            attributes: .destructive
        ) { _ in
            onDelete()
        }
        action.accessibilityIdentifier = A11y.deleteFolder
        return action
    }
}
