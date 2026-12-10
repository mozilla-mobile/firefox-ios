// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import XCTest
import SummarizeKit
import QuickAnswersKit

@testable import Client

final class BrowserViewControllerStateTests: XCTestCase, StoreTestUtility {
    var mockStore: MockStoreForMiddleware<AppState>!

    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
        setupStore()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        resetStore()
        try await super.tearDown()
    }

    func testAddNewTabAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigateTo)

        let action = getAction(for: .addNewTab)
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertEqual(newState.navigateTo, .newTab)
    }

    func testShowGoogleLensPhotoPickerAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.displayView)

        let action = getAction(for: .showGoogleLensPhotoPicker)
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertEqual(newState.displayView, .googleLensPhotoPicker)
    }

    func testShowGoogleLensCameraAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.displayView)

        let action = getAction(for: .showGoogleLensCamera)
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertEqual(newState.displayView, .googleLensCamera)
    }

    func testShowVPNFailureAlertAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let newState = reducer.modernReducer(initialState, VPNAlertModernAction.showFailureAlert, .XCTestDefaultUUID)

        XCTAssertEqual(newState.displayView, .vpnFailureAlert)
    }

    func testShowVPNDataLimitAlertAction_setsDisplayViewWithDataLimit() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let newState = reducer.modernReducer(
            initialState,
            VPNAlertModernAction.showDataLimitAlert(dataLimitBytes: 5_000_000_000),
            .XCTestDefaultUUID
        )

        XCTAssertEqual(newState.displayView, .vpnDataLimitAlert(dataLimitBytes: 5_000_000_000))
    }

    func testShowVPNLocationUnavailableAlertAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let newState = reducer.modernReducer(
            initialState,
            VPNAlertModernAction.showLocationUnavailableAlert,
            .XCTestDefaultUUID
        )

        XCTAssertEqual(newState.displayView, .vpnLocationUnavailableAlert)
    }

    func testShowVPNConnectionFailedAlertAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let newState = reducer.modernReducer(
            initialState,
            VPNAlertModernAction.showConnectionFailedAlert,
            .XCTestDefaultUUID
        )

        XCTAssertEqual(newState.displayView, .vpnConnectionFailedAlert)
    }

    func testShowVPNLaunchReconnectFailedAlertAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let newState = reducer.modernReducer(
            initialState,
            VPNAlertModernAction.showLaunchReconnectFailedAlert,
            .XCTestDefaultUUID
        )

        XCTAssertEqual(newState.displayView, .vpnLaunchReconnectFailedAlert)
    }

    func testShowVPNFailureAlertAction_forAnotherWindow_doesNotSetDisplayView() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let newState = reducer.modernReducer(initialState, VPNAlertModernAction.showFailureAlert, WindowUUID())

        XCTAssertNil(newState.displayView)
    }

    func testShowPasswordGeneratorAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()
        let mockEvaluator = MockPasswordGeneratorScriptEvaluator()
        let frameContext = PasswordGeneratorFrameContext(origin: "https://foo.com",
                                                         host: "foo.com",
                                                         scriptEvaluator: mockEvaluator,
                                                         frameInfo: nil)

        XCTAssertNil(initialState.displayView)

        let action = GeneralBrowserAction(frameContext: frameContext,
                                          windowUUID: .XCTestDefaultUUID,
                                          actionType: GeneralBrowserActionType.showPasswordGenerator)
        let newState = reducer.legacyReducer(initialState, action)
        let displayView = newState.displayView!
        let desiredDisplayView =
        BrowserViewControllerState.DisplayType.passwordGenerator

        XCTAssertEqual(displayView, desiredDisplayView)
        XCTAssertNotNil(newState.frameContext)
    }

    func testReloadWebsiteAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigateTo)

        let action = getAction(for: .reloadWebsite)
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertEqual(newState.navigateTo, .reload)
    }

    func testLoadWaybackURLAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigateTo)

        let archivedURL = URL(string: "https://web.archive.org/web/20130919044612/http://example.com/")!
        let action = getGeneralBrowserAction(destinationURL: archivedURL, for: .loadWaybackURL)
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertEqual(newState.navigateTo, .loadURL(archivedURL))
    }

    func test_loadWaybackURLAction_withNilURL_doesNotNavigate() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let action = getGeneralBrowserAction(destinationURL: nil, for: .loadWaybackURL)
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertNil(newState.navigateTo)
    }

    func testShowSummarizerAction() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let summarizerConfig = SummarizerConfig(instructions: "Test instructions", options: [:])
        let action = GeneralBrowserAction(
            summarizerConfig: summarizerConfig,
            summarizerTrigger: .toolbarIcon,
            windowUUID: .XCTestDefaultUUID,
            actionType: GeneralBrowserActionType.showSummarizer
        )
        let newState = reducer.legacyReducer(initialState, action)

        guard case .summarizer(let config, let trigger) = newState.navigationDestination?.destination else {
            return XCTFail("Expected .summarizer")
        }
        XCTAssertEqual(config, summarizerConfig)
        XCTAssertEqual(trigger, .toolbarIcon)
    }

    func test_showSummarizerAction_withNilConfig_doesNotNavigate() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let action = getAction(for: .showSummarizer)
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertNil(newState.navigationDestination)
    }

    // MARK: - Summarizer middleware actions
    func test_showReaderModeBarSummarizerButton_setsReaderModeBarSummarizerButtonVisible() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let action = SummarizeAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: SummarizeMiddlewareActionType.showReaderModeBarSummarizerButton,
        )
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertTrue(newState.shouldShowReaderModeBarSummarizerButton)
    }

    func test_summarizerNotAvailable_setsReaderModeBarSummarizerButtonHidden() {
        var initialState = createSubject()
        initialState.shouldShowReaderModeBarSummarizerButton = true
        let reducer = browserViewControllerReducer()

        let action = SummarizeAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: SummarizeMiddlewareActionType.summaryNotAvailable,
        )
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertFalse(newState.shouldShowReaderModeBarSummarizerButton)
    }

    // MARK: - Navigation Browser Action
    func test_tapOnCell_navigationBrowserAction_returnsExpectedState() throws {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let url = try XCTUnwrap(URL(string: "www.example.com"))
        let action = getNavigationBrowserAction(for: .tapOnCell, destination: .link, url: url)
        let newState = reducer.legacyReducer(initialState, action)

        let destination = newState.navigationDestination?.destination
        switch destination {
        case .link:
            break
        default:
            XCTFail("destination is not the right type")
        }

        XCTAssertEqual(newState.navigationDestination?.url?.absoluteString, "www.example.com")
    }

    func test_tapOnLink_navigationBrowserAction_returnsExpectedState() throws {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let url = try XCTUnwrap(URL(string: "www.example.com"))
        let action = getNavigationBrowserAction(for: .tapOnLink, destination: .link, url: url)
        let newState = reducer.legacyReducer(initialState, action)

        let destination = newState.navigationDestination?.destination
        switch destination {
        case .link:
            break
        default:
            XCTFail("destination is not the right type")
        }

        XCTAssertEqual(newState.navigationDestination?.url?.absoluteString, "www.example.com")
    }

    func test_tapOnShareSheet_navigationBrowserAction_returnsExpectedState() throws {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let url = try XCTUnwrap(URL(string: "www.example.com"))
        let shareSheetConfiguration = ShareSheetConfiguration(
            shareType: .site(url: url),
            shareMessage: nil,
            sourceView: UIView(),
            sourceRect: nil,
            toastContainer: UIView(),
            popoverArrowDirection: [.up]
        )
        let action = getNavigationBrowserAction(
            for: .tapOnShareSheet,
            destination: .shareSheet(shareSheetConfiguration)
        )
        let newState = reducer.legacyReducer(initialState, action)

        let destination = newState.navigationDestination?.destination
        switch destination {
        case .shareSheet(let configuration):
            switch configuration.shareType {
            case .site(let url):
                XCTAssertEqual(url, try XCTUnwrap(URL(string: "www.example.com")))
            default:
                XCTFail("shareType is not the right type")
            }
        default:
            XCTFail("destination is not the right type")
        }

        XCTAssertEqual(newState.navigationDestination?.url, nil)
    }

    func test_longPressOnCell_navigationBrowserAction_returnsExpectedState() throws {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let url = try XCTUnwrap(URL(string: "www.example.com"))
        let action = getNavigationBrowserAction(for: .longPressOnCell, destination: .link, url: url)
        let newState = reducer.legacyReducer(initialState, action)

        let destination = newState.navigationDestination?.destination
        switch destination {
        case .link:
            break
        default:
            XCTFail("destination is not the right type")
        }

        XCTAssertEqual(newState.navigationDestination?.url?.absoluteString, "www.example.com")
    }

    func test_tapOnOpenInNewTab_navigationBrowserAction_returnsExpectedState() throws {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let url = try XCTUnwrap(URL(string: "www.example.com"))
        let action = NavigationBrowserAction(
            navigationDestination: NavigationDestination(.newTab, url: url, isPrivate: false, selectNewTab: false),
            windowUUID: .XCTestDefaultUUID,
            actionType: NavigationBrowserActionType.tapOnOpenInNewTab
        )
        let newState = reducer.legacyReducer(initialState, action)

        let navigationDestination = try XCTUnwrap(newState.navigationDestination)
        switch navigationDestination.destination {
        case .newTab:
            break
        default:
            XCTFail("destination is not the right type")
        }

        XCTAssertEqual(navigationDestination.url?.absoluteString, "www.example.com")
        XCTAssertFalse(navigationDestination.isPrivate ?? true)
        XCTAssertFalse(navigationDestination.selectNewTab ?? true)
    }

    func test_tapOnOpenInNewTab_forPrivateTab_navigationBrowserAction_returnsExpectedState() throws {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let url = try XCTUnwrap(URL(string: "www.example.com"))
        let action = NavigationBrowserAction(
            navigationDestination: NavigationDestination(.newTab, url: url, isPrivate: true, selectNewTab: true),
            windowUUID: .XCTestDefaultUUID,
            actionType: NavigationBrowserActionType.tapOnOpenInNewTab
        )
        let newState = reducer.legacyReducer(initialState, action)

        let navigationDestination = try XCTUnwrap(newState.navigationDestination)
        switch navigationDestination.destination {
        case .newTab:
            break
        default:
            XCTFail("destination is not the right type")
        }

        XCTAssertEqual(navigationDestination.url?.absoluteString, "www.example.com")
        XCTAssertTrue(navigationDestination.isPrivate ?? false)
        XCTAssertTrue(navigationDestination.selectNewTab ?? false)
    }

    func test_searchQuery_navigationBrowserAction_returnsExpectedState() throws {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let action = NavigationBrowserAction(
            navigationDestination: NavigationDestination(.searchQuery("Test")),
            windowUUID: .XCTestDefaultUUID,
            actionType: NavigationBrowserActionType.tapOnCell
        )
        let newState = reducer.legacyReducer(initialState, action)

        let navigationDestination = try XCTUnwrap(newState.navigationDestination)
        switch navigationDestination.destination {
        case .searchQuery(let query):
            XCTAssertEqual(query, "Test")
        default:
            XCTFail("destination is not the right type")
        }

        XCTAssertNil(navigationDestination.url)
    }

    func test_tapOnSettingsSection_navigationBrowserAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let action = getNavigationBrowserAction(for: .tapOnSettingsSection, destination: .settings(.topSites))
        let newState = reducer.legacyReducer(initialState, action)

        let destination = newState.navigationDestination?.destination
        switch destination {
        case .settings(let section):
            XCTAssertEqual(section, .topSites)
        default:
            XCTFail("destination is not the right type")
        }

        XCTAssertEqual(newState.navigationDestination?.url, nil)
    }

    // MARK: StartAtHomeAction

    func test_shouldStartAtHome_withStartAtHomeAction_returnsTrue() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertFalse(initialState.shouldStartAtHome)

        let action = StartAtHomeAction(
            shouldStartAtHome: true,
            windowUUID: .XCTestDefaultUUID,
            actionType: StartAtHomeMiddlewareActionType.startAtHomeCheckCompleted
        )
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertTrue(newState.shouldStartAtHome)
    }

    func test_shouldStartAtHome_withStartAtHomeAction_returnsFalse() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertFalse(initialState.shouldStartAtHome)

        let action = StartAtHomeAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: StartAtHomeMiddlewareActionType.startAtHomeCheckCompleted
        )
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertFalse(newState.shouldStartAtHome)
    }

    // MARK: - Zero Search State

    func test_tapOnHomepageSearchBar_navigationBrowserAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let action = getNavigationBrowserAction(for: .tapOnHomepageSearchBar, destination: .homepageZeroSearch)
        let newState = reducer.legacyReducer(initialState, action)
        let destination = newState.navigationDestination?.destination
        switch destination {
        case .homepageZeroSearch:
            break
        default:
            XCTFail("destination is not the right type")
        }

        XCTAssertEqual(newState.navigationDestination?.url, nil)
    }

    func test_didStartEditingUrl_withToolbarModernAction_navigatesToZeroSearch() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            .XCTestDefaultUUID
        )

        switch newState.navigationDestination?.destination {
        case .zeroSearch:
            break
        default:
            XCTFail("destination is not the right type")
        }
    }

    func test_didStartEditingUrl_fromAnotherWindow_doesNotNavigateToZeroSearch() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            WindowUUID()
        )

        XCTAssertNil(newState.navigationDestination)
    }

    func test_didTapButtonToolbarAction_withHomepageSearch_andSearchButtonType_navigateToZeroSearch() {
        setupStoreForSearchBar()
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let action = ToolbarMiddlewareAction(
            buttonType: .search,
            windowUUID: .XCTestDefaultUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton
        )
        let newState = reducer.legacyReducer(initialState, action)
        let destination = newState.navigationDestination?.destination
        switch destination {
        case .homepageZeroSearch:
            break
        default:
            XCTFail("destination is not the right type")
        }

        XCTAssertEqual(newState.navigationDestination?.url, nil)
    }

    func test_didTapButtonToolbarAction_withHomepageSearch_andNoButtonType_navigateToZeroSearch() {
        setupStoreForSearchBar(isCenterSearchEnabled: true)
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let action = ToolbarMiddlewareAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton
        )
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertNil(newState.navigationDestination)
    }

    func test_didTapButtonToolbarAction_withoutHomepageSearch_andSearchButtonType_doesNotNavigateToZeroSearch() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let action = ToolbarMiddlewareAction(
            buttonType: .search,
            windowUUID: .XCTestDefaultUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton
        )
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertNil(newState.navigationDestination)
    }

    func test_didTapButtonToolbarAction_withoutHomepageSearch_andNoButtonType_doesNotNavigateToZeroSearch() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let action = ToolbarMiddlewareAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton
        )
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertNil(newState.navigationDestination)
    }

    // MARK: - Shortcuts Library

    func test_tapOnShortcutsShowAllButton_navigationBrowserAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let action = getNavigationBrowserAction(for: .tapOnShortcutsShowAllButton, destination: .shortcutsLibrary)
        let newState = reducer.legacyReducer(initialState, action)

        let destination = newState.navigationDestination?.destination
        switch destination {
        case .shortcutsLibrary:
            break
        default:
            XCTFail("destination is not the right type")
        }
    }

    // MARK: - Privacy Notice Link

    func test_tapOnPrivacyNoticeLink_navigationBrowserAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        guard let url = URL(string: "https://www.mozilla.com") else { return }

        let action = getNavigationBrowserAction(for: .tapOnPrivacyNoticeLink, destination: .privacyNoticeLink(url))
        let newState = reducer.legacyReducer(initialState, action)

        let destination = newState.navigationDestination?.destination
        switch destination {
        case .privacyNoticeLink:
            break
        default:
            XCTFail("destination is not the right type")
        }
    }

    // MARK: - Quick Answers
    func test_tapOnQuickAnswersButton_navigationBrowserAction_returnsExpectedState() throws {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let action = getNavigationBrowserAction(
            for: .tapOnQuickAnswersButton,
            destination: .quickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        )
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertEqual(
            newState.navigationDestination?.destination,
            .quickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        )
    }

    // MARK: - Fox Dash
    func test_longPressOnHomepageLogo_navigationBrowserAction_returnsFoxDashDestination() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let action = getNavigationBrowserAction(for: .longPressOnHomepageLogo, destination: .foxDash)
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertEqual(newState.navigationDestination?.destination, .foxDash)
    }

    // MARK: - Reader Mode

    func test_tapOnReaderMode_navigationBrowserAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        XCTAssertNil(initialState.navigationDestination)

        let action = getNavigationBrowserAction(for: .tapOnReaderMode, destination: .readerMode)
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertEqual(newState.navigationDestination?.destination, .readerMode)
    }

    func test_navigationDestinationHandled_clearsNavigationDestination() {
        let initialState = createSubject()
        let reducer = browserViewControllerReducer()

        let navigateAction = getNavigationBrowserAction(
            for: .tapOnQuickAnswersButton,
            destination: .quickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        )
        let navigatedState = reducer.legacyReducer(initialState, navigateAction)

        let handledAction = getNavigationBrowserAction(
            for: .navigationDestinationHandled,
            destination: .quickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        )
        let handledState = reducer.legacyReducer(navigatedState, handledAction)

        XCTAssertNotNil(navigatedState.navigationDestination)
        XCTAssertNil(handledState.navigationDestination)
    }

    // MARK: - Private
    private func createSubject() -> BrowserViewControllerState {
        return BrowserViewControllerState(windowUUID: .XCTestDefaultUUID)
    }

    private func browserViewControllerReducer() -> Reducer<BrowserViewControllerState> {
        return BrowserViewControllerState.reducer
    }

    private func getAction(for actionType: GeneralBrowserActionType) -> GeneralBrowserAction {
        return GeneralBrowserAction(windowUUID: .XCTestDefaultUUID, actionType: actionType)
    }

    private func getNavigationBrowserAction(
        for actionType: NavigationBrowserActionType,
        destination: BrowserNavigationDestination,
        url: URL? = nil
    ) -> NavigationBrowserAction {
        return NavigationBrowserAction(
            navigationDestination: NavigationDestination(destination, url: url),
            windowUUID: .XCTestDefaultUUID,
            actionType: actionType
        )
    }

    private func getPrivateModeAction(isPrivate: Bool, for actionType: PrivateModeActionType) -> PrivateModeAction {
        return  PrivateModeAction(isPrivate: isPrivate, windowUUID: .XCTestDefaultUUID, actionType: actionType)
    }

    func getGeneralBrowserAction(selectedTabURL: URL? = nil,
                                 destinationURL: URL? = nil,
                                 for actionType: GeneralBrowserActionType) -> GeneralBrowserAction {
        return  GeneralBrowserAction(selectedTabURL: selectedTabURL,
                                     destinationURL: destinationURL,
                                     windowUUID: .XCTestDefaultUUID,
                                     actionType: actionType)
        }

    /// We need to set up the state for the homepage search bar in order to test method that relies on this state
    func setupStoreForSearchBar(isCenterSearchEnabled: Bool) {
        let initialHomepageState = HomepageState
            .reducer.legacyReducer(
                HomepageState(windowUUID: .XCTestDefaultUUID),
                HomepageAction(
                    windowUUID: .XCTestDefaultUUID,
                    actionType: HomepageActionType.viewWillAppear
                )
            )
        let newHomepageState = HomepageState.reducer.modernReducer(
            initialHomepageState,
            HomepageMiddlewareModernAction.didInitializeCenterSearch(isEnabled: isCenterSearchEnabled),
            .XCTestDefaultUUID
        )

        StoreTestUtilityHelper.setupStore(
            with: AppState(
                presentedComponents: PresentedComponentsState(
                    components: [
                        .browserViewController(
                            BrowserViewControllerState(
                                windowUUID: .XCTestDefaultUUID
                            )
                        ),
                        .homepage(
                            newHomepageState
                        )
                    ]
                )
            ),
            middlewares: []
        )
    }

    // MARK: StoreTestUtility
    func setupAppState() -> AppState {
        return AppState(
            presentedComponents: PresentedComponentsState(
                components: [
                    .browserViewController(
                        BrowserViewControllerState(
                            windowUUID: .XCTestDefaultUUID
                        )
                    )
                ]
            )
        )
    }
}
