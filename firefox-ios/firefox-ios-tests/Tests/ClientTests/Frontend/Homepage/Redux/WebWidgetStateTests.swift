// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Redux
import XCTest

@testable import Client

final class WebWidgetStateTests: XCTestCase, FeatureFlagTestUtility {
    internal var mockProfile: MockProfile!
    internal var mockNimbusLayer: MockNimbusFeatureFlagLayer!

    override func setUp() async throws {
        try await super.setUp()
        mockProfile = makeProfile()
        mockNimbusLayer = MockNimbusFeatureFlagLayer()
    }

    override func tearDown() async throws {
        mockProfile = nil
        mockNimbusLayer = nil
        try await super.tearDown()
    }

    func test_initialState_withFeatureDisabled_hidesSection() {
        setFeatureFlag(.homepageWebWidget, isEnabled: false)

        let subject = createSubject()

        XCTAssertEqual(subject.windowUUID, .XCTestDefaultUUID)
        XCTAssertFalse(subject.shouldShowSection)
    }

    func test_initialState_withFeatureEnabled_showsSection() {
        setFeatureFlag(.homepageWebWidget, isEnabled: true)

        let subject = createSubject()

        XCTAssertTrue(subject.shouldShowSection)
    }

    @MainActor
    func test_legacyReducer_withUnrelatedAction_keepsState() {
        setFeatureFlag(.homepageWebWidget, isEnabled: true)
        let state = createSubject()

        let newState = WebWidgetState.reducer.legacyReducer(
            state,
            HomepageAction(windowUUID: .XCTestDefaultUUID, actionType: HomepageActionType.initialize)
        )

        XCTAssertEqual(newState, state)
    }

    private func createSubject() -> WebWidgetState {
        return WebWidgetState(
            featureFlagsProvider: featureFlagsProviderFactory(),
            windowUUID: .XCTestDefaultUUID
        )
    }
}
