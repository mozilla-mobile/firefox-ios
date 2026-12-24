// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux

@testable import Client

enum LensTestUtility {
    enum StateArgument<T> {
        case hasState(T)
        case noState
    }

    // MARK: Basic Factory methods

    @MainActor
    static func homepageViewControllerLensFactory(
        withHomepageState homepageState: HomepageState? = nil,
        isAddressBarTop: Bool = false,
        isEditingAddressBar: Bool = false
    ) -> HomepageLens {
        return HomepageLens(
            homepageState: homepageState ?? HomepageState(windowUUID: .XCTestDefaultUUID),
            isAddressBarTop: isAddressBarTop,
            isEditingAddressBar: isEditingAddressBar
        )
    }

    @MainActor
    static func browserViewControllerLensFactory(
        withBrowserViewControllerState state: BrowserViewControllerState? = nil
    ) -> BrowserViewControllerLens {
        return BrowserViewControllerLens(
            browserViewControllerState: state ?? BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            homepageSearchBarState: SearchBarState(windowUUID: .XCTestDefaultUUID),
            isAddressBarMinimized: false,
            isAddressBarTop: false,
            isEditingAddressBar: false
        )
    }

    static func searchBarStateFactory(isCenterSearchEnabled: Bool) -> SearchBarState {
        return SearchBarState(
            windowUUID: .XCTestDefaultUUID,
            isCenterSearchEnabled: isCenterSearchEnabled,
            startTranslationAnimation: nil,
            startSwapAnimation: nil,
            animationStep: nil
        )
    }

    // MARK: Randomly populated states for tests (so you can ensure non-default states are returned)

    static func populatedHomepageStateFactory(withSearchBarState: SearchBarState? = nil) -> HomepageState {
        let searchBarState = withSearchBarState ?? searchBarStateFactory(isCenterSearchEnabled: true)
        return HomepageState(
            windowUUID: .XCTestDefaultUUID,
            headerState: HeaderState(
                windowUUID: .XCTestDefaultUUID,
                isPrivate: true,
                quickAnswersStore: MockQuickAnswersStore()
            ),
            privacyNoticeState: PrivacyNoticeState(windowUUID: .XCTestDefaultUUID),
            notificationCardState: NotificationCardState(windowUUID: .XCTestDefaultUUID),
            messageState: MessageCardState(windowUUID: .XCTestDefaultUUID),
            topSitesState: TopSitesSectionState(windowUUID: .XCTestDefaultUUID),
            webWidgetState: WebWidgetState(windowUUID: .XCTestDefaultUUID),
            searchBarState: searchBarState,
            jumpBackInState: JumpBackInSectionState(windowUUID: .XCTestDefaultUUID),
            trackerBlockerModuleState: TrackerBlockerModuleState(windowUUID: .XCTestDefaultUUID),
            bookmarkState: BookmarksSectionState(windowUUID: .XCTestDefaultUUID),
            merinoState: MerinoState(windowUUID: .XCTestDefaultUUID),
            wallpaperState: WallpaperState(windowUUID: .XCTestDefaultUUID),
            telemetryState: HomepageTelemetryState(
                windowUUID: .XCTestDefaultUUID,
                isZeroSearch: true,
                shouldTriggerImpression: true
            )
        )
    }

    static func populatedToolbarStateFactory() -> ToolbarState {
        return ToolbarState(
            windowUUID: .XCTestDefaultUUID,
            toolbarPosition: .bottom,
            toolbarLayout: .version2,
            tabTrayButtonStyle: .number,
            isPrivateMode: false,
            addressToolbar: AddressBarState(windowUUID: .XCTestDefaultUUID),
            navigationToolbar: NavigationBarState(windowUUID: .XCTestDefaultUUID),
            isShowingNavigationToolbar: true,
            isShowingTopTabs: false,
            canGoBack: true,
            canGoForward: true,
            numberOfTabs: 30,
            showMenuWarningBadge: false,
            canShowNavigationHint: false,
            shouldAnimate: false,
            isTranslucent: true,
            isTranslationsEnabled: false,
            previousTabScreenshot: nil,
            nextTabScreenshot: nil,
            isAddressBarMinimized: false,
            isAccessoryViewVisible: true,
            isScrolled: false
        )
    }

    static func populatedBrowserViewControllerStateFactory() -> BrowserViewControllerState {
        return BrowserViewControllerState(
            windowUUID: .XCTestDefaultUUID,
            searchScreenState: SearchScreenState(inPrivateMode: true),
            toast: .addBookmark(urlString: "test_url"),
            showOverlay: true,
            reloadWebView: true,
            shouldStartAtHome: false,
            shouldShowReaderModeBarSummarizerButton: false,
            browserViewType: .normalHomepage,
            navigateTo: .home,
            displayView: .backForwardList,
            buttonTapped: nil,
            frameContext: nil,
            microsurveyState: MicrosurveyPromptState(windowUUID: .XCTestDefaultUUID),
            autoTranslatePromptState: AutoTranslatePromptState(windowUUID: .XCTestDefaultUUID),
            navigationDestination: NavigationDestination(.bookmarksPanel)
        )
    }
}
