// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

struct DebugMenuSelectors {
    let menuRow = Selector.tableCellById(
        AccessibilityIdentifiers.Settings.Debug.menu,
        description: "Debug Menu row in Settings"
    )
    let rateOnAppStoreRow = Selector.tableCellById(
        AccessibilityIdentifiers.Settings.RateOnAppStore.title,
        description: "Rate on the App Store row in Settings"
    )
    let searchField = Selector.searchFieldById(
        AccessibilityIdentifiers.Settings.Debug.search,
        description: "Debug Menu search field"
    )
    let remoteSettingsServerRow = Selector.tableCellById(
        "Remote Settings Server",
        description: "Remote Settings Server row"
    )
    let experimentsRow = Selector.tableCellById("Experiments", description: "Experiments row")
    let emptyState = Selector.staticTextByExactLabel("No results", description: "Debug Menu empty state")
    let clearSearchButton = Selector.buttonByLabel("Clear text", description: "Clear Debug Menu search")
    let remoteSettingsServerAlert = Selector.alertByTitle(
        "Remote Settings Server",
        description: "Remote Settings Server alert"
    )
    var productionButton: Selector {
        Selector.buttonByLabel(
            "Production",
            in: remoteSettingsServerAlert,
            description: "Production button in the Remote Settings Server alert"
        )
    }
    let experimentsNavigationBar = Selector.navigationBarByTitle(
        "Experiments",
        description: "Experiments navigation bar"
    )
}
