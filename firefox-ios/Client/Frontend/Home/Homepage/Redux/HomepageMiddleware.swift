// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Redux
import Common
import Shared

/// Middleware to handle generic homepage related actions
/// If this gets too big, can split out notifications and feature flags
@MainActor
final class HomepageMiddleware: FeatureFlaggable, Notifiable {
    private let profile: Profile
    private let homepageTelemetry: HomepageTelemetry
    private let privacyNoticeHelper: PrivacyNoticeHelperProtocol
    private let notificationManager: NotificationManagerProtocol
    private let notificationCenter: NotificationProtocol
    private let userDefaults: UserDefaultsInterface
    private let windowManager: WindowManager
    private let userPreferences: UserFeaturePreferring

    var isCenterSearchEnabled: Bool {
        let isFeatureFlagEnabled = featureFlagsProvider.isEnabled(.homepageAnimatedCenterSearchBar)
        return isFeatureFlagEnabled
    }

    init(profile: Profile = AppContainer.shared.resolve(),
         homepageTelemetry: HomepageTelemetry = HomepageTelemetry(),
         privacyNoticeHelper: PrivacyNoticeHelperProtocol? = nil,
         notificationManager: NotificationManagerProtocol = NotificationManager(),
         notificationCenter: NotificationProtocol,
         userDefaults: UserDefaultsInterface = UserDefaults.standard,
         windowManager: WindowManager = AppContainer.shared.resolve(),
         userPreferences: UserFeaturePreferring = AppContainer.shared.resolve()) {
        self.profile = profile
        self.homepageTelemetry = homepageTelemetry
        self.privacyNoticeHelper = privacyNoticeHelper ?? PrivacyNoticeHelper(prefs: profile.prefs)
        self.notificationManager = notificationManager
        self.notificationCenter = notificationCenter
        self.userDefaults = userDefaults
        self.windowManager = windowManager
        self.userPreferences = userPreferences
        observeNotifications()
    }

    lazy var homepageProvider: Middleware<AppState> = (legacyProvider, modernProvider)

    lazy var modernProvider: MiddlewareClosure<AppState> = { [self] state, action, windowUUID in
        if let action = action as? ToolbarModernAction {
            switch action {
            case .cancelEdit, .toolbarPositionChanged:
                dispatchSearchBarConfigurationAction(state: state, windowUUID: windowUUID)
            default:
                break
            }
        } else if let action = action as? HomepageModernAction {
            switch action {
            case .didFinishAnimatingEmbeddedToRealAddressBarSwap:
                // Trigger editing in the toolbar once the embedded search bar has completed its animation to the top
                // address bar area
                let action = ToolbarAction(windowUUID: windowUUID, actionType: ToolbarActionType.didStartEditingUrl)
                store.dispatch(action)
            default:
                break
            }
        }
    }

    // swiftlint:disable:next closure_body_length
    lazy var legacyProvider: LegacyMiddlewareClosure<AppState> = { [self] state, action in
        switch action.actionType {
        case HomepageActionType.viewDidAppear:
            homepageTelemetry.sendHomepageImpressionEvent()
            dispatchNotificationCardConfigurationAction(action: action)

        case NavigationBrowserActionType.tapOnBookmarksShowMoreButton:
            self.homepageTelemetry.sendItemTappedTelemetryEvent(for: .bookmarkShowAll)

        case NavigationBrowserActionType.tapOnJumpBackInShowAllButton:
            guard case let .tabTray(panelType) = (action as? NavigationBrowserAction)?
                .navigationDestination.destination
            else { return }

            self.homepageTelemetry.sendItemTappedTelemetryEvent(
                for: panelType == .syncedTabs ? .jumpBackInSyncedTabShowAll : .jumpBackInTabShowAll
            )

        case HomepageActionType.didSelectItem:
            guard let extras = (action as? HomepageAction)?.telemetryExtras,
                  let type = extras.itemType else {
                return
            }
            self.homepageTelemetry.sendItemTappedTelemetryEvent(for: type)

        case HomepageActionType.sectionSeen:
            self.handleSectionSeenAction(action: action)

        case HomepageActionType.initialize:
            self.dispatchPrivacyNoticeConfigurationAction(action: action)
            self.dispatchNotificationCardConfigurationAction(action: action)
            self.dispatchSearchBarConfigurationAction(state: state, windowUUID: action.windowUUID)
            initializeCenterSearch(action: action)

        case HomepageActionType.notificationCardCloseButtonTapped,
            HomepageActionType.notificationCardEnableButtonTapped:
            self.handleNotificationCardDismissed(action: action)

        case HomepageActionType.viewWillTransition, HomepageActionType.viewWillAppear,
            GeneralBrowserActionType.navigateBack,
            GeneralBrowserActionType.didCloseTabFromToolbar:
            self.dispatchSearchBarConfigurationAction(state: state, windowUUID: action.windowUUID)

        default:
            break
        }
    }

    private func handleSectionSeenAction(action: Action) {
        guard let extras = (action as? HomepageAction)?.telemetryExtras,
              let type = extras.itemType else {
            return
        }
        switch type {
        case .quickAnswersEntryPoint:
            self.homepageTelemetry.sendQuickAnswersButtonViewedEvent()
        default:
            self.homepageTelemetry.sendSectionLabeledCounter(for: type)
        }
    }

    private func dispatchPrivacyNoticeConfigurationAction(action: Action) {
        if privacyNoticeHelper.shouldShowPrivacyNotice() {
            store.dispatch(
                HomepageAction(
                    windowUUID: action.windowUUID,
                    actionType: HomepageMiddlewareActionType.configuredPrivacyNotice
                )
            )
        }
    }

    private func dispatchNotificationCardConfigurationAction(action: Action) {
        guard shouldShowNotificationCard() else { return }

        let windowUUID = action.windowUUID
        // The card prompts the user to enable notifications, so it should only
        // appear when they aren't already on. hasPermission() is async, so we
        // confirm the live system permission before queueing the action.
        Task { [weak self] in
            guard let self else { return }
            let notificationsEnabled = await self.notificationManager.hasPermission()
            guard !notificationsEnabled else { return }
            ensureMainThread {
                store.dispatch(
                    HomepageAction(
                        windowUUID: windowUUID,
                        actionType: HomepageMiddlewareActionType.configuredNotificationCard
                    )
                )
            }
        }
    }

    // The homepage "enable notifications" card shows on day 3, after
    // the user declined notifications on the day 2 onboarding card.
    // System notification settings are checked separately in dispatchNotificationCardConfigurationAction.
    private func shouldShowNotificationCard() -> Bool {
        let usesHardcodedOnboarding = featureFlagsProvider.isEnabled(.multiDayOnboarding)
        let declinedNotifs = profile.prefs.boolForKey(PrefsKeys.onboardingNotificationsDeclined) ?? false
        let dismissedNotifsCard = profile.prefs.boolForKey(PrefsKeys.onboardingNotificationCardDismissed) ?? false
        let dayCount = profile.prefs.intForKey(PrefsKeys.onboardingActiveDayCount) ?? 0
        let atLeastThreeDays = dayCount >= 3
        return usesHardcodedOnboarding && declinedNotifs && !dismissedNotifsCard && atLeastThreeDays
    }

    // Handles dismissal of the homepage notification card
    private func handleNotificationCardDismissed(action: Action) {
        if let actionType = action.actionType as? HomepageActionType,
           actionType == .notificationCardEnableButtonTapped {
            notificationManager.enableNotifications(userDefaults: userDefaults, notificationCenter: notificationCenter)
        }
        profile.prefs.setBool(true, forKey: PrefsKeys.onboardingNotificationCardDismissed)
    }

    private func dispatchSearchBarConfigurationAction(state: AppState, windowUUID: WindowUUID) {
        let isEditing = state.componentState(
            ToolbarState.self,
            for: .toolbar,
            window: windowUUID
        )?.addressToolbar.isEditing ?? false

        store.dispatch(
            HomepageAction(
                isCenterSearchEnabled: self.shouldShowSearchBar(isEditing: isEditing),
                windowUUID: windowUUID,
                actionType: HomepageMiddlewareActionType.configuredSearchBar
            )
        )
    }

    private func shouldShowSearchBar(
        isEditing: Bool,
        for device: UIUserInterfaceIdiom = UIDevice.current.userInterfaceIdiom,
        and isLandscape: Bool = UIWindow.isLandscape
    ) -> Bool {
        let isHomepageSearchEnabled = featureFlagsProvider.isEnabled(.homepageAnimatedCenterSearchBar)
        let isCompact = device == .phone && !isLandscape
        let isTopAddressBar = userPreferences.searchBarPosition == .top

        guard isHomepageSearchEnabled, isCompact, isTopAddressBar, !isEditing else {
            return false
        }
        return true
    }

    private func initializeCenterSearch(action: Action) {
        guard let action = action as? HomepageAction else { return }
        store.dispatch(
            HomepageMiddlewareModernActionType.didInitializeCenterSearch(
                isEnabled: isCenterSearchEnabled
            ),
            forWindowUUID: action.windowUUID
        )
    }

    // MARK: - Notifications
    private func observeNotifications() {
        let notifications: [Notification.Name] = [
            UIApplication.didBecomeActiveNotification,
            UIApplication.didEnterBackgroundNotification,
            .FirefoxAccountChanged,
            .PrivateDataClearedHistory,
            .ProfileDidFinishSyncing,
            .TopSitesUpdated,
            .DefaultSearchEngineUpdated,
            .BookmarksUpdated,
            .RustPlacesOpened
        ]

        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: notifications
        )
    }

    func handleNotifications(_ notification: Notification) {
        // This update occurs for all windows and we need to pass along
        // the windowUUID to any subsequent actions or state changes.
        // Time complexity: O(n), where n is the number of windows in windowManager.windows
        // In the case of the phone layout, there should only be one window so n = 1

        // TODO: FXIOS-12199 Update to improve how we handle notifications for multi-window
        let notificationName = notification.name
        ensureMainThread {
            self.windowManager.windows.forEach { windowUUID, _ in
                switch notificationName {
                case UIApplication.didBecomeActiveNotification:
                    let storiesAction = HomepageAction(
                        windowUUID: windowUUID,
                        actionType: HomepageMiddlewareActionType.didBecomeActive
                    )
                    store.dispatch(storiesAction)

                case UIApplication.didEnterBackgroundNotification:
                    let backgroundAction = HomepageAction(
                        windowUUID: windowUUID,
                        actionType: HomepageMiddlewareActionType.didEnterBackground
                    )
                    store.dispatch(backgroundAction)

                case .PrivateDataClearedHistory,
                        .TopSitesUpdated,
                        .DefaultSearchEngineUpdated:
                    self.dispatchActionToFetchTopSites(windowUUID: windowUUID)

                case .BookmarksUpdated, .RustPlacesOpened:
                    let bookmarksAction = HomepageAction(
                        windowUUID: windowUUID,
                        actionType: HomepageMiddlewareActionType.bookmarksUpdated
                    )
                    store.dispatch(bookmarksAction)

                case .ProfileDidFinishSyncing, .FirefoxAccountChanged:
                    self.dispatchActionToFetchTopSites(windowUUID: windowUUID)
                    self.dispatchActionToFetchTabs(windowUUID: windowUUID)

                default: break
                }
            }
        }
    }

    private func dispatchActionToFetchTopSites(windowUUID: WindowUUID) {
        store.dispatch(
            HomepageAction(
                windowUUID: windowUUID,
                actionType: HomepageMiddlewareActionType.topSitesUpdated
            )
        )
    }

    private func dispatchActionToFetchTabs(windowUUID: WindowUUID) {
        store.dispatch(
            HomepageAction(
                windowUUID: windowUUID,
                actionType: HomepageMiddlewareActionType.jumpBackInLocalTabsUpdated
            )
        )
        store.dispatch(
            HomepageAction(
                windowUUID: windowUUID,
                actionType: HomepageMiddlewareActionType.jumpBackInRemoteTabsUpdated
            )
        )
    }
}
