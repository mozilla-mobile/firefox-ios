// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import XCTest
import TestKit

@testable import Client

final class TabManagerMiddlewareTests: XCTestCase, StoreTestUtility, FeatureFlagTestUtility {
    internal var mockProfile: MockProfile!
    internal var mockNimbusLayer: MockNimbusFeatureFlagLayer!
    private var mockPinnedSites: MockablePinnedSites!
    private var mockWindowManager: MockWindowManager!
    private var mockTabsPanelTelemetry: MockTabsPanelTelemetry!
    var mockStore: MockStoreForMiddleware<AppState>!
    private var mockTabManager: MockTabManager!
    private var mockSummarizerConfigFactory: MockSummarizerConfigFactory!
    private var appState: AppState!
    private let homepageURLString = "internal://local/about/home"

    @MainActor
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()

        setIsHostedSummaryEnabled(false)
        mockSummarizerConfigFactory = MockSummarizerConfigFactory()

        mockPinnedSites = MockablePinnedSites()
        mockProfile = makeProfile(injectedPinnedSites: mockPinnedSites)
        mockNimbusLayer = MockNimbusFeatureFlagLayer()
        mockTabManager = MockTabManager()
        mockTabManager.recentlyAccessedNormalTabs = [createTab(profile: mockProfile)]
        mockWindowManager = MockWindowManager(
            wrappedManager: WindowManagerImplementation(),
            tabManager: mockTabManager
        )
        mockTabsPanelTelemetry = MockTabsPanelTelemetry()

        DependencyHelperMock().bootstrapDependencies(
            injectedWindowManager: mockWindowManager,
            injectedFeatureFlagProvider: featureFlagsProviderFactory()
        )

        setupStore()
        appState = setupAppState()
    }

    override func tearDown() async throws {
        mockProfile = nil
        mockWindowManager = nil
        mockTabManager = nil
        mockSummarizerConfigFactory = nil
        DependencyHelperMock().reset()
        resetStore()
        try await super.tearDown()
    }

    func test_screenshotAction_triggersRefresh() throws {
        let subject = createSubject()
        let action = ScreenshotAction(
            windowUUID: .XCTestDefaultUUID,
            tab: Tab(profile: mockProfile, windowUUID: .XCTestDefaultUUID),
            actionType: ScreenshotActionType.screenshotTaken
        )

        let expectation = XCTestExpectation(description: "Recent tabs should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        mockWindowManager.overrideWindows = true

        subject.tabsPanelProvider.legacyMiddleware(appState, action)
        wait(for: [expectation])
        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabPanelMiddlewareAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? TabPanelMiddlewareActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, TabPanelMiddlewareActionType.refreshTabs)
    }

    func test_screenshotAction_returnsEarlyIfTabManagerDoesNotExistForWindow() {
        let subject = createSubject()
        let action = ScreenshotAction(
            windowUUID: .XCTestDefaultUUID,
            tab: Tab(profile: mockProfile, windowUUID: .XCTestDefaultUUID),
            actionType: ScreenshotActionType.screenshotTaken
        )

        let expectation = XCTestExpectation(description: "Recent tabs should be returned")
        expectation.isInverted = true

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)
        wait(for: [expectation], timeout: 0.1)
        XCTAssertTrue(mockWindowManager.windowsWereAccessed)
    }

    func test_screenshotRestoredAction_triggersRefresh_withoutSavingToDisk() throws {
        let subject = createSubject()
        let tab = Tab(profile: mockProfile, windowUUID: .XCTestDefaultUUID)
        let action = ScreenshotAction(
            windowUUID: .XCTestDefaultUUID,
            tab: tab,
            actionType: ScreenshotActionType.screenshotRestored
        )

        let expectation = XCTestExpectation(description: "Refresh dispatched")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        mockWindowManager.overrideWindows = true

        subject.tabsPanelProvider.legacyMiddleware(appState, action)
        wait(for: [expectation])
        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabPanelMiddlewareAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? TabPanelMiddlewareActionType)

        XCTAssertEqual(actionType, TabPanelMiddlewareActionType.refreshTabs)
        XCTAssertEqual(
            mockTabManager.tabDidSetScreenshotCalls,
            0,
            "screenshotRestored should not write the loaded image back to disk."
        )
    }

    func test_prefetchScreenshotsAction_callsPreloadScreenshotForTab() {
        let subject = createSubject()
        let tabA = createTab(profile: mockProfile, urlString: "https://firefox.com")
        mockTabManager.tabsByUUID = [tabA.tabUUID: tabA]

        let action = TabPanelViewAction(
            panelType: .tabs,
            tabUUID: tabA.tabUUID,
            windowUUID: .XCTestDefaultUUID,
            actionType: TabPanelViewActionType.prefetchScreenshots
        )

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        XCTAssertEqual(
            mockTabManager.restoreScreenshotCalls.map { $0.tabUUID },
            [tabA.tabUUID]
        )
    }

    func test_prefetchScreenshotsAction_skipsUnknownUUID() {
        let subject = createSubject()
        mockTabManager.tabsByUUID = [:]

        let action = TabPanelViewAction(
            panelType: .tabs,
            tabUUID: "not-a-real-uuid",
            windowUUID: .XCTestDefaultUUID,
            actionType: TabPanelViewActionType.prefetchScreenshots
        )

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        XCTAssertTrue(mockTabManager.restoreScreenshotCalls.isEmpty)
    }

    // MARK: - Recent Tabs
    func test_viewWillAppearHomeAction_returnsRecentTabs() throws {
        let subject = createSubject()
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.viewWillAppear
        )

        let expectation = XCTestExpectation(description: "Recent tabs should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabManagerAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? TabManagerMiddlewareActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, TabManagerMiddlewareActionType.fetchedRecentTabs)
        XCTAssertEqual(actionCalled.recentTabs?.first?.displayTitle, "www.mozilla.org")
    }

    func test_homepageAction_returnsRecentTabs() throws {
        let subject = createSubject()
        let action = JumpBackInAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageMiddlewareActionType.jumpBackInLocalTabsUpdated
        )

        let expectation = XCTestExpectation(description: "Recent tabs should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabManagerAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? TabManagerMiddlewareActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, TabManagerMiddlewareActionType.fetchedRecentTabs)
        XCTAssertEqual(actionCalled.recentTabs?.first?.displayTitle, "www.mozilla.org")
    }

    func test_tabTrayDismissAction_returnsRecentTabs() throws {
        let subject = createSubject()
        let action = TabTrayAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: TabTrayActionType.dismissTabTray
        )

        let expectation = XCTestExpectation(description: "Recent tabs should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabManagerAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? TabManagerMiddlewareActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, TabManagerMiddlewareActionType.fetchedRecentTabs)
        XCTAssertEqual(actionCalled.recentTabs?.first?.displayTitle, "www.mozilla.org")
    }

    func test_tabTrayModalSwipedToCloseAction_returnsRecentTabs() throws {
        let subject = createSubject()
        let action = TabTrayAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: TabTrayActionType.modalSwipedToClose
        )

        let expectation = XCTestExpectation(description: "Recent tabs should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabManagerAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? TabManagerMiddlewareActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, TabManagerMiddlewareActionType.fetchedRecentTabs)
        XCTAssertEqual(actionCalled.recentTabs?.first?.displayTitle, "www.mozilla.org")
    }

    func test_tabTrayDoneButtonTappedAction_returnsRecentTabs() throws {
        let subject = createSubject()
        let action = TabTrayAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: TabTrayActionType.doneButtonTapped
        )

        let expectation = XCTestExpectation(description: "Recent tabs should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabManagerAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? TabManagerMiddlewareActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, TabManagerMiddlewareActionType.fetchedRecentTabs)
        XCTAssertEqual(actionCalled.recentTabs?.first?.displayTitle, "www.mozilla.org")
    }

    func test_topTabsNewTabAction_returnsRecentTabs() throws {
        let subject = createSubject()
        let action = TopTabsAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: TopTabsActionType.didTapNewTab
        )

        let expectation = XCTestExpectation(description: "Recent tabs should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabManagerAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? TabManagerMiddlewareActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, TabManagerMiddlewareActionType.fetchedRecentTabs)
        XCTAssertEqual(actionCalled.recentTabs?.first?.displayTitle, "www.mozilla.org")
    }

    func test_topTabsCloseTabAction_returnsRecentTabs() throws {
        let subject = createSubject()
        let action = TopTabsAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: TopTabsActionType.didTapCloseTab
        )

        let expectation = XCTestExpectation(description: "Recent tabs should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabManagerAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? TabManagerMiddlewareActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, TabManagerMiddlewareActionType.fetchedRecentTabs)
        XCTAssertEqual(actionCalled.recentTabs?.first?.displayTitle, "www.mozilla.org")
    }

    func test_tapOnCell_fromJumpBackInAction_selectsCorrectTabs() {
        let subject = createSubject()
        let action = JumpBackInAction(
            tab: createTab(profile: mockProfile),
            windowUUID: .XCTestDefaultUUID,
            actionType: JumpBackInActionType.tapOnCell
        )

        let expectation = XCTestExpectation(description: "Recent tabs should be returned")

        let mockTabManager = mockWindowManager.tabManager(for: .XCTestDefaultUUID) as? MockTabManager
        mockTabManager?.selectTabExpectation = expectation

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let selectedTab = mockWindowManager.tabManager(for: .XCTestDefaultUUID)!.selectedTab
        XCTAssertEqual(selectedTab?.displayTitle, "www.mozilla.org")
        XCTAssertEqual(selectedTab?.url?.absoluteString, "www.mozilla.org")
    }

    func testTabPanelProvider_dispatchesMainMenuAction_withSummaryIsAvailableTrue() throws {
        setIsHostedSummaryEnabled(true)
        let expectation = XCTestExpectation(description: "expect main menu action to be fired")
        let subject = createSubject()

        let mockTabManager = mockWindowManager.tabManager(for: .XCTestDefaultUUID) as? MockTabManager
        let tab = MockTab(profile: mockProfile, windowUUID: .XCTestDefaultUUID)
        tab.webView = MockTabWebView(tab: tab)
        mockTabManager?.selectedTab = tab
        mockSummarizerConfigFactory.returnedConfig = .defaultConfig

        mockStore.dispatchCalled = { [weak self] in
            // requestTabInfo dispatches 2 actions, fulfill only when the second action is dispatched.
            guard self?.mockStore.dispatchedActions.count == 2 else { return }
            expectation.fulfill()
        }
        subject.tabsPanelProvider.legacyMiddleware(
            appState,
            MainMenuAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: MainMenuMiddlewareActionType.requestTabInfo
            )
        )
        wait(for: [expectation])

        let action = try XCTUnwrap(mockStore.dispatchedActions[1] as? MainMenuAction)
        XCTAssertEqual(action.currentTabInfo?.summaryIsAvailable, true)
    }

    func testTabPanelProvider_dispatchesMainMenuAction_withSummaryIsAvailableFalse_whenWebViewNil() throws {
        setIsHostedSummaryEnabled(true)
        let expectation = XCTestExpectation(description: "expect main menu action to be fired")
        let subject = createSubject()

        let mockTabManager = mockWindowManager.tabManager(for: .XCTestDefaultUUID) as? MockTabManager
        let tab = MockTab(profile: mockProfile, windowUUID: .XCTestDefaultUUID)
        mockTabManager?.selectedTab = tab

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.tabsPanelProvider.legacyMiddleware(
            appState,
            MainMenuAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: MainMenuMiddlewareActionType.requestTabInfo
            )
        )
        wait(for: [expectation])

        let action = try XCTUnwrap(mockStore.dispatchedActions.first as? MainMenuAction)
        XCTAssertEqual(action.currentTabInfo?.summaryIsAvailable, false)
    }

    func testTabPanelProvider_dispatchesMainMenuAction_withSummaryIsAvailableFalse_whenSummarizeFeatureOff() throws {
        let expectation = XCTestExpectation(description: "expect main menu action to be fired")
        let subject = createSubject()

        let mockTabManager = mockWindowManager.tabManager(for: .XCTestDefaultUUID) as? MockTabManager
        let tab = MockTab(profile: mockProfile, windowUUID: .XCTestDefaultUUID)
        mockTabManager?.selectedTab = tab

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.tabsPanelProvider.legacyMiddleware(
            appState,
            MainMenuAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: MainMenuMiddlewareActionType.requestTabInfo
            )
        )
        wait(for: [expectation])

        let action = try XCTUnwrap(mockStore.dispatchedActions.first as? MainMenuAction)
        XCTAssertEqual(action.currentTabInfo?.summaryIsAvailable, false)
    }

    func testTabPanelProvider_withSummaryIsAvailableFalse_whenSummarizeFeatureOn_andIsHomepage() throws {
        let expectation = XCTestExpectation(description: "expect main menu action to be fired")
        let subject = createSubject()

        let mockTabManager = mockWindowManager.tabManager(for: .XCTestDefaultUUID) as? MockTabManager
        let tab = MockTab(profile: mockProfile, windowUUID: .XCTestDefaultUUID, isHomePage: true)
        mockTabManager?.selectedTab = tab

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.tabsPanelProvider.legacyMiddleware(
            appState,
            MainMenuAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: MainMenuMiddlewareActionType.requestTabInfo
            )
        )
        wait(for: [expectation])

        let action = try XCTUnwrap(mockStore.dispatchedActions.first as? MainMenuAction)
        XCTAssertEqual(action.currentTabInfo?.summaryIsAvailable, false)
    }

    func testTabPanelProvider_dispatchesMainMenuAction_withReaderModeIsEnabledFalse_byDefault() throws {
        let expectation = XCTestExpectation(description: "expect main menu action to be fired")
        let subject = createSubject()

        let mockTabManager = mockWindowManager.tabManager(for: .XCTestDefaultUUID) as? MockTabManager
        let tab = MockTab(profile: mockProfile, windowUUID: .XCTestDefaultUUID)
        mockTabManager?.selectedTab = tab

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.tabsPanelProvider.legacyMiddleware(
            appState,
            MainMenuAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: MainMenuMiddlewareActionType.requestTabInfo
            )
        )
        wait(for: [expectation])

        let action = try XCTUnwrap(mockStore.dispatchedActions.first as? MainMenuAction)
        XCTAssertEqual(action.currentTabInfo?.readerModeConfiguration.isAvailable, false)
        XCTAssertEqual(action.currentTabInfo?.readerModeConfiguration.isActive, false)
    }

    func testTabPanelProvider_dispatchesMainMenuAction_withReaderModeIsActive() throws {
        let expectation = XCTestExpectation(description: "expect main menu action to be fired")
        let subject = createSubject()

        let mockTabManager = mockWindowManager.tabManager(for: .XCTestDefaultUUID) as? MockTabManager
        let tab = MockTab(profile: mockProfile, windowUUID: .XCTestDefaultUUID)
        tab.overrideReaderModeState = .active
        mockTabManager?.selectedTab = tab

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.tabsPanelProvider.legacyMiddleware(
            appState,
            MainMenuAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: MainMenuMiddlewareActionType.requestTabInfo
            )
        )
        wait(for: [expectation])

        let action = try XCTUnwrap(mockStore.dispatchedActions.first as? MainMenuAction)
        XCTAssertEqual(action.currentTabInfo?.readerModeConfiguration.isAvailable, true)
        XCTAssertEqual(action.currentTabInfo?.readerModeConfiguration.isActive, true)
    }

    func testRequestTabInfo_dispatchesMainMenuAction_withAccountData() throws {
        let subject = createSubject()
        let expectation = XCTestExpectation(description: "Main Menu tab info with account data is dispatched.")
        let tabManager = mockWindowManager.tabManager(for: .XCTestDefaultUUID) as? MockTabManager
        tabManager?.selectedTab = MockTab(profile: mockProfile, windowUUID: .XCTestDefaultUUID)

        mockStore.dispatchCalled = { expectation.fulfill() }

        subject.tabsPanelProvider.legacyMiddleware(
            appState,
            MainMenuAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: MainMenuMiddlewareActionType.requestTabInfo
            )
        )
        wait(for: [expectation])

        // `requestTabInfo` builds the menu's tab info, which must carry the account header the menu renders
        // (the menu reads `currentTabInfo.accountData`).
        let action = try XCTUnwrap(mockStore.dispatchedActions.first as? MainMenuAction)
        let accountData = try XCTUnwrap(action.currentTabInfo?.accountData)
        // With no signed-in account in the test environment, the menu shows the signed-out header.
        XCTAssertEqual(accountData.title, String.MainMenu.Account.SignedOutTitle)
    }

    func test_shortcutsLibraryAction_switchTabToastButtonPressed_selectsTab() throws {
        let subject = createSubject()
        let tab = Tab(profile: mockProfile, windowUUID: .XCTestDefaultUUID)
        let action = ShortcutsLibraryAction(
            tab: tab,
            windowUUID: .XCTestDefaultUUID,
            actionType: ShortcutsLibraryActionType.switchTabToastButtonTapped
        )

        subject.tabsPanelProvider.legacyMiddleware(appState, action)
        let selectedTab = mockWindowManager.tabManager(for: .XCTestDefaultUUID)!.selectedTab

        XCTAssertEqual(selectedTab, tab)
    }

    func test_shortcutsLibraryAction_withNonSwitchTabActionType_doesNotSelectTab() throws {
        let subject = createSubject()
        let tab = Tab(profile: mockProfile, windowUUID: .XCTestDefaultUUID)
        let action = ShortcutsLibraryAction(
            tab: tab,
            windowUUID: .XCTestDefaultUUID,
            actionType: ShortcutsLibraryActionType.initialize
        )

        subject.tabsPanelProvider.legacyMiddleware(appState, action)
        let selectedTab = mockWindowManager.tabManager(for: .XCTestDefaultUUID)!.selectedTab

        XCTAssertNotEqual(selectedTab, tab)
    }

    func test_mainMenuAddToShortcutsAction_dispatchesShortcutPinnedTelemetryAction() throws {
        let subject = createSubject()
        let tab = createTab(profile: mockProfile, urlString: "https://www.mozilla.org")
        mockTabManager.tabForUUID = tab
        let action = MainMenuAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: MainMenuActionType.tapAddToShortcuts,
            tabID: tab.tabUUID
        )

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        let dispatchedAction = try XCTUnwrap(mockStore.dispatchedActions.first as? TopSitesAction)
        let actionType = try XCTUnwrap(dispatchedAction.actionType as? TopSitesActionType)

        XCTAssertEqual(actionType, .shortcutPinned)
        XCTAssertEqual(dispatchedAction.shortcutPinnedSource, .appMenu)
        XCTAssertEqual(mockPinnedSites.addPinnedTopSiteCalledCount, 1)
    }

    func test_mainMenuAddToShortcutsAction_withoutTab_doesNotDispatchShortcutPinnedTelemetryAction() {
        let subject = createSubject()
        let action = MainMenuAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: MainMenuActionType.tapAddToShortcuts
        )

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        XCTAssertTrue(mockStore.dispatchedActions.isEmpty)
    }

    func test_mainMenuRemoveFromShortcutsAction_dispatchesShortcutUnpinnedTelemetryAction() throws {
        let subject = createSubject()
        let tab = createTab(profile: mockProfile, urlString: "https://www.mozilla.org")
        mockTabManager.tabForUUID = tab
        let action = MainMenuAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: MainMenuActionType.tapRemoveFromShortcuts,
            tabID: tab.tabUUID
        )

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        let dispatchedAction = try XCTUnwrap(mockStore.dispatchedActions.first as? TopSitesAction)
        let actionType = try XCTUnwrap(dispatchedAction.actionType as? TopSitesActionType)

        XCTAssertEqual(actionType, .shortcutUnpinned)
        XCTAssertEqual(dispatchedAction.shortcutUnpinnedSource, .appMenu)
        XCTAssertEqual(mockPinnedSites.removeFromPinnedTopSitesCalledCount, 1)
    }

    func test_mainMenuRemoveFromShortcutsAction_withoutTab_doesNotDispatchShortcutUnpinnedTelemetryAction() {
        let subject = createSubject()
        let action = MainMenuAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: MainMenuActionType.tapRemoveFromShortcuts
        )

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        XCTAssertTrue(mockStore.dispatchedActions.isEmpty)
    }

    // MARK: - Tab Peek Actions
    func testTabPanelProvider_dispatchesTabPeekDidLoadAction_WithBookmarksOptions() throws {
        let subject = createSubject()
        let windowUUID: WindowUUID = .XCTestDefaultUUID
        let tab = createTab(profile: mockProfile)
        mockTabManager.tabForUUID = tab

        let action = TabPeekAction(tabUUID: tab.tabUUID,
                                   windowUUID: windowUUID,
                                   actionType: TabPeekActionType.didLoadTabPeek)

        let expectation = XCTestExpectation(description: "TabPeekModel should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabPeekAction)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertTrue(actionCalled.tabPeekModel?.canTabBeSaved ?? false)
    }

    func testTabPanelProvider_dispatchesTabPeekDidLoadAction_NoBookmarks_withNilTab() throws {
        let subject = createSubject()
        let windowUUID: WindowUUID = .XCTestDefaultUUID
        let tab = createTab(profile: mockProfile)
        mockTabManager.tabForUUID = nil

        let action = TabPeekAction(tabUUID: tab.tabUUID,
                                   windowUUID: windowUUID,
                                   actionType: TabPeekActionType.didLoadTabPeek)

        let expectation = XCTestExpectation(description: "TabPeekModel should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabPeekAction)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        // Expected to fail because tab is nil
        XCTAssertFalse(actionCalled.tabPeekModel?.canTabBeSaved ?? false)
    }

    func testTabPanelProvider_dispatchesTabPeekDidLoadAction_NoBookmarks_URLToLong() throws {
        let subject = createSubject()
        let windowUUID: WindowUUID = .XCTestDefaultUUID
        // Long URL that exceeds AppConstants.databaseURLLengthMax
        // Long URL that exceeds AppConstants.databaseURLLengthMax
        let longString = String(repeating: "a", count: 65536)
        let urlString = "https://example.com/\(longString)"
        let tab = createTab(profile: mockProfile, urlString: urlString)
        mockTabManager.tabForUUID = tab

        let action = TabPeekAction(tabUUID: tab.tabUUID,
                                   windowUUID: windowUUID,
                                   actionType: TabPeekActionType.didLoadTabPeek)

        let expectation = XCTestExpectation(description: "TabPeekModel should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabPeekAction)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertFalse(actionCalled.tabPeekModel?.canTabBeSaved ?? false)
    }

    func testTabPanelProvider_dispatchesTabPeekDidLoadAction_NoBookmarks_Homepage() throws {
        let subject = createSubject()
        let windowUUID: WindowUUID = .XCTestDefaultUUID
        let tab = createTab(profile: mockProfile, urlString: homepageURLString)
        mockTabManager.tabForUUID = tab

        let action = TabPeekAction(tabUUID: tab.tabUUID,
                                   windowUUID: windowUUID,
                                   actionType: TabPeekActionType.didLoadTabPeek)

        let expectation = XCTestExpectation(description: "TabPeekModel should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabPeekAction)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertFalse(actionCalled.tabPeekModel?.canTabBeSaved ?? false)
    }

    func testTabPanelProvider_dispatchesTabPeekDidLoadAction_NoBookmarks_BlankURL() throws {
        let subject = createSubject()
        let windowUUID: WindowUUID = .XCTestDefaultUUID
        let tab = createTab(profile: mockProfile, urlString: "")
        mockTabManager.tabForUUID = tab

        let action = TabPeekAction(tabUUID: tab.tabUUID,
                                   windowUUID: windowUUID,
                                   actionType: TabPeekActionType.didLoadTabPeek)

        let expectation = XCTestExpectation(description: "TabPeekModel should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabPeekAction)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertFalse(actionCalled.tabPeekModel?.canTabBeSaved ?? false)
    }

    func testTabPanelProvider_dispatchesTabPeekDidLoadAction_CopyOption() throws {
        let subject = createSubject()
        let windowUUID: WindowUUID = .XCTestDefaultUUID
        let tab = createTab(profile: mockProfile)
        mockTabManager.tabForUUID = tab

        let action = TabPeekAction(tabUUID: tab.tabUUID,
                                   windowUUID: windowUUID,
                                   actionType: TabPeekActionType.didLoadTabPeek)

        let expectation = XCTestExpectation(description: "TabPeekModel should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabPeekAction)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertTrue(actionCalled.tabPeekModel?.canCopyURL ?? false)
    }

    func testTabPanelProvider_dispatchesTabPeekDidLoadAction_NoCopy_Homepage() throws {
        let subject = createSubject()
        let windowUUID: WindowUUID = .XCTestDefaultUUID
        let tab = createTab(profile: mockProfile, urlString: homepageURLString)
        mockTabManager.tabForUUID = tab

        let action = TabPeekAction(tabUUID: tab.tabUUID,
                                   windowUUID: windowUUID,
                                   actionType: TabPeekActionType.didLoadTabPeek)

        let expectation = XCTestExpectation(description: "TabPeekModel should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabPeekAction)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertFalse(actionCalled.tabPeekModel?.canCopyURL ?? false)
    }

    func testTabPanelProvider_dispatchesTabPeekDidLoadAction_NoCopy_BlankURL() throws {
        let subject = createSubject()
        let windowUUID: WindowUUID = .XCTestDefaultUUID
        let tab = createTab(profile: mockProfile, urlString: "")
        mockTabManager.tabForUUID = tab

        let action = TabPeekAction(tabUUID: tab.tabUUID,
                                   windowUUID: windowUUID,
                                   actionType: TabPeekActionType.didLoadTabPeek)

        let expectation = XCTestExpectation(description: "TabPeekModel should be returned")

        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.tabsPanelProvider.legacyMiddleware(appState, action)

        wait(for: [expectation])

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? TabPeekAction)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertFalse(actionCalled.tabPeekModel?.canCopyURL ?? false)
    }

    func testRefreshTabsRebuildsTheCurrentPanelFromLiveTabs() throws {
        setFeatureFlag(.tabGroups, isEnabled: true)
        mockTabManager.normalTabs = [createTab(profile: mockProfile)]
        mockTabManager.privateTabs = [Tab(profile: mockProfile, isPrivate: true, windowUUID: .XCTestDefaultUUID)]
        let subject = createSubject()
        for isPrivate in [false, true] {
            let panel = TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: isPrivate)
            let state = AppState(presentedComponents: PresentedComponentsState(components: [.tabsPanel(panel)]))
            mockStore.dispatchedActions.removeAll()

            subject.modernProvider(state, TabPanelViewModernAction.refreshTabs, .XCTestDefaultUUID)

            let action = try XCTUnwrap(mockStore.dispatchedActions.last as? TabPanelMiddlewareAction)
            let expected = isPrivate ? mockTabManager.privateTabs : mockTabManager.normalTabs
            XCTAssertEqual(action.actionType as? TabPanelMiddlewareActionType, .refreshTabs)
            XCTAssertEqual(action.tabDisplayModel?.isPrivateMode, isPrivate)
            XCTAssertEqual(action.tabDisplayModel?.tabs.map(\.tabUUID), expected.map(\.tabUUID))
        }
    }

    func testRefreshTabsWithFeatureDisabledDoesNotChangeThePanel() {
        setFeatureFlag(.tabGroups, isEnabled: false)
        let subject = createSubject()

        subject.modernProvider(appState, TabPanelViewModernAction.refreshTabs, .XCTestDefaultUUID)

        XCTAssertTrue(mockStore.dispatchedActions.isEmpty)
    }

    // MARK: Test addNewTab action

    func testAddNewTab_callsAddNewTabTelemetry_forNormalTabs() {
        let addNewTabAction = TabPanelViewModernAction.addNewTab(ofType: .normal)
        let subject = createSubject()

        subject.modernProvider(appState, addNewTabAction, .XCTestDefaultUUID)

        XCTAssertEqual(mockTabsPanelTelemetry.newTabButtonCalled.callCount, 1)
        XCTAssertEqual(mockTabsPanelTelemetry.newTabButtonCalled.withMode, TabsPanelTelemetry.Mode.normal)
    }

    func testAddNewTab_callsAddNewTabTelemetry_forPrivateTabs() {
        let addNewTabAction = TabPanelViewModernAction.addNewTab(ofType: .private)
        let subject = createSubject()

        subject.modernProvider(appState, addNewTabAction, .XCTestDefaultUUID)

        XCTAssertEqual(mockTabsPanelTelemetry.newTabButtonCalled.callCount, 1)
        XCTAssertEqual(mockTabsPanelTelemetry.newTabButtonCalled.withMode, TabsPanelTelemetry.Mode.private)
    }

    func testAddNewTab_addsNewNormalTab_andSelectsNewNormalTab() throws {
        let mockTabManager = try XCTUnwrap(mockWindowManager.tabManager(for: .XCTestDefaultUUID) as? MockTabManager)
        let addNewTabAction = TabPanelViewModernAction.addNewTab(ofType: .normal)
        let expectation = XCTestExpectation(description: "Tab should be selected")
        mockTabManager.selectTabExpectation = expectation

        let subject = createSubject()

        XCTAssertEqual(mockTabManager.tabs.count, 0)
        XCTAssertNil(mockTabManager.selectedTab)

        subject.modernProvider(appState, addNewTabAction, .XCTestDefaultUUID)

        wait(for: [expectation], timeout: 1.0)

        XCTAssertTrue(mockTabManager.addTabWasCalled)
        XCTAssertEqual(mockTabManager.lastSelectedTabs.count, 1)
        XCTAssertEqual(mockTabManager.lastSelectedTabs.first?.isNormal, true)
    }

    func testAddNewTab_addsNewPrivateTab_andSelectsNewPrivateTab() throws {
        let mockTabManager = try XCTUnwrap(mockWindowManager.tabManager(for: .XCTestDefaultUUID) as? MockTabManager)
        let addNewTabAction = TabPanelViewModernAction.addNewTab(ofType: .private)
        let expectation = XCTestExpectation(description: "Tab should be selected")
        mockTabManager.selectTabExpectation = expectation

        let subject = createSubject()

        XCTAssertEqual(mockTabManager.tabs.count, 0)
        XCTAssertNil(mockTabManager.selectedTab)

        subject.modernProvider(appState, addNewTabAction, .XCTestDefaultUUID)

        wait(for: [expectation], timeout: 1.0)

        XCTAssertTrue(mockTabManager.addTabWasCalled)
        XCTAssertEqual(mockTabManager.lastSelectedTabs.count, 1)
        XCTAssertEqual(mockTabManager.lastSelectedTabs.first?.isPrivate, true)
    }

    func testAddNewTab_dispatchesDismissTabTrayAction() throws {
        let addNewTabAction = TabPanelViewModernAction.addNewTab(ofType: .private)
        let subject = createSubject()
        let expectation = XCTestExpectation(description: "General browser action is dispatched")
        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.modernProvider(appState, addNewTabAction, .XCTestDefaultUUID)
        wait(for: [expectation])

        _ = try XCTUnwrap(
            mockStore.dispatchedActions.first(where: {
                ($0.actionType as? TabTrayActionType) == .dismissTabTray
            })
        )
    }

    func testAddNewTab_doesNotDispatchShowOverlayAction_whenTabTrayUIExperimentsEnabled() {
        setFeatureFlag(.tabTrayUIExperiments, isEnabled: true)

        let addNewTabAction = TabPanelViewModernAction.addNewTab(ofType: .private)
        let subject = createSubject()
        let expectation = XCTestExpectation(description: "showOverlay action dispatched")
        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.modernProvider(appState, addNewTabAction, .XCTestDefaultUUID)
        wait(for: [expectation])

        XCTAssertNil(
            mockStore.dispatchedActions.first(where: {
                ($0.actionType as? GeneralBrowserActionType) == .showOverlay
            })
        )
    }

    func testAddNewTab_dispatchShowOverlayAction_whenTabTrayUIExperimentsDisabled() throws {
        setFeatureFlag(.tabTrayUIExperiments, isEnabled: false)

        let addNewTabAction = TabPanelViewModernAction.addNewTab(ofType: .private)
        let subject = createSubject()
        let expectation = XCTestExpectation(description: "showOverlay action dispatched")
        mockStore.dispatchCalled = {
            expectation.fulfill()
        }

        subject.modernProvider(appState, addNewTabAction, .XCTestDefaultUUID)
        wait(for: [expectation])

        _ = try XCTUnwrap(
            mockStore.dispatchedActions.first(where: {
                ($0.actionType as? GeneralBrowserActionType) == .showOverlay
            })
        )
    }

    @MainActor
    func testClosingCardUsesGroupActionsOnlyForEnabledNormalTabs() {
        let scenarios = [(true, false, true), (false, false, true), (true, true, true), (true, false, false)]
        for (enabled, isPrivate, hasManager) in scenarios {
            setFeatureFlag(.tabGroups, isEnabled: enabled)
            let manager = CardClosingTabManager()
            manager.tabGroupManager = hasManager ? MockTabGroupManager() : nil
            let tabs = (0..<2).map { _ in
                Tab(profile: mockProfile, isPrivate: isPrivate, windowUUID: .XCTestDefaultUUID)
            }
            manager.normalTabs = isPrivate ? [] : tabs
            manager.privateTabs = isPrivate ? tabs : []
            manager.selectedTab = tabs[1]
            manager.tabsByUUID = Dictionary(uniqueKeysWithValues: tabs.map { ($0.tabUUID, $0) })
            mockWindowManager = MockWindowManager(wrappedManager: WindowManagerImplementation(), tabManager: manager)
            defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }
            let action = TabPanelViewAction(panelType: isPrivate ? .privateTabs : .tabs,
                                            tabUUID: tabs[0].tabUUID,
                                            windowUUID: manager.windowUUID,
                                            actionType: TabPanelViewActionType.closeTab)

            createSubject().tabsPanelProvider.legacyMiddleware(appState, action)

            let usesGroupActions = enabled && !isPrivate && hasManager
            XCTAssertEqual(manager.bulkRemovedTabIDs, usesGroupActions ? [tabs[0].tabUUID] : [])
            XCTAssertEqual(manager.removeTabCalledWith, usesGroupActions ? [] : [tabs[0].tabUUID])
        }
    }

    @MainActor
    func testClosingAbsentCardDuringRestorePreservesRemoveTabPath() {
        setFeatureFlag(.tabGroups, isEnabled: true)
        mockTabManager.isRestoringTabs = true
        let absentTabID = UUID().uuidString
        let action = TabPanelViewAction(panelType: .tabs,
                                        tabUUID: absentTabID,
                                        windowUUID: .XCTestDefaultUUID,
                                        actionType: TabPanelViewActionType.closeTab)

        createSubject().tabsPanelProvider.legacyMiddleware(appState, action)

        XCTAssertEqual(mockTabManager.removeTabCalledWith, [absentTabID])
        XCTAssertFalse(mockTabManager.addTabWasCalled)
    }

    @MainActor
    func testGroupReorder_usesStableIDsOnlyForEnabledNormalTabs() {
        let scenarios = [(true, false), (false, false), (true, true)]
        for (enabled, isPrivate) in scenarios {
            setFeatureFlag(.tabGroups, isEnabled: enabled)
            mockTabManager.reorderTabIDsCalledWith.removeAll()
            mockTabManager.reorderTabsCalledWith.removeAll()
            mockStore.dispatchedActions.removeAll()
            let ids = ["second-tab", "first-tab"]
            let move = MoveTabData(originIndex: 1, destinationIndex: 0, isPrivate: isPrivate, orderedTabIDs: ids)
            let action = TabPanelViewAction(panelType: isPrivate ? .privateTabs : .tabs,
                                            moveTabData: move,
                                            windowUUID: .XCTestDefaultUUID,
                                            actionType: TabPanelViewActionType.moveTab)

            createSubject().tabsPanelProvider.legacyMiddleware(appState, action)

            XCTAssertEqual(mockTabManager.reorderTabIDsCalledWith, enabled && !isPrivate ? [ids] : [])
            XCTAssertTrue(mockTabManager.reorderTabsCalledWith.isEmpty)
            let refresh = mockStore.dispatchedActions.last as? TabPanelMiddlewareAction
            XCTAssertEqual(refresh?.actionType as? TabPanelMiddlewareActionType, .refreshTabs)
        }
    }

    @MainActor
    func testLegacyReorder_keepsIndexBasedPathForBothBrowsingModes() {
        let scenarios = [(false, false), (true, false), (true, true)]
        for (enabled, isPrivate) in scenarios {
            setFeatureFlag(.tabGroups, isEnabled: enabled)
            mockTabManager.reorderTabsCalledWith.removeAll()
            let move = MoveTabData(originIndex: 2, destinationIndex: 0, isPrivate: isPrivate)
            let action = TabPanelViewAction(panelType: isPrivate ? .privateTabs : .tabs,
                                            moveTabData: move,
                                            windowUUID: .XCTestDefaultUUID,
                                            actionType: TabPanelViewActionType.moveTab)

            createSubject().tabsPanelProvider.legacyMiddleware(appState, action)

            XCTAssertEqual(mockTabManager.reorderTabsCalledWith.count, 1)
            XCTAssertEqual(mockTabManager.reorderTabsCalledWith.first?.isPrivate, isPrivate)
            XCTAssertEqual(mockTabManager.reorderTabsCalledWith.first?.originIndex, 2)
            XCTAssertEqual(mockTabManager.reorderTabsCalledWith.first?.destinationIndex, 0)
            XCTAssertTrue(mockTabManager.reorderTabIDsCalledWith.isEmpty)
        }
    }

    // MARK: - Helpers
    private func createSubject() -> TabManagerMiddleware {
        let subject = TabManagerMiddleware(
            profile: mockProfile,
            windowManager: mockWindowManager,
            summarizerConfigFactory: mockSummarizerConfigFactory,
            tabsPanelTelemetry: mockTabsPanelTelemetry
        )

        return subject
    }

    private func createTab(
        profile: MockProfile,
        urlString: String? = "www.mozilla.org"
    ) -> Tab {
        let tab = Tab(profile: profile, windowUUID: .XCTestDefaultUUID)

        if let urlString = urlString, !urlString.isEmpty {
            tab.url = URL(string: urlString)!
        }
        return tab
    }

    private func setIsHostedSummaryEnabled(_ isEnabled: Bool) {
        return FxNimbus.shared.features.hostedSummarizerFeature.with { _ in
            return HostedSummarizerFeature(enabled: isEnabled)
        }
    }

    // MARK: StoreTestUtility
    func setupAppState() -> Client.AppState {
        let appState = AppState(
            presentedComponents: PresentedComponentsState(
                components: [
                    .tabsPanel(
                        TabsPanelState(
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

@MainActor
private final class CardClosingTabManager: MockTabManager {
    private(set) var bulkRemovedTabIDs: [TabUUID] = []

    override func removeTabs(_ tabs: [Tab]) {
        bulkRemovedTabIDs += tabs.map(\.tabUUID)
    }
}
