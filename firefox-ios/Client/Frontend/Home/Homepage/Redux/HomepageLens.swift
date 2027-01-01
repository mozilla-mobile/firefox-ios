// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common

/// Computes the state that drives the HomepageViewController.
struct HomepageLens: StateLens {
    /// Main screen state
    let homepageState: HomepageState

    /// Whether the real address bar is set to the top position
    let isAddressBarTop: Bool

    /// Whether the user is actively typing in the real address bar
    let isEditingAddressBar: Bool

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

        let isAddressBarTop = toolbarState?.toolbarPosition == .top
        let isEditingAddressBar = toolbarState?.addressToolbar.isEditing ?? false

        self.init(
            homepageState: homepageState,
            isAddressBarTop: isAddressBarTop,
            isEditingAddressBar: isEditingAddressBar
        )
    }

    init(windowUUID: WindowUUID) {
        self.init(
            homepageState: HomepageState(windowUUID: windowUUID),
            isAddressBarTop: false,
            isEditingAddressBar: false
        )
    }

    init(
        homepageState: HomepageState,
        isAddressBarTop: Bool,
        isEditingAddressBar: Bool
    ) {
        self.homepageState = homepageState
        self.isAddressBarTop = isAddressBarTop
        self.isEditingAddressBar = isEditingAddressBar
    }
}
