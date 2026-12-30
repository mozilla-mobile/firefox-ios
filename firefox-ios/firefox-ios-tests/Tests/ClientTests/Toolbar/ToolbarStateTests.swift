// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Redux
import XCTest
import Common

@testable import Client

final class ToolbarStateTests: XCTestCase, StoreTestUtility {
    let windowUUID: WindowUUID = .XCTestDefaultUUID
    var mockStore: MockStoreForMiddleware<AppState>!
    var mockProfile: MockProfile!

    override func setUp() async throws {
        try await super.setUp()
        mockProfile = makeProfile()
        DependencyHelperMock().bootstrapDependencies()

        // We must reset the global mock store prior to each test
        setupStore()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        resetStore()
        mockProfile = nil
        try await super.tearDown()
    }

    func tests_initialState_returnsExpectedState() {
        let initialState = createSubject()

        XCTAssertEqual(initialState.windowUUID, windowUUID)
        XCTAssertEqual(initialState.toolbarPosition, .top)
        XCTAssertFalse(initialState.isPrivateMode)
        XCTAssertEqual(initialState.addressToolbar, AddressBarState(windowUUID: windowUUID))
        XCTAssertEqual(initialState.navigationToolbar, NavigationBarState(windowUUID: windowUUID))
        XCTAssertTrue(initialState.isShowingNavigationToolbar)
        XCTAssertFalse(initialState.isShowingTopTabs)
        XCTAssertFalse(initialState.canGoBack)
        XCTAssertFalse(initialState.canGoForward)
        XCTAssertEqual(initialState.numberOfTabs, 1)
        XCTAssertFalse(initialState.showMenuWarningBadge)
        XCTAssertFalse(initialState.canShowNavigationHint)
        XCTAssertTrue(initialState.shouldAnimate)
    }

    func test_didLoadToolbarsAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let configuration = ToolbarLoadConfiguration(
            toolbarPosition: .top,
            toolbarLayout: .version2,
            tabTrayButtonStyle: .screenshot,
            isTranslucent: true,
            middleButton: .home,
            isTranslationsEnabled: false,
            isNovaDesignEnabled: true
        )

        let newState = reducer.modernReducer(
            initialState,
            ToolbarMiddlewareModernAction.didLoadToolbars(configuration: configuration),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertEqual(newState.toolbarPosition, .top)
        XCTAssertEqual(newState.toolbarLayout, .version2)
        XCTAssertEqual(newState.tabTrayButtonStyle, .screenshot)
        XCTAssertTrue(newState.isTranslucent)
        XCTAssertFalse(newState.isTranslationsEnabled)
        XCTAssertEqual(newState.navigationToolbar.middleButton, .home)
        XCTAssertTrue(newState.navigationToolbar.isNovaDesignEnabled)
        XCTAssertTrue(newState.addressToolbar.isNovaDesignEnabled)
        XCTAssertFalse(newState.isPrivateMode)
        XCTAssertTrue(newState.isShowingNavigationToolbar)
        XCTAssertFalse(newState.isShowingTopTabs)
        XCTAssertFalse(newState.canGoBack)
        XCTAssertFalse(newState.canGoForward)
        XCTAssertEqual(newState.numberOfTabs, 1)
        XCTAssertFalse(newState.showMenuWarningBadge)
        XCTAssertFalse(newState.canShowNavigationHint)
        XCTAssertNil(newState.addressToolbar.translationConfiguration)
    }

    func test_urlDidChangeAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = loadWebsiteAction(state: initialState, reducer: reducer)

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertFalse(newState.isPrivateMode)
        XCTAssertTrue(newState.isShowingNavigationToolbar)
        XCTAssertTrue(newState.canGoBack)
        XCTAssertFalse(newState.canGoForward)
        XCTAssertNil(newState.addressToolbar.translationConfiguration)
    }

    func test_urlDidChangeAction_withTranslationConfiguration_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            urlDidChangeAction(translationConfiguration: TranslationConfiguration(prefs: mockProfile.prefs)),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertNotNil(newState.addressToolbar.translationConfiguration)
    }

    func test_searchTermDidSetAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.searchTermDidSet(searchTerm: "text"),
            windowUUID
        )

        XCTAssertNotEqual(newState.addressToolbar, initialState.addressToolbar)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_didStartEditingUrlAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            windowUUID
        )

        XCTAssertNotEqual(newState.addressToolbar, initialState.addressToolbar)
        XCTAssertTrue(newState.addressToolbar.isEditing)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_didStartEditingUrlAction_fromAnotherWindow_doesNotChangeState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            WindowUUID()
        )

        XCTAssertEqual(newState.addressToolbar, initialState.addressToolbar)
        XCTAssertEqual(newState.shouldAnimate, initialState.shouldAnimate)
    }

    func test_didStartEditingUrlAction_whenAnimationsDisabled_reenablesAnimations() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let animationsDisabledState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.animationStateChanged(shouldAnimate: false),
            windowUUID
        )
        XCTAssertFalse(animationsDisabledState.shouldAnimate)

        let newState = reducer.modernReducer(
            animationsDisabledState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            windowUUID
        )

        XCTAssertTrue(newState.shouldAnimate)
    }

    func test_didStartEditingUrlAction_whenAddressBarMinimized_restoresAddressBar() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let minimizedState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.userDidScroll(minimizeAddressBar: true),
            windowUUID
        )
        XCTAssertTrue(minimizedState.isAddressBarMinimized)

        let newState = reducer.modernReducer(
            minimizedState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            windowUUID
        )

        XCTAssertTrue(newState.addressToolbar.isEditing)
        XCTAssertFalse(newState.isAddressBarMinimized)
    }

    func test_userDidScrollAction_whileEditing_doesNotMinimizeAddressBar() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let editingState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            windowUUID
        )
        XCTAssertTrue(editingState.addressToolbar.isEditing)

        let newState = reducer.modernReducer(
            editingState,
            ToolbarModernAction.userDidScroll(minimizeAddressBar: true),
            windowUUID
        )

        XCTAssertFalse(newState.isAddressBarMinimized)
    }

    func test_cancelEditAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.cancelEdit(url: nil),
            windowUUID
        )

        XCTAssertEqual(newState.addressToolbar, initialState.addressToolbar)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_keyboardRequestChangeAction_whenHiding_returnsExpectedState() {
        let baseState = createSubject()
        let initialState = baseState.copy(addressToolbar: baseState.addressToolbar.copy(shouldShowKeyboard: true))
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didKeyboardRequestChange(shouldShow: false),
            windowUUID
        )

        XCTAssertNotEqual(newState.addressToolbar, initialState.addressToolbar)
        XCTAssertFalse(newState.addressToolbar.shouldShowKeyboard)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_keyboardRequestChangeAction_whenShowing_returnsExpectedState() {
        let baseState = createSubject()
        let initialState = baseState.copy(addressToolbar: baseState.addressToolbar.copy(shouldShowKeyboard: false))
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didKeyboardRequestChange(shouldShow: true),
            windowUUID
        )

        XCTAssertNotEqual(newState.addressToolbar, initialState.addressToolbar)
        XCTAssertTrue(newState.addressToolbar.shouldShowKeyboard)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_websiteLoadingStateDidChangeAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.websiteLoadingStateDidChange(isLoading: true),
            windowUUID
        )

        XCTAssertTrue(newState.addressToolbar.isLoading)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_websiteLoadingStateDidChangeAction_fromAnotherWindow_doesNotChangeState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.websiteLoadingStateDidChange(isLoading: true),
            WindowUUID()
        )

        XCTAssertFalse(newState.addressToolbar.isLoading)
    }

    func test_websiteDidScrollAction_pastTopOfPage_setsIsScrolled() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.legacyReducer(
            initialState,
            GeneralBrowserMiddlewareAction(
                scrollOffset: CGPoint(x: 0, y: 100),
                windowUUID: windowUUID,
                actionType: GeneralBrowserMiddlewareActionType.websiteDidScroll)
        )

        XCTAssertTrue(newState.isScrolled)
    }

    func test_websiteDidScrollAction_backAtTopOfPage_clearsIsScrolled() {
        let initialState = createSubject().copy(isScrolled: true)
        let reducer = toolbarReducer()

        let newState = reducer.legacyReducer(
            initialState,
            GeneralBrowserMiddlewareAction(
                scrollOffset: CGPoint(x: 0, y: 0),
                windowUUID: windowUUID,
                actionType: GeneralBrowserMiddlewareActionType.websiteDidScroll)
        )

        XCTAssertFalse(newState.isScrolled)
    }

    func test_urlDidChangeAction_withScrollOffsetPastTop_updatesIsScrolled() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            urlDidChangeAction(scrollOffset: CGPoint(x: 0, y: 50)),
            windowUUID
        )

        XCTAssertTrue(newState.isScrolled)
    }

    func test_urlDidChangeAction_withScrollOffsetAtTop_updatesIsScrolled() {
        let initialState = createSubject().copy(isScrolled: true)
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            urlDidChangeAction(scrollOffset: .zero),
            windowUUID
        )

        XCTAssertFalse(newState.isScrolled)
    }

    func test_urlDidChangeAction_withPrivateTab_updatesIsPrivateMode() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(initialState, urlDidChangeAction(isPrivate: true), windowUUID)

        XCTAssertTrue(newState.isPrivateMode)
    }

    func test_urlDidChangeAction_withoutIsShowingNavigationToolbar_keepsPreviousValue() {
        let initialState = createSubject().copy(isShowingNavigationToolbar: false)
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            urlDidChangeAction(isShowingNavigationToolbar: nil),
            windowUUID
        )

        XCTAssertFalse(newState.isShowingNavigationToolbar)
    }

    func test_googleLensAvailabilityDidChangeAction_updatesAddressToolbarGoogleLensAvailability() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.legacyReducer(
            initialState,
            ToolbarMiddlewareAction(
                isGoogleLensEnabled: true,
                windowUUID: windowUUID,
                actionType: ToolbarMiddlewareActionType.googleLensAvailabilityDidChange)
        )

        XCTAssertEqual(newState.addressToolbar.editingAccessoryAction?.actionType, .googleLens)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_searchTermDidClearAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()
        let stateWithSearchTerm = initialState.copy(
            addressToolbar: initialState.addressToolbar.copy(searchTerm: "text").copy(isEmptySearch: false)
        )

        let newState = reducer.modernReducer(
            stateWithSearchTerm,
            ToolbarModernAction.searchTermDidClear,
            windowUUID
        )

        XCTAssertNil(newState.addressToolbar.searchTerm)
        XCTAssertTrue(newState.addressToolbar.isEmptySearch)
        XCTAssertTrue(newState.addressToolbar.isEditing)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_searchTermDidClearAction_fromAnotherWindow_doesNotChangeState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()
        let stateWithSearchTerm = initialState.copy(
            addressToolbar: initialState.addressToolbar.copy(searchTerm: "text").copy(isEmptySearch: false)
        )

        let newState = reducer.modernReducer(
            stateWithSearchTerm,
            ToolbarModernAction.searchTermDidClear,
            WindowUUID()
        )

        XCTAssertEqual(newState.addressToolbar, stateWithSearchTerm.addressToolbar)
    }

    func test_searchTermDidChangeAction_whenEmpty_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()
        let stateWithSearchTerm = initialState.copy(
            addressToolbar: initialState.addressToolbar.copy(isEmptySearch: false)
        )

        let newState = reducer.modernReducer(
            stateWithSearchTerm,
            ToolbarModernAction.searchTermDidChange(isEmpty: true),
            windowUUID
        )

        XCTAssertTrue(newState.addressToolbar.isEmptySearch)
        XCTAssertTrue(newState.addressToolbar.isEditing)
        XCTAssertTrue(newState.addressToolbar.didStartTyping)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_searchTermDidChangeAction_whenNotEmpty_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.searchTermDidChange(isEmpty: false),
            windowUUID
        )

        XCTAssertFalse(newState.addressToolbar.isEmptySearch)
        XCTAssertTrue(newState.addressToolbar.isEditing)
        XCTAssertTrue(newState.addressToolbar.didStartTyping)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_searchTermDidChangeAction_fromAnotherWindow_doesNotChangeState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.searchTermDidChange(isEmpty: false),
            WindowUUID()
        )

        XCTAssertEqual(newState.addressToolbar, initialState.addressToolbar)
    }

    func test_animationStateChanged_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.animationStateChanged(shouldAnimate: false),
            windowUUID
        )

        XCTAssertNotEqual(newState.shouldAnimate, initialState.shouldAnimate)
        XCTAssertFalse(newState.shouldAnimate)
    }

    func test_animationStateChanged_afterDisabled_restoresAnimation() {
        let subject = createSubject()
        let reducer = toolbarReducer()
        let disabledState = reducer.modernReducer(
            subject,
            ToolbarModernAction.animationStateChanged(shouldAnimate: false),
            windowUUID
        )

        let newState = reducer.modernReducer(
            disabledState,
            ToolbarModernAction.animationStateChanged(shouldAnimate: true),
            windowUUID
        )

        XCTAssertFalse(disabledState.shouldAnimate)
        XCTAssertTrue(newState.shouldAnimate)
    }

    func test_animationStateChanged_fromAnotherWindow_doesNotChangeState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.animationStateChanged(shouldAnimate: false),
            WindowUUID()
        )

        XCTAssertTrue(newState.shouldAnimate)
    }

    func test_translucencyDidChange_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.translucencyDidChange(isTranslucent: !initialState.isTranslucent),
            windowUUID
        )

        XCTAssertNotEqual(newState.isTranslucent, initialState.isTranslucent)
    }

    func test_translucencyDidChange_fromAnotherWindow_doesNotChangeState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.translucencyDidChange(isTranslucent: !initialState.isTranslucent),
            WindowUUID()
        )

        XCTAssertEqual(newState.isTranslucent, initialState.isTranslucent)
    }

    func test_showMenuWarningBadgeAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.showMenuWarningBadge(isShown: true),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertTrue(newState.showMenuWarningBadge)
    }

    func test_showMenuWarningBadgeAction_fromAnotherWindow_doesNotChangeState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.showMenuWarningBadge(isShown: true),
            WindowUUID()
        )

        XCTAssertFalse(newState.showMenuWarningBadge)
    }

    func test_numberOfTabsChangedAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.numberOfTabsChanged(count: 2),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertEqual(newState.numberOfTabs, 2)
        XCTAssertEqual(newState.addressToolbar, initialState.addressToolbar)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_tabGroupsButtonChangedAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()
        let configuration = TabGroupsToolbarButtonConfiguration(selectedGroup: TabGroup(title: "Work"))

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.tabGroupsButtonChanged(configuration: configuration),
            windowUUID
        )
        let clearedState = reducer.modernReducer(
            newState,
            ToolbarModernAction.tabGroupsButtonChanged(configuration: nil),
            windowUUID
        )

        XCTAssertNil(initialState.tabGroupsButton)
        XCTAssertEqual(newState.tabGroupsButton, configuration)
        XCTAssertEqual(newState.numberOfTabs, initialState.numberOfTabs)
        XCTAssertNil(clearedState.tabGroupsButton)
    }

    func test_toolbarPositionChangedAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.toolbarPositionChanged(position: .bottom),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertEqual(newState.toolbarPosition, .bottom)
    }

    func test_toolbarPositionChangedAction_fromAnotherWindow_doesNotChangeState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.toolbarPositionChanged(position: .bottom),
            WindowUUID()
        )

        XCTAssertEqual(newState.toolbarPosition, initialState.toolbarPosition)
    }

    func test_canSummarizeDidChangeAction_setsCanSummarizeAndKeepsReaderModeState() {
        let initialState = createSubject().copy(
            addressToolbar: createSubject().addressToolbar.copy(readerModeState: .active)
        )
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.canSummarizeDidChange(canSummarize: true),
            windowUUID
        )

        XCTAssertTrue(newState.addressToolbar.canSummarize)
        XCTAssertEqual(newState.addressToolbar.readerModeState, .active)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_readerModeStateDidChangeAction_setsReaderModeStateAndKeepsCanSummarize() {
        let initialState = createSubject().copy(
            addressToolbar: createSubject().addressToolbar.copy(canSummarize: true)
        )
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.readerModeStateDidChange(readerModeState: .active),
            windowUUID
        )

        XCTAssertEqual(newState.addressToolbar.readerModeState, .active)
        XCTAssertTrue(newState.addressToolbar.canSummarize)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_navigationMiddleButtonDidChangeAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.navigationMiddleButtonDidChange(middleButton: .home),
            windowUUID
        )

        XCTAssertEqual(newState.addressToolbar, initialState.addressToolbar)
        XCTAssertEqual(newState.navigationToolbar.middleButton, .home)
    }

    func test_navigationMiddleButtonDidChangeAction_forDifferentWindow_returnsUnchangedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.navigationMiddleButtonDidChange(middleButton: .home),
            WindowUUID()
        )

        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_backForwardButtonStateChangedAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let urlDidChangeState = loadWebsiteAction(state: initialState, reducer: reducer)
        let newState = reducer.modernReducer(
            urlDidChangeState,
            ToolbarModernAction.backForwardButtonStateChanged(canGoBack: false, canGoForward: true),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertFalse(newState.canGoBack)
        XCTAssertTrue(newState.canGoForward)
    }

    func test_backForwardButtonStateChangedAction_withOnlyCanGoBack_keepsCanGoForward() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let urlDidChangeState = loadWebsiteAction(state: initialState, reducer: reducer)
        let newState = reducer.modernReducer(
            urlDidChangeState,
            ToolbarModernAction.backForwardButtonStateChanged(canGoBack: false, canGoForward: nil),
            windowUUID
        )

        XCTAssertFalse(newState.canGoBack)
        XCTAssertEqual(newState.canGoForward, urlDidChangeState.canGoForward)
    }

    func test_backForwardButtonStateChangedAction_withOnlyCanGoForward_keepsCanGoBack() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let urlDidChangeState = loadWebsiteAction(state: initialState, reducer: reducer)
        let newState = reducer.modernReducer(
            urlDidChangeState,
            ToolbarModernAction.backForwardButtonStateChanged(canGoBack: nil, canGoForward: true),
            windowUUID
        )

        XCTAssertTrue(newState.canGoForward)
        XCTAssertEqual(newState.canGoBack, urlDidChangeState.canGoBack)
    }

    func test_traitCollectionDidChangeAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.traitCollectionDidChange(isShowingNavigationToolbar: false, isShowingTopTabs: true),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertFalse(newState.isShowingNavigationToolbar)
        XCTAssertTrue(newState.isShowingTopTabs)
    }

    func test_traitCollectionDidChangeAction_fromAnotherWindow_doesNotChangeState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.traitCollectionDidChange(isShowingNavigationToolbar: false, isShowingTopTabs: true),
            WindowUUID()
        )

        XCTAssertEqual(newState.isShowingNavigationToolbar, initialState.isShowingNavigationToolbar)
        XCTAssertEqual(newState.isShowingTopTabs, initialState.isShowingTopTabs)
    }

    func test_navigationHintAvailabilityChangedAction_canShow_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.navigationHintAvailabilityChanged(canShow: true),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertTrue(newState.canShowNavigationHint)
    }

    func test_navigationHintAvailabilityChangedAction_cannotShow_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let hintShownState = initialState.copy(canShowNavigationHint: true)

        let newState = reducer.modernReducer(
            hintShownState,
            ToolbarModernAction.navigationHintAvailabilityChanged(canShow: false),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertFalse(newState.canShowNavigationHint)
    }

    func test_didSetTabScreenshotAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()
        let previousScreenshot = UIImage()
        let nextScreenshot = UIImage()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didSetTabScreenshot(
                previousTabScreenshot: previousScreenshot,
                nextTabScreenshot: nextScreenshot
            ),
            windowUUID
        )

        XCTAssertTrue(newState.previousTabScreenshot === previousScreenshot)
        XCTAssertTrue(newState.nextTabScreenshot === nextScreenshot)
    }

    func test_didSetTabScreenshotAction_fromAnotherWindow_doesNotChangeState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didSetTabScreenshot(previousTabScreenshot: UIImage(), nextTabScreenshot: UIImage()),
            WindowUUID()
        )

        XCTAssertNil(newState.previousTabScreenshot)
        XCTAssertNil(newState.nextTabScreenshot)
    }

    func test_didTapSearchEngineAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()
        let searchEngineModel = SearchEngineModel(
            name: "Google",
            image: UIImage(named: StandardImageIdentifiers.ExtraSmall.chevronDown)!)

        let newState = reducer.legacyReducer(
            initialState,
            SearchEngineSelectionAction(
                windowUUID: self.windowUUID,
                actionType: SearchEngineSelectionActionType.didTapSearchEngine,
                selectedSearchEngine: searchEngineModel
            )
        )

        XCTAssertNotEqual(newState.addressToolbar, initialState.addressToolbar)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_urlDidChangeStateAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let urlDidChangeState = loadWebsiteAction(state: initialState, reducer: reducer)
        let newState = reducer.modernReducer(
            urlDidChangeState,
            ToolbarModernAction.backForwardButtonStateChanged(canGoBack: true, canGoForward: false),
            windowUUID
        )

        XCTAssertTrue(newState.shouldAnimate)
    }

    func test_didClearAlternativeSearchEngineAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.legacyReducer(
            initialState,
            SearchEngineSelectionAction(
                windowUUID: self.windowUUID,
                actionType: SearchEngineSelectionMiddlewareActionType.didClearAlternativeSearchEngine
            )
        )

        XCTAssertNil(newState.addressToolbar.alternativeSearchEngine)
        XCTAssertEqual(newState.navigationToolbar, initialState.navigationToolbar)
    }

    func test_showToastAction_forShakeToSummarizeNotAvailable_restoresMinimizedAddressBar() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let minimizedState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.userDidScroll(minimizeAddressBar: true),
            windowUUID
        )
        XCTAssertTrue(minimizedState.isAddressBarMinimized)

        let newState = reducer.legacyReducer(
            minimizedState,
            GeneralBrowserAction(
                toastType: .shakeToSummarizeNotAvailable,
                windowUUID: windowUUID,
                actionType: GeneralBrowserActionType.showToast
            )
        )

        XCTAssertFalse(newState.isAddressBarMinimized)
    }

    func test_userDidScrollAction_fromAnotherWindow_doesNotMinimizeAddressBar() {
        let initialState = createSubject()
        let reducer = toolbarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.userDidScroll(minimizeAddressBar: true),
            WindowUUID()
        )

        XCTAssertFalse(newState.isAddressBarMinimized)
    }

    func test_keyboardDidHideAction_fromAnotherWindow_doesNotRestoreAddressBar() {
        let subject = createSubject()
        let reducer = toolbarReducer()
        let minimizedState = reducer.modernReducer(
            subject,
            ToolbarModernAction.userDidScroll(minimizeAddressBar: true),
            windowUUID
        )

        let newState = reducer.modernReducer(
            minimizedState,
            ToolbarModernAction.keyboardDidHide,
            WindowUUID()
        )

        XCTAssertTrue(newState.isAddressBarMinimized)
    }

    // MARK: - Private
    private func createSubject() -> ToolbarState {
        return ToolbarState(windowUUID: windowUUID)
    }

    private func toolbarReducer() -> Reducer<ToolbarState> {
        return ToolbarState.reducer
    }

    private func urlDidChangeAction(
        isPrivate: Bool = false,
        isShowingNavigationToolbar: Bool? = true,
        scrollOffset: CGPoint = .zero,
        translationConfiguration: TranslationConfiguration? = nil
    ) -> ToolbarModernAction {
        let configuration = URLDidChangeConfiguration(url: URL(string: "http://mozilla.com"),
                                                      isPrivate: isPrivate,
                                                      isShowingNavigationToolbar: isShowingNavigationToolbar,
                                                      canGoBack: true,
                                                      canGoForward: false,
                                                      hasOnlySecureContent: true,
                                                      scrollOffset: scrollOffset,
                                                      isWebsiteMode: true,
                                                      translationConfiguration: translationConfiguration)
        return ToolbarModernAction.urlDidChange(configuration: configuration)
    }

    private func loadWebsiteAction(state: ToolbarState, reducer: Reducer<ToolbarState>) -> ToolbarState {
        return reducer.modernReducer(state, urlDidChangeAction(), windowUUID)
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
}
