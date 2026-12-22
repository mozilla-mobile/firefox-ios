// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import Redux
import SwiftUI
import Shared

protocol SettingsCoordinatorDelegate: AnyObject {
    @MainActor
    func openURLinNewTab(_ url: URL)

    @MainActor
    func openDebugTestTabs(count: Int)

    @MainActor
    func didFinishSettings(from coordinator: SettingsCoordinator)
}

final class SettingsCoordinator: BaseCoordinator,
                                 SettingsDelegate,
                                 SettingsFlowDelegate,
                                 GeneralSettingsDelegate,
                                 PrivacySettingsDelegate,
                                 PasswordManagerCoordinatorDelegate,
                                 AccountSettingsDelegate,
                                 AboutSettingsDelegate,
                                 ParentCoordinatorDelegate,
                                 QRCodeNavigationHandler,
                                 BrowsingSettingsDelegate,
                                 AppearanceSettingsDelegate,
                                 WallpaperSettingsDelegate,
                                 TranslationPickerSettingsDelegate,
                                 FeatureFlaggable {
    var settingsViewController: AppSettingsScreen?
    private let wallpaperManager: WallpaperManagerInterface
    private let profile: Profile
    private let tabManager: TabManager
    private let themeManager: ThemeManager
    private let relayController: RelayControllerProtocol
    private let gleanUsageReportingMetricsService: GleanUsageReportingMetricsService
    weak var parentCoordinator: SettingsCoordinatorDelegate?
    private var windowUUID: WindowUUID { return tabManager.windowUUID }
    private let settingsTelemetry: SettingsTelemetry
    private let browserDataImportTelemetry: BrowserDataImportTelemetry

    init(
        router: Router,
        wallpaperManager: WallpaperManagerInterface = WallpaperManager(),
        profile: Profile = AppContainer.shared.resolve(),
        tabManager: TabManager,
        themeManager: ThemeManager = AppContainer.shared.resolve(),
        relayController: RelayControllerProtocol,
        gleanUsageReportingMetricsService: GleanUsageReportingMetricsService = AppContainer.shared.resolve(),
        gleanWrapper: GleanWrapper = DefaultGleanWrapper()
    ) {
        self.wallpaperManager = wallpaperManager
        self.profile = profile
        self.tabManager = tabManager
        self.themeManager = themeManager
        self.gleanUsageReportingMetricsService = gleanUsageReportingMetricsService
        self.settingsTelemetry = SettingsTelemetry(gleanWrapper: gleanWrapper)
        self.browserDataImportTelemetry = BrowserDataImportTelemetry(gleanWrapper: gleanWrapper)
        self.relayController = relayController
        super.init(router: router)

        // It's important we initialize AppSettingsTableViewController with a settingsDelegate and parentCoordinator
        let settingsViewController = AppSettingsTableViewController(
            with: profile,
            and: tabManager,
            settingsDelegate: self,
            parentCoordinator: self,
            gleanUsageReportingMetricsService: gleanUsageReportingMetricsService
        )
        self.settingsViewController = settingsViewController
        router.setRootViewController(settingsViewController)
    }

    func start(with settingsSection: Route.SettingsSection, shouldResetNavigationStack: Bool = false) {
        // We might already know the sub-settings page we want to show, but in some case we don't and
        // the flow decision needs to be figured out by the view controller
        if let viewController = getSettingsViewController(settingsSection: settingsSection) {
            // FIXME: FXIOS-15967 We should pop to the root of the settings screen before pushing new screens from deeplinks,
            // which might push a view controller to the wrong sub-settings nav hierarchy.
            if isAlreadyOnTop(viewController) { return }
            // If Settings is already showing a subpage, reset to root before opening the routed destination.
            if shouldResetNavigationStack,
               let root = router.rootViewController,
               router.navigationController.viewControllers.count > 1 {
                router.navigationController.setViewControllers([root, viewController], animated: false)
            } else {
                router.push(viewController)
            }
        } else {
            if shouldResetNavigationStack, let root = router.rootViewController {
                router.popToViewController(root, reason: .deeplink, animated: false)
            }
            assert(settingsViewController != nil)
            settingsViewController?.handle(route: settingsSection)
        }
    }

    private func isAlreadyOnTop(_ vc: UIViewController) -> Bool {
        guard let top = router.navigationController.topViewController else { return false }
        return type(of: top) == type(of: vc)
    }

    override func canHandle(route: Route) -> Bool {
        switch route {
        case .settings:
            return true
        default:
            return false
        }
    }

    override func handle(route: Route) {
        switch route {
        case let .settings(section):
            start(with: section, shouldResetNavigationStack: true)
        default:
            break
        }
    }

    // swiftlint:disable:next function_body_length
    private func getSettingsViewController(settingsSection section: Route.SettingsSection) -> UIViewController? {
        switch section {
        case .appIcon:
            let viewController = UIHostingController(
                rootView: AppIconSelectionView(
                    windowUUID: windowUUID
                )
            )
            viewController.title = .Settings.AppIconSelection.ScreenTitle
            return viewController
        case .addresses:
            let viewModel = AddressAutofillSettingsViewModel(
                profile: profile,
                windowUUID: windowUUID
            )
            return AddressAutofillSettingsViewController(
                addressAutofillViewModel: viewModel,
                windowUUID: windowUUID
            )
        case .newTab:
            let viewController = NewTabContentSettingsViewController(prefs: profile.prefs,
                                                                     windowUUID: windowUUID)
            viewController.profile = profile
            return viewController

        case .homePage:
            let viewController = HomePageSettingViewController(prefs: profile.prefs,
                                                               settingsDelegate: self,
                                                               tabManager: tabManager)
            viewController.profile = profile
            return viewController

        case .mailto:
            return OpenWithSettingsViewController(prefs: profile.prefs, windowUUID: windowUUID)

        case .search:
            return SearchSettingsTableViewController(
                profile: profile,
                windowUUID: windowUUID
            )

        case .clearPrivateData:
            return makeClearPrivateDataViewController()

        case .fxa:
            let fxaParams = FxALaunchParams(entrypoint: .fxaDeepLinkSetting, query: [:])
            let viewController = FirefoxAccountSignInViewController.getSignInOrFxASettingsVC(
                fxaParams,
                flowType: .emailLoginFlow,
                referringPage: .settings,
                profile: profile,
                windowUUID: windowUUID
            )
            (viewController as? FirefoxAccountSignInViewController)?.qrCodeNavigationHandler = self
            return viewController

        case .theme:
            let appearanceView = AppearanceSettingsView(
                windowUUID: windowUUID,
                delegate: self,
                isWallpaperSectionEnabled: wallpaperManager.canSettingsBeShown
            )
            return UIHostingController(rootView: appearanceView)

        case .wallpaper:
            if wallpaperManager.canSettingsBeShown {
                let viewModel = WallpaperSettingsViewModel(
                    wallpaperManager: wallpaperManager,
                    tabManager: tabManager,
                    theme: themeManager.resolveTheme(for: windowUUID, privateOverride: false),
                    windowUUID: windowUUID
                )
                let wallpaperVC = WallpaperSettingsViewController(viewModel: viewModel, windowUUID: windowUUID)
                wallpaperVC.settingsDelegate = self
                wallpaperVC.wallpaperSettingsDelegate = self
                return wallpaperVC
            } else {
                return nil
            }

        case .contentBlocker:
            let contentBlockerVC = ContentBlockerSettingViewController(windowUUID: windowUUID,
                                                                       prefs: profile.prefs,
                                                                       isShownFromSettings: false)
            contentBlockerVC.settingsDelegate = self
            contentBlockerVC.profile = profile
            contentBlockerVC.tabManager = tabManager
            return contentBlockerVC

        case .browser:
            let viewController = BrowsingSettingsViewController(profile: profile, windowUUID: windowUUID)
            viewController.parentCoordinator = self
            return viewController

        case .toolbar:
            // Toolbar position cannot be changed on iPad
            guard UIDeviceDetails.userInterfaceIdiom != .pad else { return nil }
            let viewModel = SearchBarSettingsViewModel(prefs: profile.prefs)
            return UIHostingController(
                rootView: AddressBarSettingsView(
                    windowUUID: windowUUID,
                    viewModel: viewModel,
                    prefs: profile.prefs
                )
            )

        case .topSites:
            let viewController = TopSitesSettingsViewController(windowUUID: windowUUID)
            viewController.profile = profile
            return viewController

        case .creditCard, .password:
            return nil // Needs authentication, decision handled by VC

        case .translation: return translationSettingsViewController()
        case .vpn:
            guard #available(iOS 17.0, *), featureFlagsProvider.isEnabled(.vpnFeature) else {
                return nil
            }
            return VPNSettingsViewController(windowUUID: windowUUID)
        case .general, .rateApp:
            return nil // Return nil since we're already at the general page
        }
    }

    // MARK: - SettingsDelegate
    func settingsOpenURLInNewTab(_ url: URL) {
        parentCoordinator?.openURLinNewTab(url)
    }

    func didFinish() {
        parentCoordinator?.didFinishSettings(from: self)
    }

    // MARK: - SettingsFlowDelegate
    func showDevicePassCode() {
        let passcodeViewController = DevicePasscodeRequiredViewController(windowUUID: windowUUID)
        passcodeViewController.profile = profile
        router.push(passcodeViewController)
    }

    func showCreditCardSettings() {
        let viewModel = CreditCardSettingsViewModel(profile: profile, windowUUID: windowUUID)
        let creditCardViewController = CreditCardSettingsViewController(creditCardViewModel: viewModel)
        router.push(creditCardViewController)
    }

    func showDebugSettings() {
        let debugViewController = DebugSettingsTableViewController(
            profile: profile,
            tabManager: tabManager,
            parentCoordinator: self
        )
        router.push(debugViewController)
    }

    func showExperiments() {
        let experimentsViewController = ExperimentsViewController()
        router.push(experimentsViewController)
    }

    func showFirefoxSuggest() {
        let firefoxSuggestViewController = FirefoxSuggestSettingsViewController(profile: profile, windowUUID: windowUUID)
        router.push(firefoxSuggestViewController)
    }

    func openDebugTestTabs(count: Int) {
        parentCoordinator?.openDebugTestTabs(count: count)
    }

    func showDebugFeatureFlags() {
        let featureFlagsViewController = FeatureFlagsDebugViewController(profile: profile, windowUUID: windowUUID)
        router.push(featureFlagsViewController)
    }

    func showPasswordManager(shouldShowOnboarding: Bool) {
        let passwordCoordinator = PasswordManagerCoordinator(
            router: router,
            profile: profile,
            windowUUID: windowUUID
        )
        add(child: passwordCoordinator)
        passwordCoordinator.parentCoordinator = self
        passwordCoordinator.start(with: shouldShowOnboarding)
    }

    func showQRCode(delegate: QRCodeViewControllerDelegate, rootNavigationController: UINavigationController?) {
        var coordinator: QRCodeCoordinator
        if let qrCodeCoordinator = childCoordinators.first(where: { $0 is QRCodeCoordinator }) as? QRCodeCoordinator {
            coordinator = qrCodeCoordinator
        } else {
            if rootNavigationController != nil {
                coordinator = QRCodeCoordinator(
                    parentCoordinator: self,
                    router: DefaultRouter(navigationController: rootNavigationController!)
                )
            } else {
                coordinator = QRCodeCoordinator(
                    parentCoordinator: self,
                    router: router
                )
            }
            add(child: coordinator)
        }
        coordinator.showQRCode(delegate: delegate)
    }

    func didFinishShowingSettings() {
        didFinish()
    }

    // MARK: PrivacySettingsDelegate

    func pressedAutoFillsPasswords() {
        let viewController = AutoFillPasswordSettingsViewController(profile: profile,
                                                                    relayController: relayController,
                                                                    windowUUID: windowUUID)
        viewController.parentCoordinator = self
        router.push(viewController)
    }

    func pressedAddressAutofill() {
        let viewModel = AddressAutofillSettingsViewModel(
            profile: profile,
            windowUUID: windowUUID
        )
        let viewController = AddressAutofillSettingsViewController(
            addressAutofillViewModel: viewModel,
            windowUUID: windowUUID
        )
        router.push(viewController)
        TelemetryWrapper.recordEvent(
            category: .action,
            method: .tap,
            object: .addressAutofillSettings
        )
    }

    func pressedCreditCard() {
        settingsViewController?.handle(route: .creditCard)
    }

    func pressedRelayMask() {
        let viewController = RelayMaskSettingsViewController(profile: profile,
                                                             windowUUID: windowUUID,
                                                             tabManager: tabManager,
                                                             relayController: relayController)
        router.push(viewController)
    }

    func pressedClearPrivateData() {
        router.push(makeClearPrivateDataViewController())
    }

    private func makeClearPrivateDataViewController() -> ClearPrivateDataTableViewController {
        let viewController = ClearPrivateDataTableViewController(profile: profile, tabManager: tabManager)
        viewController.browserDataTransferActions[.import] = { [weak self, weak viewController] in
            self?.browserDataImportTelemetry.importButtonTapped()
            guard #available(iOS 26.4, *),
                  let windowScene = viewController?.view.window?.windowScene,
                  let sceneDelegate = windowScene.delegate as? SceneDelegate else { return }
            sceneDelegate.browserDataTransferActivityHandler.importHandler(for: windowScene).startImport()
        }
        return viewController
    }

    func pressedVPN() {
        guard #available(iOS 17.0, *) else { return }
        let viewController = VPNSettingsViewController(windowUUID: windowUUID)
        router.push(viewController)
        settingsTelemetry.optionSelected(option: .VPN)
    }

    func pressedContentBlocker() {
        let viewController = ContentBlockerSettingViewController(windowUUID: windowUUID, prefs: profile.prefs)
        viewController.settingsDelegate = self
        viewController.profile = profile
        viewController.tabManager = tabManager
        router.push(viewController)
    }

    func pressedPasswords() {
        settingsViewController?.handle(route: .password)
    }

    func pressedNotifications() {
        let viewController = NotificationsSettingsViewController(prefs: profile.prefs,
                                                                 hasAccount: profile.hasAccount(),
                                                                 windowUUID: windowUUID)
        router.push(viewController)
    }

    func askedToOpen(url: URL?, withTitle title: NSAttributedString?) {
        guard let url = url else { return }
        let viewController = SettingsContentViewController(
            windowUUID: windowUUID,
            shouldUsePrivateOverride: true,
            shouldBeInPrivateTheme: false
        )
        viewController.settingsTitle = title
        viewController.url = url
        router.push(viewController)
    }

    // MARK: GeneralSettingsDelegate
    func pressedAIControls() {
        let model = AIControlsModel(prefs: profile.prefs, windowUUID: windowUUID)

        let viewController = UIHostingController(
            rootView: AIControlsSettingsView(
                aiControlsModel: model
            )
        )
        viewController.title = .Settings.AIControls.Title
        router.push(viewController)
    }

    func pressedCustomizeAppIcon() {
        settingsTelemetry.optionSelected(option: .AppIconSelection)

        let viewController = UIHostingController(
            rootView: AppIconSelectionView(
                windowUUID: windowUUID
            )
        )
        viewController.title = .Settings.AppIconSelection.ScreenTitle
        router.push(viewController)
    }

    func pressedHome() {
        let viewController = HomePageSettingViewController(prefs: profile.prefs,
                                                           settingsDelegate: self,
                                                           tabManager: tabManager)
        viewController.profile = profile
        router.push(viewController)
    }

    func pressedNewTab() {
        let viewController = NewTabContentSettingsViewController(prefs: profile.prefs, windowUUID: windowUUID)
        viewController.profile = profile
        router.push(viewController)
    }

    func pressedSearchEngine() {
        let viewController = SearchSettingsTableViewController(
            profile: profile,
            windowUUID: windowUUID
        )
        router.push(viewController)
    }

    func pressedSiri() {
        let viewController = SiriSettingsViewController(prefs: profile.prefs, windowUUID: windowUUID)
        viewController.profile = profile
        router.push(viewController)
    }

    func pressedToolbar() {
        // Toolbar position cannot be changed on iPad
        guard UIDeviceDetails.userInterfaceIdiom != .pad else { return }
        let viewModel = SearchBarSettingsViewModel(prefs: profile.prefs)
        let viewController = UIHostingController(
            rootView: AddressBarSettingsView(
                windowUUID: windowUUID,
                viewModel: viewModel,
                prefs: profile.prefs))
        viewController.title = .Settings.AddressBar.AddressBarMenuTitle
        router.push(viewController)
    }

    func pressedTheme() {
        let appearanceView = AppearanceSettingsView(
            windowUUID: windowUUID,
            delegate: self,
            isWallpaperSectionEnabled: wallpaperManager.canSettingsBeShown
        )
        let viewController = UIHostingController(rootView: appearanceView)
        viewController.title = .SettingsAppearanceTitle
        router.push(viewController)
    }

    func pressedBrowsing() {
        let viewController = BrowsingSettingsViewController(profile: profile,
                                                            windowUUID: windowUUID)
        viewController.parentCoordinator = self
        router.push(viewController)
    }

    func pressedQuickAnswers() {
        let viewController = QuickAnswersSettingsViewController(
            prefs: profile.prefs,
            windowUUID: windowUUID
        )
        router.push(viewController)
    }

    func pressedSummarize() {
        let viewController = SummarizeSettingsViewController(
            prefs: profile.prefs,
            windowUUID: windowUUID
        )
        router.push(viewController)
    }

    func pressedTranslation() {
        router.push(translationSettingsViewController())
    }

    private func translationSettingsViewController() -> UIViewController {
        if featureFlagsProvider.isEnabled(.translationLanguagePicker) {
            let viewController = TranslationPickerSettingsViewController(windowUUID: windowUUID)
            viewController.coordinator = self
            return viewController
        } else {
            return TranslationSettingsViewController(prefs: profile.prefs, windowUUID: windowUUID)
        }
    }

    func showLanguagePicker(availableLanguages: [String]) {
        let picker = TranslationLanguagePickerViewController(
            windowUUID: windowUUID,
            languages: availableLanguages
        )
        let navigationController = UINavigationController(rootViewController: picker)
        router.present(navigationController)
    }

    // MARK: AccountSettingsDelegate

    func pressedConnectSetting() {
        let fxaParams = FxALaunchParams(entrypoint: .connectSetting, query: [:])
        let viewController = FirefoxAccountSignInViewController(profile: profile,
                                                                parentType: .settings,
                                                                deepLinkParams: fxaParams,
                                                                windowUUID: windowUUID)
        viewController.qrCodeNavigationHandler = self
        router.push(viewController)
    }

    func pressedAdvancedAccountSetting() {
        let viewController = AdvancedAccountSettingViewController(windowUUID: windowUUID)
        viewController.profile = profile
        router.push(viewController)
    }

    func pressedToShowSyncContent() {
        let viewController = SyncContentSettingsViewController(windowUUID: windowUUID)
        viewController.profile = profile
        router.push(viewController)
    }

    func pressedToShowFirefoxAccount() {
        let fxaParams = FxALaunchParams(entrypoint: .accountStatusSettingReauth, query: [:])
        let viewController = FirefoxAccountSignInViewController(profile: profile,
                                                                parentType: .settings,
                                                                deepLinkParams: fxaParams,
                                                                windowUUID: windowUUID)
        viewController.qrCodeNavigationHandler = self
        router.push(viewController)
    }

    // MARK: - BrowsingSettingsDelegate

    func pressedMailApp() {
        let viewController = OpenWithSettingsViewController(prefs: profile.prefs, windowUUID: windowUUID)
        router.push(viewController)
    }

    func pressedAutoPlay() {
        let viewController = AutoplaySettingsViewController(prefs: profile.prefs, windowUUID: windowUUID)
        router.push(viewController)
    }

    // MARK: - SupportSettingsDelegate

    func pressedOpenSupportPage(url: URL) {
        didFinish()
        settingsOpenURLInNewTab(url)
    }

    // MARK: - PasswordManagerCoordinatorDelegate

    func didFinishPasswordManager(from coordinator: PasswordManagerCoordinator) {
        didFinish()
        remove(child: coordinator)
    }

    // MARK: - AppearanceSettingsDelegate

    func pressedPageZoom() {
        let appearanceView = PageZoomSettingsView(windowUUID: windowUUID)
        let viewController = UIHostingController(rootView: appearanceView)
        viewController.title = .Settings.Appearance.PageZoom.PageZoomTitle
        router.push(viewController)
    }

    func pressedWallpaper() {
        guard wallpaperManager.canSettingsBeShown else { return }
        let viewModel = WallpaperSettingsViewModel(
            wallpaperManager: wallpaperManager,
            tabManager: tabManager,
            theme: themeManager.resolveTheme(for: windowUUID, privateOverride: false),
            windowUUID: windowUUID
        )
        let viewController = WallpaperSettingsViewController(viewModel: viewModel, windowUUID: windowUUID)
        viewController.settingsDelegate = self
        viewController.wallpaperSettingsDelegate = self
        router.push(viewController)
    }

    // MARK: - WallpaperSettingsDelegate

    func pressedAddCustomWallpaper(onLoadingFinished: @escaping @MainActor () -> Void,
                                   onWallpaperSet: @escaping @MainActor () -> Void) {
        guard featureFlagsProvider.isEnabled(.customWallpapers),
              !childCoordinators.contains(where: { $0 is CustomWallpaperCoordinator }) else { return }
        let coordinator = CustomWallpaperCoordinator(router: router,
                                                     windowUUID: windowUUID,
                                                     wallpaperManager: wallpaperManager,
                                                     parentCoordinatorDelegate: self,
                                                     onLoadingFinished: onLoadingFinished,
                                                     onWallpaperSet: onWallpaperSet)
        add(child: coordinator)
        coordinator.start()
    }

    // MARK: - AboutSettingsDelegate

    func pressedRateApp() {
        assert(settingsViewController != nil)
        settingsViewController?.handle(route: .rateApp)
    }

    func pressedLicense(url: URL, title: NSAttributedString) {
        let viewController = SettingsContentViewController(
            windowUUID: windowUUID,
            shouldUsePrivateOverride: true,
            shouldBeInPrivateTheme: false
        )
        viewController.settingsTitle = title
        viewController.url = url
        router.push(viewController)
    }

    func pressedYourRights(url: URL, title: NSAttributedString) {
        let viewController = SettingsContentViewController(
            windowUUID: windowUUID,
            shouldUsePrivateOverride: true,
            shouldBeInPrivateTheme: false
        )
        viewController.settingsTitle = title
        viewController.url = url
        router.push(viewController)
    }

    // MARK: - ParentCoordinatorDelegate

    func didFinish(from childCoordinator: Coordinator) {
        remove(child: childCoordinator)
    }
}
