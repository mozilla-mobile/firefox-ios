// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ComponentLibrary
import UIKit
import Shared
import Redux
import MenuKit

class MainMenuViewController: UIViewController,
                              UIAdaptivePresentationControllerDelegate,
                              UISheetPresentationControllerDelegate,
                              UIScrollViewDelegate,
                              Themeable,
                              Notifiable,
                              FeatureFlaggable,
                              StoreSubscriber {
    private enum UX {
        static let hintViewCornerRadius: CGFloat = 20
        static let hintViewHeight: CGFloat = 140
        static let hintViewMargin: CGFloat = 20
        static let menuHeightTolerance: CGFloat = 20
        static let topMarginCFR: CGFloat = 100
        static let novaBackgroundAlpha: CGFloat = 0.85
    }
    typealias SubscriberStateType = MainMenuState

    // MARK: - UI/UX elements
    private lazy var menuContent: MenuMainView = .build()
    private var hintView: ContextualHintView = .build { view in
        view.isAccessibilityElement = true
    }
    private var hintViewHeightConstraint: NSLayoutConstraint?

    // MARK: - Properties
    var notificationCenter: NotificationProtocol
    var themeManager: ThemeManager
    var themeListenerCancellable: Any?
    weak var coordinator: MainMenuCoordinator?

    private let windowUUID: WindowUUID
    private let profile: Profile
    private var menuState: MainMenuState
    private let logger: Logger
    private let mainMenuHelper: MainMenuInterface
    private let userPreferences: UserFeaturePreferring

    var viewProvider: ContextualHintViewProvider?

    var currentWindowUUID: UUID? { return windowUUID }

    private var isPad: Bool {
        traitCollection.verticalSizeClass == .regular &&
        !(UIDevice.current.userInterfaceIdiom == .phone)
    }

    private var bannerShown: Bool {
        profile.prefs.boolForKey(PrefsKeys.defaultBrowserBannerShown) ?? false
    }

    private var hasBeenExpanded = false
    private var currentCustomMenuHeight = 0.0
    private var menuContentHeight: CGFloat = 0
    private var navigationCloseItem: UIBarButtonItem?

    private var menuSheetPresentationController: UISheetPresentationController? {
        navigationController?.sheetPresentationController ?? sheetPresentationController
    }
    private var isBrowserDefault = false
    private var isPhoneLandscape = false

    private var isHomepage: Bool {
        guard let element = menuState.menuElements.first(where: { $0.isHomepage }) else { return false }
        return element.isHomepage
    }

    private var isExpanded: Bool {
        guard let element = menuState.menuElements.first(where: { $0.isExpanded ?? false }),
              let isExpanded = element.isExpanded else { return false }
        return isExpanded
    }

    // Used to save the last screen orientation
    private var lastOrientation: UIDeviceOrientation

    // MARK: - Initializers
    init(
        windowUUID: WindowUUID,
        profile: Profile,
        notificationCenter: NotificationProtocol = NotificationCenter.default,
        themeManager: ThemeManager = AppContainer.shared.resolve(),
        logger: Logger = DefaultLogger.shared,
        mainMenuHelper: MainMenuInterface = MainMenuHelper(),
        userPreferences: UserFeaturePreferring = AppContainer.shared.resolve()
    ) {
        self.windowUUID = windowUUID
        self.profile = profile
        self.notificationCenter = notificationCenter
        self.themeManager = themeManager
        self.logger = logger
        self.mainMenuHelper = mainMenuHelper
        self.userPreferences = userPreferences
        self.menuState = MainMenuState(windowUUID: windowUUID)
        self.lastOrientation = UIDevice.current.orientation
        super.init(nibName: nil, bundle: nil)

        viewProvider = ContextualHintViewProvider(forHintType: .mainMenu,
                                                  with: profile)
        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: [UIContentSizeCategory.didChangeNotification,
                        UIAccessibility.reduceTransparencyStatusDidChangeNotification]
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View lifecycle & setup
    override func viewDidLoad() {
        super.viewDidLoad()
        (navigationController?.presentationController ?? presentationController)?.delegate = self
        menuSheetPresentationController?.delegate = self
        setupNavigationCloseButton()

        subscribeToRedux()

        setupView()
        setupMenuOrientation()

        setupTableView()

        listenForThemeChanges(withNotificationCenter: notificationCenter)
        applyTheme()

        store.dispatch(
            MainMenuAction(
                windowUUID: windowUUID,
                actionType: MainMenuActionType.viewDidLoad
            )
        )

        menuContent.siteProtectionHeader.closeButtonCallback = { [weak self] in
            self?.dispatchCloseMenuAction()
        }

        menuContent.onCalculatedHeight = { [weak self] height in
            guard let self, menuContentHeight != height else { return }
            menuContentHeight = height
            view.setNeedsLayout()
        }

        menuContent.bannerButtonCallback = { [weak self] in
            self?.dispatchDefaultBrowserAction()
        }

        menuContent.closeBannerButtonCallback = { [weak self] in
            self?.profile.prefs.setBool(true, forKey: PrefsKeys.defaultBrowserBannerShown)
        }

        menuContent.siteProtectionHeader.siteProtectionsButtonCallback = { [weak self] in
            self?.dispatchSiteProtectionAction()
        }

        menuContent.siteProtectionHeader.adBlockerButtonCallback = { [weak self] in
            self?.dispatchAdBlockerAction()
        }

        menuContent.siteProtectionHeader.vpnButtonCallback = { [weak self] in
            self?.dispatchVPNAction()
        }

        menuContent.closeButtonCallback = { [weak self] in
            self?.dispatchCloseMenuAction()
        }

        setupAccessibilityIdentifiers()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyTheme()

        // An extra reload for menu content is necessary only on iOS 15
        if #unavailable(iOS 16) {
            reloadTableView(with: menuState.menuElements)
        }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        updateCloseButtonPlacement()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateMenuDetent()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        view.setNeedsLayout()
    }

    private func updateMenuDetent() {
        guard #available(iOS 16.0, *), menuContentHeight > 0,
              let sheet = menuSheetPresentationController else { return }
        let height = menuContentHeight + view.safeAreaInsets.top
        guard abs(height - currentCustomMenuHeight) > UX.menuHeightTolerance else { return }
        currentCustomMenuHeight = height
        let customDetent = UISheetPresentationController.Detent.custom { context in
            min(height, context.maximumDetentValue)
        }
        // Keep the initial presentation animation; animate subsequent content or bar-size changes.
        let shouldAnimate = sheet.detents.contains { $0.identifier != .medium && $0.identifier != .large }
        if shouldAnimate {
            sheet.animateChanges { sheet.detents = [customDetent] }
        } else {
            sheet.detents = [customDetent]
        }
    }

    private func setupNavigationCloseButton() {
        guard navigationController != nil else { return }
        let closeItem = UIBarButtonItem(barButtonSystemItem: .close,
                                        target: self,
                                        action: #selector(dispatchCloseMenuAction))
        closeItem.accessibilityIdentifier = AccessibilityIdentifiers.MainMenu.HeaderView.closeButton
        closeItem.accessibilityLabel = .MainMenu.AccessibilityLabels.CloseButton
        closeItem.accessibilityTraits = .button
        navigationCloseItem = closeItem
    }

    private func updateCloseButtonPlacement() {
        guard let navigationController else { return }
        let usesVerticalBar: Bool = {
            #if compiler(>=6.4)
            if #available(iOS 27.1, *) {
                switch traitCollection.verticalBarEdge {
                case .leading, .trailing:
                    return true
                default:
                    break
                }
            }
            #endif
            return false
        }()
        let closeItem = usesVerticalBar ? navigationCloseItem : nil
        if navigationItem.leftBarButtonItem !== closeItem {
            navigationItem.leftBarButtonItem = closeItem
        }
        menuContent.siteProtectionHeader.setCloseButtonHidden(usesVerticalBar)
        if navigationController.isNavigationBarHidden == usesVerticalBar {
            navigationController.setNavigationBarHidden(!usesVerticalBar, animated: false)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if E03MenuProbe.enabled {
            E03MenuProbe.record("menu-appeared")
            E03MenuProbe.reload = { [weak self] swap in
                guard let self, self.view.window != nil else { return false }
                E03MenuProbe.record("injected-reload-begin", fields: ["swap": swap])
                let data = self.menuState.menuElements.map { section in
                    guard swap, section.isHorizontalTabsSection, section.options.count >= 2 else { return section }
                    var options = section.options
                    options.swapAt(0, 1)
                    return MenuSection(isHorizontalTabsSection: section.isHorizontalTabsSection,
                                       groupA11yLabel: section.groupA11yLabel,
                                       isExpanded: section.isExpanded,
                                       isHomepage: section.isHomepage, options: options)
                }
                self.reloadTableView(with: data)
                // Explicitly force the controlled replacement to finish before the command returns.
                self.view.layoutIfNeeded()
                E03MenuProbe.captureViews(in: self.view)
                E03MenuProbe.record("injected-reload-end", fields: ["swap": swap])
                return true
            }
        }
        updateModalA11y()

        if shouldDisplayHintView() {
            setupHintView()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        hintView.removeFromSuperview()
    }

    deinit {
        // TODO: FXIOS-13097 This is a work around until we can leverage isolated deinits
        guard Thread.isMainThread else {
            logger.log(
                "MainMenuViewController was not deallocated on the main thread. Redux was not cleaned up.",
                level: .fatal,
                category: .lifecycle
            )
            assertionFailure("The view controller was not deallocated on the main thread. Redux was not cleaned up.")
            return
        }

        MainActor.assumeIsolated {
            unsubscribeFromRedux()
        }
    }

    private func updateBlur() {
        let shouldShowBlur = !mainMenuHelper.isReduceTransparencyEnabled

        if shouldShowBlur {
            if #unavailable(iOS 26.0) {
                view.addBlurEffectWithClearBackgroundAndClipping(using: .regular)
            }
        } else {
            view.removeVisualEffectView()
        }

        applyTheme()
    }

    // MARK: Notifications
    func handleNotifications(_ notification: Notification) {
        switch notification.name {
        case UIContentSizeCategory.didChangeNotification:
            ensureMainThread {
                self.adjustLayout()
            }
        case UIAccessibility.reduceTransparencyStatusDidChangeNotification:
            ensureMainThread {
                self.updateBlur()
            }
        default: break
        }
    }

    // MARK: View Transitions
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        adjustLayout()
        store.dispatch(
            MainMenuAction(
                windowUUID: self.windowUUID,
                actionType: MainMenuActionType.updateMenuAppearance
            )
        )
        setupMenuOrientation()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            // We should dismiss CFR when device is rotating
            if UIDevice.current.orientation != self?.lastOrientation {
                self?.lastOrientation = UIDevice.current.orientation
                self?.adjustLayout(isDeviceRotating: true)
            } else {
                self?.adjustLayout()
            }
        }, completion: nil)
        store.dispatch(
            MainMenuAction(
                windowUUID: windowUUID,
                actionType: MainMenuActionType.viewWillTransition
            )
        )
    }

    // MARK: - UI setup
    private func setupTableView() {
        reloadTableView(with: menuState.menuElements)
    }

    private func setupView() {
        if #unavailable(iOS 26.0) {
            view.addBlurEffectWithClearBackgroundAndClipping(using: .regular)
        }
        view.addSubview(menuContent)

        NSLayoutConstraint.activate([
            menuContent.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            menuContent.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            menuContent.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            menuContent.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])

        menuContent.setupDetails(
            title: String(format: .MainMenu.HeaderBanner.Title, AppName.shortName.rawValue),
            subtitle: .MainMenu.HeaderBanner.Subtitle,
            image: UIImage(named: ImageIdentifiers.foxDefaultBrowser),
            isBrowserDefault: isBrowserDefault,
            bannerShown: bannerShown
        )
    }

    private func setupMenuOrientation() {
        menuContent.setupMenuMenuOrientation(isPhoneLandscape: isPhoneLandscape)
    }

    private func setupHintView() {
        guard let viewProvider else { return }
        var viewModel = ContextualHintViewModel(
            actionButtonTitle: viewProvider.getCopyFor(.action),
            title: viewProvider.getCopyFor(.title),
            description: viewProvider.getCopyFor(.description),
            arrowDirection: .unknown,
            closeButtonA11yLabel: .ContextualHints.ContextualHintsCloseAccessibility,
            actionButtonA11yId: AccessibilityIdentifiers.ContextualHints.actionButton
        )
        viewModel.closeButtonAction = { [weak self] _ in
            self?.hintView.removeFromSuperview()
        }
        hintView.configure(viewModel: viewModel)
        viewProvider.markContextualHintPresented()
        hintView.applyTheme(theme: themeManager.getCurrentTheme(for: windowUUID))
        if isPad {
            view.addSubview(hintView)
            NSLayoutConstraint.activate([
                hintView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor,
                                                  constant: UX.hintViewMargin * 4),
                hintView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor,
                                                   constant: -UX.hintViewMargin * 4)
            ])
            hintView.topAnchor.constraint(equalTo: menuContent.topAnchor,
                                          constant: UX.hintViewMargin).isActive = true
        } else if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let window = windowScene.windows.first {
            window.addSubview(hintView)

            let contentHeight =  UX.hintViewHeight + menuContent.frame.height + UX.hintViewMargin
            let safeHeight = window.bounds.height - UX.topMarginCFR
            if safeHeight < contentHeight {
                hintView.topAnchor.constraint(equalTo: menuContent.topAnchor,
                                              constant: UX.hintViewMargin).isActive = true
            } else {
                hintView.bottomAnchor.constraint(equalTo: menuContent.topAnchor,
                                                 constant: -UX.hintViewMargin).isActive = true
            }
            NSLayoutConstraint.activate([
                hintView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor,
                                                  constant: UX.hintViewMargin),
                hintView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor,
                                                   constant: -UX.hintViewMargin)
            ])
        }
        hintViewHeightConstraint = hintView.heightAnchor.constraint(equalToConstant: UX.hintViewHeight)
        hintViewHeightConstraint?.isActive = true
        hintView.layer.cornerRadius = UX.hintViewCornerRadius
        hintView.layer.masksToBounds = true
        adjustLayout()
    }

    // MARK: - Redux
    func subscribeToRedux() {
        store.dispatch(
            ComponentAction(
                windowUUID: windowUUID,
                actionType: ComponentActionType.addComponent,
                component: .mainMenu
            )
        )
        let uuid = windowUUID
        store.subscribe(self, transform: {
            return $0.select({ appState in
                return MainMenuState(appState: appState, uuid: uuid)
            })
        })
    }

    func unsubscribeFromRedux() {
        store.dispatch(
            ComponentAction(
                windowUUID: windowUUID,
                actionType: ComponentActionType.removeComponent,
                component: .mainMenu
            )
        )
    }

    func newState(state: MainMenuState) {
        E03MenuProbe.record("menu-new-state", fields: ["changed": menuState != state,
                                                      "navigating": state.navigationDestination != nil,
                                                      "dismissing": state.shouldDismiss])
        menuState = state

        isBrowserDefault = menuState.isBrowserDefault
        menuContent.updateDefaultBrowserStatus(to: isBrowserDefault)
        isPhoneLandscape = menuState.isPhoneLandscape

        if let siteProtectionsData = menuState.siteProtectionsData {
            updateSiteProtectionsHeaderWith(siteProtectionsData: siteProtectionsData)
        }

        if let navigationDestination = menuState.navigationDestination {
            coordinator?.navigateTo(navigationDestination, animated: true)
            return
        }

        if menuState.shouldDismiss {
            coordinator?.dismissMenuModal(animated: true)
            return
        }

        changeDetentIfNecessary()
        removeHintViewIfNecessary()
        reloadTableView(with: menuState.menuElements)

        if menuState.moreCellTapped {
            let expandedHint = String.MainMenu.ToolsSection.AccessibilityLabels.ExpandedHint
            menuContent.announceAccessibility(expandedHint: expandedHint)
        }
    }

    @objc private func dispatchCloseMenuAction() {
        store.dispatch(
            MainMenuAction(
                windowUUID: self.windowUUID,
                actionType: MainMenuActionType.tapCloseMenu,
                currentTabInfo: menuState.currentTabInfo
            )
        )
    }

    private func dispatchSiteProtectionAction() {
        store.dispatch(
            MainMenuAction(
                windowUUID: self.windowUUID,
                actionType: MainMenuActionType.tapNavigateToDestination,
                navigationDestination: MenuNavigationDestination(.siteProtections),
                currentTabInfo: menuState.currentTabInfo
            )
        )
    }

    private func dispatchAdBlockerAction() {
        store.dispatch(
            MainMenuAction(
                windowUUID: self.windowUUID,
                actionType: MainMenuActionType.tapNavigateToDestination,
                navigationDestination: MenuNavigationDestination(.adBlocker),
                currentTabInfo: menuState.currentTabInfo
            )
        )
    }

    private func dispatchVPNAction() {
        store.dispatch(
            MainMenuAction(
                windowUUID: self.windowUUID,
                actionType: MainMenuActionType.tapNavigateToDestination,
                navigationDestination: MenuNavigationDestination(.vpn),
                currentTabInfo: menuState.currentTabInfo
            )
        )
    }

    private func dispatchDefaultBrowserAction() {
        store.dispatch(
            MainMenuAction(
                windowUUID: self.windowUUID,
                actionType: MainMenuActionType.tapNavigateToDestination,
                navigationDestination: MenuNavigationDestination(.defaultBrowser),
                currentTabInfo: menuState.currentTabInfo
            )
        )
    }

    // MARK: - UX related
    func applyTheme() {
        let theme = themeManager.getCurrentTheme(for: windowUUID)
        let menuBackground = theme.isNova ? theme.colors.layer1 : theme.colors.layerSurfaceLow
        let shouldUseNovaAlpha = theme.isNova && !mainMenuHelper.isReduceTransparencyEnabled
        let alpha = shouldUseNovaAlpha ? UX.novaBackgroundAlpha : mainMenuHelper.backgroundAlpha()
        view.backgroundColor = menuBackground.withAlphaComponent(alpha)
        navigationCloseItem?.tintColor = theme.colors.iconPrimary
        menuContent.applyTheme(theme: theme)
    }

    private func updateSiteProtectionsHeaderWith(siteProtectionsData: SiteProtectionsData) {
        let state = String.MainMenu.SiteProtection.Protections
        var stateImage = StandardImageIdentifiers.Small.shieldCheckmarkFill
        var shouldUseRenderMode = false
        var isProtectionsOn = false

        switch siteProtectionsData.state {
        case .notSecure:
            stateImage = StandardImageIdentifiers.Small.shieldSlashFillMulticolor
        case .on:
            shouldUseRenderMode = true
            isProtectionsOn = true
        case .off:
            stateImage = StandardImageIdentifiers.Small.shieldSlashFillMulticolor
        }

        let currentTheme = themeManager.getCurrentTheme(for: windowUUID)
        if currentTheme.isNova {
            stateImage = isProtectionsOn
                ? StandardImageIdentifiers.Small.shieldCheckmarkFillGradient
                : StandardImageIdentifiers.Small.shieldSlashFillMulticolor
            shouldUseRenderMode = false
        }

        let protectionsTintColor = isProtectionsOn
            ? currentTheme.colors.iconAccentGreen
            : currentTheme.colors.iconAccentYellow

        let adBlocker: MenuSiteBadgeData? = {
            guard featureFlagsProvider.isEnabled(.adBlocker),
                  featureFlagsProvider.isEnabled(.adBlockerBadge) else { return nil }
            let isAdBlockerOn = profile.prefs.boolForKey(PrefsKeys.BlockAds) ?? false
            let adBlockerImage = isAdBlockerOn
                ? StandardImageIdentifiers.Medium.adBlockerCheckmark
                : StandardImageIdentifiers.Medium.adBlockerCross
            let adBlockerTintColor = isAdBlockerOn
                ? currentTheme.colors.iconAccentGreen
                : currentTheme.colors.iconAccentYellow
            return MenuSiteBadgeData(title: String.MainMenu.SiteProtection.AdBlocker,
                                     image: adBlockerImage,
                                     shouldUseRenderMode: true,
                                     iconTintColor: adBlockerTintColor)
        }()

        let vpn: MenuSiteBadgeData? = {
            // VPN backend is only possible on iOS 17 and later
            guard #available(iOS 17.0, *), featureFlagsProvider.isEnabled(.vpnFeature) else { return nil }
            let isVPNOn = userPreferences.getPreferenceFor(.vpnFeature)
            return MenuSiteBadgeData(title: String.MainMenu.SiteProtection.VPN,
                                     image: StandardImageIdentifiers.Large.globe,
                                     shouldUseRenderMode: true,
                                     iconTintColor: isVPNOn ? currentTheme.colors.iconAccentViolet : nil)
        }()

        menuContent.siteProtectionHeader.setupDetails(
            title: siteProtectionsData.title,
            subtitle: siteProtectionsData.subtitle,
            image: siteProtectionsData.image,
            state: state,
            stateImage: stateImage,
            shouldUseRenderMode: shouldUseRenderMode,
            stateIconTintColor: protectionsTintColor,
            stateTextColor: currentTheme.isNova ? currentTheme.colors.textPrimary : nil,
            stateChevronTintColor: currentTheme.isNova ? currentTheme.colors.iconPrimary : nil,
            adBlocker: adBlocker,
            vpn: vpn)
    }

    // MARK: - A11y
    // In iOS 15 modals with a large detent read content underneath the modal
    // in voice over. To prevent this we manually turn this off.
    private func updateModalA11y() {
        var currentDetent: UISheetPresentationController.Detent.Identifier? = getCurrentDetent(
            for: menuSheetPresentationController
        )

        if currentDetent == nil,
           let sheetPresentationController = menuSheetPresentationController,
           let firstDetent = sheetPresentationController.detents.first {
            if firstDetent == .medium() {
                currentDetent = .medium
            } else if firstDetent == .large() {
                currentDetent = .large
            }
        }

        let accessibilityContainer = navigationController?.view ?? view
        accessibilityContainer?.accessibilityViewIsModal = currentDetent == .large
    }

    private func getCurrentDetent(
        for presentedController: UIPresentationController?
    ) -> UISheetPresentationController.Detent.Identifier? {
        guard let sheetController = presentedController as? UISheetPresentationController else { return nil }
        return sheetController.selectedDetentIdentifier
    }

    private func setupAccessibilityIdentifiers() {
        menuContent.setupAccessibilityIdentifiers(
            menuA11yId: AccessibilityIdentifiers.MainMenu.mainMenu,
            menuA11yLabel: .MainMenu.TabsSection.AccessibilityLabels.MainMenu,
            closeButtonA11yLabel: .MainMenu.AccessibilityLabels.CloseButton,
            closeButtonA11yIdentifier: AccessibilityIdentifiers.MainMenu.HeaderView.closeButton,
            siteProtectionHeaderIdentifier: AccessibilityIdentifiers.MainMenu.SiteProtectionsHeaderView.header,
            headerBannerCloseButtonA11yIdentifier: AccessibilityIdentifiers.MainMenu.HeaderBanner.closeButton,
            headerBannerCloseButtonA11yLabel: .MainMenu.AccessibilityLabels.DismissBanner)
    }

    private func adjustLayout(isDeviceRotating: Bool = false) {
        if isDeviceRotating {
            hintView.removeFromSuperview()
        } else {
            if let screenHeight = view.window?.windowScene?.screen.bounds.height {
                let maxHeight: CGFloat = if isPad {
                    view.frame.height / 2
                } else {
                    screenHeight - view.frame.height - UX.hintViewMargin * 4
                }
                let height = min(UIFontMetrics.default.scaledValue(for: UX.hintViewHeight), maxHeight)
                let contentSizeCategory = UIApplication.shared.preferredContentSizeCategory
                hintViewHeightConstraint?.constant =
                contentSizeCategory.isAccessibilityCategory ? height : UX.hintViewHeight
            }
        }
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    private func shouldDisplayHintView() -> Bool {
        guard let viewProvider, !isHomepage else { return false }

        // Don't display CFR in landscape mode for iPhones
        if UIDevice.current.isIphoneLandscape {
            return false
        }

        // Don't display CFR for fresh installs
        if InstallType.get() == .fresh {
            viewProvider.markContextualHintPresented()
            return false
        }

        return viewProvider.shouldPresentContextualHint()
    }

    private func changeDetentIfNecessary() {
        // For iOS 16 or above we are using custom detents
        if #unavailable(iOS 16) {
            if isExpanded {
                if let sheet = self.menuSheetPresentationController, !hasBeenExpanded {
                    sheet.selectedDetentIdentifier = .large
                    hasBeenExpanded = true
                }
            }
        }
    }

    private func removeHintViewIfNecessary() {
        if isExpanded { hintView.removeFromSuperview() }
    }

    // MARK: - UIAdaptivePresentationControllerDelegate
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        store.dispatch(
            MainMenuAction(
                windowUUID: self.windowUUID,
                actionType: MainMenuActionType.menuDismissed,
                currentTabInfo: menuState.currentTabInfo
            )
        )
        coordinator?.removeCoordinatorFromParent()
    }

    // MARK: - UISheetPresentationControllerDelegate
    func sheetPresentationControllerDidChangeSelectedDetentIdentifier(
        _ sheetPresentationController: UISheetPresentationController
    ) {
        hintView.removeFromSuperview()
        updateModalA11y()
    }

    // MARK: - MenuTableViewDelegate
    func reloadTableView(with data: [MenuSection]) {
        E03MenuProbe.record("menu-reload-begin")
        menuContent.reloadDataView(with: data)
        E03MenuProbe.record("menu-reload-returned")
    }
}
