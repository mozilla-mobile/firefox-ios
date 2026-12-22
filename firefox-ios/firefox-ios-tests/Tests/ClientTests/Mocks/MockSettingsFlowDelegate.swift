// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

@testable import Client

class MockSettingsFlowDelegate: SettingsFlowDelegate,
                                GeneralSettingsDelegate,
                                PrivacySettingsDelegate,
                                AccountSettingsDelegate,
                                AboutSettingsDelegate,
                                SupportSettingsDelegate,
                                BrowsingSettingsDelegate {
    var showDevicePassCodeCalled = 0
    var showCreditCardSettingsCalled = 0
    var didFinishShowingSettingsCalled = 0
    var showExperimentsCalled = 0
    var showFirefoxSuggestCalled = 0
    var debugTestTabsCount: Int?
    var showDebugFeatureFlagsCalled = 0
    var showDebugSettingsCalled = 0
    var showPasswordManagerCalled = 0
    var savedShouldShowOnboarding = false
    var showQRCodeCalled = 0
    var pressedVPNCalled = 0

    func showDevicePassCode() {
        showDevicePassCodeCalled += 1
    }

    func showCreditCardSettings() {
        showCreditCardSettingsCalled += 1
    }

    func didFinishShowingSettings() {
        didFinishShowingSettingsCalled += 1
    }

    func showDebugSettings() {
        showDebugSettingsCalled += 1
    }

    func showExperiments() {
        showExperimentsCalled += 1
    }

    func showFirefoxSuggest() {
        showFirefoxSuggestCalled += 1
    }

    func openDebugTestTabs(count: Int) {
        debugTestTabsCount = count
    }

    func showDebugFeatureFlags() {
        showDebugFeatureFlagsCalled += 1
    }

    func showPasswordManager(shouldShowOnboarding: Bool) {
        savedShouldShowOnboarding = shouldShowOnboarding
        showPasswordManagerCalled += 1
    }

    func showQRCode(delegate: QRCodeViewControllerDelegate) {
        showQRCodeCalled += 1
    }

    // MARK: GeneralSettingsDelegate

    func pressedCustomizeAppIcon() {}

    func pressedHome() {}

    func pressedNewTab() {}

    func pressedSearchEngine() {}

    func pressedSiri() {}

    func pressedAIControls() {}

    func pressedToolbar() {}

    func pressedTheme() {}

    func pressedBrowsing() {}

    func pressedQuickAnswers() {}

    func pressedSummarize() {}

    func pressedTranslation() {}

    func pressedAutoFillsPasswords() {}

    // MARK: BrowsingSettingsDelegate

    func pressedMailApp() {}

    func pressedAutoPlay() {}

    // MARK: PrivacySettingsDelegate

    func pressedCreditCard() {}

    func pressedClearPrivateData() {}

    func pressedVPN() {
        pressedVPNCalled += 1
    }

    func pressedContentBlocker() {}

    func pressedPasswords() {}

    func pressedRelayMask() {}

    func pressedNotifications() {}

    func pressedAddressAutofill() {}

    func askedToOpen(url: URL?, withTitle title: NSAttributedString?) {}

    // MARK: AccountSettingsDelegate

    func pressedConnectSetting() {}

    func pressedAdvancedAccountSetting() {}

    func pressedToShowSyncContent() {}

    func pressedToShowFirefoxAccount() {}

    // MARK: AboutSettingsDelegate

    func pressedRateApp() {}

    func pressedLicense(url: URL, title: NSAttributedString) {}

    func pressedYourRights(url: URL, title: NSAttributedString) {}

    // MARK: SupportSettingsDelegate

    func pressedOpenSupportPage(url: URL) {}
}
