// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import XCTest

@testable import Client

@MainActor
final class HomepageLensTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    // MARK: Test direct initialization

    func testHomepageLens_usesProvidedHomepageState() {
        let homepageState = LensTestUtility.populatedHomepageStateFactory()

        let initialAppState = setupAppState(
            homepageState: .hasState(homepageState),
            toolbarState: .noState
        )

        let subject = HomepageLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.homepageState, homepageState)
    }

    func testHomepageLensTests_withMissingStates_ProvidesEmptyStates() {
        let initialAppState = setupAppState(
            homepageState: .noState,
            toolbarState: .noState,
        )

        let subject = HomepageLens(appState: initialAppState, uuid: .XCTestDefaultUUID)

        XCTAssertEqual(subject.homepageState, HomepageState(windowUUID: .XCTestDefaultUUID))
    }

    func test() {
        // TODO: Test toolbar state influence
    }

    // MARK: - Private

    private func setupAppState(
        homepageState: LensTestUtility.StateArgument<HomepageState>,
        toolbarState: LensTestUtility.StateArgument<ToolbarState>
    ) -> AppState {
        var componentState: [ComponentState] = []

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
