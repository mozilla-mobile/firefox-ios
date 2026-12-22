// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Shared

protocol NimbusFeatureFlagLayerProviding: Sendable {
    func checkNimbusConfigFor(_ featureID: FeatureFlagID, with prefs: Prefs) -> Bool
    func checkStartAtHomeConfiguration() -> StartAtHome
}

final class NimbusFeatureFlagLayer: NimbusFeatureFlagLayerProviding, Sendable {
    private let nimbus: FxNimbus

    init(nimbus: FxNimbus = FxNimbus.shared) {
        self.nimbus = nimbus
    }

    // MARK: - Public methods
    // swiftlint:disable:next function_body_length
    public func checkNimbusConfigFor(_ featureID: FeatureFlagID, with prefs: Prefs) -> Bool {
        // Always override Nimbus defaults if we're toggling things in the debug menu
        #if MOZ_CHANNEL_beta || MOZ_CHANNEL_developer
        if let debugKey = featureID.debugKey,
           let override = prefs.boolForKey(debugKey) {
            return override
        }
        #endif

        // For better code readability, please keep in alphabetical order by FeatureFlagID
        switch featureID {
        case .adBlocker:
            return checkAdBlockerFeature()

        case .adBlockerBadge:
            return checkAdBlockerBadgeFeature()

        case .addressAutofillEdit:
            return checkAddressAutofillEditing()

        case .addressBarGestureToOpenTabTrayCloseTab:
            return checkAddressBarGestureToOpenTabTrayCloseTabFeature()

        case .addressBarGestureToOpenTabTrayInteractive:
            return checkAddressBarGestureToOpenTabTrayInteractiveFeature()

        case .addressBarGestureToOpenTabTraySwipe:
            return checkAddressBarGestureToOpenTabTraySwipeFeature()

        case .addressBarMenu:
            return false

        case .adsClient:
            return false

        case .aiKillSwitch:
            return checkAiKillSwitchFeature()

        case .backgroundAudio:
            return checkBackgroundAudioFeature()

        case .bookmarksSearchFeature:
            return checkBookmarksSearchFeature()

        case .browserDataExport:
            return nimbus.features.browserDataTransferFeature.value().exportEnabled

        case .browserDataImport:
            return nimbus.features.browserDataTransferFeature.value().importEnabled

        case .cellularDataRestrictedErrorPage:
            return checkCellularDataRestrictedErrorPageFeature()

        case .checkForReinstalls:
            return checkForReinstallsFeature()

        case .configurationProfile:
            return checkConfigurationProfileFeature()

        case .customReaderModeScheme:
            return checkCustomReaderModeSchemeFeature()

        case .customWallpapers:
            return checkCustomWallpapersFeature()

        case .deeplinkOptimizationRefactor:
            return checkDeeplinkOptimizationRefactorFeature()

        case .downloadLiveActivities:
            return checkDownloadLiveActivitiesFeature()

        case .firefoxJpGuideDefaultSite:
            return checkFirefoxJpGuideDefaultSiteFeature()

        case .firefoxSuggestFeature:
            return checkFirefoxSuggestFeature()

        case .foxDash:
            return checkFoxDashFeature()

        case .googleLens:
            return checkGoogleLensFeature()

        case .googleLensSearchInterstitial:
            return checkGoogleLensSearchInterstitialFeature()

        case .homepageAddShortcutTile:
            return checkHomepageAddShortcutTile()

        case .homepageBookmarksSectionDefault:
            return checkHomepageBookmarksSectionDefault()

        case .homepageJumpBackinSectionDefault:
            return checkHomepageJumpBackInSectionDefault()

        case .homepagePinnedHeader:
            return checkHomepagePinnedHeaderFeature()

        case .homepageAnimatedCenterSearchBar:
            return checkHomepageAnimatedCenterSearchBarFeature()

        case .homepageStoryCategories:
            return checkHomepageStoriesCaterogiesFeature()

        case .homepageTrackerBlockerModule:
            return checkHomepageTrackerBlockerModuleFeature()

        case .homepageWebWidget:
            return checkHomepageWebWidgetFeature()

        case .hostedSummarizer:
            return checkHostedSummarizerFeature()

        case .hostedSummarizerShakeGesture:
           return checkHostedSummarizerShakeGesture()

        case .hostedSummarizerToolbarEntrypoint:
           return checkHostedSummarizerToolbarEntrypoint()

        case .httpsUpgrade:
            return checkHttpsUpgradeFeature()

        case .improvedAppStoreReviewTriggerFeature:
            return checkImprovedAppStoreReviewTriggerFeature()

        case .mergeWindows:
            return checkMergeWindowsFeature()

        case .microsurvey:
            return checkMicrosurveyFeature()

        case .modernOnboardingUI:
            return checkMondernOnboardingUIFeature()

        case .multiDayOnboarding:
            return checkMultiDayOnboardingFeature()
        case .nativeErrorPage:
            return checkNativeErrorPageFeature()

        case .newBookmarkFolderTree:
            return checkNewBookmarkFolderTreeFeature()

        case .novaDesign:
            return checkNovaDesignFeature()

        case .novaPrivateThemeOverride:
            return checkNovaPrivateThemeOverrideFeature()

        case .perDeviceSync:
            return checkPerDeviceSyncFeature()

        case .privacyDashboard:
            return checkPrivacyDashboardFeature()

        case .quickAnswers:
            return checkQuickAnswersFeature()

        case .quickAnswersOptInRedesign:
            return checkQuickAnswersOptInRedesignFeature()

        case .quickAnswersFollowUp:
            return checkQuickAnswersFollowUpFeature()

        case .quickAnswersReturnToAnswer:
            return checkQuickAnswersReturnToAnswerFeature()

        case .recentSearches:
            return checkRecentSearchesFeature()

        case .relayIntegration:
            return checkRelayIntegration()

        case .reportBrokenSite:
            return checkReportBrokenSiteFeature()

        case .searchConfigV3:
            return checkSearchConfigV3Feature()

        case .searchTermInAddressBar:
            return checkSearchTermInAddressBarFeature()

        case .sentFromFirefox:
            return checkSentFromFirefoxFeature()

        case .sentFromFirefoxTreatmentA:
            return checkSentFromFirefoxFeatureTreatmentA()

        case .shouldUseBrandRefreshConfiguration:
            return checkShouldUseBrandRefreshConfigurationFeature()

        case .shouldUseJapanConfiguration:
            return checkShouldUseJapanConfigurationFeature()

        case .startAtHome:
            return checkStartAtHomeFeature(for: featureID) != .disabled

        case .summarizerAppAttestAuth:
            return checkSummarizerAppAttestAuthFeature()

        case .summarizerLanguageExpansion:
            return checkSummarizerLanguageExpansionFeature()

        case .summarizerPermissiveGuardrails:
            return checkSummarizerPermissiveGuardrailsFeature()

        case .tabGroups:
            return checkTabGroupsFeature()

        case .tabScrollRefactorFeature:
            return checkTabScrollRefactorFeature()

        case .tabTrayiPadUIExperiments:
            return checkTabTrayiPadUIExperiments()

        case .tabTrayScreenshotButtonStyle:
            return checkTabTrayScreenshotButtonStyleFeature()

        case .tabTrayTranslucency:
            return checkTabTrayTranslucencyFeature()

        case .tabTrayUIExperiments:
            return checkTabTrayUIExperiments()

        case .tosFeature:
            return checkTosFeature()

        case .touFeature:
            return checkTouFeature()

        case .touNotificationRedesign:
            return checkTouNotificationRedesign()

        case .translation:
            return checkTranslationFeature()

        case .translationLanguagePicker:
            return checkTranslationLanguagePickerFeature()

        case .trendingSearches:
            return checkTrendingSearches()

        case .unifiedSearch:
            return checkUnifiedSearchFeature()

        case .videoIntroOnboarding:
            return checkVideoIntroOnboardingFeature()

        case .vpnFeature:
            return checkVPNFeature()

        case .vpnLeakGuardToast:
            return checkVPNLeakGuardToastFeature()

        case .vpnOnboardingSheet:
            return checkVPNOnboardingSheetFeature()

        case .vpnReconnectAtLaunch:
            return checkVPNReconnectAtLaunchFeature()

        case .vpnReloadAfterExpiredPass:
            return checkVPNReloadAfterExpiredPassFeature()

        case .vpnStatusPill:
            return checkVPNStatusPillFeature()

        case .wallpaperEngagementSheet:
            return checkWallpaperEngagementSheetFeature()

        case .waybackMachine:
            return checkWaybackMachineFeature()

        case .webViewDocumentFetchRefactor:
            return checkWebViewDocumentFetchRefactor()

        // This feature flag has no Nimbus configuration because it is only tied to a user setting.
        // Requesting Nimbus configuration for it is a developer error.
        case .hntSponsoredShortcuts:
            fatalError("There's no nimbus configuration for this feature. This is a developer error.")
        }
    }

    // MARK: - Private methods
    private func checkSentFromFirefoxFeature() -> Bool {
        let config = nimbus.features.sentFromFirefoxFeature.value()
        return config.enabled
    }

    private func checkSentFromFirefoxFeatureTreatmentA() -> Bool {
        let config = nimbus.features.sentFromFirefoxFeature.value()
        return config.isTreatmentA
    }

    private func checkHomepageAddShortcutTile() -> Bool {
        return nimbus.features.homepageRedesignFeature.value().addShortcutTile
    }

    private func checkHomepageBookmarksSectionDefault() -> Bool {
        return nimbus.features.homepageRedesignFeature.value().bookmarksSectionDefault
    }

    private func checkHomepageJumpBackInSectionDefault() -> Bool {
        return nimbus.features.homepageRedesignFeature.value().jbiSectionDefault
    }

    private func checkHomepagePinnedHeaderFeature() -> Bool {
        return nimbus.features.homepageRedesignFeature.value().pinnedHeaderEnabled
    }

    private func checkHomepageAnimatedCenterSearchBarFeature() -> Bool {
        return nimbus.features.homepageRedesignFeature.value().animatedCenterSearchBar
    }

    private func checkHomepageStoriesCaterogiesFeature() -> Bool {
        return nimbus.features.homepageRedesignFeature.value().categoriesEnabled
    }

    private func checkTabGroupsFeature() -> Bool {
        return nimbus.features.tabGroupsFeature.value().enabled
    }

    private func checkTabScrollRefactorFeature() -> Bool {
        return nimbus.features.tabScrollRefactorFeature.value().enabled
    }

    private func checkTabTrayiPadUIExperiments() -> Bool {
        let config = nimbus.features.tabTrayUiExperiments.value()
        return config.iPadUpdateEnabled
    }

    private func checkTabTrayScreenshotButtonStyleFeature() -> Bool {
        return nimbus.features.toolbarRefactorFeature.value().tabTrayButtonType == .screenshot
    }

    private func checkTabTrayTranslucencyFeature() -> Bool {
        let config = nimbus.features.tabTrayUiExperiments.value()
        return config.translucency
    }

    private func checkTabTrayUIExperiments() -> Bool {
        let config = nimbus.features.tabTrayUiExperiments.value()
        return config.enabled
    }

    private func checkUnifiedSearchFeature() -> Bool {
        let config = nimbus.features.toolbarRefactorFeature.value()
        return config.unifiedSearch
    }

    private func checkSearchTermInAddressBarFeature() -> Bool {
        return nimbus.features.toolbarRefactorFeature.value().searchTermInAddressBar
    }

    private func checkRelayIntegration() -> Bool {
        return nimbus.features.relayIntegrationFeature.value().enabled
    }

    private func checkTosFeature() -> Bool {
        let config = nimbus.features.tosFeature.value()
        return config.status
    }

    private func checkTouFeature() -> Bool {
        return nimbus.features.touFeature.value().status
    }

    private func checkTouNotificationRedesign() -> Bool {
        let config = nimbus.features.touFeature.value()
        return config.enableNotificationRedesign
    }

    private func checkTranslationFeature() -> Bool {
        // This guard should be kept when removing the feature flag since translations are not
        // eligible on older iOS versions due to Bergamot using WASM SIMD instructions.
        guard #available(iOS 16.4, *) else { return false }
        return nimbus.features.translationsFeature.value().enabled
    }

    private func checkTranslationLanguagePickerFeature() -> Bool {
        return nimbus.features.translationsFeature.value().languagePickerEnabled
    }

    private func checkTrendingSearches() -> Bool {
        return nimbus.features.trendingSearchesFeature.value().enabled
    }

    private func checkQuickAnswersFeature() -> Bool {
        return nimbus.features.quickAnswersFeature.value().enabled
    }

    private func checkQuickAnswersOptInRedesignFeature() -> Bool {
        return nimbus.features.quickAnswersFeature.value().optInRedesign
    }

    private func checkQuickAnswersFollowUpFeature() -> Bool {
        return nimbus.features.quickAnswersFeature.value().followUpEnabled
    }

    private func checkQuickAnswersReturnToAnswerFeature() -> Bool {
        return nimbus.features.quickAnswersFeature.value().returnToAnswerEnabled
    }

    private func checkStartAtHomeFeature(for featureID: FeatureFlagID) -> StartAtHome {
        let config = nimbus.features.startAtHomeFeature.value()
        let nimbusSetting = config.setting

        switch nimbusSetting {
        case .afterFourHours: return .afterFourHours
        case .always: return .always
        case .disabled: return .disabled
        }
    }

    private func checkRecentSearchesFeature() -> Bool {
        return nimbus.features.recentSearchesFeature.value().enabled
    }

    private func checkAddressAutofillEditing() -> Bool {
        let config = nimbus.features.addressAutofillEdit.value()

        return config.status
    }

    private func checkDeeplinkOptimizationRefactorFeature() -> Bool {
        let config = nimbus.features.deeplinkOptimizationRefactorFeature.value()
        return config.enabled
    }

    private func checkDownloadLiveActivitiesFeature() -> Bool {
        return nimbus.features.downloadLiveActivitiesFeature.value().enabled
    }

    private func checkFirefoxJpGuideDefaultSiteFeature() -> Bool {
        return nimbus.features.firefoxJpGuideDefaultSite.value().enabled
    }

    private func checkFoxDashFeature() -> Bool {
        return nimbus.features.foxDashFeature.value().enabled
    }

    private func checkFirefoxSuggestFeature() -> Bool {
        let config = nimbus.features.firefoxSuggestFeature.value()

        return config.status
    }

    private func checkGoogleLensFeature() -> Bool {
        return nimbus.features.googleLensFeature.value().enabled
    }

    private func checkGoogleLensSearchInterstitialFeature() -> Bool {
        return nimbus.features.googleLensFeature.value().searchInterstitialEnabled
    }

    private func checkMicrosurveyFeature() -> Bool {
        let config = nimbus.features.microsurveyFeature.value()

        return config.enabled
    }

    private func checkNativeErrorPageFeature() -> Bool {
        return nimbus.features.nativeErrorPageFeature.value().enabled
    }

    private func checkImprovedAppStoreReviewTriggerFeature() -> Bool {
        return nimbus.features.improvedAppStoreReviewTriggerFeature.value().enabled
    }

    private func checkForReinstallsFeature() -> Bool {
        return nimbus.features.checkForReinstallsFeature.value().enabled
    }

    // MARK: - Summarizer Feature

    private func checkHostedSummarizerFeature() -> Bool {
        let config = nimbus.features.hostedSummarizerFeature.value()
        return config.enabled
    }

    private func checkHostedSummarizerToolbarEntrypoint() -> Bool {
        let config = nimbus.features.hostedSummarizerFeature.value()
        return config.toolbarEntrypoint
    }

    private func checkHostedSummarizerShakeGesture() -> Bool {
        return nimbus.features.hostedSummarizerFeature.value().shakeGesture
    }

    private func checkHttpsUpgradeFeature() -> Bool {
        return nimbus.features.httpsUpgradeFeature.value().enabled
    }

    private func checkSummarizerAppAttestAuthFeature() -> Bool {
        return nimbus.features.summarizerAppAttestAuthFeature.value().enabled
    }

    private func checkSummarizerLanguageExpansionFeature() -> Bool {
        return nimbus.features.summarizerLanguageExpansionFeature.value().enabled
    }

    private func checkSummarizerPermissiveGuardrailsFeature() -> Bool {
        return nimbus.features.summarizerPermissiveGuardrailsFeature.value().enabled
    }

    private func checkPerDeviceSyncFeature() -> Bool {
        return nimbus.features.perDeviceSyncFeature.value().enabled
    }

    private func checkMondernOnboardingUIFeature() -> Bool {
        return nimbus.features.onboardingFrameworkFeature.value().enableModernUi
    }

    private func checkShouldUseBrandRefreshConfigurationFeature() -> Bool {
        return nimbus.features.onboardingFrameworkFeature.value().shouldUseBrandRefreshConfiguration
    }

    private func checkShouldUseJapanConfigurationFeature() -> Bool {
        return nimbus.features.onboardingFrameworkFeature.value().shouldUseJapanConfiguration
    }

    private func checkVideoIntroOnboardingFeature() -> Bool {
        return nimbus.features.onboardingFrameworkFeature.value().enableVideoIntro
    }

    private func checkNovaDesignFeature() -> Bool {
        return nimbus.features.novaDesignFeature.value().enabled
    }

    private func checkNovaPrivateThemeOverrideFeature() -> Bool {
        return nimbus.features.novaDesignFeature.value().privateThemeOverride
    }

    private func checkAiKillSwitchFeature() -> Bool {
        return nimbus.features.aiKillSwitchFeature.value().enabled
    }

    private func checkBookmarksSearchFeature() -> Bool {
        return nimbus.features.bookmarksSearchFeature.value().enabled
    }

    private func checkAdBlockerFeature() -> Bool {
        // Hardcoded on so the ad blocker is enabled for everyone, without risking changes to the code directly.
        return true
    }

    private func checkBackgroundAudioFeature() -> Bool {
        return nimbus.features.backgroundAudioFeature.value().enabled
    }

    private func checkAdBlockerBadgeFeature() -> Bool {
        // Hardcoded on so the ad blocker is enabled for everyone, without risking changes to the code directly.
        return true
    }

    func checkStartAtHomeConfiguration() -> StartAtHome {
        return nimbus.features.startAtHomeFeature.value().setting
    }

    private func checkCustomReaderModeSchemeFeature() -> Bool {
        return nimbus.features.customReaderModeSchemeFeature.value().enabled
    }

    private func checkHomepageTrackerBlockerModuleFeature() -> Bool {
        return nimbus.features.homepageTrackerBlockerModuleFeature.value().enabled
    }

    private func checkHomepageWebWidgetFeature() -> Bool {
        return nimbus.features.homepageWebWidgetFeature.value().enabled
    }

    private func checkReportBrokenSiteFeature() -> Bool {
        return nimbus.features.reportBrokenSiteFeature.value().enabled
    }

    private func checkAddressBarGestureToOpenTabTrayCloseTabFeature() -> Bool {
           return nimbus.features.addressBarGestureToOpenTabTrayFeature.value().enabledClosetab
       }

    private func checkAddressBarGestureToOpenTabTrayInteractiveFeature() -> Bool {
        return nimbus.features.addressBarGestureToOpenTabTrayFeature.value().enabledInteractive
    }

    private func checkAddressBarGestureToOpenTabTraySwipeFeature() -> Bool {
        return nimbus.features.addressBarGestureToOpenTabTrayFeature.value().enabledSwipe
    }

    private func checkNewBookmarkFolderTreeFeature() -> Bool {
        return nimbus.features.newBookmarkFolderTreeFeature.value().enabled
    }

    private func checkWaybackMachineFeature() -> Bool {
        return nimbus.features.waybackMachineFeature.value().enabled
    }

    private func checkWebViewDocumentFetchRefactor() -> Bool {
        return nimbus.features.webViewDocumentFetchRefactorFeature.value().enabled
    }

    private func checkMergeWindowsFeature() -> Bool {
        return nimbus.features.mergeWindowsFeature.value().enabled
    }

    private func checkVPNFeature() -> Bool {
        return nimbus.features.vpnFeature.value().enabled
    }

    private func checkVPNLeakGuardToastFeature() -> Bool {
        return nimbus.features.vpnFeature.value().leakGuardToast
    }

    private func checkVPNOnboardingSheetFeature() -> Bool {
        return nimbus.features.vpnOnboardingFeature.value().enabled
    }

    private func checkVPNReconnectAtLaunchFeature() -> Bool {
        return nimbus.features.vpnFeature.value().reconnectAtLaunch
    }

    private func checkVPNReloadAfterExpiredPassFeature() -> Bool {
        return nimbus.features.vpnFeature.value().reloadAfterExpiredPass
    }

    private func checkVPNStatusPillFeature() -> Bool {
        return nimbus.features.vpnFeature.value().statusPill
    }

    private func checkWallpaperEngagementSheetFeature() -> Bool {
        return nimbus.features.wallpaperEngagementSheetFeature.value().enabled
    }

    private func checkCustomWallpapersFeature() -> Bool {
        return nimbus.features.wallpapersImprovementsFeature.value().customWallpapersEnabled
    }

    private func checkPrivacyDashboardFeature() -> Bool {
        return nimbus.features.privacyDashboardFeature.value().enabled
    }

    private func checkCellularDataRestrictedErrorPageFeature() -> Bool {
        return nimbus.features.cellularDataRestrictedErrorPageFeature.value().enabled
    }

    private func checkConfigurationProfileFeature() -> Bool {
        return nimbus.features.configurationProfileFeature.value().enabled
    }

    private func checkMultiDayOnboardingFeature() -> Bool {
        return nimbus.features.multiDayOnboardingFeature.value().useMultiDayOnboarding
    }

    private func checkSearchConfigV3Feature() -> Bool {
        return nimbus.features.searchConfigV3Feature.value().enabled
    }
}
