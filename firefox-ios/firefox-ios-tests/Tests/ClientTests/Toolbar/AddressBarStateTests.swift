// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Redux
import XCTest
import Common
import Shared
import SummarizeKit

@testable import Client

final class AddressBarStateTests: XCTestCase, StoreTestUtility {
    var mockStore: MockStoreForMiddleware<AppState>!
    let windowUUID: WindowUUID = .XCTestDefaultUUID
    var mockProfile: MockProfile!

    override func setUp() async throws {
        try await super.setUp()
        mockProfile = makeProfile()
        setIsHostedSummarizerFeatureEnabled(enabled: false)
        setIsSummarizerLanguageExpansionEnabled(enabled: false)
        DependencyHelperMock().bootstrapDependencies(injectedTabManager: MockTabManager())
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        resetStore()
        mockProfile = nil
        try await super.tearDown()
    }

    func tests_initialState_returnsExpectedState() {
        setupStore()
        let initialState = createSubject()

        XCTAssertEqual(initialState.windowUUID, windowUUID)
        XCTAssertNil(initialState.url)
        XCTAssertNil(initialState.searchTerm)
        XCTAssertNil(initialState.hasOnlySecureContent)
        XCTAssertFalse(initialState.isWebsiteMode)
        XCTAssertNil(initialState.safeListedURLImageName)
        XCTAssertFalse(initialState.isEditing)
        XCTAssertFalse(initialState.shouldShowKeyboard)
        XCTAssertFalse(initialState.shouldSelectSearchTerm)
        XCTAssertFalse(initialState.isLoading)
        XCTAssertNil(initialState.readerModeState)
        XCTAssertFalse(initialState.didStartTyping)
        XCTAssertTrue(initialState.isEmptySearch)
    }

    func test_didLoadToolbarsAction_returnsExpectedState() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let configuration = ToolbarLoadConfiguration(
            toolbarPosition: .top,
            toolbarLayout: .version1,
            tabTrayButtonStyle: .number,
            isTranslucent: false,
            middleButton: .newTab,
            isTranslationsEnabled: true,
            isNovaDesignEnabled: true
        )

        let newState = reducer.modernReducer(
            initialState,
            ToolbarMiddlewareModernAction.didLoadToolbars(configuration: configuration),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertTrue(newState.isNovaDesignEnabled)
        // Only the Nova flag comes from the configuration, everything else keeps its initial value
        XCTAssertEqual(newState, initialState.copy(isNovaDesignEnabled: true))
    }

    func test_googleLensAvailabilityDidChangeAction_withGoogleLensDisabled_removesEditingAccessoryAction() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let stateWithGoogleLens = reducer.legacyReducer(
            initialState,
            ToolbarMiddlewareAction(
                isGoogleLensEnabled: true,
                windowUUID: windowUUID,
                actionType: ToolbarMiddlewareActionType.googleLensAvailabilityDidChange
            )
        )
        let newState = reducer.legacyReducer(
            stateWithGoogleLens,
            ToolbarMiddlewareAction(
                isGoogleLensEnabled: false,
                windowUUID: windowUUID,
                actionType: ToolbarMiddlewareActionType.googleLensAvailabilityDidChange
            )
        )

        XCTAssertNil(newState.editingAccessoryAction)
    }

    func test_googleLensAvailabilityDidChangeAction_withGoogleLensEnabled_setsEditingAccessoryAction() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()
        let expectedMenuElements = [
            ToolbarMenuElementConfiguration(
                actionType: .googleLensTakePhoto,
                title: .AddressToolbar.GoogleLens.ContextMenu.TakePhotoActionTitle,
                imageName: StandardImageIdentifiers.Large.screenshot,
                a11yIdentifier: AccessibilityIdentifiers.Browser.AddressToolbar.googleLensTakePhotoAction
            ),
            ToolbarMenuElementConfiguration(
                actionType: .googleLensPhotoLibrary,
                title: .AddressToolbar.GoogleLens.ContextMenu.PhotoLibraryActionTitle,
                imageName: StandardImageIdentifiers.Large.image,
                a11yIdentifier: AccessibilityIdentifiers.Browser.AddressToolbar.googleLensPhotoLibraryAction
            )
        ]

        let newState = reducer.legacyReducer(
            initialState,
            ToolbarMiddlewareAction(
                isGoogleLensEnabled: true,
                windowUUID: windowUUID,
                actionType: ToolbarMiddlewareActionType.googleLensAvailabilityDidChange
            )
        )

        XCTAssertEqual(newState.editingAccessoryAction?.actionType, .googleLens)
        XCTAssertEqual(newState.editingAccessoryAction?.iconName, StandardImageIdentifiers.Medium.logoGoogleLens)
        XCTAssertEqual(newState.editingAccessoryAction?.contextualHintType, TipKitHintType.googleLens.rawValue)
        XCTAssertEqual(newState.editingAccessoryAction?.a11yLabel, .AddressToolbar.GoogleLens.A11yLabel)
        XCTAssertEqual(newState.editingAccessoryAction?.menuElements, expectedMenuElements)
    }

    func test_websiteLoadingStateDidChangeAction_withLoadingTrue_returnsExpectedState() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let urlDidChangeState = loadWebsiteAction(state: initialState, reducer: reducer)
        let newState = reducer.modernReducer(
            urlDidChangeState,
            ToolbarModernAction.websiteLoadingStateDidChange(isLoading: true),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertTrue(newState.isLoading)
    }

    func test_websiteLoadingStateDidChangeAction_withLoadingFalse_returnsExpectedState() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let urlDidChangeState = loadWebsiteAction(state: initialState, reducer: reducer)
        let newState = reducer.modernReducer(
            urlDidChangeState,
            ToolbarModernAction.websiteLoadingStateDidChange(isLoading: false),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertFalse(newState.isLoading)
    }

    /// urlDidChange with `.active` config overrides existing Redux state.
    func test_urlDidChangeAction_withActiveState_overridesExisting() {
        setTranslationsFeatureEnabled(enabled: true)
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let stateWithInactiveIcon = reducer.legacyReducer(
            initialState,
            TranslationsAction(
                translationConfiguration: TranslationConfiguration(prefs: mockProfile.prefs, state: .inactive),
                windowUUID: windowUUID,
                actionType: TranslationsActionType.receivedTranslationLanguage
            )
        )

        let newState = reducer.modernReducer(
            stateWithInactiveIcon,
            urlDidChangeAction(
                translationConfiguration: TranslationConfiguration(prefs: mockProfile.prefs, state: .active)
            ),
            windowUUID
        )

        XCTAssertEqual(newState.translationConfiguration?.state, .active)
    }

    /// urlDidChange with nil config preserves existing Redux state.
    func test_urlDidChangeAction_withNilActionConfig_preservesExistingTranslationConfig() {
        setTranslationsFeatureEnabled(enabled: true)
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let stateWithInactiveIcon = reducer.legacyReducer(
            initialState,
            TranslationsAction(
                translationConfiguration: TranslationConfiguration(prefs: mockProfile.prefs, state: .inactive),
                windowUUID: windowUUID,
                actionType: TranslationsActionType.receivedTranslationLanguage
            )
        )

        let newState = reducer.modernReducer(
            stateWithInactiveIcon,
            urlDidChangeAction(translationConfiguration: nil),
            windowUUID
        )

        XCTAssertEqual(newState.translationConfiguration?.state, .inactive)
    }

    /// urlDidChange with default config (non-nil, state=nil) clears previous tab's Redux state.
    func test_urlDidChangeAction_withDefaultActionConfig_clearsPreviousTabState() {
        setTranslationsFeatureEnabled(enabled: true)
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        // Simulate the previous tab's `.active` state still in Redux at the moment of switch.
        let stateWithActiveIcon = reducer.legacyReducer(
            initialState,
            TranslationsAction(
                translationConfiguration: TranslationConfiguration(
                    prefs: mockProfile.prefs,
                    state: .active,
                    translatedToLanguage: "fr"
                ),
                windowUUID: windowUUID,
                actionType: TranslationsActionType.translationCompleted
            )
        )

        // Switching to a fresh tab dispatches urlDidChange with a default config (no state).
        let newState = reducer.modernReducer(
            stateWithActiveIcon,
            urlDidChangeAction(translationConfiguration: TranslationConfiguration(prefs: mockProfile.prefs)),
            windowUUID
        )

        XCTAssertNil(newState.translationConfiguration?.state)
        XCTAssertNil(newState.translationConfiguration?.translatedToLanguage)
    }

    func test_searchTermDidSetAction_returnsExpectedState() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()
        let searchTerm = "mozilla"

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.searchTermDidSet(searchTerm: searchTerm),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)

        XCTAssertEqual(newState.searchTerm, searchTerm)
        XCTAssertTrue(newState.isEditing)
        XCTAssertTrue(newState.shouldShowKeyboard)
        XCTAssertFalse(newState.shouldSelectSearchTerm)
        XCTAssertFalse(newState.didStartTyping)
        XCTAssertFalse(newState.isEmptySearch)
    }

    func test_didStartEditingUrlAction_onHomepage_returnsExpectedState() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)

        XCTAssertEqual(newState.searchTerm, nil)
        XCTAssertTrue(newState.isEditing)
        XCTAssertTrue(newState.shouldShowKeyboard)
        XCTAssertTrue(newState.shouldSelectSearchTerm)
        XCTAssertFalse(newState.didStartTyping)
        XCTAssertTrue(newState.isEmptySearch)
    }

    func test_didStartEditingUrlAction_withWebsite_returnsExpectedState() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let urlDidChangeState = loadWebsiteAction(state: initialState, reducer: reducer)
        let newState = reducer.modernReducer(
            urlDidChangeState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)

        XCTAssertEqual(newState.searchTerm, nil)
        XCTAssertTrue(newState.isEditing)
        XCTAssertTrue(newState.shouldShowKeyboard)
        XCTAssertTrue(newState.shouldSelectSearchTerm)
        XCTAssertFalse(newState.didStartTyping)
        XCTAssertFalse(newState.isEmptySearch)
    }

    func test_didStartEditingUrlAction_withSearchTerm_usesSearchTerm() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let urlDidChangeState = loadWebsiteAction(state: initialState, reducer: reducer)
        let newState = reducer.modernReducer(
            urlDidChangeState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: "pizza"),
            windowUUID
        )

        XCTAssertEqual(newState.searchTerm, "pizza")
        XCTAssertTrue(newState.isEditing)
        XCTAssertFalse(newState.isEmptySearch)
    }

    func test_didStartEditingUrlAction_withoutSearchTerm_keepsStateSearchTerm() {
        setupStore()
        let initialState = createSubject().copy(searchTerm: "existing term")
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            windowUUID
        )

        XCTAssertEqual(newState.searchTerm, "existing term")
        XCTAssertFalse(newState.isEmptySearch)
    }

    func test_didStartEditingUrlAction_afterTyping_resetsDidStartTyping() {
        setupStore()
        let initialState = createSubject().copy(isEditing: true).copy(didStartTyping: true)
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            windowUUID
        )

        XCTAssertFalse(newState.didStartTyping)
        XCTAssertTrue(newState.shouldSelectSearchTerm)
    }

    func test_lockIconChangedAction_returnsExpectedState() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.lockIconChanged(hasOnlySecureContent: true, isWebsiteMode: true),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertEqual(newState.hasOnlySecureContent, true)
        XCTAssertTrue(newState.isWebsiteMode)
    }

    func test_urlDidChangeAction_withLockIconInputs_returnsExpectedState() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            urlDidChangeAction(hasOnlySecureContent: false, isWebsiteMode: true),
            windowUUID
        )

        XCTAssertEqual(newState.hasOnlySecureContent, false)
        XCTAssertTrue(newState.isWebsiteMode)
    }

    func test_urlDidChangeAction_withoutLockIconInputs_keepsPreviousValues() {
        setupStore()
        let reducer = addressBarReducer()
        let secureState = reducer.modernReducer(
            createSubject(),
            ToolbarModernAction.lockIconChanged(hasOnlySecureContent: true, isWebsiteMode: true),
            windowUUID
        )

        let newState = reducer.modernReducer(
            secureState,
            urlDidChangeAction(),
            windowUUID
        )

        XCTAssertEqual(newState.hasOnlySecureContent, true)
        XCTAssertTrue(newState.isWebsiteMode)
    }

    func test_urlDidChangeAction_withSafeListedURLImageName_setsIt() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            urlDidChangeAction(safeListedURLImageName: "safeListedImage"),
            windowUUID
        )

        XCTAssertEqual(newState.safeListedURLImageName, "safeListedImage")
    }

    func test_urlDidChangeAction_withoutSafeListedURLImageName_clearsPreviousValue() {
        setupStore()
        let initialState = createSubject().copy(safeListedURLImageName: "safeListedImage")
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            urlDidChangeAction(safeListedURLImageName: nil),
            windowUUID
        )

        XCTAssertNil(newState.safeListedURLImageName)
    }

    func test_urlDidChangeAction_withNilURL_clearsPreviousURLAndMarksSearchAsEmpty() {
        setupStore()
        let initialState = createSubject()
            .copy(url: URL(string: "http://mozilla.com"))
            .copy(isEmptySearch: false)
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            urlDidChangeAction(url: nil),
            windowUUID
        )

        XCTAssertNil(newState.url)
        XCTAssertTrue(newState.isEmptySearch)
    }

    func test_urlDidChangeAction_withURL_clearsSearchTerm() {
        setupStore()
        let initialState = createSubject().copy(searchTerm: "existing term")
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            urlDidChangeAction(),
            windowUUID
        )

        XCTAssertNil(newState.searchTerm)
        XCTAssertEqual(newState.url, URL(string: "http://mozilla.com"))
        XCTAssertFalse(newState.isEmptySearch)
    }

    func test_userDidScrollAction_returnsExpectedState() {
        setupStore()
        let initialState = ToolbarState(windowUUID: windowUUID)
        let reducer = ToolbarState.reducer

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.userDidScroll(minimizeAddressBar: true),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertEqual(newState.isAddressBarMinimized, true)
        XCTAssertNotEqual(initialState.isAddressBarMinimized, newState.isAddressBarMinimized)
    }

    func test_keyboardDidHideAction_returnsExpectedState() {
        setupStore()
        var initialState = ToolbarState(windowUUID: windowUUID)
        let reducer = ToolbarState.reducer

        // Minimize toolbar first
        initialState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.userDidScroll(minimizeAddressBar: true),
            windowUUID
        )
        XCTAssertEqual(initialState.isAddressBarMinimized, true)

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.keyboardDidHide,
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertEqual(newState.isAddressBarMinimized, false)
        XCTAssertNotEqual(initialState.isAddressBarMinimized, newState.isAddressBarMinimized)
    }

    func test_accessoryViewVisibilityChangedAction_whenVisible_returnsExpectedState() {
        setupStore()
        let initialState = ToolbarState(windowUUID: windowUUID)
        let reducer = ToolbarState.reducer

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.accessoryViewVisibilityChanged(isVisible: true),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertEqual(newState.isAccessoryViewVisible, true)
        XCTAssertEqual(newState.isAddressBarMinimized, true)
        XCTAssertNotEqual(initialState.isAddressBarMinimized, newState.isAddressBarMinimized)
    }

    func test_accessoryViewVisibilityChangedAction_whenNotVisible_doesNotRestoreMinimizedState() {
        setupStore()
        var initialState = ToolbarState(windowUUID: windowUUID)
        let reducer = ToolbarState.reducer

        // Minimize the toolbar first, independently of the accessory view
        initialState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.userDidScroll(minimizeAddressBar: true),
            windowUUID
        )

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.accessoryViewVisibilityChanged(isVisible: false),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertEqual(newState.isAccessoryViewVisible, false)
        XCTAssertEqual(newState.isAddressBarMinimized, true)
    }

    func test_cancelEditAction_withWebsite_returnsExpectedState() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let urlDidChangeState = loadWebsiteAction(state: initialState, reducer: reducer)
        let newState = reducer.modernReducer(
            urlDidChangeState,
            ToolbarModernAction.cancelEdit(url: nil),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)

        XCTAssertEqual(newState.searchTerm, nil)
        XCTAssertFalse(newState.isEditing)
        XCTAssertFalse(newState.shouldShowKeyboard)
        XCTAssertFalse(newState.shouldSelectSearchTerm)
        XCTAssertFalse(newState.didStartTyping)
        XCTAssertFalse(newState.isEmptySearch)
    }

    func test_cancelEditAction_withURL_restoresURL() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()
        let url = URL(string: "https://www.mozilla.org")!

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.cancelEdit(url: url),
            windowUUID
        )

        XCTAssertEqual(newState.url, url)
        XCTAssertFalse(newState.isEditing)
        XCTAssertFalse(newState.isEmptySearch)
    }

    func test_keyboardRequestChangeAction_whenHiding_returnsExpectedState() {
        setupStore()
        let initialState = createSubject().copy(shouldShowKeyboard: true)
        let reducer = addressBarReducer()

        XCTAssertTrue(initialState.shouldShowKeyboard)

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didKeyboardRequestChange(shouldShow: false),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertFalse(newState.shouldShowKeyboard)
    }

    func test_keyboardRequestChangeAction_whenShowing_returnsExpectedState() {
        setupStore()
        let initialState = createSubject().copy(shouldShowKeyboard: false)
        let reducer = addressBarReducer()

        XCTAssertFalse(initialState.shouldShowKeyboard)

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.didKeyboardRequestChange(shouldShow: true),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertTrue(newState.shouldShowKeyboard)
    }

    /// Regression test for FXIOS-16741: hiding the keyboard while still editing must not
    /// permanently leave `shouldShowKeyboard` at
    /// `false`, once the keyboard genuinely finishes presenting again while still editing
    /// (`BrowserViewController.keyboardHelper(_:keyboardDidShowWithState:)` dispatches
    /// `didKeyboardRequestChange(shouldShow: true)`), it must be restored.
    func test_keyboardHiddenWhileEditingThenKeyboardDidShow_restoresShouldShowKeyboard() {
        setupStore()
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let urlDidChangeState = loadWebsiteAction(state: initialState, reducer: reducer)
        let editingState = reducer.modernReducer(
            urlDidChangeState,
            ToolbarModernAction.didStartEditingUrl(searchTerm: nil),
            windowUUID
        )
        XCTAssertTrue(editingState.isEditing)
        XCTAssertTrue(editingState.shouldShowKeyboard)

        let scrolledState = reducer.modernReducer(
            editingState,
            ToolbarModernAction.didKeyboardRequestChange(shouldShow: false),
            windowUUID
        )
        XCTAssertTrue(scrolledState.isEditing)
        XCTAssertFalse(scrolledState.shouldShowKeyboard)

        let resumedState = reducer.modernReducer(
            scrolledState,
            ToolbarModernAction.didKeyboardRequestChange(shouldShow: true),
            windowUUID
        )

        XCTAssertTrue(resumedState.isEditing)
        XCTAssertTrue(resumedState.shouldShowKeyboard)
    }

    func test_searchTermDidClearAction_returnsExpectedState() {
        let initialState = createSubject().copy(searchTerm: "text").copy(isEmptySearch: false)
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.searchTermDidClear,
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertNil(newState.searchTerm)
        XCTAssertTrue(newState.isEditing)
        XCTAssertTrue(newState.isEmptySearch)
    }

    func test_searchTermDidChangeAction_whenEmpty_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.searchTermDidChange(isEmpty: true),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertTrue(newState.isEditing)
        XCTAssertTrue(newState.didStartTyping)
        XCTAssertTrue(newState.isEmptySearch)
        XCTAssertFalse(newState.shouldSelectSearchTerm)
    }

    func test_searchTermDidChangeAction_whenNotEmpty_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.searchTermDidChange(isEmpty: false),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertTrue(newState.isEditing)
        XCTAssertTrue(newState.didStartTyping)
        XCTAssertFalse(newState.isEmptySearch)
        XCTAssertFalse(newState.shouldSelectSearchTerm)
    }

    func test_searchTermDidChangeAction_whenAlreadyTyping_doesNotChangeState() {
        let initialState = createSubject()
            .copy(isEditing: true)
            .copy(didStartTyping: true)
            .copy(shouldSelectSearchTerm: false)
            .copy(isEmptySearch: false)
        let reducer = addressBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.searchTermDidChange(isEmpty: false),
            windowUUID
        )

        XCTAssertEqual(newState, initialState)
    }

    // MARK: - Private
    private func createSubject() -> AddressBarState {
        return AddressBarState(windowUUID: windowUUID)
    }

    private func addressBarReducer() -> Reducer<AddressBarState> {
        return AddressBarState.reducer
    }

    private func urlDidChangeAction(
        url: URL? = URL(string: "http://mozilla.com"),
        safeListedURLImageName: String? = nil,
        hasOnlySecureContent: Bool? = nil,
        isWebsiteMode: Bool? = nil,
        translationConfiguration: TranslationConfiguration? = nil
    ) -> ToolbarModernAction {
        let configuration = URLDidChangeConfiguration(url: url,
                                                      isPrivate: false,
                                                      canGoBack: false,
                                                      canGoForward: false,
                                                      hasOnlySecureContent: hasOnlySecureContent,
                                                      scrollOffset: .zero,
                                                      safeListedURLImageName: safeListedURLImageName,
                                                      isWebsiteMode: isWebsiteMode,
                                                      translationConfiguration: translationConfiguration)
        return ToolbarModernAction.urlDidChange(configuration: configuration)
    }

    private func loadWebsiteAction(state: AddressBarState,
                                   reducer: Reducer<AddressBarState>
    ) -> AddressBarState {
        return reducer.modernReducer(
            state,
            urlDidChangeAction(hasOnlySecureContent: true, isWebsiteMode: true),
            windowUUID
        )
    }

    private func setIsHostedSummarizerFeatureEnabled(enabled: Bool) {
        FxNimbus.shared.features.hostedSummarizerFeature.with { _ in
            return HostedSummarizerFeature(enabled: enabled, toolbarEntrypoint: enabled)
        }
    }

    private func setIsSummarizerLanguageExpansionEnabled(enabled: Bool) {
        FxNimbus.shared.features.summarizerLanguageExpansionFeature.with { _ in
            return SummarizerLanguageExpansionFeature(enabled: enabled)
        }
    }

    private func setTranslationsFeatureEnabled(enabled: Bool) {
        FxNimbus.shared.features.translationsFeature.with { _ in
            return TranslationsFeature(enabled: enabled)
        }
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
