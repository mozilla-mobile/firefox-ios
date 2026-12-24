// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import UIKit

import struct MozillaAppServices.VisitObservation

final class DebugSettingsTableViewController: SearchableDebugSettingsViewController,
                                              DebugSettingsDelegate,
                                              FeatureFlaggable {
    private weak var parentCoordinator: SettingsFlowDelegate?
    private let collation = UILocalizedIndexedCollation.current()

    init(profile: Profile, tabManager: TabManager, parentCoordinator: SettingsFlowDelegate) {
        self.parentCoordinator = parentCoordinator
        super.init(style: .plain, windowUUID: tabManager.windowUUID)
        self.profile = profile
        self.tabManager = tabManager
        self.title = "Debug Menu"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func generateSettings() -> [SettingSection] {
        var hiddenDebugOptions = [
            ExperimentsSettings(settings: self, settingsDelegate: self),
            ExportLogDataSetting(settings: self),
            ExportBrowserDataSetting(settings: self),
            AppDataUsageReportSetting(settings: self),
            DeleteExportedDataSetting(settings: self),
            ForceCrashSetting(settings: self),
            ForceRSSyncSetting(settings: self),
            ChangeToChinaSetting(settings: self),
            AppReviewPromptSetting(settings: self, settingsDelegate: self),
            ResetContextualHints(settings: self),
            ResetTermsOfServiceAcceptancePage(settings: self, settingsDelegate: self),
            ResetSearchEnginePrefsSetting(settings: self),
            SentryIDSetting(settings: self, settingsDelegate: self),
            TermsOfUseTimeout(settings: self, settingsDelegate: self),
            OpenFiftyTabsDebugOption(settings: self, settingsDelegate: self),
            OffloadBackgroundWebViewsSetting(settings: self, settingsDelegate: self),
            FirefoxSuggestSettings(settings: self, settingsDelegate: self),
            ScreenshotSetting(settings: self),
            LaunchPairingFromURLSetting(settings: self),
            DeleteLoginsKeysSetting(settings: self),
            DeleteAutofillKeysSetting(settings: self),
            ChangeRSServerSetting(settings: self),
            PopupHTMLSetting(settings: self),
            AddShortcutsSetting(settings: self, settingsDelegate: self),
            MerinoTestDataSetting(settings: self, settingsDelegate: self)
        ]

        #if MOZ_CHANNEL_beta || MOZ_CHANNEL_developer
        hiddenDebugOptions.append(ResetTipsSetting(settings: self))
        hiddenDebugOptions.append(ChangeMLPAEndpointSetting(settings: self))
        hiddenDebugOptions.append(QuickAnswersModelSetting(settings: self))
        hiddenDebugOptions.append(ChangeVPNEndpointSetting(settings: self))
        hiddenDebugOptions.append(TriggerVPNAttestationSetting(settings: self))
        hiddenDebugOptions.append(RefreshVPNSessionSetting(settings: self))
        hiddenDebugOptions.append(FetchVPNProxyTokenSetting(settings: self))
        hiddenDebugOptions.append(ClearVPNSessionSetting(settings: self))
        hiddenDebugOptions.append(ShowVPNFailureAlertSetting(settings: self))
        hiddenDebugOptions.append(ShowVPNDataLimitAlertSetting(settings: self))
        // TODO: FXIOS-17399 Remove simulateQuotaExceeded debug hook after testing
        hiddenDebugOptions.append(SimulateVPNQuotaExceededSetting(settings: self))
        hiddenDebugOptions.append(ShowVPNLocationUnavailableAlertSetting(settings: self))
        hiddenDebugOptions.append(ShowVPNConnectionFailedAlertSetting(settings: self))
        // TODO: FXIOS-17399 Remove simulated VPN failure debug hooks after testing
        hiddenDebugOptions.append(SimulateVPNConnectionFailureSetting(settings: self))
        hiddenDebugOptions.append(SimulateVPNLocationFallbackSetting(settings: self))
        hiddenDebugOptions.append(SkipVPNStatusPillInactivityThresholdSetting(settings: self))
        hiddenDebugOptions.append(DeleteAppAttestKeySetting(settings: self))
        hiddenDebugOptions.append(InstallationDetailsSetting(settings: self))
        hiddenDebugOptions.append(ResetInstallationHistorySetting(settings: self))
        hiddenDebugOptions.append(PrivacyNoticeUpdate(settings: self))
        if featureFlagsProvider.isEnabled(.multiDayOnboarding) {
            hiddenDebugOptions.append(AdvanceOnboardingDripSetting(settings: self, settingsDelegate: self))
            hiddenDebugOptions.append(ResetOnboardingDripSetting(settings: self, settingsDelegate: self))
            for day in OnboardingCardSchedule.cardsByDay.keys.sorted() {
                hiddenDebugOptions.append(
                    JumpToOnboardingDripDaySetting(settings: self, settingsDelegate: self, day: day)
                )
            }
        }
        hiddenDebugOptions.append(FeatureFlagsSettings(settings: self, settingsDelegate: self))
        hiddenDebugOptions.append(MockBreachAlertsSetting(settings: self, settingsDelegate: self))
        #endif

        hiddenDebugOptions.append(SafeAreaGuidesSetting(settings: self))

        return indexedSections(for: filterAndSort([SettingSection(children: hiddenDebugOptions)]))
    }

    private func indexedSections(for sections: [SettingSection]) -> [SettingSection] {
        let groups = Dictionary(grouping: sections.flatMap(\.children)) {
            collation.section(for: $0, collationStringSelector: #selector(getter: Setting.debugMenuTitle))
        }
        return groups.keys.sorted().map { index in
            SettingSection(title: NSAttributedString(string: collation.sectionTitles[index]),
                           children: groups[index] ?? [])
        }
    }

    override func sectionIndexTitles(for tableView: UITableView) -> [String]? {
        guard searchQuery.isEmpty else { return nil }
        return settings.compactMap { $0.title?.string }
    }

    override func tableView(_ tableView: UITableView,
                            sectionForSectionIndexTitle title: String,
                            at index: Int) -> Int {
        return index
    }

    func pressedExperiments() {
        parentCoordinator?.showExperiments()
    }

    func pressedFirefoxSuggest() {
        parentCoordinator?.showFirefoxSuggest()
    }

    func pressedOpenFiftyTabs() {
        parentCoordinator?.openDebugTestTabs(count: 50)
    }

    func pressedOffloadBackgroundWebViews() {
        Task {
            await tabManager?.offloadBackgroundWebViews()
        }
    }

    /// Adds 20 random shortcuts to the top sites / shortcuts library
    func pressedAddShortcuts() {
        guard let filePath = Bundle.main.path(forResource: "topdomains", ofType: "txt"),
              let fileContents = try? String(contentsOfFile: filePath, encoding: .utf8) else { return }

        let allDomains = Array(Set(
            fileContents
                .components(separatedBy: .newlines)
                .filter { !$0.isEmpty && $0.filter { $0 == "." }.count < 2 }
        ))

        let randomDomains = Array(allDomains.shuffled().prefix(20))

        let sites = Dictionary(uniqueKeysWithValues: randomDomains.map { domain in
            let title = domain.components(separatedBy: ".").first ?? domain
            let url = "https://\(domain)"
            return (title, url)
        })

        for site in sites {
            let visitObservation = VisitObservation(url: site.value, title: site.key, visitType: .link)
            _ = profile?.places.applyObservation(visitObservation: visitObservation)
        }
    }

    func pressedDebugFeatureFlags() {
        parentCoordinator?.showDebugFeatureFlags()
    }

    func askedToReload() {
        reloadView()
    }

    func askedToShow(alert: AlertController) {
        present(alert, animated: true) {
            // Dismiss the debug alert briefly after it's shown
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                alert.dismiss(animated: true)
            }
        }
    }
}

private extension Setting {
    @objc var debugMenuTitle: String { title?.string ?? "" }
}
