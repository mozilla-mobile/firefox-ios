// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux

/// Extras are optionals since we pass in `item.telemetryItemType` as `itemType`
/// and not all items will have telemetry extras (i.e. `header`)
/// Only sponsored sites telemetry are using `topSitesTelemetryConfig`
struct HomepageTelemetryExtras {
    let itemType: HomepageTelemetry.ItemType?
    let topSitesTelemetryConfig: TopSitesTelemetryConfig?
}

struct HomepageAction: Action {
    let windowUUID: WindowUUID
    let actionType: ActionType
    let isCenterSearchEnabled: Bool?
    let shouldShowSpacer: Bool?
    let numberOfTopSitesPerRow: Int?
    let telemetryExtras: HomepageTelemetryExtras?
    let isZeroSearch: Bool?
    let availableContentHeight: CGFloat?
    let availableWallpaperHeight: CGFloat?

    init(
        isCenterSearchEnabled: Bool? = nil,
        shouldShowSpacer: Bool? = nil,
        numberOfTopSitesPerRow: Int? = nil,
        telemetryExtras: HomepageTelemetryExtras? = nil,
        isZeroSearch: Bool? = nil,
        availableContentHeight: CGFloat? = nil,
        availableWallpaperHeight: CGFloat? = nil,
        windowUUID: WindowUUID,
        actionType: any ActionType
    ) {
        self.windowUUID = windowUUID
        self.actionType = actionType
        self.isCenterSearchEnabled = isCenterSearchEnabled
        self.shouldShowSpacer = shouldShowSpacer
        self.numberOfTopSitesPerRow = numberOfTopSitesPerRow
        self.telemetryExtras = telemetryExtras
        self.isZeroSearch = isZeroSearch
        self.availableContentHeight = availableContentHeight
        self.availableWallpaperHeight = availableWallpaperHeight
    }
}

enum HomepageActionType: ActionType {
    case initialize
    case traitCollectionDidChange
    case viewWillTransition
    case viewWillAppear
    case viewDidAppear
    case viewWillDisappear
    case viewDidLayoutSubviews
    case didSelectItem
    case embeddedHomepage
    case sectionSeen
    case availableContentHeightDidChange
    case privacyNoticeCloseButtonTapped
    case notificationCardCloseButtonTapped
    case notificationCardEnableButtonTapped
}

enum HomepageMiddlewareActionType: ActionType {
    case topSitesUpdated
    case jumpBackInLocalTabsUpdated
    case jumpBackInRemoteTabsUpdated
    case bookmarksUpdated
    case didBecomeActive
    case didEnterBackground
    case configuredPrivacyNotice
    case configuredNotificationCard
}

enum HomepageModernAction: ModernAction, Equatable {
    /// Fired when the user has toggled the feature on/off (likely via the secret debug settings).
    case didUpdateCenterSearchPreference(isEnabled: Bool)

    /// Fired when the user taps the proxy center search bar embedded within the normal homepage.
    case didTapEmbeddedCenterSearchBar

    /// Fired when the translation part of the Center Search bar animation is complete.
    case didFinishTranslatingEmbeddedCenterSearchBar(direction: CenterSearchBarAnimationDirection)

    /// Fired when the cross fade part of the Center Search bar animation is complete.
    case didFinishAnimatingEmbeddedToRealAddressBarSwap(direction: CenterSearchBarAnimationDirection)
}

enum HomepageMiddlewareModernAction: ModernAction, Equatable {
    /// Fired when the enable state for the Center Search feature is first set (or changed).
    case didInitializeCenterSearch(isEnabled: Bool)
}
