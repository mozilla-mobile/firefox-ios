// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import ToolbarKit
import XCTest

@testable import Client

@MainActor
final class BrowserViewControllerLensTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    // MARK: Test direct initialization

    func testBrowserViewControllerLens_usesProvidedStates() {
        let browserViewControllerState = LensTestUtility.populatedBrowserViewControllerStateFactory()
        let homepageState = LensTestUtility.populatedHomepageStateFactory()
        let toolbarState = LensTestUtility.populatedToolbarStateFactory()

        let initialAppState = setupAppState(
            bvcState: .hasState(browserViewControllerState),
            homepageState: .hasState(homepageState),
            toolbarState: .noState // This is not stored in the lens
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.browserViewControllerState, browserViewControllerState)
        XCTAssertEqual(subject.homepageSearchBarState, homepageState.searchBarState)
    }

    func testBrowserViewControllerLens_withMissingHomepageState_usesProvidedBrowserViewControllerState() {
        let browserViewControllerState = LensTestUtility.populatedBrowserViewControllerStateFactory()

        // It is possible that the BrowserViewController is initialized before the HomepageViewController adds its
        // HomepageState to the Redux store. When that happens, we need to ensure that we do not wipe the preexisting
        // BrowserViewControllerState.
        let initialAppState = setupAppState(
            bvcState: .hasState(browserViewControllerState),
            homepageState: .noState,
            toolbarState: .noState // This is not stored in the lens
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.browserViewControllerState, browserViewControllerState)
    }

    func testBrowserViewControllerLens_withMissingBrowserViewControllerState_usesProvidedHomepageState() {
        let homepageState = LensTestUtility.populatedHomepageStateFactory()

        // If the store is not fully initialized, it is possible that one of the two states the Lens needs is not yet
        // initialized.
        let initialAppState = setupAppState(
            bvcState: .noState,
            homepageState: .hasState(homepageState),
            toolbarState: .noState // This is not stored in the lens
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.homepageSearchBarState, homepageState.searchBarState)
    }

    func testBrowserViewControllerLens_withMinimizedToolbarState_isAddressBarMinimizedTrue() {
        let toolbarState = ToolbarState(windowUUID: .XCTestDefaultUUID).copy(isAddressBarMinimized: true)
        let initialAppState = setupAppState(
            bvcState: .hasState(LensTestUtility.populatedBrowserViewControllerStateFactory()),
            homepageState: .noState,
            toolbarState: .hasState(toolbarState)
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertTrue(subject.isAddressBarMinimized)
    }

    func testBrowserViewControllerLens_withNonMinimizedToolbarState_isAddressBarMinimizedFalse() {
        let toolbarState = ToolbarState(windowUUID: .XCTestDefaultUUID).copy(isAddressBarMinimized: false)
        let initialAppState = setupAppState(
            bvcState: .hasState(LensTestUtility.populatedBrowserViewControllerStateFactory()),
            homepageState: .noState,
            toolbarState: .hasState(toolbarState)
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertFalse(subject.isAddressBarMinimized)
    }

    // MARK: - Test Center Search

    func test_isCenterSearchEmbeddedInHomepageTrue_withAddressBarBottom() throws {
        let searchBarState = LensTestUtility.searchBarStateFactory(isCenterSearchEnabled: true)
        let populatedToolbarState = LensTestUtility.populatedToolbarStateFactory()
                                    .copy(toolbarPosition: .bottom)

        let initialAppState = setupAppState(
            bvcState: .hasState(BrowserViewControllerState(windowUUID: .XCTestDefaultUUID)),
            homepageState: .hasState(LensTestUtility.populatedHomepageStateFactory(withSearchBarState: searchBarState)),
            toolbarState: .hasState(populatedToolbarState)
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.isCenterSearchEmbeddedInHomepage, false)
    }

    func test_isCenterSearchEmbeddedInHomepageTrue_withAddressBarTop() throws {
        let searchBarState = LensTestUtility.searchBarStateFactory(isCenterSearchEnabled: true)
        let populatedToolbarState = LensTestUtility.populatedToolbarStateFactory()
                                    .copy(toolbarPosition: .top)

        let initialAppState = setupAppState(
            bvcState: .hasState(BrowserViewControllerState(windowUUID: .XCTestDefaultUUID)),
            homepageState: .hasState(LensTestUtility.populatedHomepageStateFactory(withSearchBarState: searchBarState)),
            toolbarState: .hasState(populatedToolbarState)
        )

        let subject = BrowserViewControllerLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.isCenterSearchEmbeddedInHomepage, true)
    }

    // MARK: - Private
 
    private func setupAppState(
        bvcState: LensTestUtility.StateArgument<BrowserViewControllerState>,
        homepageState: LensTestUtility.StateArgument<HomepageState>,
        toolbarState: LensTestUtility.StateArgument<ToolbarState>
    ) -> AppState {
        var componentState: [ComponentState] = []

        switch bvcState {
        case .hasState(let state):
            componentState.append(.browserViewController(state))
        case .noState:
            break
        }

        switch homepageState {
        case .hasState(let state):
            componentState.append(.homepage(state))
        case .noState:
            break
        }

        switch toolbarState {
        case .hasState(let state):
            componentState.append(.toolbar(state))
        case .noState:
            break
        }

        return AppState(
            presentedComponents: PresentedComponentsState(
                components: componentState
            )
        )
    }
}
