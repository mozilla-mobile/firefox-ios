// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Glean
import Redux
import ToolbarKit
import Shared
import XCTest

@testable import Client

final class ToolbarMiddlewareTests: XCTestCase, StoreTestUtility {
    let windowUUID: WindowUUID = .XCTestDefaultUUID
    var mockStore: MockStoreForMiddleware<AppState>!
    var mockGleanWrapper: MockGleanWrapper!
    var mockRecentSearchProvider: MockRecentSearchProvider!
    var windowManager: MockWindowManager!
    var tabManager: MockTabManager!
    var profile: MockProfile!
    var summarizerConfigFactory: MockSummarizerConfigFactory!

    override func setUp() async throws {
        try await super.setUp()
        setIsHostedSummaryEnabled(false)
        mockGleanWrapper = MockGleanWrapper()
        mockRecentSearchProvider = MockRecentSearchProvider()
        tabManager = MockTabManager()
        profile = makeProfile()
        summarizerConfigFactory = MockSummarizerConfigFactory()
        windowManager = MockWindowManager(wrappedManager: WindowManagerImplementation(), tabManager: tabManager)
        DependencyHelperMock().bootstrapDependencies(injectedWindowManager: windowManager,
                                                     injectedTabManager: tabManager)

        // We must reset the global mock store prior to each test
        setupStore()
    }

    override func tearDown() async throws {
        mockGleanWrapper = nil
        mockRecentSearchProvider = nil
        tabManager = nil
        profile = nil
        windowManager = nil
        summarizerConfigFactory = nil
        DependencyHelperMock().reset()
        resetStore()
        try await super.tearDown()
    }

    func testNumberOfTabsChanged_afterBackgroundMembershipMove_refreshesCachedNeighbor() async throws {
        let groups = TabGroupManager(storage: MockTabGroupStorage())
        try await groups.restore()
        let tabs = try ["a.circle", "b.circle", "c.circle"].map { try makeTab(screenshotName: $0) }
        let manager = createTabManager(tabs: tabs, groupManager: groups)
        manager.selectTab(tabs[0])
        let selectedTime = tabs[0].lastExecutedTime
        let neighborTime = tabs[1].lastExecutedTime
        createTabGroupsSubject(tabManager: manager)
        store.dispatch(ToolbarModernAction.numberOfTabsChanged(count: 3), forWindowUUID: windowUUID)
        XCTAssertTrue(try toolbarState().nextTabScreenshot === tabs[1].screenshot)
        let groupID = try groups.createGroup(title: "Work")

        try groups.moveTab(tabs[1], to: groupID)
        store.dispatch(ToolbarModernAction.numberOfTabsChanged(count: 3), forWindowUUID: windowUUID)

        let state = try toolbarState()
        XCTAssertEqual(state.numberOfTabs, 3)
        XCTAssertNil(state.previousTabScreenshot)
        XCTAssertTrue(state.nextTabScreenshot === tabs[2].screenshot)
        XCTAssertTrue(manager.selectedTab === tabs[0])
        XCTAssertEqual(tabs[0].lastExecutedTime, selectedTime)
        XCTAssertEqual(tabs[1].lastExecutedTime, neighborTime)
    }

    func testNumberOfTabsChanged_afterBackgroundRemovalAndAddition_refreshesCachedNeighbor() async throws {
        let groups = TabGroupManager(storage: MockTabGroupStorage())
        try await groups.restore()
        let tabs = try ["a.circle", "b.circle", "c.circle"].map { try makeTab(screenshotName: $0) }
        let manager = createTabManager(tabs: tabs, groupManager: groups)
        manager.selectTab(tabs[0])
        createTabGroupsSubject(tabManager: manager)
        store.dispatch(ToolbarModernAction.numberOfTabsChanged(count: 3), forWindowUUID: windowUUID)
        XCTAssertTrue(try toolbarState().nextTabScreenshot === tabs[1].screenshot)

        manager.removeTab(tabs[1].tabUUID)
        store.dispatch(ToolbarModernAction.numberOfTabsChanged(count: 2), forWindowUUID: windowUUID)
        XCTAssertTrue(try toolbarState().nextTabScreenshot === tabs[2].screenshot)

        let addedTab = manager.addTab(afterTab: tabs[0], zombie: true)
        addedTab.setScreenshot(try XCTUnwrap(UIImage(systemName: "d.circle")))
        store.dispatch(ToolbarModernAction.numberOfTabsChanged(count: 3), forWindowUUID: windowUUID)

        XCTAssertTrue(try toolbarState().nextTabScreenshot === addedTab.screenshot)
        XCTAssertTrue(manager.selectedTab === tabs[0])
    }

    func testNumberOfTabsChanged_usesOnlyTheSelectedGroupInTheActionWindow() async throws {
        let groups = TabGroupManager(storage: MockTabGroupStorage())
        try await groups.restore()
        let tabs = try ["a.circle", "b.circle", "c.circle"].map { try makeTab(screenshotName: $0) }
        tabs.forEach { groups.registerTab($0) }
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTabs([tabs[0], tabs[2]], to: groupID)
        tabManager.tabs = tabs
        tabManager.normalTabs = tabs
        tabManager.selectedTab = tabs[0]
        tabManager.tabGroupManager = groups
        let otherWindow = WindowUUID()
        let otherManager = MockTabManager(windowUUID: otherWindow)
        let otherTab = try makeTab(screenshotName: "d.circle", windowUUID: otherWindow)
        otherManager.tabs = [otherTab]
        otherManager.normalTabs = [otherTab]
        otherManager.selectedTab = otherTab
        let subject = createTabGroupsSubject(tabManager: tabManager, otherTabManager: otherManager)
        let otherState = ToolbarState(windowUUID: otherWindow)
        StoreTestUtilityHelper.setupStore(
            with: AppState(presentedComponents: PresentedComponentsState(components: [
                .toolbar(ToolbarState(windowUUID: windowUUID)), .toolbar(otherState)
            ])),
            middlewares: [subject.toolbarProvider]
        )

        store.dispatch(ToolbarModernAction.numberOfTabsChanged(count: 3), forWindowUUID: windowUUID)

        XCTAssertTrue(try toolbarState().nextTabScreenshot === tabs[2].screenshot)
        XCTAssertEqual(try toolbarState(windowUUID: otherWindow), otherState)
        XCTAssertTrue(tabManager.selectedTab === tabs[0])
        XCTAssertTrue(otherManager.selectedTab === otherTab)
    }

    func testNumberOfTabsChanged_withPrivateSelection_doesNotDispatchScreenshots() throws {
        let privateTab = try makeTab(screenshotName: "a.circle", isPrivate: true)
        tabManager.selectedTab = privateTab
        tabManager.tabs = [privateTab]
        tabManager.privateTabs = [privateTab]
        let subject = createTabGroupsSubject(tabManager: tabManager)
        StoreTestUtilityHelper.setupStore(with: mockStore)

        subject.toolbarProvider.modernMiddleware(
            mockStore.state,
            ToolbarModernAction.numberOfTabsChanged(count: 1),
            windowUUID
        )

        XCTAssertTrue(mockStore.dispatchedModernActions.isEmpty)
        XCTAssertTrue(tabManager.selectedTab === privateTab)
    }

    func testNumberOfTabsChanged_withFeatureDisabled_doesNotDispatchScreenshots() throws {
        let tabs = try ["a.circle", "b.circle"].map { try makeTab(screenshotName: $0) }
        tabManager.tabs = tabs
        tabManager.normalTabs = tabs
        tabManager.selectedTab = tabs[0]
        let subject = createTabGroupsSubject(tabManager: tabManager, isEnabled: false)
        StoreTestUtilityHelper.setupStore(with: mockStore)

        subject.toolbarProvider.modernMiddleware(
            mockStore.state,
            ToolbarModernAction.numberOfTabsChanged(count: 2),
            windowUUID
        )

        XCTAssertTrue(mockStore.dispatchedModernActions.isEmpty)
        XCTAssertTrue(tabManager.selectedTab === tabs[0])
    }

    // MARK: GeneralBrowserMiddlewareAction
    func testBrowserDidLoad_dispatchesDidLoadToolbars() throws {
        let subject = createSubject()
        let action = GeneralBrowserMiddlewareAction(
            toolbarPosition: .top,
            windowUUID: windowUUID,
            actionType: GeneralBrowserMiddlewareActionType.browserDidLoad)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? ToolbarActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 2)
        XCTAssertEqual(actionType, ToolbarActionType.didLoadToolbars)
        XCTAssertEqual(actionCalled.toolbarPosition, action.toolbarPosition)
        XCTAssertEqual(actionCalled.middleButton, .newTab)

        let lensAction = try XCTUnwrap(mockStore.dispatchedActions.last as? ToolbarMiddlewareAction)
        XCTAssertEqual(lensAction.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(lensAction.isGoogleLensEnabled, false)

        let savedValue = try XCTUnwrap(
            mockGleanWrapper.savedValues.first as? String
        )
        XCTAssertEqual(savedValue, "newTab")
    }

    func testBrowserDidLoad_withGoogleLensEnabledAndGoogleDefault_dispatchesWithGoogleLensEnabled() throws {
        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID)]
            )
        )
        let action = GeneralBrowserMiddlewareAction(
            toolbarPosition: .top,
            windowUUID: windowUUID,
            actionType: GeneralBrowserMiddlewareActionType.browserDidLoad)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.last as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, true)
    }

    func testBrowserDidLoad_withGoogleLensEnabledAndNonGoogleDefault_dispatchesWithGoogleLensDisabled() throws {
        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            searchEnginesManager: MockSearchEnginesManager(searchEngines: [makeSearchEngine(engineID: "bing")])
        )
        let action = GeneralBrowserMiddlewareAction(
            toolbarPosition: .top,
            windowUUID: windowUUID,
            actionType: GeneralBrowserMiddlewareActionType.browserDidLoad)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.last as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, false)
    }

    func testDefaultSearchEngineDidChange_withGoogleDefault_dispatchesGoogleLensEnabled() throws {
        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID)]
            )
        )
        let action = SearchSettingsModernAction.searchEngineDidChange

        subject.toolbarProvider.modernMiddleware(mockStore.state, action, windowUUID)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, true)
    }

    func testDefaultSearchEngineDidChange_withRegionalGoogleDefault_dispatchesGoogleLensEnabled() throws {
        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: "\(OpenSearchEngine.googleEngineID)-b-1-m")]
            )
        )
        let action = SearchSettingsModernAction.searchEngineDidChange

        subject.toolbarProvider.modernMiddleware(mockStore.state, action, windowUUID)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, true)
    }

    func testDefaultSearchEngineDidChange_withNonGoogleDefault_dispatchesGoogleLensDisabled() throws {
        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            searchEnginesManager: MockSearchEnginesManager(searchEngines: [makeSearchEngine(engineID: "bing")])
        )
        let action = SearchSettingsModernAction.searchEngineDidChange

        subject.toolbarProvider.modernMiddleware(mockStore.state, action, windowUUID)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, false)
    }

    func testDefaultSearchEngineDidChange_withCustomGoogleDefault_dispatchesGoogleLensDisabled() throws {
        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID, isCustomEngine: true)]
            )
        )
        let action = SearchSettingsModernAction.searchEngineDidChange

        subject.toolbarProvider.modernMiddleware(mockStore.state, action, windowUUID)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, false)
    }

    func testDefaultSearchEngineDidChange_withGoogleLensDisabled_dispatchesGoogleLensDisabled() throws {
        let subject = createSubject(
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID)]
            )
        )
        let action = SearchSettingsModernAction.searchEngineDidChange

        subject.toolbarProvider.modernMiddleware(mockStore.state, action, windowUUID)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, false)
    }

    func testGoogleLensSettingDidChange_withSettingEnabled_dispatchesGoogleLensEnabled() throws {
        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            userPreferences: makeUserPreferences(googleLensEnabled: true),
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID)]
            )
        )
        let action = SearchSettingsModernAction.googleLensSettingDidChange

        subject.toolbarProvider.modernMiddleware(mockStore.state, action, windowUUID)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, true)
    }

    func testGoogleLensSettingDidChange_withSettingDisabled_dispatchesGoogleLensDisabled() throws {
        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            userPreferences: makeUserPreferences(googleLensEnabled: false),
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID)]
            )
        )
        let action = SearchSettingsModernAction.googleLensSettingDidChange

        subject.toolbarProvider.modernMiddleware(mockStore.state, action, windowUUID)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, false)
    }

    func testBrowserDidLoad_withGoogleLensEnabledInPrivateMode_dispatchesWithGoogleLensDisabled() throws {
        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        tabManager.selectedTab = MockTab(profile: profile, isPrivate: true, windowUUID: windowUUID)
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID)]
            )
        )
        let action = GeneralBrowserMiddlewareAction(
            toolbarPosition: .top,
            windowUUID: windowUUID,
            actionType: GeneralBrowserMiddlewareActionType.browserDidLoad)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.last as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, false)
    }

    func testBrowserDidLoad_withGoogleLensSettingDisabled_dispatchesWithGoogleLensDisabled() throws {
        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            userPreferences: makeUserPreferences(googleLensEnabled: false),
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID)]
            )
        )
        let action = GeneralBrowserMiddlewareAction(
            toolbarPosition: .top,
            windowUUID: windowUUID,
            actionType: GeneralBrowserMiddlewareActionType.browserDidLoad)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.last as? ToolbarMiddlewareAction)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, false)
    }

    func testUrlDidChange_whenEnteringPrivateModeWithLensShowing_dispatchesGoogleLensDisabled() throws {
        mockStore = MockStoreForMiddleware(state: setupAppState(isGoogleLensAccessoryShowing: true))
        StoreTestUtilityHelper.setupStore(with: mockStore)

        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        tabManager.selectedTab = MockTab(profile: profile, isPrivate: true, windowUUID: windowUUID)
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID)]
            )
        )
        let action = ToolbarAction(windowUUID: windowUUID, actionType: ToolbarActionType.urlDidChange)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarMiddlewareAction)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, false)
    }

    func testUrlDidChange_whenLeavingPrivateModeWithLensHidden_dispatchesGoogleLensEnabled() throws {
        mockStore = MockStoreForMiddleware(state: setupAppState(isGoogleLensAccessoryShowing: false))
        StoreTestUtilityHelper.setupStore(with: mockStore)

        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        tabManager.selectedTab = MockTab(profile: profile, isPrivate: false, windowUUID: windowUUID)
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID)]
            )
        )
        let action = ToolbarAction(windowUUID: windowUUID, actionType: ToolbarActionType.urlDidChange)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarMiddlewareAction)
        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionCalled.actionType as? ToolbarMiddlewareActionType,
                       ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        XCTAssertEqual(actionCalled.isGoogleLensEnabled, true)
    }

    func testUrlDidChange_whenLensVisibilityUnchanged_doesNotDispatch() throws {
        mockStore = MockStoreForMiddleware(state: setupAppState(isGoogleLensAccessoryShowing: true))
        StoreTestUtilityHelper.setupStore(with: mockStore)

        let featureFlagsProvider = MockNimbusFeatureFlags()
        featureFlagsProvider.enabledFlags = [.googleLens]
        tabManager.selectedTab = MockTab(profile: profile, isPrivate: false, windowUUID: windowUUID)
        let subject = createSubject(
            featureFlagsProvider: featureFlagsProvider,
            searchEnginesManager: MockSearchEnginesManager(
                searchEngines: [makeSearchEngine(engineID: OpenSearchEngine.googleEngineID)]
            )
        )
        let action = ToolbarAction(windowUUID: windowUUID, actionType: ToolbarActionType.urlDidChange)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        XCTAssertTrue(mockStore.dispatchedActions.isEmpty)
    }

    func testBrowserDidLoad_withHomeCustomMiddleButton_dispatchesDidLoadToolbars() throws {
        profile.prefs.setString(NavigationBarMiddleButtonType.home.rawValue,
                                forKey: PrefsKeys.Settings.navigationToolbarMiddleButton)
        let subject = createSubject()
        let action = GeneralBrowserMiddlewareAction(
            toolbarPosition: .top,
            windowUUID: windowUUID,
            actionType: GeneralBrowserMiddlewareActionType.browserDidLoad)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? ToolbarActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 2)
        XCTAssertEqual(actionType, ToolbarActionType.didLoadToolbars)
        XCTAssertEqual(actionCalled.toolbarPosition, action.toolbarPosition)
        XCTAssertEqual(actionCalled.middleButton, .home)
    }

    func testLoadSummary_whenWebViewIsNil_doesntDispatchToolbarAction() {
        setIsHostedSummaryEnabled(true)
        let subject = createSubject()

        let action = ToolbarMiddlewareAction(windowUUID: .XCTestDefaultUUID,
                                             actionType: ToolbarMiddlewareActionType.loadSummaryState)
        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        XCTAssertTrue(mockStore.dispatchedActions.isEmpty)
        XCTAssertTrue(mockStore.dispatchedModernActions.isEmpty)
    }

    func testLoadSummary_whenCannotSummarize_dispatchesCanSummarizeFalse() throws {
        setIsHostedSummaryEnabled(true)
        let expectation = XCTestExpectation(description: "Store should dispatch an action")
        let subject = createSubject()
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.selectedTab = tab
        summarizerConfigFactory.returnedConfig = nil

        let action = ToolbarMiddlewareAction(windowUUID: .XCTestDefaultUUID,
                                             actionType: ToolbarMiddlewareActionType.loadSummaryState)
        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)
        wait(for: [expectation])

        let result = try XCTUnwrap(mockStore.dispatchedModernActions.first as? ToolbarModernAction)
        guard case let .canSummarizeDidChange(canSummarize) = result else {
            return XCTFail("Unexpected action \(result)")
        }
        XCTAssertFalse(canSummarize)
    }

    func testLoadSummary_whenCanSummarize_dispatchesCanSummarizeTrue() throws {
        setIsHostedSummaryEnabled(true)
        let expectation = XCTestExpectation(description: "Store should dispatch an action")
        let subject = createSubject()
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.selectedTab = tab
        summarizerConfigFactory.returnedConfig = .defaultConfig

        let action = ToolbarMiddlewareAction(windowUUID: .XCTestDefaultUUID,
                                             actionType: ToolbarMiddlewareActionType.loadSummaryState)
        mockStore.dispatchCalled = {
            expectation.fulfill()
        }
        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)
        wait(for: [expectation])

        let result = try XCTUnwrap(mockStore.dispatchedModernActions.first as? ToolbarModernAction)
        guard case let .canSummarizeDidChange(canSummarize) = result else {
            return XCTFail("Unexpected action \(result)")
        }
        XCTAssertTrue(canSummarize)
    }

    // MARK: - ToolbarMiddlewareAction
    func testCustomA11yAction_dispatchesAddToReadingListLongPressAction() throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            buttonType: .readerMode,
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.customA11yAction)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? GeneralBrowserAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? GeneralBrowserActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, GeneralBrowserActionType.addToReadingListLongPressAction)
    }

    func testDidTapButton_tapOnHomeButton_dispatchesGoToHomepage() throws {
        try didTapButton(buttonType: .home, expectedActionType: GeneralBrowserActionType.goToHomepage)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.HomeButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.HomeButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.homeButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_tapOnNewTabButton_dispatchesAddNewTab() throws {
        try didTapButton(buttonType: .newTab, expectedActionType: GeneralBrowserActionType.addNewTab)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.OneTapNewTabButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.OneTapNewTabButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.oneTapNewTabButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_tapOnBackButton_dispatchesNavigateBack() throws {
        try didTapButton(buttonType: .back, expectedActionType: GeneralBrowserActionType.navigateBack)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.BackButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.BackButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.backButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_tapOnForwardButton_dispatchesNavigateForward() throws {
        try didTapButton(buttonType: .forward, expectedActionType: GeneralBrowserActionType.navigateForward)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.ForwardButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.ForwardButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.forwardButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_tapOnTabsButton_dispatchesShowTabTray() throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            buttonType: .tabs,
            gestureType: .tap,
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        try cancelEditMode(dispatchedActionsCount: 2)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.last as? GeneralBrowserAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? GeneralBrowserActionType)

        XCTAssertEqual(actionType, GeneralBrowserActionType.showTabTray)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.TabTrayButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.TabTrayButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.tabTrayButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_tapOnTrackingProtectionButton_dispatchesShowTrackingProtectionDetails() throws {
        try didTapButton(
            buttonType: .trackingProtection,
            expectedActionType: GeneralBrowserActionType.showTrackingProtectionDetails)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.SiteInfoButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.SiteInfoButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.siteInfoButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_tapOnMenuButton_dispatchesShowMenu() throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            buttonType: .menu,
            buttonTapped: UIButton(),
            gestureType: .tap,
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        try cancelEditMode(dispatchedActionsCount: 2)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.last as? GeneralBrowserAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? GeneralBrowserActionType)

        XCTAssertEqual(actionType, GeneralBrowserActionType.showMenu)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.AppMenuButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.AppMenuButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.appMenuButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_tapOnCancelEditButton_dispatchesShowMenu() throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            buttonType: .cancelEdit,
            gestureType: .tap,
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        try cancelEditMode()
    }

    func testDidTapButton_tapOnReaderModeButton_dispatchesShowReaderModes() throws {
        try didTriggerReaderMode(buttonType: .readerMode, gestureType: .tap)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.ReaderModeButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.ReaderModeButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.readerModeButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
        XCTAssertEqual(savedExtras.enabled, false)
        XCTAssertEqual(savedExtras.hasSummarizer, false)
    }

    func testDidTapButton_tapOnReaderModeWithSummarizerButton_dispatchesShowReaderModes() throws {
        try didTriggerReaderMode(buttonType: .readerModeWithSummarizer, gestureType: .tap)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.ReaderModeButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.ReaderModeButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.readerModeButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
        XCTAssertEqual(savedExtras.enabled, false)
        XCTAssertEqual(savedExtras.hasSummarizer, true)
    }

    func testDidTapButton_tapOnReloadButton_dispatchesReloadWebsite() throws {
        try didTapButton(buttonType: .reload, expectedActionType: GeneralBrowserActionType.reloadWebsite)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.RefreshButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.RefreshButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.refreshButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_tapOnStopLoadingButton_dispatchesStopLoadingWebsite() throws {
        try didTapButton(buttonType: .stopLoading, expectedActionType: GeneralBrowserActionType.stopLoadingWebsite)
    }

    func testDidTapButton_tapOnShareButton_dispatchesShowShare() throws {
        try didTapButton(buttonType: .share, expectedActionType: GeneralBrowserActionType.showShare)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.ShareButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.ShareButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.shareButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_tapOnGoogleLensButton_recordsButtonTappedTelemetry() throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            buttonType: .googleLens,
            gestureType: .tap,
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<NoExtras>
        )
        let event = GleanMetrics.ToolbarGoogleLensButton.tapped

        XCTAssertEqual(mockGleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func testDidTapButton_tapOnGoogleLensPhotoLibraryButton_dispatchesShowGoogleLensPhotoPicker() throws {
        try didTapButton(buttonType: .googleLensPhotoLibrary,
                         expectedActionType: GeneralBrowserActionType.showGoogleLensPhotoPicker)

        try assertGoogleLensContextMenuOptionSelected(option: .photoPicker)
    }

    func testDidTapButton_tapOnGoogleLensTakePhotoButton_dispatchesShowGoogleLensCamera() throws {
        try didTapButton(buttonType: .googleLensTakePhoto,
                         expectedActionType: GeneralBrowserActionType.showGoogleLensCamera)

        try assertGoogleLensContextMenuOptionSelected(option: .camera)
    }

    private func assertGoogleLensContextMenuOptionSelected(
        option: ToolbarTelemetry.GoogleLensContextMenuOption
    ) throws {
        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first
                as? EventMetricType<GleanMetrics.ToolbarGoogleLensButtonContextMenu.OptionSelectedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.ToolbarGoogleLensButtonContextMenu.OptionSelectedExtra
        )
        let event = GleanMetrics.ToolbarGoogleLensButtonContextMenu.optionSelected

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.option, option.rawValue)
    }

    func testDidTapButton_tapOnSearchButton_dispatchesDidStartEditingUrl() throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            buttonType: .search,
            gestureType: .tap,
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? ToolbarAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? ToolbarActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, ToolbarActionType.didStartEditingUrl)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.SearchButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.SearchButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.searchButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_tapOnSummarizerButton_dispatchesShowSummarizer() throws {
        summarizerConfigFactory.returnedConfig = .defaultConfig
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.selectedTab = tab

        let expectation = XCTestExpectation(
            description: "GeneralBrowserActionType.showSummarizer should have been dispatched"
        )
        try didTapButton(
            buttonType: .summarizer,
            expectedActionType: .showSummarizer,
            expectation: expectation
        )
    }

    func testDidTapButton_longPressOnBackButton_dispatchesShowBackForwardList() throws {
        try didLongPressButton(buttonType: .back, expectedActionType: GeneralBrowserActionType.showBackForwardList)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.BackLongPressExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.BackLongPressExtra
        )
        let event = GleanMetrics.Toolbar.backLongPress

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_longPressOnForwardButton_dispatchesShowBackForwardList() throws {
        try didLongPressButton(buttonType: .forward, expectedActionType: GeneralBrowserActionType.showBackForwardList)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.ForwardLongPressExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.ForwardLongPressExtra
        )
        let event = GleanMetrics.Toolbar.forwardLongPress

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidTapButton_longPressOnReaderMode_dispatchesAddToReadingListLongPressAction() throws {
        try didLongPressButton(buttonType: .readerMode,
                               expectedActionType: GeneralBrowserActionType.addToReadingListLongPressAction)
    }

    func testDidTapButton_longPressOnSummarizer_dispatchesShowReaderModeAction() throws {
        try didTriggerReaderMode(buttonType: .summarizer, gestureType: .longPress)
    }

    func testDidTapButton_longPressOnReaderModeWithSummarizer_dispatchesShowSummarizerAction() throws {
        let tab = MockTab(profile: profile, windowUUID: windowUUID)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.selectedTab = tab

        try didLongPressButton(
            buttonType: .readerModeWithSummarizer,
            expectedActionType: .showSummarizer,
            expectation: expectation(description: "The show summarizer action should have been dispatched.")) { action in
                XCTAssertEqual(action.summarizerTrigger, .readerModeWithSummarizerButton)
        }
    }

    func testDidClearSearch_dispatchesSearchTermDidClear() throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didClearSearch)
        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        XCTAssertEqual(mockStore.dispatchedModernActions.count, 1)
        let isSearchTermDidClear = mockStore.dispatchedModernActions.first.map { action -> Bool in
            guard case .searchTermDidClear = action as? ToolbarModernAction else { return false }
            return true
        }
        XCTAssertEqual(isSearchTermDidClear, true)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Toolbar.ClearSearchButtonTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Toolbar.ClearSearchButtonTappedExtra
        )
        let event = GleanMetrics.Toolbar.clearSearchButtonTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.isPrivate, false)
    }

    func testDidStartDragInteraction_recordsTelemetry() throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didStartDragInteraction)
        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        XCTAssertEqual(mockStore.dispatchedActions.count, 0)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<NoExtras>
        )
        let event = GleanMetrics.Awesomebar.dragLocationBar

        XCTAssertEqual(mockGleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func testDidSwipeToOpenTabTray_withTopToolbar_recordsIsAtBottomFalse() throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didSwipeToOpenTabTray)
        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<NoExtras>
        )
        let event = GleanMetrics.ToolbarAddressBar.swiped

        XCTAssertEqual(mockGleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func testDidSwipeToOpenTabTray_withBottomToolbar_recordsIsAtBottomTrue() throws {
        mockStore = MockStoreForMiddleware(state: setupToolbarBottomPositionAppState())
        StoreTestUtilityHelper.setupStore(with: mockStore)

        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didSwipeToOpenTabTray)

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<NoExtras>
        )
        let event = GleanMetrics.ToolbarAddressBar.swiped

        XCTAssertEqual(mockGleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    // MARK: - ToolbarModernAction
    func testCancelEdit_dispatchesDidClearAlternativeSearchEngine() throws {
        let subject = createSubject()

        subject.toolbarProvider.modernMiddleware(mockStore.state, ToolbarModernAction.cancelEdit(url: nil), windowUUID)

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? SearchEngineSelectionAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? SearchEngineSelectionMiddlewareActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, SearchEngineSelectionMiddlewareActionType.didClearAlternativeSearchEngine)
    }

    func test_didSubmitSearchTerm_withProperPayload_addsRecentSearchToHistoryStorage() {
        let subject = createSubject()
        let action = ToolbarAction(
            url: URL(string: "https://example.com")!,
            searchTerm: "cookies",
            windowUUID: windowUUID,
            actionType: ToolbarActionType.didSubmitSearchTerm
        )

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)
        XCTAssertEqual(mockRecentSearchProvider.addRecentSearchCalledCount, 1)
    }

    func test_didSubmitSearchTerm_withoutURL_doesNotAddRecentSearchToHistoryStorage() {
        let subject = createSubject()
        let action = ToolbarAction(
            searchTerm: "cookies",
            windowUUID: windowUUID,
            actionType: ToolbarActionType.didSubmitSearchTerm
        )

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)
        XCTAssertEqual(mockRecentSearchProvider.addRecentSearchCalledCount, 0)
    }

    func test_didSubmitSearchTerm_withoutSearchTerm_doesNotAddRecentSearchToHistoryStorage() {
        let subject = createSubject()
        let action = ToolbarAction(
            windowUUID: windowUUID,
            actionType: ToolbarActionType.didSubmitSearchTerm
        )

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)
        XCTAssertEqual(mockRecentSearchProvider.addRecentSearchCalledCount, 0)
    }

    func test_didSubmitSearchTerm_forPrivateMode_withProperPayload_addsRecentSearchToHistoryStorage() {
        mockStore = MockStoreForMiddleware(state: setupPrivateModeAppState())
        StoreTestUtilityHelper.setupStore(with: mockStore)

        let subject = createSubject()
        let action = ToolbarAction(
            url: URL(string: "https://example.com")!,
            searchTerm: "cookies",
            windowUUID: windowUUID,
            actionType: ToolbarActionType.didSubmitSearchTerm
        )

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)
        XCTAssertEqual(mockRecentSearchProvider.addRecentSearchCalledCount, 0)
    }

    func test_didSubmitSearchTerm_forPrivateMode_withoutURL_doesNotAddRecentSearchToHistoryStorage() {
        mockStore = MockStoreForMiddleware(state: setupPrivateModeAppState())
        StoreTestUtilityHelper.setupStore(with: mockStore)

        let subject = createSubject()
        let action = ToolbarAction(
            searchTerm: "cookies",
            windowUUID: windowUUID,
            actionType: ToolbarActionType.didSubmitSearchTerm
        )

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)
        XCTAssertEqual(mockRecentSearchProvider.addRecentSearchCalledCount, 0)
    }

    func test_didSubmitSearchTerm_forPrivateMode_withoutSearchTerm_doesNotAddRecentSearchToHistoryStorage() {
        mockStore = MockStoreForMiddleware(state: setupPrivateModeAppState())
        StoreTestUtilityHelper.setupStore(with: mockStore)

        let subject = createSubject()
        let action = ToolbarAction(
            windowUUID: windowUUID,
            actionType: ToolbarActionType.didSubmitSearchTerm
        )

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)
        XCTAssertEqual(mockRecentSearchProvider.addRecentSearchCalledCount, 0)
    }

    // MARK: - Helpers
    private func createSubject(
        featureFlagsProvider: FeatureFlagProviding = MockNimbusFeatureFlags(),
        userPreferences: UserFeaturePreferring? = nil,
        searchEnginesManager: SearchEnginesManagerProvider = MockSearchEnginesManager(),
        windowManager: WindowManager? = nil
    ) -> ToolbarMiddleware {
        return ToolbarMiddleware(
            toolbarTelemetry: ToolbarTelemetry(gleanWrapper: mockGleanWrapper),
            profile: profile,
            summarizerConfigFactory: summarizerConfigFactory,
            recentSearchProvider: mockRecentSearchProvider,
            featureFlagsProvider: featureFlagsProvider,
            userPreferences: userPreferences ?? makeUserPreferences(),
            searchEnginesManager: searchEnginesManager,
            windowManager: windowManager ?? self.windowManager,
        )
    }

    @discardableResult
    private func createTabGroupsSubject(tabManager: TabManager,
                                        isEnabled: Bool = true,
                                        otherTabManager: TabManager? = nil) -> ToolbarMiddleware {
        let windows = WindowManagerImplementation(tabDataStore: MockTabDataStore())
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: tabManager), uuid: tabManager.windowUUID)
        if let otherTabManager {
            windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: otherTabManager), uuid: otherTabManager.windowUUID)
        }
        let flags = MockNimbusFeatureFlags()
        flags.enabledFlags = isEnabled ? [.tabGroups] : []
        DependencyHelperMock().bootstrapDependencies(injectedWindowManager: windows,
                                                     injectedTabManager: tabManager,
                                                     injectedFeatureFlagProvider: flags)
        let subject = createSubject(featureFlagsProvider: flags, windowManager: windows)
        StoreTestUtilityHelper.setupStore(with: setupAppState(), middlewares: [subject.toolbarProvider])
        return subject
    }

    private func createTabManager(tabs: [Tab], groupManager: TabGroupManager) -> TabManagerImplementation {
        let manager = TabManagerImplementation(profile: profile,
                                               imageStore: MockDiskImageStore(),
                                               uuid: ReservedWindowUUID(uuid: windowUUID, isNew: false),
                                               tabDataStore: MockTabDataStore(),
                                               tabGroupManager: groupManager,
                                               isTabGroupsEnabled: true,
                                               tabSessionStore: MockTabSessionStore(),
                                               themeManager: MockThemeManager(),
                                               tabs: tabs)
        trackForMemoryLeaks(manager)
        return manager
    }

    private func makeTab(screenshotName: String,
                         isPrivate: Bool = false,
                         windowUUID: WindowUUID = .XCTestDefaultUUID) throws -> Tab {
        let tab = Tab(profile: profile, isPrivate: isPrivate, windowUUID: windowUUID)
        tab.setScreenshot(try XCTUnwrap(UIImage(systemName: screenshotName)))
        return tab
    }

    private func toolbarState(windowUUID: WindowUUID = .XCTestDefaultUUID) throws -> ToolbarState {
        try XCTUnwrap(store.state.componentState(ToolbarState.self, for: .toolbar, window: windowUUID))
    }

    private func makeUserPreferences(googleLensEnabled: Bool = true) -> MockUserFeaturePreferences {
        let preferences = MockUserFeaturePreferences()
        preferences.setPreferenceFor(.googleLens, to: googleLensEnabled)
        return preferences
    }

    private func makeSearchEngine(engineID: String, isCustomEngine: Bool = false) -> OpenSearchEngine {
        return OpenSearchEngine(
            engineID: engineID,
            shortName: engineID.capitalized,
            telemetrySuffix: nil,
            image: UIImage(),
            searchTemplate: "https://example.com/search?q={searchTerms}",
            suggestTemplate: nil,
            isCustomEngine: isCustomEngine
        )
    }

    private func didTapButton(buttonType: ToolbarActionConfiguration.ActionType,
                              expectedActionType: GeneralBrowserActionType,
                              expectation: XCTestExpectation? = nil) throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            buttonType: buttonType,
            gestureType: .tap,
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton)

        mockStore.dispatchCalled = {
            expectation?.fulfill()
        }

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        if let expectation {
            wait(for: [expectation], timeout: 1.0)
        }

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? GeneralBrowserAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? GeneralBrowserActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, expectedActionType)
    }

    private func didLongPressButton(buttonType: ToolbarActionConfiguration.ActionType,
                                    expectedActionType: GeneralBrowserActionType,
                                    expectation: XCTestExpectation? = nil,
                                    assertAction: (GeneralBrowserAction) -> Void = { _ in }) throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            buttonType: buttonType,
            gestureType: .longPress,
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton)

        mockStore.dispatchCalled = {
            expectation?.fulfill()
        }

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        if let expectation {
            wait(for: [expectation], timeout: 1.0)
        }

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? GeneralBrowserAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? GeneralBrowserActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, expectedActionType)
        assertAction(actionCalled)
    }

    private func didTriggerReaderMode(buttonType: ToolbarActionConfiguration.ActionType,
                                      gestureType: ToolbarButtonGesture,
                                      expectation: XCTestExpectation? = nil) throws {
        let subject = createSubject()
        let action = ToolbarMiddlewareAction(
            buttonType: buttonType,
            gestureType: gestureType,
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton)

        mockStore.dispatchCalled = {
            expectation?.fulfill()
        }

        subject.toolbarProvider.legacyMiddleware(mockStore.state, action)

        if let expectation {
            wait(for: [expectation], timeout: 1.0)
        }

        let actionCalled = try XCTUnwrap(mockStore.dispatchedActions.first as? NavigationBrowserAction)
        let actionType = try XCTUnwrap(actionCalled.actionType as? NavigationBrowserActionType)

        XCTAssertEqual(mockStore.dispatchedActions.count, 1)
        XCTAssertEqual(actionType, NavigationBrowserActionType.tapOnReaderMode)
        XCTAssertEqual(actionCalled.navigationDestination.destination, .readerMode)
    }

    private func cancelEditMode(dispatchedActionsCount: Int = 1) throws {
        let modernAction = try XCTUnwrap(mockStore.dispatchedModernActions.first as? ToolbarModernAction)
        let browserAction = try XCTUnwrap(mockStore.dispatchedActions.first as? GeneralBrowserAction)
        let browserActionType = try XCTUnwrap(browserAction.actionType as? GeneralBrowserActionType)

        guard case .cancelEdit = modernAction else {
            return XCTFail("Expected cancelEdit, got \(modernAction)")
        }
        XCTAssertEqual(mockStore.dispatchedActions.count, dispatchedActionsCount)
        XCTAssertEqual(browserActionType, GeneralBrowserActionType.leaveOverlay)
    }

    private func setIsHostedSummaryEnabled(_ isEnabled: Bool) {
        return FxNimbus.shared.features.hostedSummarizerFeature.with { _ in
            return HostedSummarizerFeature(enabled: isEnabled)
        }
    }

    func setupPrivateModeAppState() -> AppState {
        var toolbarState = ToolbarState(windowUUID: windowUUID)
        toolbarState.isPrivateMode = true

        return AppState(
            presentedComponents: PresentedComponentsState(
                components: [
                    .browserViewController(
                        BrowserViewControllerState(
                            windowUUID: windowUUID
                        )
                    ),
                    .toolbar(toolbarState)
                ]
            )
        )
    }

    func setupToolbarBottomPositionAppState() -> AppState {
        var toolbarState = ToolbarState(windowUUID: windowUUID)
        toolbarState.toolbarPosition = .bottom

        return AppState(
            presentedComponents: PresentedComponentsState(
                components: [
                    .browserViewController(
                        BrowserViewControllerState(
                            windowUUID: windowUUID
                        )
                    ),
                    .toolbar(toolbarState)
                ]
            )
        )
    }

    // MARK: StoreTestUtility
    func setupAppState() -> AppState {
        return AppState(
            presentedComponents: PresentedComponentsState(
                components: [
                    .browserViewController(
                        BrowserViewControllerState(
                            windowUUID: windowUUID
                        )
                    ),
                    .toolbar(
                        ToolbarState(
                            windowUUID: windowUUID
                        )
                    )
                ]
            )
        )
    }

    private func setupAppState(isGoogleLensAccessoryShowing: Bool) -> AppState {
        var addressBarState = AddressBarState(windowUUID: windowUUID)
        addressBarState.editingAccessoryAction = isGoogleLensAccessoryShowing ? makeGoogleLensAccessoryAction() : nil
        var toolbarState = ToolbarState(windowUUID: windowUUID)
        toolbarState.addressToolbar = addressBarState

        return AppState(
            presentedComponents: PresentedComponentsState(
                components: [
                    .browserViewController(
                        BrowserViewControllerState(
                            windowUUID: windowUUID
                        )
                    ),
                    .toolbar(toolbarState)
                ]
            )
        )
    }

    private func makeGoogleLensAccessoryAction() -> ToolbarActionConfiguration {
        return ToolbarActionConfiguration(
            actionType: .googleLens,
            iconName: StandardImageIdentifiers.Medium.logoGoogleLens,
            isEnabled: true,
            a11yLabel: .AddressToolbar.GoogleLens.A11yLabel,
            a11yId: AccessibilityIdentifiers.Browser.AddressToolbar.googleLensButton
        )
    }
}
