// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import MozillaAppServices
import Storage
import XCTest
import Glean
import Common
import Redux
import Shared

@testable import Client

class BrowserViewControllerTests: XCTestCase, StoreTestUtility {
    var profile: MockProfile!
    var tabManager: MockTabManager!
    var screenshotHelper: MockScreenshotHelper!
    var browserCoordinator: MockBrowserCoordinator!
    var mockStore: MockStoreForMiddleware<AppState>!
    var appStartupTelemetry: MockAppStartupTelemetry!
    var appState: AppState!
    var recordVisitManager: MockRecordVisitObservationManager!

    override func setUp() async throws {
        try await super.setUp()
        tabManager = MockTabManager()
        profile = makeProfile()
        browserCoordinator = MockBrowserCoordinator()
        appStartupTelemetry = MockAppStartupTelemetry()
        recordVisitManager = MockRecordVisitObservationManager()
        DependencyHelperMock().bootstrapDependencies(injectedTabManager: tabManager)
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        setIsSwipingTabsEnabled(false)
        setIsHostedSummarizerEnabled(false)
        setupStore()
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in
            TabGroupsFeature(variables)
        }
        DependencyHelperMock().reset()
        profile = nil
        tabManager = nil
        appStartupTelemetry = nil
        recordVisitManager = nil
        resetStore()
        try await super.tearDown()
    }

    func testTrackVisibleSuggestion() {
        TelemetryContextualIdentifier.setupContextId()
        let subject = createSubject()
        let locale = MockLocaleProvider()
        let gleanWrapper = MockGleanWrapper()
        let telemetry = FxSuggestTelemetry(locale: locale, gleanWrapper: gleanWrapper)
        subject.trackVisibleSuggestion(telemetryInfo: .firefoxSuggestion(
            RustFirefoxSuggestionTelemetryInfo.amp(
                blockId: 1,
                advertiser: "test advertiser",
                iabCategory: "999 - Test Category",
                impressionReportingURL: URL(string: "https://example.com/ios_test_impression_reporting_url"),
                clickReportingURL: URL(string: "https://example.com/ios_test_click_reporting_url"),
                suggestionId: "test-suggestion-id"
            ),
            position: 3,
            didTap: false
        ), suggestTelemetry: telemetry)

        guard let savedPing = gleanWrapper.savedPing as? Ping<NoReasonCodes> else {
            XCTFail("savedPing is not of type Ping<NoReasonCodes>")
            return
        }
        XCTAssert(savedPing === GleanMetrics.Pings.shared.fxSuggest, "FxSuggest ping called")
        XCTAssertEqual(gleanWrapper.submitPingCalled, 1)
    }

    func testAppWillResignActiveNotification_takesScreenshot_ifNoViewIsPresented() {
        let subject = createSubject()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        subject.appWillResignActiveNotification()
        XCTAssertTrue(screenshotHelper.takeScreenshotCalled)
    }

    func testAppWillResignActiveNotification_doesNotTakeScreenshot_ifAViewIsPresented() {
        // Using the mock BVC here so we can "present" a view controller without loading it
        // into the window. The function under test `appWillResignActiveNotification` is not stubbed out
        let mockBVC = MockBrowserViewController(profile: profile, tabManager: tabManager)
        screenshotHelper = MockScreenshotHelper(controller: mockBVC)
        mockBVC.screenshotHelper = screenshotHelper
        mockBVC.viewControllerToPresent = UIViewController()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        mockBVC.appWillResignActiveNotification()
        XCTAssertFalse(screenshotHelper.takeScreenshotCalled)
    }

    func testOpenURLInNewTab_withPrivateModeEnabled() {
        let subject = createSubject()

        subject.openURLInNewTab(nil, isPrivate: true)
        XCTAssertTrue(tabManager.addTabWasCalled)
        XCTAssertNotNil(tabManager.selectedTab)
        guard let selectedTab = tabManager.selectedTab else {
            XCTFail("selected tab was nil")
            return
        }
        XCTAssertTrue(selectedTab.isPrivate)
    }

    @MainActor
    func testOpenURLInNewTab_usesSelectedNormalGroupOnlyWhenEnabled() async throws {
        let groups = TabGroupManager(storage: MockTabGroupStorage())
        try await groups.restore()
        tabManager.tabGroupManager = groups
        let actualGroup = try groups.createGroup(title: "Browser")
        let trayGroup = try groups.createGroup(title: "Tray")
        _ = try groups.openGroup(trayGroup, in: tabManager.windowUUID)
        let selected = MockTab(profile: profile, windowUUID: tabManager.windowUUID)
        groups.registerTab(selected)
        try groups.moveTab(selected, to: actualGroup)
        tabManager.normalTabs = [selected]
        tabManager.tabs = [selected]
        for enabled in [true, false] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: enabled) }
            tabManager.selectedTab = selected
            let controller = TabGroupsSessionStore.controller(for: tabManager.windowUUID, tabManager: tabManager)
            controller?.selectGroup(id: trayGroup)
            defer { TabGroupsSessionStore.removeController(for: tabManager.windowUUID) }
            let subject = createSubject()

            let tab = subject.openURLInNewTab(nil)

            XCTAssertEqual(tab.groupID, enabled ? actualGroup : nil)
            let privateTab = subject.openURLInNewTab(nil, isPrivate: true)
            XCTAssertNil(privateTab.groupID)
        }
        try await groups.savePendingChanges()
    }

    @MainActor
    func testNewTabEntryPoints_inheritSourceGroupWithDifferentTrayDestination() async throws {
        let groups = TabGroupManager(storage: MockTabGroupStorage())
        try await groups.restore()
        tabManager.tabGroupManager = groups
        let sourceGroup = try groups.createGroup(title: "Source")
        let browserGroup = try groups.createGroup(title: "Browser")
        let trayGroup = try groups.createGroup(title: "Tray")
        _ = try groups.openGroup(trayGroup, in: tabManager.windowUUID)
        let source = MockTab(profile: profile, windowUUID: tabManager.windowUUID)
        let selected = MockTab(profile: profile, windowUUID: tabManager.windowUUID)
        [source, selected].forEach { groups.registerTab($0) }
        try groups.moveTab(source, to: sourceGroup)
        try groups.moveTab(selected, to: browserGroup)
        tabManager.normalTabs = [source, selected]
        tabManager.tabs = [source, selected]
        let url = URL(string: "https://example.com/link")!
        let subject = createSubject()
        let promptHost = MockBrowserViewController(profile: profile, tabManager: tabManager)
        promptHost.viewControllerToPresent = JSPromptAlertController(title: nil, message: nil, preferredStyle: .alert)
        let navigation = UINavigationController()
        navigation.setViewControllers([subject, promptHost], animated: false)
        defer {
            subject.pendingToast = nil
            TabGroupsSessionStore.removeController(for: tabManager.windowUUID)
        }

        for enabled in [true, false] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: enabled) }
            tabManager.selectedTab = selected
            TabGroupsSessionStore.controller(for: tabManager.windowUUID, tabManager: tabManager)?
                .selectGroup(id: trayGroup)
            for isPrivate in [false, true] {
                subject.addTab(rURL: url, isPrivate: isPrivate, currentTab: source)
                XCTAssertEqual(tabManager.addedTabs.last?.groupID, enabled && !isPrivate ? sourceGroup : nil)
                subject.libraryPanelDidRequestToOpenInNewTab(url, isPrivate: isPrivate)
                XCTAssertEqual(tabManager.addedTabs.last?.groupID, enabled && !isPrivate ? browserGroup : nil)
                subject.homePanelDidRequestToOpenInNewTab(url, isPrivate: isPrivate)
                XCTAssertEqual(tabManager.addedTabs.last?.groupID, enabled && !isPrivate ? browserGroup : nil)
                subject.openRecentlyClosedSiteInNewTab(url, isPrivate: isPrivate)
                XCTAssertEqual(tabManager.addedTabs.last?.groupID, enabled && !isPrivate ? browserGroup : nil)
                tabManager.selectedTab = selected
                subject.switchToTabForURLOrOpen(url, isPrivate: isPrivate)
                XCTAssertEqual(tabManager.addedTabs.last?.groupID, enabled && !isPrivate ? browserGroup : nil)
                XCTAssertTrue(tabManager.selectedTab === selected)
            }
        }
        try await groups.savePendingChanges()
    }

    @MainActor
    func testDidSelectedTabChange_appliesExpectedUIModeToTopTabsViewController() {
        let subject = createSubject()
        let topTabsViewController = TopTabsViewController(tabManager: tabManager, profile: profile)
        let testTab = Tab(profile: profile, isPrivate: true, windowUUID: .XCTestDefaultUUID)
        let mockTabWebView = MockTabWebView(tab: testTab)
        testTab.webView = mockTabWebView
        setupNimbusToolbarRefactorTesting(isEnabled: true)

        subject.topTabsViewController = topTabsViewController

        subject.tabManager(tabManager, didSelectedTabChange: testTab, previousTab: nil, isRestoring: false)

        XCTAssertEqual(topTabsViewController.privateModeButton.tintColor, DarkTheme().colors.iconOnColor)
    }

    func test_didSelectedTabChange_fromHomepageToHomepage_triggersAppropriateDispatchAction() throws {
        let subject = createSubject()
        let testTab = Tab(profile: profile, isPrivate: true, windowUUID: .XCTestDefaultUUID)
        testTab.url = URL(string: "internal://local/about/home")!
        let mockTabWebView = MockTabWebView(tab: testTab)
        testTab.webView = mockTabWebView

        let expectation = XCTestExpectation(description: "General browser action is dispatched")
        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.tabManager(tabManager, didSelectedTabChange: testTab, previousTab: testTab, isRestoring: false)
        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions[0] as? GeneralBrowserAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? GeneralBrowserActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 4)
        XCTAssertEqual(mockStore.dispatchedModernActions.count, 2)
        XCTAssertEqual(actionType, GeneralBrowserActionType.didSelectedTabChangeToHomepage)
    }

    func testUpdateReaderModeState_whenSummarizeFeatureOn_dispatchesReaderModeStateAndLoadSummaryState() throws {
        let expectation = XCTestExpectation(description: "expect mock store to dispatch an action")
        expectation.expectedFulfillmentCount = 2
        let nimbusUtils = MockSummarizerNimbusUtils()
        nimbusUtils.isToolbarButtonEnabled = true
        let subject = createSubject(summarizerNimbusUtils: nimbusUtils)
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        tab.webView = MockTabWebView(tab: tab)

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.updateReaderModeState(for: tab, readerModeState: .active)
        wait(for: [expectation])

        XCTAssertEqual(mockStore.dispatchedModernActions.count, 1)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)

        let modernAction = try XCTUnwrap(mockStore.dispatchedModernActions.first as? ToolbarModernAction)
        guard case .readerModeStateDidChange(.active) = modernAction else {
            return XCTFail("Unexpected action \(modernAction)")
        }

        let action = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarMiddlewareAction)
        XCTAssertEqual(action.actionType as? ToolbarMiddlewareActionType, .loadSummaryState)
    }

    func testUpdateReaderModeState_whenSummarizeFeatureOff_dispatchesReaderModeStateAndCanSummarizeFalse() throws {
        let expectation = XCTestExpectation(description: "expect mock store to dispatch an action")
        expectation.expectedFulfillmentCount = 2
        let nimbusUtils = MockSummarizerNimbusUtils()
        nimbusUtils.isToolbarButtonEnabled = false
        let subject = createSubject(summarizerNimbusUtils: nimbusUtils)
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.updateReaderModeState(for: tab, readerModeState: .active)
        wait(for: [expectation])

        XCTAssertTrue(mockStore.dispatchedActions.isEmpty)
        XCTAssertEqual(mockStore.dispatchedModernActions.count, 2)

        let readerModeAction = try XCTUnwrap(mockStore.dispatchedModernActions.first as? ToolbarModernAction)
        guard case .readerModeStateDidChange(.active) = readerModeAction else {
            return XCTFail("Unexpected action \(readerModeAction)")
        }

        let canSummarizeAction = try XCTUnwrap(mockStore.dispatchedModernActions.last as? ToolbarModernAction)
        guard case .canSummarizeDidChange(false) = canSummarizeAction else {
            return XCTFail("Unexpected action \(canSummarizeAction)")
        }
    }

    func testSearchEnginesDidUpdate_dispatchesSearchEngineDidChangeAction() throws {
        let subject = createSubject()

        subject.searchEnginesDidUpdate()

        let action = try XCTUnwrap(mockStore.dispatchedModernActions.first as? SearchSettingsModernAction)
        XCTAssertEqual(action, .searchEngineDidChange)
    }

    func testHandle_withoutURL_withSelectedTab_notRestoring_opensBlankNewTab_ifTabHasURL_and_isNotHomepage() {
        let mockBVC = MockBrowserViewController(profile: profile, tabManager: tabManager)
        tabManager.selectedTab = MockTab(
            profile: profile,
            isPrivate: false,
            windowUUID: .XCTestDefaultUUID,
            isHomePage: false
        )
        tabManager.isRestoringTabs = false
        tabManager.selectedTab?.url = URL(string: "https://example.com/")
        mockBVC.handle(url: nil, isPrivate: false, options: nil)
        XCTAssertTrue(mockBVC.openBlankNewTabCalled)
    }

    func testHandleQuery_opensBlankNewTab_byDefault() throws {
        let subject = createSubject()

        subject.handle(query: "Test", isPrivate: false)

        let selectedTab = try XCTUnwrap(tabManager.selectedTab)
        XCTAssertTrue(tabManager.addTabWasCalled)
        XCTAssertFalse(selectedTab.isPrivate)
    }

    func testHandleQuery_inPrivateMode_opensPrivateBlankNewTab() throws {
        let subject = createSubject()

        subject.handle(query: "Test", isPrivate: true)

        let selectedTab = try XCTUnwrap(tabManager.selectedTab)
        XCTAssertTrue(tabManager.addTabWasCalled)
        XCTAssertTrue(selectedTab.isPrivate)
    }

    func testHandleQuery_withShouldOpenNewTabFalse_doesNotOpenNewTab() {
        let subject = createSubject()

        subject.handle(query: "Test", isPrivate: false, shouldOpenNewTab: false)

        XCTAssertFalse(tabManager.addTabWasCalled)
    }

    func testHandle_withoutURL_withSelectedTab_notRestoring_opensBlankNewTab_ifPrivateDoesNotMatch() {
        let mockBVC = MockBrowserViewController(profile: profile, tabManager: tabManager)
        tabManager.selectedTab = MockTab(
            profile: profile,
            isPrivate: false,
            windowUUID: .XCTestDefaultUUID,
            isHomePage: true
        )
        tabManager.isRestoringTabs = false
        mockBVC.handle(url: nil, isPrivate: true, options: nil)
        XCTAssertTrue(mockBVC.openBlankNewTabCalled)
    }

    func testShouldFocusLocationTextField_true_whenPrivateMatches_andIsFxHome() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, isPrivate: false, windowUUID: .XCTestDefaultUUID, isHomePage: true)
        XCTAssertTrue(subject.shouldFocusLocationTextField(for: tab, isPrivate: false))
    }

    func testShouldFocusLocationTextField_true_whenPrivateMatches_andUrlIsNil() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, isPrivate: false, windowUUID: .XCTestDefaultUUID, isHomePage: false)
        XCTAssertTrue(subject.shouldFocusLocationTextField(for: tab, isPrivate: false))
    }

    func testShouldFocusLocationTextField_false_whenPrivateMismatch() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, isPrivate: false, windowUUID: .XCTestDefaultUUID, isHomePage: false)
        XCTAssertFalse(subject.shouldFocusLocationTextField(for: tab, isPrivate: true))
    }

    func testShouldFocusLocationTextField_false_whenHasURL_andNotFxHome() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, isPrivate: true, windowUUID: .XCTestDefaultUUID, isHomePage: false)
        tab.url = URL(string: "https://example.com/")
        XCTAssertFalse(subject.shouldFocusLocationTextField(for: tab, isPrivate: true))
    }

    // MARK: - Handle PDF

    func testHandlePDFDownloadRequest_doesntDocumentLoadingView_whenTabNotSelected() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let request = URLRequest(url: URL(fileURLWithPath: "test"))

        subject.handlePDFDownloadRequest(request: request, tab: tab, filename: "test")
        XCTAssertEqual(browserCoordinator.showDocumentLoadingCalled, 0)
    }

    func testHandlePDFDownloadRequest_showDocumentLoadingView_whenTabSelected() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let request = URLRequest(url: URL(fileURLWithPath: "test"))

        tabManager.selectedTab = tab
        subject.handlePDFDownloadRequest(request: request, tab: tab, filename: "test")

        XCTAssertEqual(browserCoordinator.showDocumentLoadingCalled, 1)
    }

    func testHandlePDFDownloadRequest_callsEnqueueDocumentOnTab() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let request = URLRequest(url: URL(fileURLWithPath: "test"))

        subject.handlePDFDownloadRequest(request: request, tab: tab, filename: "test")

        XCTAssertEqual(tab.enqueueDocumentCalled, 1)
        XCTAssertNotNil(tab.temporaryDocument)
    }

    // MARK: - Start At Home
    func test_browserDidBecomeActive_triggersAppropriateDispatchAction() throws {
        let subject = createSubject()
        let expectation = XCTestExpectation(description: "Start at home action is dispatched")
        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.browserDidBecomeActive()
        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? StartAtHomeAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? StartAtHomeActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, StartAtHomeActionType.didBrowserBecomeActive)
    }

    // MARK: - Shake motion
    func testMotionEnded_withShakeGestureEnabled_showsSummaryPanel() throws {
        profile.prefs.setBool(true, forKey: PrefsKeys.Summarizer.shakeGestureEnabled)
        setupSummarizedShakeGestureForTesting(isEnabled: true)
        let subject = createSubject()
        let expectation = XCTestExpectation(description: "General browser action is dispatched")
        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        subject.motionEnded(.motionShake, with: nil)
        wait(for: [expectation], timeout: 1)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? GeneralBrowserAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? GeneralBrowserActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, GeneralBrowserActionType.shakeMotionEnded)
    }

    func testMotionEnded_withShakeGestureDisabled_doesNotShowSummaryPanel() async {
        profile.prefs.setBool(false, forKey: PrefsKeys.Summarizer.shakeGestureEnabled)
        setupSummarizedShakeGestureForTesting(isEnabled: false)
        let subject = createSubject()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        subject.motionEnded(.motionShake, with: nil)
        try? await Task.sleep(nanoseconds: 100_000_000)
        let showSummarizerWasDispatched = mockStore.dispatchedActions.contains { action in
            guard let action = action as? GeneralBrowserAction,
                  let actionType = action.actionType as? GeneralBrowserActionType else { return false }
            if case .showSummarizer = actionType { return true }
            return false
        }
        XCTAssertFalse(showSummarizerWasDispatched)
    }

    func testMotionEnded_withGestureNotShake_doesntShowSummarizePanel() {
        let subject = createSubject()

        subject.motionEnded(.remoteControlBeginSeekingBackward, with: nil)

        XCTAssertEqual(browserCoordinator.showSummarizePanelCalled, 0)
    }
    // MARK: - Zero Search State

    func test_tapOnHomepageSearchBarAction_withBVCState_triggersGeneralBrowserAction() throws {
        let subject = createSubject()
        let navigationAction = NavigationBrowserAction(
            navigationDestination: NavigationDestination(.homepageZeroSearch),
            windowUUID: .XCTestDefaultUUID,
            actionType: NavigationBrowserActionType.tapOnHomepageSearchBar
        )

        let newState = BrowserViewControllerState.reducer.legacyReducer(
            BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            navigationAction
        )
        let lens = BrowserViewControllerLens(
            browserViewControllerState: newState,
            homepageSearchBarState: SearchBarState(windowUUID: .XCTestDefaultUUID)
        )
        subject.newState(state: lens)

        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.first(where: { $0 is GeneralBrowserAction }) as? GeneralBrowserAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? GeneralBrowserActionType)
        XCTAssertEqual(actionType, GeneralBrowserActionType.enteredZeroSearchScreen)
        XCTAssertEqual(actionCalled.windowUUID, .XCTestDefaultUUID)
    }

    func test_didTapButtonToolbarAction_withHomepageSearch_andSearchButtonType_triggersGeneralBrowserAction() throws {
        setupStoreForSearchBar()
        let subject = createSubject()

        let newState = BrowserViewControllerState.reducer.legacyReducer(
            BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            ToolbarMiddlewareAction(
                buttonType: .search,
                windowUUID: .XCTestDefaultUUID,
                actionType: ToolbarMiddlewareActionType.didTapButton
            )
        )
        let lens = BrowserViewControllerLens(
            browserViewControllerState: newState,
            homepageSearchBarState: SearchBarState(windowUUID: .XCTestDefaultUUID)
        )
        subject.newState(state: lens)

        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.first(where: { $0 is GeneralBrowserAction }) as? GeneralBrowserAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? GeneralBrowserActionType)
        XCTAssertEqual(actionType, GeneralBrowserActionType.enteredZeroSearchScreen)
        XCTAssertEqual(actionCalled.windowUUID, .XCTestDefaultUUID)
    }

    func test_didTapButtonToolbarAction_withHomepageSearch_andNoSearchButtonType_doesNotTriggersGeneralBrowserAction() {
        setupStoreForSearchBar()
        let subject = createSubject()

        let newState = BrowserViewControllerState.reducer.legacyReducer(
            BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            ToolbarMiddlewareAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: ToolbarMiddlewareActionType.didTapButton
            )
        )
        let lens = BrowserViewControllerLens(
            browserViewControllerState: newState,
            homepageSearchBarState: SearchBarState(windowUUID: .XCTestDefaultUUID)
        )
        subject.newState(state: lens)

        let didEnteredZeroSearchScreenDispatched = mockStore.dispatchedActions.contains { action in
            guard let action = action as? GeneralBrowserAction,
                  let actionType = action.actionType as? GeneralBrowserActionType else { return false }
            if case .enteredZeroSearchScreen = actionType {
                XCTFail("Expected entered zero search screen to not dispatch")
                return true
            }
            return false
        }
        XCTAssertFalse(didEnteredZeroSearchScreenDispatched)
    }

    func test_didTapButtonToolbarAction_withoutHomepageSearch_andSearchButtonType_doesNotTriggersGeneralBrowserAction() {
        let subject = createSubject()

        let newState = BrowserViewControllerState.reducer.legacyReducer(
            BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            ToolbarMiddlewareAction(
                buttonType: .search,
                windowUUID: .XCTestDefaultUUID,
                actionType: ToolbarMiddlewareActionType.didTapButton
            )
        )
        let lens = BrowserViewControllerLens(
            browserViewControllerState: newState,
            homepageSearchBarState: SearchBarState(windowUUID: .XCTestDefaultUUID)
        )
        subject.newState(state: lens)

        let didEnteredZeroSearchScreenDispatched = mockStore.dispatchedActions.contains { action in
            guard let action = action as? GeneralBrowserAction,
                  let actionType = action.actionType as? GeneralBrowserActionType else { return false }
            if case .enteredZeroSearchScreen = actionType {
                XCTFail("Expected entered zero search screen to not dispatch")
                return true
            }
            return false
        }
        XCTAssertFalse(didEnteredZeroSearchScreenDispatched)
    }

    func test_didTapButtonToolbarAction_withoutHomepageSearch_andNoSearchButtonType_doesNotTriggersGeneralBrowserAction() {
        let subject = createSubject()

        let newState = BrowserViewControllerState.reducer.legacyReducer(
            BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            ToolbarMiddlewareAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: ToolbarMiddlewareActionType.didTapButton
            )
        )
        let lens = BrowserViewControllerLens(
            browserViewControllerState: newState,
            homepageSearchBarState: SearchBarState(windowUUID: .XCTestDefaultUUID)
        )
        subject.newState(state: lens)

        let didEnteredZeroSearchScreenDispatched = mockStore.dispatchedActions.contains { action in
            guard let action = action as? GeneralBrowserAction,
                  let actionType = action.actionType as? GeneralBrowserActionType else { return false }
            if case .enteredZeroSearchScreen = actionType {
                XCTFail("Expected entered zero search screen to not dispatch")
                return true
            }
            return false
        }
        XCTAssertFalse(didEnteredZeroSearchScreenDispatched)
    }

    func testNewState_whenSummarizeDisplayRequested() {
        let subject = createSubject()

        let newState = BrowserViewControllerState.reducer.legacyReducer(
            BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            GeneralBrowserAction(
                summarizerConfig: .defaultConfig,
                windowUUID: .XCTestDefaultUUID,
                actionType: GeneralBrowserActionType.showSummarizer
            )
        )
        let lens = BrowserViewControllerLens(
            browserViewControllerState: newState,
            homepageSearchBarState: SearchBarState(windowUUID: .XCTestDefaultUUID)
        )
        subject.newState(state: lens)

        XCTAssertEqual(browserCoordinator.showSummarizePanelCalled, 1)
    }

    func testWillNavigateAway_withValidTab_takesScreenshotAsynchronously() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let expectation = XCTestExpectation(description: "Screenshot should be taken asynchronously")

        screenshotHelper.onTakeScreenshot = {
            expectation.fulfill()
        }

        subject.willNavigateAway(from: tab)

        // Screenshot should not be taken immediately due to async dispatch
        XCTAssertFalse(screenshotHelper.takeScreenshotCalled)

        wait(for: [expectation], timeout: 2.0)
        XCTAssertTrue(screenshotHelper.takeScreenshotCalled)
    }

    func testWillNavigateAway_withNilTab_doesNotTakeScreenshot() {
        let subject = createSubject()

        subject.willNavigateAway(from: nil)

        XCTAssertFalse(screenshotHelper.takeScreenshotCalled)
    }

    // MARK: - Record visit observation for History Panel

    func testRecordVisitObservationIsCalledForNavigateInNewTabWithTitle() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        let url = URL(string: "https://example.com/")
        mockTabWebView.loadedURL = url
        tab.webView = mockTabWebView

        subject.navigateInTab(tab: tab, to: nil, webViewStatus: .title)

        XCTAssertEqual(recordVisitManager.recordVisitCalled, 1)
        XCTAssertNotNil(recordVisitManager.lastVisitObservation)
    }

    func testRecordVisitObservationIsCalledForNavigateInNewTabWithURL() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        let url = URL(string: "https://example.com/")
        mockTabWebView.loadedURL = url
        tab.webView = mockTabWebView

        subject.navigateInTab(tab: tab, to: nil, webViewStatus: .url)

        XCTAssertEqual(recordVisitManager.recordVisitCalled, 1)
        XCTAssertNotNil(recordVisitManager.lastVisitObservation)
    }

    func testRecordVisitObservationIsNotCalledForInternalURL() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        let url = URL(string: "http://localhost:\(AppInfo.webserverPort)/")
        mockTabWebView.loadedURL = url
        tab.webView = mockTabWebView

        subject.navigateInTab(tab: tab, to: nil, webViewStatus: .title)

        XCTAssertEqual(recordVisitManager.recordVisitCalled, 0)
        XCTAssertNil(recordVisitManager.lastVisitObservation)
    }

    func testRecordVisitObservationIsNotCalledForFileURL() {
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        let url = URL(fileURLWithPath: "/tmp/test.html")
        mockTabWebView.loadedURL = url
        tab.webView = mockTabWebView

        subject.navigateInTab(tab: tab, to: nil, webViewStatus: .title)

        XCTAssertEqual(recordVisitManager.recordVisitCalled, 0)
        XCTAssertNil(recordVisitManager.lastVisitObservation)
    }

    func testResetObservationIsCalledForAddNewTabAction() throws {
        let subject = createSubject()

        let action = GeneralBrowserAction(windowUUID: .XCTestDefaultUUID,
                                          actionType: GeneralBrowserActionType.addNewTab)
        let newState = BrowserViewControllerState.reducer.legacyReducer(
            BrowserViewControllerState(windowUUID: .XCTestDefaultUUID), action)
        let lens = BrowserViewControllerLens(
            browserViewControllerState: newState,
            homepageSearchBarState: SearchBarState(windowUUID: .XCTestDefaultUUID)
        )
        subject.newState(state: lens)

        XCTAssertEqual(recordVisitManager.resetVisitCalled, 1)
        XCTAssertNil(recordVisitManager.lastVisitObservation)
    }

    // MARK: - rebuildNativeErrorPageStateIfNeeded

    func testRebuildNativeErrorPageStateIfNeeded_validWaybackURL_dispatchesReceivedError() {
        let subject = createSubject()
        let waybackCode = Int(CFNetworkErrors.cfurlErrorCannotFindHost.rawValue)
        let errorPageURL = URL(
            string: "\(InternalURL.baseUrl)/\(InternalURL.Path.errorpage.rawValue)"
            + "?url=https%3A%2F%2Fexample.com&code=\(waybackCode)"
        )!

        subject.rebuildNativeErrorPageStateIfNeeded(for: errorPageURL)

        guard let dispatchedAction = mockStore.dispatchedActions.last as? NativeErrorPageAction else {
            XCTFail("Expected a NativeErrorPageAction to be dispatched")
            return
        }
        XCTAssertEqual(dispatchedAction.actionType as? NativeErrorPageActionType, .receivedError)
        XCTAssertEqual(dispatchedAction.networkError?.code, waybackCode)
        XCTAssertEqual(
            dispatchedAction.networkError?.userInfo[NSURLErrorFailingURLErrorKey] as? URL,
            URL(string: "https://example.com")
        )
    }

    func testRebuildNativeErrorPageStateIfNeeded_missingCodeParam_doesNotDispatch() {
        let subject = createSubject()
        let errorPageURL = URL(
            string: "\(InternalURL.baseUrl)/\(InternalURL.Path.errorpage.rawValue)"
            + "?url=https%3A%2F%2Fexample.com"
        )!

        subject.rebuildNativeErrorPageStateIfNeeded(for: errorPageURL)

        XCTAssertTrue(mockStore.dispatchedActions.isEmpty)
    }

    func testRebuildNativeErrorPageStateIfNeeded_missingURLParam_doesNotDispatch() {
        let subject = createSubject()
        let waybackCode = Int(CFNetworkErrors.cfurlErrorCannotFindHost.rawValue)
        let errorPageURL = URL(
            string: "\(InternalURL.baseUrl)/\(InternalURL.Path.errorpage.rawValue)"
            + "?code=\(waybackCode)"
        )!

        subject.rebuildNativeErrorPageStateIfNeeded(for: errorPageURL)

        XCTAssertTrue(mockStore.dispatchedActions.isEmpty)
    }

    // MARK: - ReaderMode

    func testReaderModeBar_didSelectSummarizeButton_dispatchesGeneralBrowserAction() throws {
        let subject = createSubject()

        subject.readerModeBar(ReaderModeBarView(frame: .zero), didSelectButton: .summarizer)

        let dispatchAction = try XCTUnwrap(mockStore.dispatchedActions.first as? GeneralBrowserAction)
        let dispatchActionType = try XCTUnwrap(dispatchAction.actionType as? GeneralBrowserActionType)
        XCTAssertEqual(dispatchActionType, GeneralBrowserActionType.didTapReaderModeBarSummarizerButton)
    }

    func testNewState_whenSelectedTabIsNotReaderModePage_andReaderModeStateIsStillActive_hidesReaderModeBar() {
        let subject = createSubject()
        setupSelectedTabWithReaderMode(url: URL(string: "https://example.com/article"), readerModeState: .active)
        subject.readerModeBar = ReaderModeBarView(frame: .zero)

        let lens = BrowserViewControllerLens(
            browserViewControllerState: BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            homepageSearchBarState: SearchBarState(windowUUID: .XCTestDefaultUUID)
        )
        subject.newState(state: lens)

        XCTAssertNil(subject.readerModeBar)
    }

    func testNewState_whenSelectedTabIsReaderModePage_andReaderModeStateIsNotActiveYet_showsReaderModeBar() {
        let subject = createSubject()
        let readerModeURL = URL(string: "https://example.com/article")?
            .encodeReaderModeURL(ReaderModeSchemeHandler.baseURL)
        setupSelectedTabWithReaderMode(url: readerModeURL, readerModeState: .available)

        let lens = BrowserViewControllerLens(
            browserViewControllerState: BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            homepageSearchBarState: SearchBarState(windowUUID: .XCTestDefaultUUID)
        )
        subject.newState(state: lens)

        XCTAssertNotNil(subject.readerModeBar)
    }

    // MARK: - Toolbar

    @MainActor
    func testAddressToolbarDidHideEditingAccessoryButton_dismissesGoogleLensTipAndCancelsObservation() {
        let subject = MockBrowserViewController(profile: profile, tabManager: tabManager)
        let tipViewController = UIViewController()
        let observationTask = Task<Void, Never> { }
        subject.googleLensTipViewController = tipViewController
        subject.viewControllerToPresent = tipViewController
        subject.googleLensTipObservationTask = observationTask

        subject.addressToolbarDidHideEditingAccessoryButton()

        XCTAssertEqual(subject.dismissCalled, 1)
        XCTAssertNil(subject.googleLensTipViewController)
        XCTAssertTrue(observationTask.isCancelled)
        XCTAssertNil(subject.googleLensTipObservationTask)
    }

    @MainActor
    func testAddressToolbarDidHideEditingAccessoryButton_cancelsPendingTipWithoutDismissingAnotherModal() {
        let subject = MockBrowserViewController(profile: profile, tabManager: tabManager)
        let otherViewController = UIViewController()
        let observationTask = Task<Void, Never> { }
        subject.viewControllerToPresent = otherViewController
        subject.googleLensTipObservationTask = observationTask

        subject.addressToolbarDidHideEditingAccessoryButton()

        XCTAssertEqual(subject.dismissCalled, 0)
        XCTAssertTrue(subject.presentedViewController === otherViewController)
        XCTAssertTrue(observationTask.isCancelled)
        XCTAssertNil(subject.googleLensTipObservationTask)
    }

    func testToolbarLongPressMenu_hasExpectedSectionsAndActions() throws {
        let gleanWrapper = MockGleanWrapper()
        let subject = createSubject(gleanWrapper: gleanWrapper)
        let menu = try XCTUnwrap(subject.contextMenu(for: .tabs))
        let sections = try menu.children.map { try XCTUnwrap($0 as? UIMenu) }
        let tabActions = try sections[0].children.map { try XCTUnwrap($0 as? UIAction) }
        let closeAction = try XCTUnwrap(sections[1].children.first as? UIAction)
        let savedMetric = try XCTUnwrap(
            gleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.TabTrayLongPressExtra>
        )

        XCTAssertEqual(sections.map(\.children.count), [2, 1])
        XCTAssertEqual(
            tabActions.map(\.title),
            [String.KeyboardShortcuts.NewTab, String.KeyboardShortcuts.NewPrivateTab]
        )
        XCTAssertEqual(closeAction.title, String.Toolbars.TabToolbarLongPressActionsMenu.CloseThisTabButton)
        XCTAssertEqual(closeAction.attributes, .destructive)
        XCTAssert(savedMetric === GleanMetrics.Toolbar.tabTrayLongPress)
    }

    func testLocationBarContextMenu_copyAddressActionHasExpectedIdentifier() throws {
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        tab.url = URL(string: "https://mozilla.org")
        tabManager.selectedTab = tab
        let subject = createSubject()

        let menu = try XCTUnwrap(subject.contextMenu(for: .locationView))
        let section = try XCTUnwrap(menu.children.first as? UIMenu)
        let copyAddressAction = try XCTUnwrap(
            section.children
                .compactMap { $0 as? UIAction }
                .first { $0.title == String.CopyAddressTitle }
        )

        XCTAssertEqual(
            copyAddressAction.accessibilityIdentifier,
            AccessibilityIdentifiers.Photon.copyAddressAction
        )
    }

    func testLocationBarContextMenu_withoutAvailableActions_returnsNil() {
        let pasteboardItems = UIPasteboard.general.items
        UIPasteboard.general.items = []
        defer { UIPasteboard.general.items = pasteboardItems }

        let subject = createSubject()

        XCTAssertNil(subject.contextMenu(for: .locationView))
    }

    @MainActor
    private func createTabGroupManager() async throws -> TabGroupManager {
        let groups = TabGroupManager(storage: MockTabGroupStorage())
        try await groups.restore()
        tabManager.tabGroupManager = groups
        tabManager.normalTabs.forEach { groups.registerTab($0) }
        trackForMemoryLeaks(groups)
        addTeardownBlock { @MainActor [weak tabManager, weak groups] in
            try await groups?.savePendingChanges()
            tabManager?.tabGroupManager = nil
        }
        return groups
    }

    func testNativeToolbarTabsMenuShowsGroupsAndMoveDestinations() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: subject.windowUUID)
        tabManager.selectedTab = tab
        tabManager.normalTabs = [tab]
        _ = try await createTabGroupManager()
        let controller = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: subject.windowUUID, tabManager: tabManager))
        defer { TabGroupsSessionStore.removeController(for: subject.windowUUID) }
        controller.createGroup(name: "Work", icon: .sfSymbol("bag.fill"), tabIDs: [tab.tabUUID], normalTabIDs: [tab.tabUUID])

        let menu = try XCTUnwrap(subject.contextMenu(for: .tabs))
        let sections = menu.children.compactMap { $0 as? UIMenu }
        XCTAssertEqual(sections.map(\.children.count), [2, 2, 2])
        let groupMenus = sections[1].children.compactMap { $0 as? UIMenu }
        XCTAssertEqual(groupMenus.map(\.title),
                       [String.Toolbars.TabToolbarLongPressActionsMenu.SwitchTabGroups,
                        String.Toolbars.TabToolbarLongPressActionsMenu.MoveToTabGroup])
        let expectedSwitch = try XCTUnwrap(UIImage(systemName: "rectangle.portrait.on.rectangle.portrait.angled")?.pngData())
        let expectedPhone = try XCTUnwrap(UIImage(named: StandardImageIdentifiers.Large.deviceMobileGradient)?.pngData())
        let expectedNewGroup = try XCTUnwrap(UIImage(named: StandardImageIdentifiers.Large.newTabGroup)?.pngData())
        XCTAssertEqual(try XCTUnwrap(groupMenus.first?.image?.pngData()), expectedSwitch)
        for (index, destinationMenu) in groupMenus.enumerated() {
            let destinations = menuActions(in: destinationMenu)
            XCTAssertEqual(destinations.map(\.title),
                           [String(format: String.TabGroups.UngroupedTabsTitle, "0"),
                            "Work",
                            index == 0 ? String.TabGroups.NewTabGroupSwitcherMenu : String.TabGroups.NewTabGroupMenu])
            XCTAssertEqual(destinations[1].state, .on)
            XCTAssertEqual(try XCTUnwrap(destinations[0].image?.pngData()), expectedPhone)
            XCTAssertEqual(destinations[0].image?.renderingMode, .alwaysOriginal)
            XCTAssertNotNil(destinations[1].image)
            XCTAssertEqual(destinations[1].image?.renderingMode, .alwaysOriginal)
            XCTAssertEqual(try XCTUnwrap(destinations[2].image?.pngData()), expectedNewGroup)
        }
        let closureActions = menuActions(in: sections[2])
        XCTAssertEqual(closureActions.first?.title, String(format: .TabGroups.CloseAllTabs, "1"))
        XCTAssertTrue(closureActions.allSatisfy { $0.attributes.contains(.destructive) })
    }

    func testNativeToolbarMoveDisablesForeignGroupWhileSwitchRemainsAvailable() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: subject.windowUUID)
        tabManager.selectedTab = tab
        tabManager.normalTabs = [tab]
        let groups = try await createTabGroupManager()
        let foreignGroup = try groups.createGroup(title: "Other Window")
        _ = try groups.openGroup(foreignGroup, in: UUID())
        defer { TabGroupsSessionStore.removeController(for: subject.windowUUID) }

        let menu = try XCTUnwrap(subject.contextMenu(for: .tabs))
        let groupSection = try XCTUnwrap(menu.children[1] as? UIMenu)
        let switchMenu = try XCTUnwrap(groupSection.children.first as? UIMenu)
        let moveMenu = try XCTUnwrap(groupSection.children.last as? UIMenu)
        let switchDestination = try XCTUnwrap(menuActions(in: switchMenu).first { $0.title == "Other Window" })
        let moveDestination = try XCTUnwrap(menuActions(in: moveMenu).first { $0.title == "Other Window" })

        XCTAssertFalse(switchDestination.attributes.contains(.disabled))
        XCTAssertTrue(moveDestination.attributes.contains(.disabled))
    }

    @available(iOS 16.0, *)
    func testNativeToolbarNewGroupActions_forwardCreationAndMoveToNavigationHandler() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: subject.windowUUID)
        tabManager.selectedTab = tab
        tabManager.normalTabs = [tab]
        _ = try await createTabGroupManager()
        let controller = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: subject.windowUUID, tabManager: tabManager))
        defer { TabGroupsSessionStore.removeController(for: subject.windowUUID) }
        controller.createGroup(name: "Work", tabIDs: [tab.tabUUID], normalTabIDs: [tab.tabUUID])
        let menu = try XCTUnwrap(subject.contextMenu(for: .tabs))
        let groupSection = try XCTUnwrap(menu.children[1] as? UIMenu)
        let destinationMenus = groupSection.children.compactMap { $0 as? UIMenu }
        XCTAssertEqual(destinationMenus.count, 2)

        for (index, destinationMenu) in destinationMenus.enumerated() {
            let newGroup = try XCTUnwrap(menuActions(in: destinationMenu).first {
                $0.identifier.rawValue == "tabGroupsToolbar.newGroup"
            })

            newGroup.performWithSender(nil, target: nil)

            XCTAssertEqual(browserCoordinator.showNewTabGroupEditorCalled, index + 1)
            XCTAssertNil(browserCoordinator.showNewTabGroupEditorURL)
            XCTAssertEqual(browserCoordinator.showNewTabGroupEditorMovingTabID, index == 0 ? nil : tab.tabUUID)
        }
    }

    @available(iOS 16.0, *)
    func testNativeToolbarTabsMenuSwitchesAndMovesActiveTab() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        let subject = createSubject()
        let mobileTab = MockTab(profile: profile, windowUUID: subject.windowUUID)
        let groupTab = MockTab(profile: profile, windowUUID: subject.windowUUID)
        tabManager.normalTabs = [mobileTab, groupTab]
        tabManager.selectedTab = mobileTab
        tabManager.tabsByUUID[groupTab.tabUUID] = groupTab
        _ = try await createTabGroupManager()
        let controller = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: subject.windowUUID, tabManager: tabManager))
        defer { TabGroupsSessionStore.removeController(for: subject.windowUUID) }
        let groupID = try XCTUnwrap(controller.createGroup(name: "Work",
                                                           tabIDs: [groupTab.tabUUID],
                                                           normalTabIDs: [mobileTab.tabUUID, groupTab.tabUUID]))
        controller.selectGroup(id: nil)

        let menu = try XCTUnwrap(subject.contextMenu(for: .tabs))
        let groupSection = try XCTUnwrap(menu.children[1] as? UIMenu)
        let switchMenu = try XCTUnwrap(groupSection.children.first as? UIMenu)
        let groupAction = try XCTUnwrap(menuActions(in: switchMenu).first { $0.title == "Work" })
        let selection = expectation(description: "Group selected after opening")
        controller.onChange = { _ in selection.fulfill() }
        groupAction.performWithSender(nil, target: nil)
        await fulfillment(of: [selection], timeout: 5)
        controller.onChange = nil

        XCTAssertEqual(controller.state.selectedGroupID, groupID)
        XCTAssertEqual(tabManager.selectedTab?.tabUUID, groupTab.tabUUID)

        let updatedMenu = try XCTUnwrap(subject.contextMenu(for: .tabs))
        let actionsSection = try XCTUnwrap(updatedMenu.children[1] as? UIMenu)
        let moveMenu = try XCTUnwrap(actionsSection.children.last as? UIMenu)
        let moveToMobile = try XCTUnwrap(menuActions(in: moveMenu).first)
        moveToMobile.performWithSender(nil, target: nil)

        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: tabManager.normalTabs.map(\.tabUUID)),
                       [mobileTab.tabUUID, groupTab.tabUUID])
        XCTAssertEqual(tabManager.selectedTab?.tabUUID, groupTab.tabUUID)
    }

    @available(iOS 16.0, *)
    func testNativeToolbarTabsMenu_usesBrowserGroupWhenTrayDestinationDiffers() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        let manager = ToolbarGroupClosingTabManager()
        tabManager = manager
        let subject = createSubject()
        let tabs: [Tab] = (0..<5).map { _ in MockTab(profile: profile, windowUUID: subject.windowUUID) }
        manager.tabs = tabs
        manager.normalTabs = tabs
        manager.selectedTab = tabs[0]
        manager.tabsByUUID = Dictionary(uniqueKeysWithValues: tabs.map { ($0.tabUUID, $0) })
        let groups = try await createTabGroupManager()
        let browserGroup = try groups.createGroup(title: "Browser")
        let trayGroup = try groups.createGroup(title: "Tray")
        try groups.moveTabs(Array(tabs.prefix(2)), to: browserGroup)
        try groups.moveTabs(Array(tabs.suffix(3)), to: trayGroup)
        let controller = try XCTUnwrap(TabGroupsSessionStore.controller(for: subject.windowUUID, tabManager: manager))
        defer { TabGroupsSessionStore.removeController(for: subject.windowUUID) }
        controller.selectGroup(id: trayGroup)

        let menu = try XCTUnwrap(subject.contextMenu(for: .tabs))

        XCTAssertEqual(controller.state.selectedGroupID, trayGroup)
        let groupSection = try XCTUnwrap(menu.children[1] as? UIMenu)
        let switchMenu = try XCTUnwrap(groupSection.children.first as? UIMenu)
        let destinations = menuActions(in: switchMenu)
        XCTAssertEqual(destinations.first { $0.title == "Browser" }?.state, .on)
        XCTAssertEqual(destinations.first { $0.title == "Tray" }?.state, .off)
        let closeAll = try XCTUnwrap(menuActions(in: menu).first {
            $0.identifier.rawValue == "tabGroupsToolbar.closeAllTabs"
        })
        XCTAssertEqual(closeAll.title, String(format: .TabGroups.CloseAllTabs, "2"))

        closeAll.performWithSender(nil, target: nil)

        XCTAssertEqual(manager.removedTabIDs, Array(tabs.prefix(2)).map(\.tabUUID))
    }

    func testNativeToolbarTabsMenuPreservesPrivateTabActions() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        let subject = createSubject()
        tabManager.selectedTab = MockTab(profile: profile, isPrivate: true, windowUUID: subject.windowUUID)
        _ = try await createTabGroupManager()
        let controller = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: subject.windowUUID, tabManager: tabManager))
        defer { TabGroupsSessionStore.removeController(for: subject.windowUUID) }
        controller.createGroup(name: "Work", normalTabIDs: [])

        let menu = subject.makeTabsLongPressMenu()
        let sections = menu.children.compactMap { $0 as? UIMenu }
        XCTAssertEqual(sections.map(\.children.count), [2, 1])
        XCTAssertEqual(menuActions(in: menu).map(\.title),
                       [String.KeyboardShortcuts.NewTab,
                        String.KeyboardShortcuts.NewPrivateTab,
                        String.Toolbars.TabToolbarLongPressActionsMenu.CloseThisTabButton])
    }

    func testNativeToolbarTabsMenuWithFlagOffPreservesOriginalActionsDespiteGroups() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        let subject = createSubject()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: subject.windowUUID)
        _ = try await createTabGroupManager()
        let controller = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: subject.windowUUID, tabManager: tabManager))
        defer { TabGroupsSessionStore.removeController(for: subject.windowUUID) }
        controller.createGroup(name: "Work", normalTabIDs: [])

        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        let menu = subject.makeTabsLongPressMenu()
        let sections = menu.children.compactMap { $0 as? UIMenu }
        XCTAssertEqual(sections.map(\.children.count), [2, 1])
        XCTAssertEqual(menuActions(in: menu).map(\.title),
                       [String.KeyboardShortcuts.NewTab,
                        String.KeyboardShortcuts.NewPrivateTab,
                        String.Toolbars.TabToolbarLongPressActionsMenu.CloseThisTabButton])
    }

    func testNativeToolbarTabsMenuWithoutGroupManagerPreservesOriginalActions() {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        let subject = createSubject()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: subject.windowUUID)
        tabManager.tabGroupManager = nil

        let menu = subject.makeTabsLongPressMenu()

        XCTAssertEqual(menu.children.compactMap { $0 as? UIMenu }.map(\.children.count), [2, 1])
        XCTAssertEqual(menuActions(in: menu).map(\.title),
                       [String.KeyboardShortcuts.NewTab,
                        String.KeyboardShortcuts.NewPrivateTab,
                        String.Toolbars.TabToolbarLongPressActionsMenu.CloseThisTabButton])
    }

    func testNativeToolbarTabsMenuWithoutGroupsOffersDirectCreationAndCountedClosure() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        let subject = createSubject()
        let tabs = (0..<2).map { _ in MockTab(profile: profile, windowUUID: subject.windowUUID) }
        tabManager.normalTabs = tabs
        tabManager.selectedTab = tabs[0]
        _ = try await createTabGroupManager()
        defer { TabGroupsSessionStore.removeController(for: subject.windowUUID) }

        let menu = try XCTUnwrap(subject.contextMenu(for: .tabs))
        let sections = menu.children.compactMap { $0 as? UIMenu }
        XCTAssertEqual(sections.map(\.children.count), [2, 1, 2])
        let groupAction = try XCTUnwrap(sections[1].children.first as? UIAction)
        XCTAssertEqual(groupAction.title, String.Toolbars.TabToolbarLongPressActionsMenu.MoveToNewTabGroup)
        let expectedImage = try XCTUnwrap(UIImage(systemName: "arrow.up.forward.square")?.pngData())
        XCTAssertEqual(try XCTUnwrap(groupAction.image?.pngData()), expectedImage)
        let closeAll = try XCTUnwrap(sections[2].children.first as? UIAction)
        XCTAssertEqual(closeAll.title, String(format: .TabGroups.CloseAllTabs, "2"))
        XCTAssertTrue(closeAll.attributes.contains(.destructive))
    }

    @MainActor
    func testStartNavigationButtonDoubleTapTimer_singleTap_doesNotDispatchDoubleTap() {
        let subject = createSubject()
        defer { subject.navigationHintDoubleTapTimer?.invalidate() }

        subject.startNavigationButtonDoubleTapTimer()

        XCTAssertFalse(mockStore.dispatchedModernActions.contains(where: isNavigationButtonDoubleTapped))
    }

    @MainActor
    func testStartNavigationButtonDoubleTapTimer_doubleTap_dispatchesDoubleTap() {
        let subject = createSubject()
        subject.startNavigationButtonDoubleTapTimer()
        let firstScheduledTimer = subject.navigationHintDoubleTapTimer
        subject.startNavigationButtonDoubleTapTimer()
        firstScheduledTimer?.invalidate()

        XCTAssertTrue(mockStore.dispatchedModernActions.contains(where: isNavigationButtonDoubleTapped))
    }

    private func isNavigationButtonDoubleTapped(_ action: ModernAction) -> Bool {
        guard case .navigationHintAvailabilityChanged(let canShow) = action as? ToolbarModernAction else { return false }
        return canShow
    }

    // MARK: - Key commands

    @MainActor
    func testKeyCommands_includesControlF5ForReloadIgnoringCache() throws {
        let subject = createSubject()

        let command = try XCTUnwrap(subject.keyCommands?.first {
            $0.input == UIKeyCommand.f5 && $0.modifierFlags == .control
        })

        XCTAssertEqual(command.action, #selector(BrowserViewController.reloadTabIgnoringCacheKeyCommand))
    }

    // MARK: - Tab manager restore

    @MainActor
    func testTabManagerDidRestoreTabs_withDeeplinkFlagEnabled_assignsTabDelegateForAllTabs() {
        setIsDeeplinkOptimizationRefactorEnabled(true)
        let subject = createSubject()
        let tab1 = Tab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let tab2 = Tab(profile: profile, windowUUID: .XCTestDefaultUUID)
        tabManager.tabs = [tab1, tab2]

        subject.tabManagerDidRestoreTabs(tabManager)

        XCTAssertTrue(tab1.tabDelegate === subject)
        XCTAssertTrue(tab2.tabDelegate === subject)
    }

    // MARK: - UI changes from Redux State updates

    func testSearchBarState_setsCenterSearchVisibility_whenTrue() {
        let isShowingCenterSearchBar = true
        let homepageSearchBarState = SearchBarState(
            windowUUID: .XCTestDefaultUUID,
            isShowingCenterSearchBar: isShowingCenterSearchBar,
            isHomepageVisible: true
        )

        let lens = BrowserViewControllerLens(
            browserViewControllerState: BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            homepageSearchBarState: homepageSearchBarState
        )

        let subject = createSubject()

        subject.newState(state: lens)

        XCTAssertEqual(subject.addressToolbarContainer.isHidden, isShowingCenterSearchBar)
    }

    func testSearchBarState_setsCenterSearchVisibility_whenFalse() {
        let isShowingCenterSearchBar = false
        let homepageSearchBarState = SearchBarState(
            windowUUID: .XCTestDefaultUUID,
            isShowingCenterSearchBar: isShowingCenterSearchBar,
            isHomepageVisible: true
        )

        let lens = BrowserViewControllerLens(
            browserViewControllerState: BrowserViewControllerState(windowUUID: .XCTestDefaultUUID),
            homepageSearchBarState: homepageSearchBarState
        )

        let subject = createSubject()

        subject.newState(state: lens)

        XCTAssertEqual(subject.addressToolbarContainer.isHidden, isShowingCenterSearchBar)
    }

    // MARK: - Private

    private func menuActions(in menu: UIMenu) -> [UIAction] {
        menu.children.flatMap { element -> [UIAction] in
            if let action = element as? UIAction { return [action] }
            if let submenu = element as? UIMenu { return menuActions(in: submenu) }
            return []
        }
    }

    private func createSubject(gleanWrapper: GleanWrapper = DefaultGleanWrapper(),
                               summarizerNimbusUtils: SummarizerNimbusUtils = DefaultSummarizerNimbusUtils(),
                               file: StaticString = #filePath,
                               line: UInt = #line) -> BrowserViewController {
        let subject = BrowserViewController(profile: profile,
                                            tabManager: tabManager,
                                            gleanWrapper: gleanWrapper,
                                            appStartupTelemetry: appStartupTelemetry,
                                            summarizerNimbusUtils: summarizerNimbusUtils,
                                            recordVisitManager: recordVisitManager)
        screenshotHelper = MockScreenshotHelper(controller: subject)
        subject.screenshotHelper = screenshotHelper
        subject.navigationHandler = browserCoordinator
        subject.browserDelegate = browserCoordinator

        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }

    private func setupSelectedTabWithReaderMode(url: URL?, readerModeState: ReaderModeState) {
        let tab = MockTab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let readerMode = ReaderMode(tab: tab)
        readerMode.state = readerModeState
        tab.addContentScript(readerMode, name: ReaderMode.name())
        tab.url = url
        tabManager.selectedTab = tab
    }

    private func setupNimbusToolbarRefactorTesting(isEnabled: Bool) {
        FxNimbus.shared.features.toolbarRefactorFeature.with { _ in
            return ToolbarRefactorFeature()
        }
    }

    private func setIsSwipingTabsEnabled(_ isEnabled: Bool) {
        FxNimbus.shared.features.toolbarRefactorFeature.with { _ in
            return ToolbarRefactorFeature()
        }
    }

    private func setIsHostedSummarizerEnabled(_ isEnabled: Bool) {
        FxNimbus.shared.features.hostedSummarizerFeature.with { _ in
            return HostedSummarizerFeature()
        }
    }

    private func setIsDeeplinkOptimizationRefactorEnabled(_ isEnabled: Bool) {
        FxNimbus.shared.features.deeplinkOptimizationRefactorFeature.with { _ in
            return DeeplinkOptimizationRefactorFeature(enabled: isEnabled)
        }
    }

    private func setupSummarizedShakeGestureForTesting(isEnabled: Bool) {
        FxNimbus.shared.features.hostedSummarizerFeature.with { _ in
            return HostedSummarizerFeature(enabled: isEnabled, shakeGesture: isEnabled)
        }
    }

    private func setupNimbusNativeErrorPageTesting(isEnabled: Bool) {
        FxNimbus.shared.features.nativeErrorPageFeature.with { _ in
            return NativeErrorPageFeature(enabled: isEnabled)
        }
    }

    /// We need to set up the state for the homepage search bar in order to test method that relies on this state.
    func setupStoreForSearchBar() {
        let initialHomepageState = HomepageState
            .reducer.legacyReducer(
                HomepageState(windowUUID: .XCTestDefaultUUID),
                HomepageAction(
                    windowUUID: .XCTestDefaultUUID,
                    actionType: HomepageActionType.viewWillAppear
                )
            )
        let newHomepageState = HomepageState
            .reducer.legacyReducer(
                initialHomepageState,
                HomepageAction(
                    isCenterSearchEnabled: true,
                    windowUUID: .XCTestDefaultUUID,
                    actionType: HomepageMiddlewareActionType.configuredSearchBar
                )
            )
        mockStore = MockStoreForMiddleware(state: AppState(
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
        ))
        StoreTestUtilityHelper.setupStore(with: mockStore)
    }

    // MARK: - StoreTestUtility
    func setupAppState() -> Client.AppState {
        let appState = AppState(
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
        self.appState = appState
        return appState
    }
}

class MockScreenshotHelper: ScreenshotHelper {
    var takeScreenshotCalled = false
    var onTakeScreenshot: (() -> Void)?

    override func takeScreenshot(_ tab: Tab,
                                 windowUUID: WindowUUID,
                                 screenshotBounds: CGRect) {
        takeScreenshotCalled = true
        onTakeScreenshot?()
    }
}

class MockAppStartupTelemetry: AppStartupTelemetry {
    var sendStartupTelemetryCalled = 0

    func sendStartupTelemetry() {
        sendStartupTelemetryCalled += 1
    }
}

private final class ToolbarGroupClosingTabManager: MockTabManager {
    private(set) var removedTabIDs: [TabUUID] = []

    override func removeTabs(_ tabs: [Tab]) {
        removedTabIDs = tabs.map(\.tabUUID)
    }
}
