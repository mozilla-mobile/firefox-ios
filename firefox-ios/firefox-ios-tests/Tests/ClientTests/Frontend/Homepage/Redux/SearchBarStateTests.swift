// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import XCTest

@testable import Client

final class SearchBarStateTests: XCTestCase {
    func tests_initialState_returnsExpectedState() {
        let initialState = createSubject()

        XCTAssertEqual(initialState.windowUUID, .XCTestDefaultUUID)
        XCTAssertFalse(initialState.isCenterSearchEnabled)
    }

    @MainActor
    func test_didInitializeCenterSearch_withFeatureEnabled_setsIsCenterSearchEnabledTrue() {
        let isHomepageCenterSearchEnabled = true
        let initialState = createSubject()

        let newState = SearchBarState.modernReducer(
            initialState,
            HomepageMiddlewareModernAction.didInitializeCenterSearch(
                isEnabled: isHomepageCenterSearchEnabled
            ),
            .XCTestDefaultUUID
        )

        XCTAssertTrue(newState.isCenterSearchEnabled)
    }

    @MainActor
    func test_didInitializeCenterSearch_withFeatureDisabled_setsIsCenterSearchEnabledFalse() {
        let isHomepageCenterSearchEnabled = false
        let initialState = createSubject()

        let newState = SearchBarState.modernReducer(
            initialState,
            HomepageMiddlewareModernAction.didInitializeCenterSearch(
                isEnabled: isHomepageCenterSearchEnabled
            ),
            .XCTestDefaultUUID
        )

        XCTAssertFalse(newState.isCenterSearchEnabled)
    }

    // MARK: - Private
    private func createSubject() -> SearchBarState {
        return SearchBarState(windowUUID: .XCTestDefaultUUID)
    }

    private func searchBarReducer() -> Reducer<SearchBarState> {
        return SearchBarState.reducer
    }
}
