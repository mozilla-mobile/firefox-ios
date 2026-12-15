// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import Storage
import Redux

import Security
import CryptoKit
import X509
import SwiftASN1

@MainActor
class TrackingProtectionModel {
    // MARK: - Constants
    private let userDefaults: UserDefaultsInterface?
    var contentBlockerStats: TPPageStats?
    var certificates = [Certificate]()
    let url: URL
    let globalETPIsEnabled: Bool
    var selectedTab: Tab?
    let profile: Profile?

    let clearCookiesButtonTitle: String = .Menu.EnhancedTrackingProtection.clearDataButtonTitle
    let clearCookiesButtonA11yId: String = AccessibilityIdentifiers.EnhancedTrackingProtection.MainScreen.clearCookiesButton

    let settingsButtonTitle: String = .Menu.EnhancedTrackingProtection.privacySettingsTitle

    let clearCookiesAlertTitle: String = .Menu.EnhancedTrackingProtection.clearDataAlertTitle
    let clearCookiesAlertText: String = .Menu.EnhancedTrackingProtection.clearDataAlertText
    let clearCookiesAlertButton: String = .Menu.EnhancedTrackingProtection.clearDataAlertButton
    let clearCookiesAlertCancelButton: String = .Menu.EnhancedTrackingProtection.clearDataAlertCancelButton

    // MARK: Accessibility Identifiers
    typealias A11y = AccessibilityIdentifiers.EnhancedTrackingProtection.MainScreen
    let connectionDetailsContentViewA11yId: String = A11y.connectionDetailsContentView
    let foxImageA11yId: String = A11y.foxImage
    let connectionDetailsLabelsContainerA11yId: String = A11y.connectionDetailsLabelsContainer
    let connectionDetailsTitleLabelA11yId: String = A11y.connectionDetailsTitleLabel
    let connectionDetailsStatusLabelA11yId: String = A11y.connectionDetailsStatusLabel
    let shieldImageA11yId: String = A11y.shieldImage
    let lockImageA11yId: String = A11y.lockImage
    let arrowImageA11yId: String = A11y.arrowImage

    let scrollViewA11yId = A11y.scrollView
    let baseViewA11yId = A11y.baseView
    let settingsA11yId = A11y.trackingProtectionSettingsButton
    let domainLabelA11yId = A11y.domainLabel
    let domainHeaderLabelA11yId = A11y.domainHeaderLabel
    let statusTitleLabelA11yId = A11y.statusTitleLabel
    let statusBodyLabelA11yId = A11y.statusBodyLabel
    let trackersBlockedButtonA11yId = A11y.trackersBlockedButton
    let securityStatusButtonA11yId = A11y.securityStatusButton
    let toggleViewContainerA11yId = A11y.toggleViewLabelsContainer
    let toggleLabelA11yId = A11y.toggleLabel
    let toggleSwitchA11yId = A11y.toggleSwitch
    let toggleStatusLabelA11yId = A11y.toggleStatusLabel
    let toggleViewBodyLabelA11yId = A11y.toggleViewBodyLabel
    let closeButtonA11yId = A11y.closeButton
    let closeButtonA11yLabel = String.Menu.EnhancedTrackingProtection.closeButtonAccessibilityLabel
    let faviconImageA11yId = A11y.faviconImage
    let trackersLabelA11yId = A11y.trackersLabel
    let trackersHorizontalLineA11yId = A11y.trackersHorizontalLine
    let trackersConnectionContainerA11yId = A11y.trackersConnectionContainer
    let connectionStatusImageA11yId = A11y.connectionStatusImage
    let connectionStatusLabelA11yId = A11y.connectionStatusLabel
    let connectionHorizontalLineA11yId = A11y.connectionHorizontalLine
    let faviconA11yId = A11y.favicon
    let titleLabelA11yId = A11y.titleLabel
    let subtitleLabelA11yId = A11y.subtitleLabel

    var displayTitle: String {
        if InternalURL(url)?.isErrorPage == true {
            return url.siteURL.shortDisplayString
        } else {
            return selectedTab?.displayTitle ?? ""
        }
    }

    var originalURL: URL {
        return url.siteURL
    }

    var websiteTitle: String {
        return url.isReaderModeURL ? .MainMenu.SiteProtection.ReaderModeSubtitle : originalURL.baseDomain ?? ""
    }

    var isConnectionSecure: Bool {
        selectedTab?.isSecure ?? false
    }

    let secureStatusString = String.Menu.EnhancedTrackingProtection.connectionSecureLabel
    let unsecureStatusString = String.Menu.EnhancedTrackingProtection.connectionUnsecureLabel
    var connectionStatusString: String {
        return isConnectionSecure ? secureStatusString : unsecureStatusString
    }

    var connectionDetailsTitle: String {
        if !isProtectionEnabled {
            return .Menu.EnhancedTrackingProtection.offTitle
        }
        if !isConnectionSecure {
            return .Menu.EnhancedTrackingProtection.onNotSecureTitle
        }
        return String(format: String.Menu.EnhancedTrackingProtection.onTitle, AppName.shortName.rawValue)
    }

    var connectionDetailsHeader: String {
        if !isProtectionEnabled {
            return String(format: .Menu.EnhancedTrackingProtection.offHeader, AppName.shortName.rawValue)
        }
        if !isConnectionSecure {
            return .Menu.EnhancedTrackingProtection.onNotSecureHeader
        }
        return .Menu.EnhancedTrackingProtection.onHeader
    }

    var isProtectionEnabled = false
    var connectionDetailsImage: UIImage? {
        if !isProtectionEnabled {
            return UIImage(named: StandardIllustrationIdentifiers.Exports.kitPrivacyPanelOff)
        }
        if !isConnectionSecure {
            return UIImage(named: StandardIllustrationIdentifiers.Exports.kitPrivacyPanelNotSecure)
        }
        return UIImage(named: StandardIllustrationIdentifiers.Exports.kitPrivacyPanelSecure)
    }

    var shouldConnectionStatusBeTappable: Bool {
        let isReaderMode = selectedTab?.url?.isReaderModeURL == true
        let isCertError = InternalURL(selectedTab?.url)?.isCertificateErrorURL == true
        let isSecure = isConnectionSecure
        let origin = CertStore.origin(for: originalURL) ?? ""
        let isManuallyTrusted = profile?.certStore.hasCertificate(forOrigin: origin) ?? false

        return !isReaderMode && (isCertError || isSecure || isManuallyTrusted)
    }

    var isContentBlockingConfigEnabled: Bool {
        profile?.prefs.boolForKey(ContentBlockingConfig.Prefs.EnabledKey) ?? true
    }

    // MARK: - Initializers

    init(userDefaults: UserDefaultsInterface?,
         url: URL,
         globalETPIsEnabled: Bool,
         contentBlockerStats: TPPageStats?,
         selectedTab: Tab?,
         profile: Profile?) {
        self.userDefaults = userDefaults
        self.url = url
        self.globalETPIsEnabled = globalETPIsEnabled
        self.contentBlockerStats = contentBlockerStats
        self.selectedTab = selectedTab
        self.profile = profile
    }

    // MARK: - Helpers
    func getConnectionDetailsBackgroundColor(theme: Theme) -> UIColor {
        if !isProtectionEnabled {
            return theme.colors.layerAccentPrivateNonOpaque
        }
        if !isConnectionSecure {
            return theme.colors.layerCriticalSubdued
        }
        return theme.colors.layerAccentPrivateNonOpaque
    }

    func getDetailsModel() -> TrackingProtectionDetailsModel {
        return TrackingProtectionDetailsModel(topLevelDomain: websiteTitle,
                                              title: displayTitle,
                                              URL: originalURL.absoluteDisplayString,
                                              getLockIcon: getConnectionStatusImage(themeType:),
                                              connectionStatusMessage: connectionStatusString,
                                              connectionSecure: isConnectionSecure,
                                              certificates: certificates)
    }

    func getBlockedTrackersModel() -> BlockedTrackersTableModel {
        return BlockedTrackersTableModel(
            userDefaults: userDefaults,
            topLevelDomain: websiteTitle,
            title: displayTitle,
            URL: originalURL.absoluteDisplayString,
            contentBlockerStats: contentBlockerStats,
            connectionSecure: isConnectionSecure
        )
    }

    func getConnectionStatusImage(themeType: ThemeType) -> UIImage {
        let imageName = isConnectionSecure ? StandardImageIdentifiers.Large.lock : StandardImageIdentifiers.Large.lockSlash
        return UIImage(imageLiteralResourceName: imageName)
            .withRenderingMode(.alwaysTemplate)
    }

    func toggleSiteSafelistStatus() {
        TelemetryWrapper.recordEvent(category: .action, method: .add, object: .trackingProtectionSafelist)
        ContentBlocker.shared.safelist(enable: !isURLSafelisted(), url: originalURL) {
        }
    }

    func isURLSafelisted() -> Bool {
        return ContentBlocker.shared.isSafelisted(url: originalURL)
    }

    func onTapClearCookiesAndSiteData(controller: UIViewController) {
        let alertMessage = String(format: clearCookiesAlertText, originalURL.baseDomain ?? originalURL.shortDisplayString)
        let alert = UIAlertController(
            title: clearCookiesAlertTitle,
            message: alertMessage,
            preferredStyle: .alert
        )

        let cancelAction = UIAlertAction(title: clearCookiesAlertCancelButton, style: .cancel, handler: nil)
        alert.addAction(cancelAction)

        let confirmAction = UIAlertAction(title: clearCookiesAlertButton,
                                          style: .destructive) { [weak self] _ in
            self?.clearCookiesAndSiteData()
            self?.selectedTab?.webView?.reload()

            guard let windowUUID = self?.selectedTab?.windowUUID else { return }
            store.dispatch(
                TrackingProtectionMiddlewareAction(
                    windowUUID: windowUUID,
                    actionType: TrackingProtectionMiddlewareActionType.dismissTrackingProtection
                )
            )

            store.dispatch(
                GeneralBrowserAction(
                    toastType: .clearCookies,
                    windowUUID: windowUUID,
                    actionType: GeneralBrowserActionType.showToast
                )
            )
        }
        alert.addAction(confirmAction)
        controller.present(alert, animated: true, completion: nil)
    }

    func clearCookiesAndSiteData() {
        guard let domain = originalURL.baseDomain else { return }
        Task {
            await CookiesClearable().clear(forDomain: domain)
            await SiteDataClearable().clear(forDomain: domain)
        }
    }
}
