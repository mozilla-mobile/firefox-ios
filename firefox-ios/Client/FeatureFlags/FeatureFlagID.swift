// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared

/// An enum describing the featureID of all features found in Nimbus.
/// Please add new features alphabetically.
enum FeatureFlagID: String, CaseIterable {
    case adBlocker
    case adBlockerBadge
    case addressAutofillEdit
    case addressBarGestureToOpenTabTrayCloseTab
    case addressBarGestureToOpenTabTrayInteractive
    case addressBarGestureToOpenTabTraySwipe
    case addressBarMenu
    case adsClient
    case aiKillSwitch
    case backgroundAudio
    case bookmarksSearchFeature
    case browserDataExport
    case browserDataImport
    case cellularDataRestrictedErrorPage
    case checkForReinstalls
    case configurationProfile
    case customReaderModeScheme
    case customWallpapers
    case deeplinkOptimizationRefactor
    case downloadLiveActivities
    case firefoxJpGuideDefaultSite
    case firefoxSuggestFeature
    case foxDash
    case googleLens
    case googleLensSearchInterstitial
    case hntSponsoredShortcuts
    case homepageAddShortcutTile
    case homepageBookmarksSectionDefault
    case homepageJumpBackinSectionDefault
    case homepagePinnedHeader
    case homepageAnimatedCenterSearchBar
    case homepageStoryCategories
    case homepageTrackerBlockerModule
    case homepageWebWidget
    case hostedSummarizer
    case hostedSummarizerShakeGesture
    case hostedSummarizerToolbarEntrypoint
    case httpsUpgrade
    case improvedAppStoreReviewTriggerFeature
    case mergeWindows
    case microsurvey
    case modernOnboardingUI
    case multiDayOnboarding
    case nativeErrorPage
    case newBookmarkFolderTree
    case novaDesign
    case novaPrivateThemeOverride
    case perDeviceSync
    case privacyDashboard
    case quickAnswers
    case quickAnswersOptInRedesign
    case quickAnswersFollowUp
    case quickAnswersReturnToAnswer
    case recentSearches
    case relayIntegration
    case reportBrokenSite
    case searchConfigV3
    case searchTermInAddressBar
    case sentFromFirefox
    case sentFromFirefoxTreatmentA
    case shouldUseBrandRefreshConfiguration
    case shouldUseJapanConfiguration
    case startAtHome
    case summarizerAppAttestAuth
    case summarizerLanguageExpansion
    case summarizerPermissiveGuardrails
    case tabGroups
    case tabScrollRefactorFeature
    case tabTrayiPadUIExperiments
    case tabTrayScreenshotButtonStyle
    case tabTrayTranslucency
    case tabTrayUIExperiments
    case tosFeature
    case touFeature
    case touNotificationRedesign
    case translation
    case translationLanguagePicker
    case trendingSearches
    case unifiedSearch
    case videoIntroOnboarding
    case vpnFeature
    case vpnLeakGuardToast
    case vpnOnboardingSheet
    case vpnPromo
    case vpnReconnectAtLaunch
    case vpnReloadAfterExpiredPass
    case vpnStatusPill
    case wallpaperEngagementSheet
    case waybackMachine
    case webViewDocumentFetchRefactor

    /// The user preferences key for features that support user-togglable settings.
    /// Returns `nil` for features that are not user-configurable.
    var userPrefsKey: String? {
        typealias FlagKeys = PrefsKeys.FeatureFlags
        typealias HomepageKeys = PrefsKeys.HomepageSettings

        switch self {
        case .aiKillSwitch: return PrefsKeys.Settings.aiKillSwitchFeature
        case .firefoxSuggestFeature: return FlagKeys.FirefoxSuggest
        case .googleLens: return FlagKeys.GoogleLens
        case .hntSponsoredShortcuts: return FlagKeys.SponsoredShortcuts
        case .homepageBookmarksSectionDefault: return HomepageKeys.BookmarksSection
        case .homepageJumpBackinSectionDefault: return HomepageKeys.JumpBackInSection
        case .homepageTrackerBlockerModule: return HomepageKeys.TrackerBlockerSection
        case .sentFromFirefox: return FlagKeys.SentFromFirefox
        case .startAtHome: return FlagKeys.StartAtHome
        case .quickAnswers: return PrefsKeys.Settings.quickAnswersFeature
        case .vpnFeature: return PrefsKeys.Settings.vpnFeature
        default: return nil
        }
    }

    // Add flags here if you want to toggle them in the `FeatureFlagsDebugViewController`.
    // Add in alphabetical order.
    var debugKey: String? {
        switch self {
        case    .adBlocker,
                .adBlockerBadge,
                .addressBarGestureToOpenTabTrayCloseTab,
                .addressBarGestureToOpenTabTrayInteractive,
                .addressBarGestureToOpenTabTraySwipe,
                .addressBarMenu,
                .adsClient,
                .aiKillSwitch,
                .backgroundAudio,
                .bookmarksSearchFeature,
                .browserDataExport,
                .browserDataImport,
                .checkForReinstalls,
                .configurationProfile,
                .customReaderModeScheme,
                .customWallpapers,
                .deeplinkOptimizationRefactor,
                .downloadLiveActivities,
                .foxDash,
                .googleLens,
                .googleLensSearchInterstitial,
                .homepageAddShortcutTile,
                .homepagePinnedHeader,
                .homepageAnimatedCenterSearchBar,
                .homepageStoryCategories,
                .homepageTrackerBlockerModule,
                .homepageWebWidget,
                .hostedSummarizer,
                .httpsUpgrade,
                .improvedAppStoreReviewTriggerFeature,
                .mergeWindows,
                .microsurvey,
                .multiDayOnboarding,
                .nativeErrorPage,
                .newBookmarkFolderTree,
                .novaPrivateThemeOverride,
                .perDeviceSync,
                .privacyDashboard,
                .quickAnswers,
                .quickAnswersOptInRedesign,
                .quickAnswersFollowUp,
                .quickAnswersReturnToAnswer,
                .recentSearches,
                .relayIntegration,
                .reportBrokenSite,
                .searchConfigV3,
                .searchTermInAddressBar,
                .sentFromFirefox,
                .summarizerAppAttestAuth,
                .summarizerLanguageExpansion,
                .summarizerPermissiveGuardrails,
                .tabGroups,
                .tabScrollRefactorFeature,
                .tabTrayScreenshotButtonStyle,
                .tabTrayUIExperiments,
                .touFeature,
                .translation,
                .translationLanguagePicker,
                .trendingSearches,
                .unifiedSearch,
                .vpnFeature,
                .vpnLeakGuardToast,
                .vpnOnboardingSheet,
                .vpnPromo,
                .vpnReconnectAtLaunch,
                .vpnReloadAfterExpiredPass,
                .vpnStatusPill,
                .waybackMachine,
                .webViewDocumentFetchRefactor:
            return rawValue + PrefsKeys.FeatureFlags.DebugSuffixKey
        default:
            return nil
        }
    }
}
