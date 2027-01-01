// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit
import Common
import WebKit
import Redux

final class TabPeekViewController: UIViewController,
                                   StoreSubscriber {
    typealias SubscriberStateType = TabPeekState

    var tabPeekState: TabPeekState
    /// Shown after the bookmark actions, such as the Tab Groups "Move Tab" menu.
    var tabGroupAction: UIMenuElement?
    private let windowUUID: WindowUUID

    private var tabModel: TabModel

    // MARK: - Lifecycle methods

    init(tab: TabModel, windowUUID: WindowUUID) {
        tabPeekState = TabPeekState(windowUUID: windowUUID)
        self.tabModel = tab
        self.windowUUID = windowUUID
        super.init(nibName: nil, bundle: nil)

        subscribeToRedux()
        let action = TabPeekAction(tabUUID: tab.tabUUID,
                                   windowUUID: windowUUID,
                                   actionType: TabPeekActionType.didLoadTabPeek)
        store.dispatch(action)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        unsubscribeFromRedux()
    }

    func newState(state: TabPeekState) {
        tabPeekState = state
        setupWithScreenshot()
    }

    func subscribeToRedux() {
        let action = ComponentAction(windowUUID: windowUUID,
                                     actionType: ComponentActionType.addComponent,
                                     component: .tabPeek)
        store.dispatch(action)
        let uuid = windowUUID
        store.subscribe(self, transform: {
            return $0.select({ appState in
                return TabPeekState(appState: appState, uuid: uuid)
            })
        })
    }

    func unsubscribeFromRedux() {
        let action = ComponentAction(windowUUID: windowUUID,
                                     actionType: ComponentActionType.removeComponent,
                                     component: .tabPeek)
        store.dispatch(action)
    }

    func contextActions(defaultActions: [UIMenuElement]) -> UIMenu {
        return makeMenuActions()
    }

    // MARK: - Private helper methods

    private func setupWithScreenshot() {
        let imageView: UIImageView = .build { imageView in
            imageView.image = self.tabPeekState.screenshot
        }
        imageView.contentMode = .scaleAspectFill
        view.addSubview(imageView)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: view.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        imageView.accessibilityLabel = tabPeekState.previewAccessibilityLabel
    }

    private func makeMenuActions() -> UIMenu {
        var actions = [UIMenuElement]()

        if tabPeekState.showAddToBookmarks {
            actions.append(UIAction(title: .TabPeekAddToBookmarks,
                                    image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.bookmark),
                                    identifier: nil) { [weak self] _ in
                guard let self else { return }
                let action = TabPeekAction(tabUUID: self.tabModel.tabUUID,
                                           windowUUID: self.windowUUID,
                                           actionType: TabPeekActionType.addToBookmarks)
                store.dispatch(action)
                return
            })
        }
        if tabPeekState.showRemoveBookmark {
            actions.append(UIAction(title: .TabPeekRemoveBookmark,
                                    image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.bookmarkFill),
                                    identifier: nil) { [weak self] _ in
                guard let self else { return }
                let action = TabPeekAction(tabUUID: self.tabModel.tabUUID,
                                           windowUUID: self.windowUUID,
                                           actionType: TabPeekActionType.removeBookmark)
                store.dispatch(action)
                return
            })
        }
        if let tabGroupAction {
            actions.append(tabGroupAction)
        }
        if tabPeekState.showCopyURL {
            actions.append(UIAction(title: .TabPeekCopyUrl,
                                    image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.link),
                                    identifier: nil) { [weak self] _ in
                guard let self else { return }
                let action = TabPeekAction(tabUUID: self.tabModel.tabUUID,
                                           windowUUID: self.windowUUID,
                                           actionType: TabPeekActionType.copyURL)
                store.dispatch(action)
                return
            })
        }
        if tabPeekState.showCloseTab {
            actions.append(UIAction(title: .TabPeekCloseTab,
                                    image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.cross),
                                    identifier: nil,
                                    attributes: TabGroupsFeatureFlag.isEnabled ? .destructive : []) { [weak self] _ in
                guard let self else { return }
                let action = TabPeekAction(tabUUID: self.tabModel.tabUUID,
                                           windowUUID: self.windowUUID,
                                           actionType: TabPeekActionType.closeTab)
                store.dispatch(action)
                return
            })
        }

        return UIMenu(title: "", children: actions)
    }
}
