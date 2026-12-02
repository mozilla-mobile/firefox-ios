// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import ToolbarKit
import XCTest

@testable import Client

@MainActor
final class BrowserViewControllerLensTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    // MARK: Test direct initialization

    func testBrowserViewControllerLens_usesProvidedStates() {
        let browserViewControllerState = createPopulatedBrowserViewControllerState()
        let homepageState = createPopulatedHomepageState()
        let toolbarState = createPopulatedToolbarState()

        let initialAppState = setupAppState(
            bvcState: .hasState(browserViewControllerState),
            homepageState: .hasState(homepageState),
            toolbarState: .noState // This is not stored in the lens
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.browserViewControllerState, browserViewControllerState)
        XCTAssertEqual(subject.homepageSearchBarState, homepageState.searchBarState)
    }

    func testBrowserViewControllerLens_withMissingHomepageState_usesProvidedBrowserViewControllerState() {
        let browserViewControllerState = createPopulatedBrowserViewControllerState()

        // It is possible that the BrowserViewController is initialized before the HomepageViewController adds its
        // HomepageState to the Redux store. When that happens, we need to ensure that we do not wipe the preexisting
        // BrowserViewControllerState.
        let initialAppState = setupAppState(
            bvcState: .hasState(browserViewControllerState),
            homepageState: .noState,
            toolbarState: .noState // This is not stored in the lens
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.browserViewControllerState, browserViewControllerState)
    }

    func testBrowserViewControllerLens_withMissingBrowserViewControllerState_usesProvidedHomepageState() {
        let homepageState = createPopulatedHomepageState()

        // If the store is not fully initialized, it is possible that one of the two states the Lens needs is not yet
        // initialized.
        let initialAppState = setupAppState(
            bvcState: .noState,
            homepageState: .hasState(homepageState),
            toolbarState: .noState // This is not stored in the lens
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.homepageSearchBarState, homepageState.searchBarState)
    }

    func testBrowserViewControllerLens_withMinimizedToolbarState_isAddressBarMinimizedTrue() {
        let toolbarState = ToolbarState(windowUUID: .XCTestDefaultUUID).copy(isAddressBarMinimized: true)
        let initialAppState = setupAppState(
            bvcState: .hasState(createPopulatedBrowserViewControllerState()),
            homepageState: .noState,
            toolbarState: .hasState(toolbarState)
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertTrue(subject.isAddressBarMinimized)
    }

    func testBrowserViewControllerLens_withNonMinimizedToolbarState_isAddressBarMinimizedFalse() {
        let toolbarState = ToolbarState(windowUUID: .XCTestDefaultUUID).copy(isAddressBarMinimized: false)
        let initialAppState = setupAppState(
            bvcState: .hasState(createPopulatedBrowserViewControllerState()),
            homepageState: .noState,
            toolbarState: .hasState(toolbarState)
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertFalse(subject.isAddressBarMinimized)
    }

    // MARK: - Test Center Search

    func test_isCenterSearchEmbeddedInHomepageTrue_withAddressBarBottom() throws {
        let searchBarState = createSearchBarState(isCenterSearchEnabled: true)
        let addressBarPosition = AddressToolbarPosition.bottom
        let initialAppState = setupAppState(
            bvcState: .hasState(BrowserViewControllerState(windowUUID: .XCTestDefaultUUID)),
            homepageState: .hasState(createPopulatedHomepageState(withSearchBarState: searchBarState)),
            toolbarState: .hasState(createPopulatedToolbarState(withAddressBarPosition: addressBarPosition))
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.isCenterSearchEmbeddedInHomepage, false)
    }

    func test_isCenterSearchEmbeddedInHomepageTrue_withAddressBarTop() throws {
        let searchBarState = createSearchBarState(isCenterSearchEnabled: true)
        let addressBarPosition = AddressToolbarPosition.top
        let initialAppState = setupAppState(
            bvcState: .hasState(BrowserViewControllerState(windowUUID: .XCTestDefaultUUID)),
            homepageState: .hasState(createPopulatedHomepageState(withSearchBarState: searchBarState)),
            toolbarState: .hasState(createPopulatedToolbarState(withAddressBarPosition: addressBarPosition))
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.isCenterSearchEmbeddedInHomepage, true)
    }

    // MARK: - Private
    private func createPopulatedBrowserViewControllerState() -> BrowserViewControllerState {
        return BrowserViewControllerState(
            windowUUID: .XCTestDefaultUUID,
            searchScreenState: SearchScreenState(inPrivateMode: true),
            toast: .addBookmark(urlString: "testurl"),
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

    private func createSearchBarState(isCenterSearchEnabled: Bool) -> SearchBarState {
        return SearchBarState(
            windowUUID: .XCTestDefaultUUID,
            isCenterSearchEnabled: isCenterSearchEnabled,
            startAnimatingEmbeddedSearchBarToTop: false,
            startAnimatingEmbeddedToRealAddressBarSwap: false
        )
    }

    private func createPopulatedHomepageState(withSearchBarState: SearchBarState? = nil) -> HomepageState {
        let searchBarState = withSearchBarState ?? createSearchBarState(isCenterSearchEnabled: true)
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

    private func createPopulatedToolbarState(
        withAddressBarPosition: AddressToolbarPosition? = nil
    ) -> ToolbarState {
        let addressBarPosition = withAddressBarPosition ?? .bottom
        return ToolbarState(
            windowUUID: .XCTestDefaultUUID,
            toolbarPosition: addressBarPosition,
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

    private enum StateArgument<T> {
        case hasState(T)
        case noState
    }

    private func setupAppState(
        bvcState: StateArgument<BrowserViewControllerState>,
        homepageState: StateArgument<HomepageState>,
        toolbarState: StateArgument<ToolbarState>
    ) -> AppState {
        var componentState: [ComponentState] = []

        switch bvcState {
        case .hasState(let state):
            componentState.append(.browserViewController(state))
        case .noState:
            break
        }

        switch homepageState {
        case .hasState(let state):
            componentState.append(.homepage(state))
        case .noState:
            break
        }

        switch toolbarState {
        case .hasState(let state):
            componentState.append(.toolbar(state))
        case .noState:
            break
        }

        return AppState(
            presentedComponents: PresentedComponentsState(
                components: componentState
            )
        )
    }
}
