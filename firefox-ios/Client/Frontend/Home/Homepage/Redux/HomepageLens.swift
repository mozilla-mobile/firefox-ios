// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common

/// Computes the state that drives the HomepageViewController.
struct HomepageLens: StateLens {
    /// Main screen state
    let homepageState: HomepageState

    /// Whether the search bar should be embedded within the normal homepage. Use in concert with
    /// `CenterSearchEmbedBuilder.isOrientationCompatibleWithCenterSearch`.
    let shouldEmbedCenterSearch: Bool

    // MARK: - Lens initialization
    init(appState: AppState, uuid: WindowUUID) {
        let homepageState = appState.componentState(
            HomepageState.self,
            for: .homepage,
            window: uuid
        ) ?? HomepageState(windowUUID: uuid)

        let toolbarState = appState.componentState(
            ToolbarState.self,
            for: .toolbar,
            window: uuid
        )

        let shouldEmbedCenterSearch = CenterSearchEmbedBuilder.getShouldEmbedCenterSearch(
            isCenterSearchEnabled: homepageState.searchBarState.isCenterSearchEnabled,
            addressBarIsEditing: toolbarState?.addressToolbar.isEditing ?? false,
            toolbarPosition: toolbarState?.toolbarPosition ?? .bottom
        )

        self.init(
            homepageState: homepageState,
            shouldEmbedCenterSearch: shouldEmbedCenterSearch
        )
    }

    init(windowUUID: WindowUUID) {
        self.init(
            homepageState: HomepageState(windowUUID: windowUUID),
            shouldEmbedCenterSearch: false
        )
    }

    init(
        homepageState: HomepageState,
        shouldEmbedCenterSearch: Bool
    ) {
        self.homepageState = homepageState
        self.shouldEmbedCenterSearch = shouldEmbedCenterSearch
    }
}
