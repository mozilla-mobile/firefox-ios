// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common

@testable import Client

final class HomepageViewControllerTests: XCTestCase, StoreTestUtility {
    let windowUUID: WindowUUID = .XCTestDefaultUUID
    var mockNotificationCenter: MockNotificationCenter?
    var mockThemeManager: MockThemeManager?
    var mockStore: MockStoreForMiddleware<AppState>!
    var mockThrottler: MockThrottler!
    var mockOverlayManager: MockOverlayModeManager!
    var homepageTabStateStore: HomepageTabStateStore!

    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
        homepageTabStateStore = HomepageTabStateStore()
        setupStore()
    }

    override func tearDown() async throws {
        homepageTabStateStore = nil
        mockOverlayManager = nil
        mockThrottler = nil
        mockNotificationCenter = nil
        mockThemeManager = nil
        DependencyHelperMock().reset()
        resetStore()
        try await super.tearDown()
    }

    // MARK: - Initial State
    func testInitialCreation_hasCorrectContentType() {
        let sut = createSubject()

        XCTAssertEqual(sut.contentType, .homepage)
    }

    func testInitialCreation_hasCorrectWindowUUID() {
        let sut = createSubject()

        XCTAssertEqual(sut.currentWindowUUID, .XCTestDefaultUUID)
    }

    func test_viewDidLoad_setsUpThemingAndNotifications() {
        let sut = createSubject()

        XCTAssertEqual(mockThemeManager?.getCurrentThemeCallCount, 0)
        XCTAssertEqual(mockNotificationCenter?.addPublisherCount, 0)

        sut.loadViewIfNeeded()

        XCTAssertEqual(mockThemeManager?.getCurrentThemeCallCount, 1)
        XCTAssertEqual(mockNotificationCenter?.addPublisherCount, 1)
        XCTAssertEqual(mockNotificationCenter?.observers, [.ThemeDidChange])
    }

    func test_scrollViewDidScroll_updatesStatusBarScrollDelegate() {
        let mockStatusBarScrollDelegate = MockStatusBarScrollDelegate()
        let homepageVC = createSubject(statusBarScrollDelegate: mockStatusBarScrollDelegate)
        let wallpaperConfiguration = WallpaperConfiguration(hasImage: true)
        let newState = HomepageState.reducer.legacyReducer(
            HomepageState(windowUUID: .XCTestDefaultUUID),
            WallpaperAction(
                wallpaperConfiguration: wallpaperConfiguration,
                windowUUID: .XCTestDefaultUUID,
                actionType: WallpaperMiddlewareActionType.wallpaperDidInitialize
            )
        )
        let lens = HomepageLens(
            homepageState: newState,
            shouldEmbedCenterSearch: false
        )
        homepageVC.newState(state: lens)
        let scrollView = UIScrollView()

        mockStatusBarScrollDelegate.savedScrollView = nil

        homepageVC.scrollViewDidScroll(scrollView)

        XCTAssertEqual(mockStatusBarScrollDelegate.savedScrollView, scrollView)
    }

    func test_scrollToTop_updatesStatusBarScrollDelegate_andSetsCollectionViewOffset() {
        let mockStatusBarScrollDelegate = MockStatusBarScrollDelegate()
        let homepageVC = createSubject(statusBarScrollDelegate: mockStatusBarScrollDelegate)
        let wallpaperConfiguration = WallpaperConfiguration(hasImage: true)
        let newState = HomepageState.reducer.legacyReducer(
            HomepageState(windowUUID: .XCTestDefaultUUID),
            WallpaperAction(
                wallpaperConfiguration: wallpaperConfiguration,
                windowUUID: .XCTestDefaultUUID,
                actionType: WallpaperMiddlewareActionType.wallpaperDidInitialize
            )
        )

        guard let collectionView = homepageVC.view.subviews.first(where: {
            $0 is UICollectionView
        }) as? UICollectionView else {
            XCTFail()
            return
        }

        let lens = HomepageLens(
            homepageState: newState,
            shouldEmbedCenterSearch: false
        )
        homepageVC.newState(state: lens)
        homepageVC.scrollToTop()

        XCTAssertEqual(collectionView.contentOffset, CGPoint(x: 0, y: -collectionView.adjustedContentInset.top))
        XCTAssertEqual(mockStatusBarScrollDelegate.savedScrollView, collectionView)
    }

    func test_scrollViewDidScroll_withoutScrollableContent_doesNotTriggerGeneralBrowserMiddlewareAction() throws {
        let mockStatusBarScrollDelegate = MockStatusBarScrollDelegate()
        let homepageVC = createSubject(statusBarScrollDelegate: mockStatusBarScrollDelegate)
        let scrollView = UIScrollView()
        scrollView.contentSize = CGSize(width: 320, height: 500)
        scrollView.frame = CGRect(x: 0, y: 0, width: 320, height: 600)
        scrollView.contentOffset.y = 10

        homepageVC.scrollViewDidScroll(scrollView)

        let actionCalled = mockStore.dispatchedActions.first(where: {
            $0 is GeneralBrowserMiddlewareAction
        })
        XCTAssertNil(actionCalled)
    }

    func test_scrollViewDidScroll_withScrollableContent_TriggersGeneralBrowserMiddlewareAction() throws {
        let mockStatusBarScrollDelegate = MockStatusBarScrollDelegate()
        let homepageVC = createSubject(statusBarScrollDelegate: mockStatusBarScrollDelegate)
        let scrollView = UIScrollView()
        scrollView.contentSize = CGSize(width: 320, height: 900)
        scrollView.frame = CGRect(x: 0, y: 0, width: 320, height: 600)
        scrollView.contentOffset.y = 10

        homepageVC.scrollViewDidScroll(scrollView)

        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.first(where: {
                $0 is GeneralBrowserMiddlewareAction
            }) as? GeneralBrowserMiddlewareAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? GeneralBrowserMiddlewareActionType)
        XCTAssertEqual(actionType, GeneralBrowserMiddlewareActionType.websiteDidScroll)
    }

    func test_scrollViewWillBeginDragging_triggersToolbarAction() throws {
        let homepageVC = createSubject()
        let scrollView = UIScrollView()
        scrollView.contentOffset.y = 10
        setupNimbusToolbarRefactorTesting(isEnabled: true)

        homepageVC.scrollViewWillBeginDragging(scrollView)

        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedModernActions.first(where: {
                $0 is ToolbarModernAction
            }) as? ToolbarModernAction
        )
        XCTAssertEqual(actionCalled.description, ToolbarModernAction.cancelEdit(url: nil).description)
    }

    func test_dismissKeyboard_whenInOverlayMode_cancelsEditing() {
        let homepageVC = createSubject()
        mockOverlayManager.stubbedInOverlayMode = true

        homepageVC.dismissKeyboard()

        XCTAssertEqual(mockOverlayManager.cancelEditingCallCount, 1)
    }

    func test_dismissKeyboard_whenNotInOverlayMode_doesNothing() {
        let homepageVC = createSubject()
        mockOverlayManager.stubbedInOverlayMode = false
        mockStore.dispatchedModernActions.removeAll()

        homepageVC.dismissKeyboard()

        XCTAssertEqual(mockOverlayManager.cancelEditingCallCount, 0)
        XCTAssertTrue(mockStore.dispatchedModernActions.isEmpty)
    }

    func test_traitCollectionDidChange_triggersHomepageAction() throws {
        let subject = createSubject()
        subject.traitCollectionDidChange(nil)

        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.first(where: { $0 is HomepageAction }) as? HomepageAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? HomepageActionType)
        XCTAssertEqual(actionType, HomepageActionType.traitCollectionDidChange)
        XCTAssertEqual(actionCalled.windowUUID, .XCTestDefaultUUID)
    }

    func test_viewWillAppear_triggersHomepageAction() throws {
        let subject = createSubject()

        subject.viewWillAppear(false)

        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.first(where: { $0 is HomepageAction }) as? HomepageAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? HomepageActionType)
        XCTAssertEqual(actionType, HomepageActionType.viewWillAppear)
        XCTAssertEqual(actionCalled.windowUUID, .XCTestDefaultUUID)
    }

    func test_viewDidAppear_triggersHomepageAction() throws {
        let subject = createSubject()

        subject.viewDidAppear(false)

        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.first(where: { $0 is HomepageAction }) as? HomepageAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? HomepageActionType)
        XCTAssertEqual(actionType, HomepageActionType.viewDidAppear)
        XCTAssertEqual(actionCalled.windowUUID, .XCTestDefaultUUID)
    }

    func test_viewDidLayoutSubviews_withTopSitesChange_triggersHomepageAction() throws {
        let subject = createSubject()

        let newState = HomepageState.reducer.legacyReducer(
            HomepageState(windowUUID: .XCTestDefaultUUID),
            HomepageAction(
                numberOfTopSitesPerRow: 10,
                windowUUID: .XCTestDefaultUUID,
                actionType: HomepageActionType.viewDidLayoutSubviews
            )
        )
        let lens = HomepageLens(
            homepageState: newState,
            shouldEmbedCenterSearch: false
        )
        subject.newState(state: lens)

        subject.viewDidLayoutSubviews()
        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.last(where: { $0 is HomepageAction }) as? HomepageAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? HomepageActionType)
        XCTAssertEqual(actionType, HomepageActionType.viewDidLayoutSubviews)
        XCTAssertEqual(actionCalled.windowUUID, .XCTestDefaultUUID)
    }

    func test_viewDidLayoutSubviews_withoutTopSitesChange_triggersNothing() throws {
        let subject = createSubject()

        subject.viewDidLayoutSubviews()
        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.last(where: { $0 is HomepageAction }) as? HomepageAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? HomepageActionType)
        XCTAssertNotEqual(actionType, HomepageActionType.viewDidLayoutSubviews)
    }

    func test_viewDidAppear_triggersHomepageAction() async throws {
        let subject = createSubject()
        let initialState = HomepageState(windowUUID: .XCTestDefaultUUID)

        // Add some visible sections in the collection view to trigger impression telemetry
        let populatedState = await getPopulatedCollectionViewState(from: initialState)

        // Need to call loadViewIfNeeded to load the view, newState to populate the datasource, and layoutIfNeeded to
        // reload the collectionView so that it's content is visible
        subject.loadViewIfNeeded()
        let lens = HomepageLens(
            homepageState: populatedState,
            shouldEmbedCenterSearch: false
        )
        subject.newState(state: lens)
        subject.view.layoutIfNeeded()

        subject.viewDidAppear(false)

        XCTAssertTrue(mockThrottler.didCallThrottle)
        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.last(where: { $0 is HomepageAction }) as? HomepageAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? HomepageActionType)
        XCTAssertEqual(actionType, HomepageActionType.sectionSeen)
        XCTAssertEqual(actionCalled.windowUUID, .XCTestDefaultUUID)
    }

    func test_scrollViewDidEndDecelerating_triggersHomepageAction() async throws {
        let subject = createSubject()
        let initialState = HomepageState(windowUUID: .XCTestDefaultUUID)

        // Add some visible sections in the collection view to trigger impression telemetry
        let populatedState = await getPopulatedCollectionViewState(from: initialState)

        // Need to call loadViewIfNeeded to load the view, newState to populate the datasource, and layoutIfNeeded to
        // reload the collectionView so that it's content is visible
        subject.loadViewIfNeeded()
        let lens = HomepageLens(
            homepageState: populatedState,
            shouldEmbedCenterSearch: false
        )
        subject.newState(state: lens)
        subject.view.layoutIfNeeded()

        subject.scrollViewDidEndDecelerating(UIScrollView())

        XCTAssertTrue(mockThrottler.didCallThrottle)
        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.last(where: { $0 is HomepageAction }) as? HomepageAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? HomepageActionType)
        XCTAssertEqual(actionType, HomepageActionType.sectionSeen)
        XCTAssertEqual(actionCalled.windowUUID, .XCTestDefaultUUID)
    }

    func test_newState_forTriggeringImpression_withPopulatedDataSource_triggersHomepageAction() async throws {
        let subject = createSubject()
        let initialState = HomepageState(windowUUID: .XCTestDefaultUUID)

        // Add some visible sections in the collection view to trigger impression telemetry
        let populatedState = await getPopulatedCollectionViewState(from: initialState)
        let newState = HomepageState.reducer.legacyReducer(
            populatedState,
            GeneralBrowserAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: GeneralBrowserActionType.didSelectedTabChangeToHomepage
            )
        )

        // Need to call loadViewIfNeeded to load the view, newState to populate the datasource, and layoutIfNeeded to
        // reload the collectionView so that it's content is visible
        subject.loadViewIfNeeded()
        let lens = HomepageLens(
            homepageState: newState,
            shouldEmbedCenterSearch: false
        )
        subject.newState(state: lens)
        subject.view.layoutIfNeeded()

        subject.newState(state: lens)

        XCTAssertTrue(newState.telemetryState.shouldTriggerImpression)
        XCTAssertTrue(mockThrottler.didCallThrottle)
        let actionCalled = try XCTUnwrap(
            mockStore.dispatchedActions.last(where: { $0 is HomepageAction }) as? HomepageAction
        )
        let actionType = try XCTUnwrap(actionCalled.actionType as? HomepageActionType)
        XCTAssertEqual(actionType, HomepageActionType.sectionSeen)
        XCTAssertEqual(actionCalled.windowUUID, .XCTestDefaultUUID)
    }

    func test_newState_didSelectedTabChangeToHomepageAction_forScrollToTop_setsCollectionViewOffsetToZero() {
        let mockStatusBarScrollDelegate = MockStatusBarScrollDelegate()
        let subject = createSubject(statusBarScrollDelegate: mockStatusBarScrollDelegate)
        let newState = HomepageState.reducer.legacyReducer(
            HomepageState(windowUUID: .XCTestDefaultUUID),
            GeneralBrowserAction(
                windowUUID: .XCTestDefaultUUID,
                actionType: GeneralBrowserActionType.didSelectedTabChangeToHomepage
            )
        )

        guard let collectionView = subject.view.subviews.first(where: {
            $0 is UICollectionView
        }) as? UICollectionView else {
            XCTFail()
            return
        }

        let lens = HomepageLens(
            homepageState: newState,
            shouldEmbedCenterSearch: false
        )
        subject.newState(state: lens)

        XCTAssertEqual(collectionView.contentOffset, CGPoint(x: 0, y: -collectionView.adjustedContentInset.top))
    }

    func test_restoreContentOffset_withStoredOffset_setsCollectionViewOffset() {
        let tabManager = HomepageRestoreContentOffsetTabManager()
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        homepageTabStateStore.updateState(for: tab.tabUUID) { $0.scrollOffsetY = 180 }
        let subject = createSubject(tabManager: tabManager)

        subject.loadViewIfNeeded()

        guard let collectionView = subject.view.subviews.first(where: {
            $0 is UICollectionView
        }) as? UICollectionView else {
            XCTFail()
            return
        }

        collectionView.contentOffset = CGPoint(x: 0, y: 0)

        subject.restoreVerticalScrollOffset()

        XCTAssertEqual(collectionView.contentOffset.y, 180)
    }

    func test_restoreContentOffset_withoutStoredOffset_scrollsToTop() {
        let tabManager = HomepageRestoreContentOffsetTabManager()
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        let subject = createSubject(tabManager: tabManager)

        subject.loadViewIfNeeded()

        guard let collectionView = subject.view.subviews.first(where: {
            $0 is UICollectionView
        }) as? UICollectionView else {
            XCTFail()
            return
        }

        collectionView.contentOffset = CGPoint(x: 0, y: 75)

        subject.restoreVerticalScrollOffset()

        XCTAssertEqual(collectionView.contentOffset, CGPoint(x: 0, y: -collectionView.adjustedContentInset.top))
    }

    func test_restoreContentOffset_whenNotForcedAndSameTab_doesNotRestoreStoredOffset() {
        let tabManager = HomepageRestoreContentOffsetTabManager()
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        homepageTabStateStore.updateState(for: tab.tabUUID) { $0.scrollOffsetY = 180 }
        let subject = createSubject(tabManager: tabManager)

        subject.loadViewIfNeeded()
        subject.viewWillAppear(false)

        guard let collectionView = subject.view.subviews.first(where: {
            $0 is UICollectionView
        }) as? UICollectionView else {
            XCTFail()
            return
        }

        collectionView.contentOffset = CGPoint(x: 0, y: 75)

        subject.restoreVerticalScrollOffset(force: false)

        XCTAssertEqual(collectionView.contentOffset.y, 75)
    }

    func test_viewDidDisappear_savesVerticalScrollOffset() {
        let tabManager = HomepageRestoreContentOffsetTabManager()
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        let subject = createSubject(tabManager: tabManager)

        subject.loadViewIfNeeded()
        subject.viewWillAppear(false)

        guard let collectionView = subject.view.subviews.first(where: {
            $0 is UICollectionView
        }) as? UICollectionView else {
            XCTFail()
            return
        }

        collectionView.contentOffset = CGPoint(x: 0, y: 140)

        subject.viewWillDisappear(false)

        XCTAssertEqual(homepageTabStateStore.state(for: tab.tabUUID).scrollOffsetY, 140)
    }

    func test_stopScrollingAndSaveVerticalScrollOffset_savesCurrentOffset() {
        let tabManager = HomepageRestoreContentOffsetTabManager()
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        let subject = createSubject(tabManager: tabManager)

        subject.loadViewIfNeeded()
        subject.viewWillAppear(false)

        guard let collectionView = subject.view.subviews.first(where: {
            $0 is UICollectionView
        }) as? UICollectionView else {
            XCTFail()
            return
        }

        collectionView.contentOffset = CGPoint(x: 0, y: 140)

        subject.stopScrollingAndSaveVerticalScrollOffset()

        XCTAssertEqual(homepageTabStateStore.state(for: tab.tabUUID).scrollOffsetY, 140)
    }

    func test_scrollViewDidEndDragging_savesVerticalScrollOffset() {
        let tabManager = HomepageRestoreContentOffsetTabManager()
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        let subject = createSubject(tabManager: tabManager)

        subject.loadViewIfNeeded()
        subject.viewWillAppear(false)

        guard let collectionView = subject.view.subviews.first(where: {
            $0 is UICollectionView
        }) as? UICollectionView else {
            XCTFail()
            return
        }

        collectionView.contentOffset = CGPoint(x: 0, y: 140)

        subject.scrollViewDidEndDragging(UIScrollView(), willDecelerate: false)

        XCTAssertEqual(homepageTabStateStore.state(for: tab.tabUUID).scrollOffsetY, 140)
    }

    func test_scrollViewDidEndDecelerating_savesVerticalScrollOffset() {
        let tabManager = HomepageRestoreContentOffsetTabManager()
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        let subject = createSubject(tabManager: tabManager)

        subject.loadViewIfNeeded()
        subject.viewWillAppear(false)

        guard let collectionView = subject.view.subviews.first(where: {
            $0 is UICollectionView
        }) as? UICollectionView else {
            XCTFail()
            return
        }

        collectionView.contentOffset = CGPoint(x: 0, y: 140)

        subject.scrollViewDidEndDecelerating(UIScrollView())

        XCTAssertEqual(homepageTabStateStore.state(for: tab.tabUUID).scrollOffsetY, 140)
    }

    func test_didSelectJumpBackInItem_withOpenTab_dispatchesTapOnCellWithThatTab() throws {
        let tab = Tab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tab.url = URL(string: "https://www.mozilla.org")!
        let tabManager = MockTabManager()
        tabManager.tabsByUUID = [tab.tabUUID: tab]
        let subject = createSubject(tabManager: tabManager)

        try selectJumpBackInItem(for: tab, in: subject)

        let action = try XCTUnwrap(mockStore.dispatchedActions.last as? JumpBackInAction)
        XCTAssertEqual(action.actionType as? JumpBackInActionType, .tapOnCell)
        XCTAssertIdentical(action.tab, tab)
    }

    func test_didSelectJumpBackInItem_withClosedTab_dispatchesNothing() throws {
        let tab = Tab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        tab.url = URL(string: "https://www.mozilla.org")!
        let subject = createSubject(tabManager: MockTabManager())

        try selectJumpBackInItem(for: tab, in: subject)

        XCTAssertTrue(mockStore.dispatchedActions.isEmpty)
    }

    func test_newState_updatesWallpaperHeightConstraint_withAvailableWallpaperHeight() throws {
        let subject = createSubject()
        subject.loadViewIfNeeded()

        let stateWithWallpaperHeight = HomepageState.reducer.legacyReducer(
            HomepageState(windowUUID: .XCTestDefaultUUID),
            HomepageAction(
                availableContentHeight: 100,
                availableWallpaperHeight: 300,
                windowUUID: .XCTestDefaultUUID,
                actionType: HomepageActionType.availableContentHeightDidChange
            )
        )

        let lens = HomepageLens(
            homepageState: stateWithWallpaperHeight,
            shouldEmbedCenterSearch: false
        )
        subject.newState(state: lens)

        let wallpaperView = try XCTUnwrap(
            subject.view.subviews.first(where: { $0 is WallpaperBackgroundView }) as? WallpaperBackgroundView
        )
        let wallpaperHeightConstraint = try XCTUnwrap(
            wallpaperView.constraints.first(where: { $0.firstAttribute == .height && $0.firstItem === wallpaperView })
        )
        XCTAssertEqual(wallpaperHeightConstraint.constant, 300)
    }

    /// Regression test for a memory leak.
    func test_newsTransitionHeader_whenRendered_doesNotRetainViewController() async throws {
        let subject = createSubject()
        let populatedState = await getPopulatedCollectionViewState(from: HomepageState(windowUUID: .XCTestDefaultUUID))
        subject.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        subject.loadViewIfNeeded()
        let lens = HomepageLens(
            homepageState: populatedState,
            shouldEmbedCenterSearch: false
        )
        subject.newState(state: lens)
        subject.view.layoutIfNeeded()

        let collectionView = try getCollectionView(from: subject)
        let pocketSectionIndex = try getPocketSectionIndex(from: collectionView)
        let headerIndexPath = IndexPath(item: 0, section: pocketSectionIndex)
        let headerAttributes = try XCTUnwrap(collectionView.layoutAttributesForSupplementaryElement(
            ofKind: UICollectionView.elementKindSectionHeader,
            at: headerIndexPath
        ))
        // The news section starts below the fold, so scroll it on screen to make the header render.
        collectionView.contentOffset.y = headerAttributes.frame.minY
        collectionView.layoutIfNeeded()

        let header = collectionView.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionHeader,
            at: headerIndexPath
        )

        XCTAssertTrue(header is NewsTransitionHeaderCell)
    }

    /// Shows `tab` as the only Jump Back In item on `subject`'s homepage and taps it. Only the actions the tap
    /// dispatches are left in `mockStore`.
    private func selectJumpBackInItem(for tab: Tab, in subject: HomepageViewController) throws {
        var state = HomepageState.reducer.legacyReducer(
            HomepageState(windowUUID: .XCTestDefaultUUID),
            TabManagerAction(
                recentTabs: [tab],
                windowUUID: .XCTestDefaultUUID,
                actionType: TabManagerMiddlewareActionType.fetchedRecentTabs
            )
        )
        state = HomepageState.reducer.legacyReducer(
            state,
            JumpBackInAction(
                isEnabled: true,
                windowUUID: .XCTestDefaultUUID,
                actionType: JumpBackInActionType.toggleShowSectionSetting
            )
        )
        subject.loadViewIfNeeded()
        let lens = HomepageLens(
            homepageState: state,
            shouldEmbedCenterSearch: false
        )
        subject.newState(state: lens)

        let collectionView = try XCTUnwrap(
            subject.view.subviews.first(where: { $0 is UICollectionView }) as? UICollectionView
        )
        let dataSource = try XCTUnwrap(collectionView.dataSource as? HomepageDiffableDataSource)
        let config = try XCTUnwrap(state.jumpBackInState.jumpBackInTabs.first)
        let indexPath = try XCTUnwrap(dataSource.indexPath(for: .jumpBackIn(config)))

        mockStore.dispatchedActions.removeAll()
        subject.collectionView(collectionView, didSelectItemAt: indexPath)
    }

    private func createSubject(
        tabManager: TabManager = MockTabManager(),
        statusBarScrollDelegate: StatusBarScrollDelegate? = nil
    ) -> HomepageViewController {
        let notificationCenter = MockNotificationCenter()
        let themeManager = MockThemeManager()
        let overlayManager = MockOverlayModeManager()
        let throttler = MockThrottler()
        mockOverlayManager = overlayManager
        mockNotificationCenter = notificationCenter
        mockThemeManager = themeManager
        mockThrottler = throttler
        let homepageViewController = HomepageViewController(
            windowUUID: .XCTestDefaultUUID,
            themeManager: themeManager,
            tabManager: tabManager,
            homepageTabStateStore: homepageTabStateStore,
            overlayManager: overlayManager,
            statusBarScrollDelegate: statusBarScrollDelegate,
            toastContainer: UIView(),
            notificationCenter: notificationCenter,
            throttler: mockThrottler
        )
        trackForMemoryLeaks(homepageViewController)
        return homepageViewController
    }

    func setupAppState() -> Client.AppState {
        return AppState()
    }

    private func setupNimbusToolbarRefactorTesting(isEnabled: Bool) {
        FxNimbus.shared.features.toolbarRefactorFeature.with { _ in
            return ToolbarRefactorFeature()
        }
    }

    private func getCollectionView(from subject: HomepageViewController) throws -> UICollectionView {
        return try XCTUnwrap(subject.view.subviews.first(where: { $0 is UICollectionView }) as? UICollectionView)
    }

    private func getPocketSectionIndex(from collectionView: UICollectionView) throws -> Int {
        let dataSource = try XCTUnwrap(collectionView.dataSource as? HomepageDiffableDataSource)
        return try XCTUnwrap(dataSource.snapshot().sectionIdentifiers.firstIndex(where: { section in
            if case .pocket = section { return true }
            return false
        }))
    }

    @available(iOS 16.0, *)
    private func emptySpaceContextMenuConfiguration(
        isCustomWallpapersEnabled: Bool,
        onSpacer: Bool = false
    ) throws -> UIContextMenuConfiguration? {
        let featureFlags = MockNimbusFeatureFlags()
        if isCustomWallpapersEnabled {
            featureFlags.enabledFlags = [.customWallpapers]
        }
        DependencyHelperMock().bootstrapDependencies(injectedFeatureFlagProvider: featureFlags)

        let sut = createSubject()
        sut.loadViewIfNeeded()
        let collectionView = try getCollectionView(from: sut)
        let indexPaths = onSpacer ? [IndexPath(item: 0, section: try getSpacerSectionIndex(from: collectionView))] : []
        return sut.collectionView(collectionView, contextMenuConfigurationForItemsAt: indexPaths, point: .zero)
    }

    private func getSpacerSectionIndex(from collectionView: UICollectionView) throws -> Int {
        let dataSource = try XCTUnwrap(collectionView.dataSource as? HomepageDiffableDataSource)
        return try XCTUnwrap(dataSource.snapshot().sectionIdentifiers.firstIndex(where: { section in
            if case .spacer = section { return true }
            return false
        }))
    }

    private func getPopulatedCollectionViewState(from currentState: HomepageState) async -> HomepageState {
        let merinoManager = MockMerinoManager()
        let merinoStories = await merinoManager.getMerinoItems(source: .homepage)
        return HomepageState.reducer.legacyReducer(
            currentState,
            MerinoAction(
                merinoStoryResponse: merinoStories,
                windowUUID: windowUUID,
                actionType: MerinoMiddlewareActionType.retrievedUpdatedHomepageStories
            )
        )
    }

    // MARK: - Empty space context menu
    @available(iOS 16.0, *)
    func test_contextMenuForEmptySpace_withCustomWallpapersEnabled_returnsMenu() throws {
        let configuration = try emptySpaceContextMenuConfiguration(isCustomWallpapersEnabled: true)

        XCTAssertNotNil(configuration)
    }

    @available(iOS 16.0, *)
    func test_contextMenuForEmptySpace_withCustomWallpapersDisabled_returnsNil() throws {
        let configuration = try emptySpaceContextMenuConfiguration(isCustomWallpapersEnabled: false)

        XCTAssertNil(configuration)
    }

    @available(iOS 16.0, *)
    func test_contextMenuForSpacer_withCustomWallpapersEnabled_returnsMenu() throws {
        let configuration = try emptySpaceContextMenuConfiguration(isCustomWallpapersEnabled: true, onSpacer: true)

        XCTAssertNotNil(configuration)
    }

    @available(iOS 16.0, *)
    func test_previewForHighlightingContextMenu_forEmptySpace_returnsClearPreviewAtPoint() throws {
        let featureFlags = MockNimbusFeatureFlags()
        featureFlags.enabledFlags = [.customWallpapers]
        DependencyHelperMock().bootstrapDependencies(injectedFeatureFlagProvider: featureFlags)
        let sut = createSubject()
        sut.loadViewIfNeeded()
        let collectionView = try getCollectionView(from: sut)
        let point = CGPoint(x: 10, y: 20)
        let configuration = try XCTUnwrap(
            sut.collectionView(collectionView, contextMenuConfigurationForItemsAt: [], point: point)
        )

        let preview = sut.collectionView(collectionView, previewForHighlightingContextMenuWithConfiguration: configuration)

        XCTAssertEqual(preview?.parameters.backgroundColor, .clear)
        XCTAssertEqual(preview?.target.center, point)
    }

    // MARK: - Embedded address bar visibility
    func test_viewDidLoad_withFlagEnabledAndTopPosition_addsEmbeddedAddressBar() {
        let embeddedAddressBar = loadEmbeddedAddressBar(isFlagEnabled: true, position: .top)

        XCTAssertNotNil(embeddedAddressBar)
    }

    func test_viewDidLoad_withFlagEnabled_embeddedAddressBarStartsHidden() {
        let embeddedAddressBar = loadEmbeddedAddressBar(isFlagEnabled: true, position: .bottom)

        XCTAssertEqual(embeddedAddressBar?.isHidden, true)
    }

    func test_viewDidLoad_withFlagDisabled_embeddedAddressBarStartsHidden() {
        let embeddedAddressBar = loadEmbeddedAddressBar(isFlagEnabled: false, position: .top)

        XCTAssertEqual(embeddedAddressBar?.isHidden, true)
    }

    // MARK: - Embedded address bar animations
    func testCenterSearchAnimation_partOneTranslationAnimation_finishesAndFiresAction() {
        let expectedAction = HomepageModernAction.didFinishTranslatingEmbeddedCenterSearchBarToTop

        let subject = createSubject()

        let initialSearchBarState = SearchBarState(
            windowUUID: .XCTestDefaultUUID,
            isCenterSearchEnabled: true,
            startAnimatingEmbeddedSearchBarToTop: true, // Fires part one of 2-part animation (translate animation)
            startAnimatingEmbeddedToRealAddressBarSwap: false
        )
        let initialHomepageState = LensTestUtility.populatedHomepageStateFactory(withSearchBarState: initialSearchBarState)
        let lens = HomepageLens(homepageState: initialHomepageState, shouldEmbedCenterSearch: true)

        let expectation = XCTestExpectation(description: "Fired action after first part of animation completed")
        mockStore.dispatchCalledWith = { withModernAction in
            guard case HomepageModernAction.didFinishTranslatingEmbeddedCenterSearchBarToTop = withModernAction else {
                return
            }
            expectation.fulfill()
        }

        subject.newState(state: lens)

        wait(for: [expectation], timeout: 3)

        let filteredActions = mockStore.dispatchedModernActions
            .compactMap { $0 as? HomepageModernAction }
            .filter {
                if case .didFinishTranslatingEmbeddedCenterSearchBarToTop = $0 { return true }
                return false
            }

        XCTAssertEqual(filteredActions, [expectedAction])
    }

    // MARK: Private helpers
    private func loadEmbeddedAddressBar(isFlagEnabled: Bool, position: SearchBarPosition) -> UIView? {
        let featureFlags = MockNimbusFeatureFlags()
        if isFlagEnabled {
            featureFlags.enabledFlags = [.homepageAnimatedCenterSearchBar]
        }
        let userPreferences = MockUserFeaturePreferences()
        userPreferences.searchBarPosition = position
        DependencyHelperMock().bootstrapDependencies(
            injectedFeatureFlagProvider: featureFlags,
            injectedUserFeaturePreferences: userPreferences
        )

        let subject = createSubject()
        subject.loadViewIfNeeded()
        return subject.view.subviews.first {
            $0.accessibilityIdentifier == AccessibilityIdentifiers.FirefoxHomepage.EmbeddedAddressBar.view
        }
    }
}

// FXIOS-13346 / FXIOS-13343 - needed to update tests since we added a bandaid fix to not call
@MainActor
private func changeInitialStateToTriggerUpdateInSnapshot() -> HomepageState {
   return HomepageState.reducer.legacyReducer(
        HomepageState(windowUUID: .XCTestDefaultUUID),
        GeneralBrowserAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: GeneralBrowserActionType.didSelectedTabChangeToHomepage
        )
    )
}

private final class HomepageRestoreContentOffsetTabManager: MockTabManager {
    override func getTabForUUID(uuid: TabUUID) -> Tab? {
        return tabs.first(where: { $0.tabUUID == uuid })
    }
}
