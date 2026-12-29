// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI

protocol TabTrayCoordinatorDelegate: AnyObject {
    @MainActor
    func didDismissTabTray(from coordinator: TabTrayCoordinator)
}

protocol TabTrayNavigationHandler: AnyObject {
    @MainActor
    func start(panelType: TabTrayPanelType, navigationController: UINavigationController)

    /// Shows the group editor, for `group` or a new group, and closes it after `onSave`.
    @MainActor
    func showTabGroupEditor(group: TabGroup?, onSave: @escaping (String, TabGroupIcon, CodableColor) -> Void)

    /// Shows the selected tabs in a sheet and returns its host so the tray can refresh it.
    @MainActor
    @discardableResult
    func showSelectedTabs(_ content: AnyView) -> UIHostingController<AnyView>

    @MainActor
    func shareTabGroup(urls: [URL], sourceView: UIView)

    @MainActor
    func showTabGroupConfirmation(_ model: TabGroupsConfirmationViewModel, onConfirm: @escaping @MainActor () -> Void)

    @MainActor
    func dismissSelectedTabs()
}

final class TabTrayCoordinator: BaseCoordinator,
                          ParentCoordinatorDelegate,
                          TabTrayViewControllerDelegate,
                          TabTrayNavigationHandler {
    var tabTrayViewController: TabTrayViewController?
    weak var parentCoordinator: TabTrayCoordinatorDelegate?
    private let profile: Profile
    private let tabManager: TabManager
    private let tabTrayUtils: TabTrayUtils
    private let themeManager: ThemeManager
    private let tabGroupsTelemetry: TabGroupsTelemetry

    init(router: Router,
         tabTraySection: TabTrayPanelType,
         profile: Profile,
         tabManager: TabManager,
         tabTrayUtils: TabTrayUtils = DefaultTabTrayUtils(),
         themeManager: ThemeManager = AppContainer.shared.resolve(),
         tabGroupsTelemetry: TabGroupsTelemetry = TabGroupsTelemetry()
    ) {
        self.profile = profile
        self.tabManager = tabManager
        self.tabTrayUtils = tabTrayUtils
        self.themeManager = themeManager
        self.tabGroupsTelemetry = tabGroupsTelemetry
        super.init(router: router)
        initializeTabTrayViewController(panelType: tabTraySection)
    }

    func dismissChildTabTrayPanels() {
        // [FXIOS-10482] Initial bandaid for memory leaking during tab tray open/close. Needs further investigation.
        guard let childVCs = tabTrayViewController?.currentPanel?.viewControllers else { return }
        childVCs.forEach { ($0 as? TabDisplayPanelViewController)?.removeTabPanel() }
    }

    private func initializeTabTrayViewController(panelType: TabTrayPanelType) {
        let tabTrayViewController = TabTrayViewController(panelType: panelType,
                                                          tabGroupsTelemetry: tabGroupsTelemetry,
                                                          windowUUID: tabManager.windowUUID)
        router.setRootViewController(tabTrayViewController)
        self.tabTrayViewController = tabTrayViewController
        tabTrayViewController.childPanelControllers = makeChildPanels(dragAndDropDelegate: tabTrayViewController)
        tabTrayViewController.childPanelThemes = makeChildPanelThemes()
        if TabGroupsFeatureFlag.isEnabled, tabManager.tabGroupManager != nil {
            tabTrayViewController.usesTabGroups = true
            for panel in tabTrayViewController.childPanelControllers {
                (panel.topViewController as? TabDisplayPanelViewController)?.usesTabGroupsTrayLayout = true
            }
            if tabTrayViewController.isViewLoaded {
                tabTrayViewController.setupTabGroupsUI()
            }
        }
        tabTrayViewController.delegate = self
        tabTrayViewController.navigationHandler = self
    }

    func start(with tabTraySection: TabTrayPanelType) {
        tabTrayViewController?.setupOpenPanel(panelType: tabTraySection)
        // Build the tray and populate the selected panel now, before `present` kicks off the transition.
        tabTrayViewController?.preloadSelectedPanelForPresentation()
    }

    private func makeChildPanels(dragAndDropDelegate: TabDisplayViewDragAndDropInteraction) -> [UINavigationController] {
        let windowUUID = tabManager.windowUUID
        let regularTabsPanel = TabDisplayPanelViewController(isPrivateMode: false,
                                                             windowUUID: windowUUID,
                                                             dragAndDropDelegate: dragAndDropDelegate)
        let privateTabsPanel = TabDisplayPanelViewController(isPrivateMode: true,
                                                             windowUUID: windowUUID,
                                                             dragAndDropDelegate: dragAndDropDelegate)
        let syncTabs = RemoteTabsPanel(windowUUID: windowUUID)

        let panels: [UIViewController]
        // Panels order is different for the experiment
        if tabTrayUtils.shouldDisplayExperimentUI() {
            panels = [privateTabsPanel, regularTabsPanel, syncTabs]
        } else {
            panels = [regularTabsPanel, privateTabsPanel, syncTabs]
        }

        return panels.map {
            ThemedNavigationController(rootViewController: $0, windowUUID: windowUUID)
        }
    }

    private func makeChildPanelThemes() -> [Theme] {
        guard let panels = tabTrayViewController?.childPanelControllers else { return [] }
        return panels.compactMap { panel in
            (panel.topViewController as? TabTrayThemeable)?.retrieveTheme()
        }
    }

    func start(panelType: TabTrayPanelType, navigationController: UINavigationController) {
        switch panelType {
        case .tabs:
            makeTabsCoordinator(navigationController: navigationController)
        case .privateTabs:
            makeTabsCoordinator(navigationController: navigationController)
        case .syncedTabs:
            makeRemoteTabsCoordinator(navigationController: navigationController, for: tabManager.windowUUID)
        }
    }

    private func makeTabsCoordinator(navigationController: UINavigationController) {
        // A panel can be selected any number of times while the tab tray stays open, so reuse the
        // coordinator already owning that navigation controller instead of appending a new
        // coordinator and router on every switch.
        guard !hasTabsCoordinator(for: navigationController) else { return }
        let router = DefaultRouter(navigationController: navigationController)
        let tabCoordinator = TabsCoordinator(router: router)
        add(child: tabCoordinator)
        tabCoordinator.parentCoordinator = self
    }

    private func hasTabsCoordinator(for navigationController: UINavigationController) -> Bool {
        return childCoordinators.contains { child in
            guard let tabsCoordinator = child as? TabsCoordinator else { return false }
            return (tabsCoordinator.router.navigationController as? UINavigationController) === navigationController
        }
    }

    private func makeRemoteTabsCoordinator(navigationController: UINavigationController, for window: WindowUUID) {
        guard !childCoordinators.contains(where: { $0 is RemoteTabsCoordinator }) else { return }
        let router = DefaultRouter(navigationController: navigationController)
        let remoteTabsCoordinator = RemoteTabsCoordinator(profile: profile,
                                                          router: router,
                                                          windowUUID: window)
        add(child: remoteTabsCoordinator)
        remoteTabsCoordinator.parentCoordinator = self
        (navigationController.topViewController as? RemoteTabsPanel)?.remoteTabsDelegate = remoteTabsCoordinator
    }

    // MARK: - Tab Groups
    func showTabGroupEditor(group: TabGroup?, onSave: @escaping (String, TabGroupIcon, CodableColor) -> Void) {
        let editor = TabGroupEditorView(windowUUID: tabManager.windowUUID,
                                        themeManager: themeManager,
                                        name: group?.title ?? "",
                                        icon: group?.icon ?? TabGroup.defaultIcon,
                                        color: group?.color ?? TabGroupColorPalette.defaultColor,
                                        isEditing: group != nil,
                                        telemetry: tabGroupsTelemetry,
                                        onCancel: { [weak self] in self?.router.dismiss(animated: true) }
        ) { [weak self] name, icon, color in
            onSave(name, icon, color)
            self?.router.dismiss(animated: true)
        }
        editor.present(in: router)
    }

    @discardableResult
    func showSelectedTabs(_ content: AnyView) -> UIHostingController<AnyView> {
        let host = UIHostingController(rootView: content)
        host.view.backgroundColor = .clear
        host.modalPresentationStyle = .pageSheet
        let detent = UISheetPresentationController.Detent.large()
        if #available(iOS 26.1, *) {
            detent.backgroundEffect = UIBlurEffect(style: .systemMaterial)
        }
        host.sheetPresentationController?.detents = [detent]
        router.present(host, animated: true)
        return host
    }

    func shareTabGroup(urls: [URL], sourceView: UIView) {
        let activity = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        activity.completionWithItemsHandler = { [tabGroupsTelemetry] _, completed, _, _ in
            if completed { tabGroupsTelemetry.shared() }
        }
        activity.popoverPresentationController?.sourceView = sourceView
        activity.popoverPresentationController?.sourceRect = sourceView.bounds
        router.present(activity, animated: true)
    }

    func showTabGroupConfirmation(_ model: TabGroupsConfirmationViewModel, onConfirm: @escaping @MainActor () -> Void) {
        let alert = UIAlertController(title: model.title, message: model.message, preferredStyle: .alert)
        let isDeleting = model.kind == .delete
        if isDeleting { tabGroupsTelemetry.deletionFlowStarted() }
        alert.addAction(UIAlertAction(title: model.cancelTitle, style: .cancel) { [tabGroupsTelemetry] _ in
            if isDeleting { tabGroupsTelemetry.deletionFlowCancelled() }
        })
        alert.addAction(UIAlertAction(title: model.actionTitle, style: .destructive) { _ in
            Task { @MainActor in onConfirm() }
        })
        // The router sets a presentation delegate, which UIKit forbids on alerts.
        router.navigationController.present(alert, animated: true, completion: nil)
    }

    func dismissSelectedTabs() {
        router.dismiss(animated: true)
    }

    // MARK: - ParentCoordinatorDelegate
    func didFinish(from childCoordinator: Coordinator) {
        remove(child: childCoordinator)
        parentCoordinator?.didDismissTabTray(from: self)
    }

    // MARK: - TabTrayViewControllerDelegate
    func didFinish() {
        parentCoordinator?.didDismissTabTray(from: self)
    }
}
