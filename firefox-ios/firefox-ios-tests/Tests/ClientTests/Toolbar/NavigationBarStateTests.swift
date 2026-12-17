// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Redux
import XCTest
import Common

@testable import Client

final class NavigationBarStateTests: XCTestCase, StoreTestUtility {
    let windowUUID: WindowUUID = .XCTestDefaultUUID
    var mockStore: MockStoreForMiddleware<AppState>!

    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()

        // We must reset the global mock store prior to each test
        setupStore()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        resetStore()
        try await super.tearDown()
    }

    func tests_initialState_returnsExpectedState() {
        let initialState = createSubject()

        XCTAssertEqual(initialState.windowUUID, windowUUID)
        XCTAssertEqual(initialState.middleButton, .newTab)
    }

    func test_didLoadToolbarsAction_returnsExpectedState() {
        let initialState = createSubject()
        let reducer = navigationBarReducer()

        let configuration = ToolbarLoadConfiguration(
            toolbarPosition: .bottom,
            toolbarLayout: .version1,
            tabTrayButtonStyle: .number,
            isTranslucent: true,
            middleButton: .home,
            isTranslationsEnabled: true,
            isNovaDesignEnabled: true
        )

        let newState = reducer.modernReducer(
            initialState,
            ToolbarMiddlewareModernAction.didLoadToolbars(configuration: configuration),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertEqual(newState.middleButton, .home)
        XCTAssertTrue(newState.isNovaDesignEnabled)
    }

    func test_navigationMiddleButtonDidChangeAction_updatesMiddleButton() {
        let initialState = createSubject()
        let reducer = navigationBarReducer()

        let newState = reducer.modernReducer(
            initialState,
            ToolbarModernAction.navigationMiddleButtonDidChange(middleButton: .home),
            windowUUID
        )

        XCTAssertEqual(newState.windowUUID, windowUUID)
        XCTAssertEqual(newState.middleButton, .home)
    }

    // MARK: - Private
    private func createSubject() -> NavigationBarState {
        return NavigationBarState(windowUUID: windowUUID)
    }

    private func navigationBarReducer() -> Reducer<NavigationBarState> {
        return NavigationBarState.reducer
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
