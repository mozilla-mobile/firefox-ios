// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import Shared
import Sync

import class Account.RustFirefoxAccounts

final class ManageFxAccountSetting: Setting {
    private var notification: NSObjectProtocol?

    let profile: Profile?

    override var accessoryType: UITableViewCell.AccessoryType { return .disclosureIndicator }

    override var accessibilityIdentifier: String? { return "Manage" }

    init(settings: SettingsTableViewController) {
        self.profile = settings.profile

        let theme = settings.currentTheme()
        super.init(
            title: NSAttributedString(
                string: .FxAManageAccount,
                attributes: [
                    NSAttributedString.Key.foregroundColor: theme.colors.textPrimary
                ]
            )
        )

        notification = NotificationCenter.default.addObserver(
            forName: .accountLoggedOut,
            object: nil,
            queue: .main
        ) { [weak settings] _ in
            ensureMainThread {
                settings?.dismiss(animated: true, completion: nil)
            }
        }
    }

    override func onClick(_ navigationController: UINavigationController?) {
        guard let profile else { return }
        let fxaParams = FxALaunchParams(entrypoint: .manageFxASetting, query: [:])
        let viewController = FxAWebViewController(pageType: .settingsPage,
                                                  profile: profile,
                                                  dismissalStyle: .popToRootVC,
                                                  deepLinkParams: fxaParams)
        navigationController?.pushViewController(viewController, animated: true)
    }

    deinit {
        // TODO: FXIOS-13097 This is a work around until we can leverage isolated deinits
        guard Thread.isMainThread else {
            assertionFailure("ManageFxAccountSetting was not deallocated on the main thread. Observer was not removed")
            return
        }

        MainActor.assumeIsolated {
            if let notification = notification {
                NotificationCenter.default.removeObserver(notification)
            }
        }
    }
}

final class DisconnectSetting: Setting, FeatureFlaggable {
    // `unowned` is chosen here because the setting can't outlive the VC that owns it.
    // It skips the optional unwrapping that `weak` would require.
    unowned let settingsVC: SettingsTableViewController
    let profile: Profile?
    override var accessoryType: UITableViewCell.AccessoryType { return .none }

    private var usesUpdatedSyncStrings: Bool {
        featureFlagsProvider.isEnabled(.perDeviceSync)
    }

    override var title: NSAttributedString? {
        let title: String = usesUpdatedSyncStrings ? .Settings.Disconnect.ButtonTitle : .SettingsDisconnectSyncButton
        return NSAttributedString(string: title)
    }

    init(settings: SettingsTableViewController) {
        self.settingsVC = settings
        self.profile = settings.profile
        super.init(title: nil)
    }

    override var accessibilityIdentifier: String? { return "SignOut" }

    override func onClick(_ navigationController: UINavigationController?) {
        let title: String = usesUpdatedSyncStrings
            ? .Settings.Disconnect.AlertTitle
            : .SettingsDisconnectSyncAlertTitle
        let message: String = usesUpdatedSyncStrings
            ? String(format: .Settings.Disconnect.AlertBody, AppName.shortName.rawValue)
            : .SettingsDisconnectSyncAlertBody
        let alertController = UIAlertController(
            title: title,
            message: message,
            preferredStyle: UIAlertController.Style.alert)

        alertController.addAction(
            UIAlertAction(title: .SettingsDisconnectCancelAction, style: .default) { (action) in
                // Do nothing.
            }
        )

        alertController.addAction(
            UIAlertAction(title: .SettingsDisconnectDestructiveAction, style: .destructive) { (action) in
                self.profile?.removeAccount()
                TelemetryWrapper.recordEvent(category: .firefoxAccount, method: .tap, object: .syncUserLoggedOut)

                // If there is more than one view controller in the navigation controller, we can pop.
                // Otherwise, assume that we got here directly from the App Menu and dismiss the VC.
                if let navigationController = navigationController, navigationController.viewControllers.count > 1 {
                    _ = navigationController.popViewController(animated: true)
                } else {
                    self.settingsVC.dismiss(animated: true, completion: nil)
                }
            }
        )

        navigationController?.present(alertController, animated: true, completion: nil)
    }
}

class DeviceNamePersister: SettingValuePersister {
    func readPersistedValue() -> String? {
        guard let val = RustFirefoxAccounts.shared.accountManager?.deviceConstellation()?
            .state()?.localDevice?.displayName else {
                return UserDefaults.standard.string(forKey: RustFirefoxAccounts.prefKeyLastDeviceName)
        }
        UserDefaults.standard.set(val, forKey: RustFirefoxAccounts.prefKeyLastDeviceName)
        return val
    }

    func writePersistedValue(value: String?) {
        guard let newName = value,
            let deviceConstellation = RustFirefoxAccounts.shared.accountManager?.deviceConstellation() else {
            return
        }
        UserDefaults.standard.set(newName, forKey: RustFirefoxAccounts.prefKeyLastDeviceName)

        deviceConstellation.setLocalDeviceName(name: newName)
    }
}

class DeviceNameSetting: StringSetting {
    weak var tableView: UITableViewController?

    private var notification: NSObjectProtocol?

    init(settings: SettingsTableViewController) {
        tableView = settings
        let settingsIsValid: (String?) -> Bool = { !($0?.isEmpty ?? true) }
        super.init(
            defaultValue: DeviceInfo.defaultClientName(),
            placeholder: "",
            accessibilityIdentifier: "DeviceNameSetting",
            persister: DeviceNamePersister(),
            settingIsValid: settingsIsValid
        )

        notification = NotificationCenter.default.addObserver(
            forName: Notification.Name.constellationStateUpdate,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard Thread.isMainThread else {
                assertionFailure("This must be called main thread")
                return
            }

            // We have set the queue to `.main` on the observer, so theoretically this is safe to call here
            MainActor.assumeIsolated {
                self?.tableView?.tableView.reloadData()
            }
        }
    }

    override func onConfigureCell(_ cell: UITableViewCell, theme: Theme) {
        super.onConfigureCell(cell, theme: theme)
        alignTextFieldToNatural()
    }

    deinit {
        // TODO: FXIOS-13097 This is a work around until we can leverage isolated deinits
        guard Thread.isMainThread else {
            assertionFailure("DeviceNameSetting was not deallocated on the main thread. Observer was not removed")
            return
        }

        MainActor.assumeIsolated {
            if let notification = notification {
                NotificationCenter.default.removeObserver(notification)
            }
        }
    }
}

final class SyncContentSettingsViewController: SettingsTableViewController {
    fileprivate var enginesToSyncOnExit: Set<String> = Set()
    private let syncUpdateBannerTelemetry: SyncUpdateBannerTelemetry
    private var hasPresentedSyncUpdateBanner = false

    /// Keep the private theme override just for Settings, since this is also presented from MainMenu.
    private let _shouldUsePrivateOverride: Bool
    override var shouldUsePrivateOverride: Bool { return _shouldUsePrivateOverride }
    override var shouldBeInPrivateTheme: Bool { return false }

    init(
        windowUUID: WindowUUID,
        referringPage: ReferringPage = .settings,
        syncUpdateBannerTelemetry: SyncUpdateBannerTelemetry = SyncUpdateBannerTelemetry()
    ) {
        self.syncUpdateBannerTelemetry = syncUpdateBannerTelemetry
        switch referringPage {
        case .settings:
            self._shouldUsePrivateOverride = true
        case .appMenu, .none, .onboarding, .tabTray, .library:
            self._shouldUsePrivateOverride = false
        }
        super.init(style: .grouped, windowUUID: windowUUID)

        self.title = .FxASettingsTitle

        RustFirefoxAccounts.shared.accountManager?.deviceConstellation()?.refreshState()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(cellType: SyncUpdateBannerCell.self)
        self.profile?.syncManager?.reportOpenSyncSettingsMenuTelemetry()
    }

    private var perDeviceSyncEnabled: Bool {
        return profile?.prefs.boolForKey(PrefsKeys.PerDeviceSyncEnabled) ?? false
    }

    /// Number of enabled engines, or nil until every engine's enablement pref has been set.
    private var enabledEngineCount: Int32? {
        guard let prefs = profile?.prefs else { return nil }
        let enablements = RustSyncManagerAPI.TogglableEngine.allCases.map {
            prefs.boolForKey("sync.engine.\($0.rawValue).enabled")
        }
        guard !enablements.contains(nil) else { return nil }
        return Int32(enablements.filter { $0 == true }.count)
    }

    override func tableView(
        _ tableView: UITableView,
        willDisplay cell: UITableViewCell,
        forRowAt indexPath: IndexPath
    ) {
        super.tableView(tableView, willDisplay: cell, forRowAt: indexPath)
        if cell is SyncUpdateBannerCell, !hasPresentedSyncUpdateBanner {
            hasPresentedSyncUpdateBanner = true
            syncUpdateBannerTelemetry.recordShown()
        }
    }

    private func dismissSyncUpdateBanner() {
        guard let prefs = profile?.prefs,
              prefs.boolForKey(PrefsKeys.perDeviceSyncBannerDismissed) != true
        else { return }

        prefs.setBool(true, forKey: PrefsKeys.perDeviceSyncBannerDismissed)
        syncUpdateBannerTelemetry.recordDismissed()
        settings = generateSettings()
        tableView.reloadData()
    }

    private func openSyncUpdateLearnMore(_ url: URL) {
        syncUpdateBannerTelemetry.recordLinkTapped()
        guard let navigationController else { return }

        let viewController = SettingsContentViewController(
            title: NSAttributedString(string: .Settings.Sync.UpdateBanner.Title),
            windowUUID: windowUUID,
            shouldUsePrivateOverride: shouldUsePrivateOverride,
            shouldBeInPrivateTheme: shouldBeInPrivateTheme
        )
        viewController.url = url
        navigationController.pushViewController(viewController, animated: true)
    }

    override func viewWillDisappear(_ animated: Bool) {
        if !enginesToSyncOnExit.isEmpty {
            self.profile?.syncManager?.syncPostSyncSettingsChange(
                why: .enabledChange,
                names: Array(enginesToSyncOnExit),
                perDeviceSyncEnabled: self.perDeviceSyncEnabled
            )
            enginesToSyncOnExit.removeAll()
        }
        super.viewWillDisappear(animated)
    }

    func engineSettingChanged(_ engineName: RustSyncManagerAPI.TogglableEngine) -> (Bool) -> Void {
        let prefName = "sync.engine.\(engineName.rawValue).enabledStateChanged"
        return { [unowned self] enabled in
            if self.perDeviceSyncEnabled {
                self.profile?.syncManager?.reportEngineToggledTelemetry(engine: engineName.rawValue,
                                                                        enabled: enabled,
                                                                        enabledCount: self.enabledEngineCount)
            }

            if engineName == .creditcards {
                self.creditCardSyncEnabledTelemetry(status: enabled)
            } else if engineName == .passwords {
                self.loginsSyncEnabledTelemetry(status: enabled)
            }

            if self.profile?.prefs.boolForKey(prefName) != nil { // Switch it back to not-changed
                self.profile?.prefs.removeObjectForKey(prefName)
                self.enginesToSyncOnExit.remove(engineName.rawValue)
            } else {
                self.profile?.prefs.setBool(true, forKey: prefName)
                self.enginesToSyncOnExit.insert(engineName.rawValue)
            }
        }
    }

    private func creditCardSyncEnabledTelemetry(status: Bool) {
        TelemetryWrapper.recordEvent(
            category: .action,
            method: .tap,
            object: .creditCardSyncToggle,
            extras: [
                TelemetryWrapper.ExtraKey.isCreditCardSyncToggleEnabled.rawValue: status
            ]
        )
    }

    private func loginsSyncEnabledTelemetry(status: Bool) {
        TelemetryWrapper.recordEvent(
            category: .action,
            method: .tap,
            object: .loginsSyncEnabled,
            extras: [
                TelemetryWrapper.ExtraKey.isLoginSyncEnabled.rawValue: status
            ]
        )
    }

    override func generateSettings() -> [SettingSection] {
        let manage = ManageFxAccountSetting(settings: self)
        let manageSection = SettingSection(title: nil, footerTitle: nil, children: [manage])
        guard let profile else { return [manageSection] }

        let bookmarks = BoolSetting(
            prefs: profile.prefs,
            prefKey: "sync.engine.bookmarks.enabled",
            defaultValue: true,
            attributedTitleText: NSAttributedString(string: .FirefoxSyncBookmarksEngine),
            attributedStatusText: nil,
            settingDidChange: engineSettingChanged(.bookmarks))
        let history = BoolSetting(
            prefs: profile.prefs,
            prefKey: "sync.engine.history.enabled",
            defaultValue: true,
            attributedTitleText: NSAttributedString(string: .FirefoxSyncHistoryEngine),
            attributedStatusText: nil,
            settingDidChange: engineSettingChanged(.history))
        let tabs = BoolSetting(
            prefs: profile.prefs,
            prefKey: PrefsKeys.TabSyncEnabled,
            defaultValue: true,
            attributedTitleText: NSAttributedString(string: .FirefoxSyncTabsEngine),
            attributedStatusText: nil,
            settingDidChange: engineSettingChanged(.tabs))
        let passwords = BoolSetting(
            prefs: profile.prefs,
            prefKey: "sync.engine.passwords.enabled",
            defaultValue: true,
            attributedTitleText: NSAttributedString(string: .FirefoxSyncLoginsEngine),
            attributedStatusText: nil,
            settingDidChange: engineSettingChanged(.passwords))

        let creditCards = BoolSetting(
            prefs: profile.prefs,
            prefKey: "sync.engine.creditcards.enabled",
            defaultValue: true,
            attributedTitleText: NSAttributedString(string: .FirefoxSyncCreditCardsEngine),
            attributedStatusText: nil,
            settingDidChange: engineSettingChanged(.creditcards))

        let addresses = BoolSetting(
            prefs: profile.prefs,
            prefKey: "sync.engine.addresses.enabled",
            defaultValue: true,
            attributedTitleText: NSAttributedString(string: .FirefoxSyncAddressesEngine),
            attributedStatusText: nil,
            settingDidChange: engineSettingChanged(.addresses))

        var engineSectionChildren: [Setting] = [bookmarks, history, tabs, passwords, creditCards]

        if AddressLocaleFeatureValidator.isValidRegion(for: SystemLocaleProvider().regionCode()) {
            engineSectionChildren.append(addresses)
        }

        let enginesSection = SettingSection(
            title: NSAttributedString(string: .FxASettingsSyncSettings),
            footerTitle: nil,
            children: engineSectionChildren)

        let deviceName = DeviceNameSetting(settings: self)
        let deviceNameSection = SettingSection(
            title: NSAttributedString(string: .FxASettingsDeviceName),
            footerTitle: nil,
            children: [deviceName])

        let disconnect = DisconnectSetting(settings: self)
        let disconnectSection = SettingSection(title: nil, footerTitle: nil, children: [disconnect])

        var sections = [manageSection, enginesSection, deviceNameSection, disconnectSection]
        
        if perDeviceSyncEnabled,
           profile.prefs.boolForKey(PrefsKeys.perDeviceSyncBannerDismissed) != true {
            let banner = SyncUpdateBannerSetting(
                onLearnMore: { [weak self] url in self?.openSyncUpdateLearnMore(url) },
                onClose: { [weak self] in self?.dismissSyncUpdateBanner() }
            )
            sections.insert(SettingSection(title: nil, footerTitle: nil, children: [banner]), at: 0)
        }
        return sections
    }
}
