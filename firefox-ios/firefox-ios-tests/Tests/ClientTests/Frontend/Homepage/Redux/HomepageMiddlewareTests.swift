// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Glean
import Redux
import XCTest

@testable import Client

final class HomepageMiddlewareTests: XCTestCase, StoreTestUtility {
    var mockGleanWrapper: MockGleanWrapper!
    var mockStore: MockStoreForMiddleware<AppState>!
    var mockNotificationCenter: MockNotificationCenter!

    override func setUp() async throws {
        try await super.setUp()
        mockGleanWrapper = MockGleanWrapper()
        mockNotificationCenter = MockNotificationCenter()
        DependencyHelperMock().bootstrapDependencies()
        setupStore()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        mockGleanWrapper = nil
        mockNotificationCenter = nil
        resetStore()
        try await super.tearDown()
    }

    func test_init_setsUpNotifications() {
        _ = createSubject()

        XCTAssertEqual(mockNotificationCenter?.addObserverCallCount, 9)
        XCTAssertEqual(mockNotificationCenter?.observers, [UIApplication.didBecomeActiveNotification,
                                                           UIApplication.didEnterBackgroundNotification,
                                                           .FirefoxAccountChanged,
                                                           .PrivateDataClearedHistory,
                                                           .ProfileDidFinishSyncing,
                                                           .TopSitesUpdated,
                                                           .DefaultSearchEngineUpdated,
                                                           .BookmarksUpdated,
                                                           .RustPlacesOpened
        ])
    }

    func test_didBecomeActiveNotification_dispatchesForegroundRefresh() throws {
        let mockWindowManager = MockWindowManager(wrappedManager: WindowManagerImplementation())
        mockWindowManager.overrideWindows = true
        let subject = createSubject(windowManager: mockWindowManager)
        mockNotificationCenter.notifiableListener = subject
        let dispatchExpectation = XCTestExpectation(description: "Homepage active refresh actions dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        mockNotificationCenter.post(name: UIApplication.didBecomeActiveNotification)

        wait(for: [dispatchExpectation], timeout: 1)

        let actionsCalled = try XCTUnwrap(mockStore.dispatchedActions as? [HomepageAction])
        let actionTypes = actionsCalled.compactMap { $0.actionType as? HomepageMiddlewareActionType }

        XCTAssertEqual(actionTypes, [.didBecomeActive])
        XCTAssertEqual(actionsCalled.map(\.windowUUID), [.XCTestDefaultUUID])
    }

    func test_didEnterBackgroundNotification_dispatchesBackgroundAction() throws {
        let mockWindowManager = MockWindowManager(wrappedManager: WindowManagerImplementation())
        mockWindowManager.overrideWindows = true
        let subject = createSubject(windowManager: mockWindowManager)
        mockNotificationCenter.notifiableListener = subject
        let dispatchExpectation = XCTestExpectation(description: "Homepage background action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        mockNotificationCenter.post(name: UIApplication.didEnterBackgroundNotification)

        wait(for: [dispatchExpectation], timeout: 1)

        let actionsCalled = try XCTUnwrap(mockStore.dispatchedActions as? [HomepageAction])
        let actionTypes = actionsCalled.compactMap { $0.actionType as? HomepageMiddlewareActionType }

        XCTAssertEqual(actionTypes, [.didEnterBackground])
        XCTAssertEqual(actionsCalled.map(\.windowUUID), [.XCTestDefaultUUID])
    }

    func test_viewWillAppearAction_doesNotSendTelemetryData() throws {
        let subject = createSubject()
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.viewWillAppear
        )

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        XCTAssertEqual(mockGleanWrapper.recordEventNoExtraCalled, 0)
        XCTAssertEqual(mockGleanWrapper.savedEvents.count, 0)
        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 0)
    }

    func test_viewDidAppearAction_sendsTelemetryData() throws {
        let subject = createSubject()
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.viewDidAppear
        )

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? EventMetricType<NoExtras>)
        let event = GleanMetrics.Homepage.viewed

        XCTAssertEqual(mockGleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_tapOnBookmarksShowMoreButtonAction_sendTelemetryData() throws {
        let subject = createSubject()
        let action = NavigationBrowserAction(
            navigationDestination: NavigationDestination(.link),
            windowUUID: .XCTestDefaultUUID,
            actionType: NavigationBrowserActionType.tapOnBookmarksShowMoreButton
        )

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Homepage.ItemTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Homepage.ItemTappedExtra
        )
        let event = GleanMetrics.Homepage.itemTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.type, "bookmarks_show_all_button")
        XCTAssertEqual(savedExtras.section, "bookmarks")
    }

    func test_tapOnJumpBackInShowAllButtonAction_sendTelemetryData() throws {
        let subject = createSubject()
        let action = NavigationBrowserAction(
            navigationDestination: NavigationDestination(.tabTray(.tabs)),
            windowUUID: .XCTestDefaultUUID,
            actionType: NavigationBrowserActionType.tapOnJumpBackInShowAllButton
        )

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Homepage.ItemTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Homepage.ItemTappedExtra
        )
        let event = GleanMetrics.Homepage.itemTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.type, "jump_back_in_show_all_button")
        XCTAssertEqual(savedExtras.section, "jump_back_in")
    }

    func test_tapOnJumpBackInSyncedShowAllButtonAction_sendTelemetryData() throws {
        let subject = createSubject()
        let action = NavigationBrowserAction(
            navigationDestination: NavigationDestination(.tabTray(.syncedTabs)),
            windowUUID: .XCTestDefaultUUID,
            actionType: NavigationBrowserActionType.tapOnJumpBackInShowAllButton
        )

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Homepage.ItemTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Homepage.ItemTappedExtra
        )
        let event = GleanMetrics.Homepage.itemTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.type, "synced_show_all_button")
        XCTAssertEqual(savedExtras.section, "jump_back_in")
    }

    func test_didSelectItemAction_sendTelemetryData() throws {
        let subject = createSubject()
        let action = HomepageAction(
            telemetryExtras: HomepageTelemetryExtras(itemType: .topSite, topSitesTelemetryConfig: nil),
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.didSelectItem
        )

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        let savedMetric = try XCTUnwrap(
            mockGleanWrapper.savedEvents.first as? EventMetricType<GleanMetrics.Homepage.ItemTappedExtra>
        )
        let savedExtras = try XCTUnwrap(
            mockGleanWrapper.savedExtras.first as? GleanMetrics.Homepage.ItemTappedExtra
        )
        let event = GleanMetrics.Homepage.itemTapped

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
        XCTAssertEqual(savedExtras.type, "top_site")
        XCTAssertEqual(savedExtras.section, "top_sites")
    }

    func test_sectionSeenAction_sendTelemetryData() throws {
        let subject = createSubject()
        let action = HomepageAction(
            telemetryExtras: HomepageTelemetryExtras(itemType: .topSite, topSitesTelemetryConfig: nil),
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.sectionSeen
        )

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? LabeledMetricType<CounterMetricType>)
        let metric = GleanMetrics.Homepage.sectionViewed

        XCTAssertEqual(mockGleanWrapper.incrementLabeledCounterCalled, 1)
        XCTAssert(savedMetric === metric, "Received \(savedMetric) instead of \(metric)")
        XCTAssertEqual(mockGleanWrapper?.savedLabel as? String, "top_sites")
    }

    func test_sectionSeenAction_withQuickAnswersEntryPoint_sendsButtonViewedEvent() throws {
        let subject = createSubject()
        let action = HomepageAction(
            telemetryExtras: HomepageTelemetryExtras(itemType: .quickAnswersEntryPoint, topSitesTelemetryConfig: nil),
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.sectionSeen
        )

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? EventMetricType<NoExtras>)
        let event = GleanMetrics.AiQuickAnswers.buttonViewed

        XCTAssertEqual(mockGleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssertEqual(mockGleanWrapper.incrementLabeledCounterCalled, 0)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    // MARK: - Search Bar
    func test_initializeAction_configuresSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let subject = createSubject()
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.initialize
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        let configuredSearchBarActionType = try XCTUnwrap(
            configuredSearchBarAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarActionType, .configuredSearchBar)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, true)
    }

    func test_initializeAction_doesNotConfigureSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: false)
        let subject = createSubject()
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.initialize
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        let configuredSearchBarActionType = try XCTUnwrap(
            configuredSearchBarAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarActionType, .configuredSearchBar)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, false)
    }

    func test_initializeAction_withBottomAddressBar_doesNotConfigureSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let subject = createSubject(searchBarPosition: .bottom)
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.initialize
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, _) = try getActionInfo(for: .configuredSearchBar)

        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, false)
    }

    func test_viewWillTransitionAction_configuresSearchBar() throws {
        let subject = createSubject()
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.viewWillTransition
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        let configuredSearchBarActionType = try XCTUnwrap(
            configuredSearchBarAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarActionType, .configuredSearchBar)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, true)
    }

    func test_viewWillTransitionAction_doesNotConfigureSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: false)
        let subject = createSubject()
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.viewWillTransition
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        let configuredSearchBarActionType = try XCTUnwrap(
            configuredSearchBarAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarActionType, .configuredSearchBar)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, false)
    }

    func test_initializeAction_withIpad_doesNotConfigureSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let subject = createSubject(deviceIdiom: .pad)
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.initialize
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, false)
    }

    func test_initializeAction_withIphoneLandscape_doesNotConfigureSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let subject = createSubject(deviceIdiom: .phone, isLandscape: true)
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.initialize
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, false)
    }

    func test_viewWillTransitionAction_withIphoneLandscape_doesNotConfigureSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let subject = createSubject(deviceIdiom: .phone, isLandscape: true)
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.viewWillTransition
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, false)
    }

    func test_toolbarCancelEditAction_configuresSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let subject = createSubject()

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.modernMiddleware(
            AppState(),
            ToolbarModernAction.cancelEdit(url: nil),
            .XCTestDefaultUUID
        )

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        let configuredSearchBarActionType = try XCTUnwrap(
            configuredSearchBarAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarActionType, .configuredSearchBar)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, true)
    }

    func test_toolbarCancelEditAction_doesNotConfigureSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: false)
        let subject = createSubject()
        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.modernMiddleware(
            AppState(),
            ToolbarModernAction.cancelEdit(url: nil),
            .XCTestDefaultUUID
        )

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        let configuredSearchBarActionType = try XCTUnwrap(
            configuredSearchBarAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarActionType, .configuredSearchBar)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, false)
    }

    func test_toolbarPositionChangedAction_configuresSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let subject = createSubject()

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.modernMiddleware(
            AppState(),
            ToolbarModernAction.toolbarPositionChanged(position: .top),
            .XCTestDefaultUUID
        )

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, true)
    }

    func test_viewWillAppearAction_configuresSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let subject = createSubject()
        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.viewWillAppear
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, true)
    }

    func test_navigateBackAction_configuresSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let subject = createSubject()
        let action = ToolbarAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: GeneralBrowserActionType.navigateBack
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        let configuredSearchBarActionType = try XCTUnwrap(
            configuredSearchBarAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarActionType, .configuredSearchBar)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, true)
    }

    func test_navigateBackAction_doesNotConfigureSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: false)
        let subject = createSubject()
        let action = ToolbarAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: GeneralBrowserActionType.navigateBack
        )
        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        let configuredSearchBarActionType = try XCTUnwrap(
            configuredSearchBarAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarActionType, .configuredSearchBar)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, false)
    }

    func test_didCloseTabAction_configuresSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: true)
        let subject = createSubject()
        let action = ToolbarAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: GeneralBrowserActionType.didCloseTabFromToolbar
        )

        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        let configuredSearchBarActionType = try XCTUnwrap(
            configuredSearchBarAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarActionType, .configuredSearchBar)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, true)
    }

    func test_didCloseTabAction_doesNotConfigureSearchBar() throws {
        setupNimbusAnimatedCenterSearchBarTesting(isEnabled: false)
        let subject = createSubject()
        let action = ToolbarAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: GeneralBrowserActionType.didCloseTabFromToolbar
        )
        let dispatchExpectation = XCTestExpectation(description: "Search bar configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredSearchBarAction, configuredSearchBarActionCount) = try getActionInfo(for: .configuredSearchBar)

        let configuredSearchBarActionType = try XCTUnwrap(
            configuredSearchBarAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredSearchBarActionCount, 1)
        XCTAssertEqual(configuredSearchBarActionType, .configuredSearchBar)
        XCTAssertEqual(configuredSearchBarAction.isCenterSearchEnabled, false)
    }

    func test_initializeAction_dispatchesConfiguresPrivacyNotice_withTrueValue() throws {
        let mockPrivacyNoticeHelper = MockPrivacyNoticeHelper()
        mockPrivacyNoticeHelper.shouldShowResult = true
        let subject = createSubject(privacyNoticeHelper: mockPrivacyNoticeHelper)

        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.initialize
        )

        let dispatchExpectation = XCTestExpectation(description: "Privacy notice configured middleware action dispatched")

        mockStore.dispatchCalled = {
            dispatchExpectation.fulfill()
        }

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        wait(for: [dispatchExpectation], timeout: 1)

        let (configuredPrivacyNoticeAction, configuredPrivacyNoticeActionCount) = try getActionInfo(
            for: .configuredPrivacyNotice
        )

        let configuredPrivacyNoticeActionType = try XCTUnwrap(
            configuredPrivacyNoticeAction.actionType as? HomepageMiddlewareActionType
        )

        XCTAssertEqual(configuredPrivacyNoticeActionCount, 1)
        XCTAssertEqual(configuredPrivacyNoticeActionType, .configuredPrivacyNotice)
    }

    func test_initializeAction_doesNotDispatchConfiguresPrivacyNotice() throws {
        let mockPrivacyNoticeHelper = MockPrivacyNoticeHelper()
        mockPrivacyNoticeHelper.shouldShowResult = false
        let subject = createSubject(privacyNoticeHelper: mockPrivacyNoticeHelper)

        let action = HomepageAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: HomepageActionType.initialize
        )

        subject.homepageProvider.legacyMiddleware(AppState(), action)

        let configuredPrivacyNoticeActions = mockStore.dispatchedActions.compactMap { $0 as? HomepageAction }
            .filter { ($0.actionType as? HomepageMiddlewareActionType) == .configuredPrivacyNotice }

        XCTAssertEqual(configuredPrivacyNoticeActions.count, 0)
    }

    // MARK: - Helpers
    private func createSubject(
        privacyNoticeHelper: PrivacyNoticeHelperProtocol? = nil,
        windowManager: WindowManager = AppContainer.shared.resolve(),
        searchBarPosition: SearchBarPosition = .top,
        deviceIdiom: UIUserInterfaceIdiom = .phone,
        isLandscape: Bool = false
    ) -> HomepageMiddleware {
        let userPreferences = MockUserFeaturePreferences()
        userPreferences.searchBarPosition = searchBarPosition
        return HomepageMiddleware(
            homepageTelemetry: HomepageTelemetry(
                gleanWrapper: mockGleanWrapper
            ),
            privacyNoticeHelper: privacyNoticeHelper,
            notificationCenter: mockNotificationCenter,
            windowManager: windowManager,
            userPreferences: userPreferences,
            deviceIdiom: { deviceIdiom },
            isLandscape: { isLandscape }
        )
    }

    private func setupNimbusAnimatedCenterSearchBarTesting(isEnabled: Bool) {
        FxNimbus.shared.features.homepageRedesignFeature.with { _ in
            return HomepageRedesignFeature(animatedCenterSearchBar: isEnabled)
        }
    }

    private func getActionInfo(for actionType: HomepageMiddlewareActionType)
    throws -> (HomepageAction, Int) {
        let actionsCalled = try XCTUnwrap(mockStore.dispatchedActions as? [HomepageAction])

        let action = try XCTUnwrap(actionsCalled.first(where: {
            $0.actionType as? HomepageMiddlewareActionType == actionType
        }))

        let actionCount = actionsCalled.filter {
            ($0.actionType as? HomepageMiddlewareActionType) == actionType
        }.count

        return (action, actionCount)
    }

    // MARK: StoreTestUtility
    func setupAppState() -> AppState {
        return AppState(
            presentedComponents: PresentedComponentsState(
                components: [
                    .homepage(
                        HomepageState(
                            windowUUID: .XCTestDefaultUUID
                        )
                    ),
                ]
            )
        )
    }
}
