// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import XCTest

protocol WebsiteDataSelectorsSet {
    var TABLE_WEBSITE_DATA: Selector { get }
    var CELL_CLEAR_ALL: Selector { get }
    var ALERT_OK_BUTTON: Selector { get }
    var BUTTON_DATA_MANAGEMENT: Selector { get }
    var BUTTON_SETTINGS: Selector { get }
    var BUTTON_BACK: Selector { get }
    var NAVBAR_DATA_MANAGEMENT: Selector { get }
    var BUTTON_DONE: Selector { get }
    var CELL_SHOW_MORE: Selector { get }
    var CLEAR_ONE_ITEM_LABEL: Selector { get }
    var FILTER_SITES_FIELD: Selector { get }
    var FILTER_RESULTS_TABLE: Selector { get }
    var FILTER_RESULT_SITE_CELLS: Selector { get }
    var EXAMPLE_CONTAINS: Selector { get }
    var CIRCLE_IMAGE_ANYWHERE: Selector { get }

    @MainActor
    func clearAllLabel(in app: XCUIApplication) -> XCUIElement
    @MainActor
    func circleImageInsideCells(_ app: XCUIApplication) -> XCUIElement
    @MainActor
    func websiteDataRowImages(_ app: XCUIApplication) -> XCUIElementQuery

    func websiteDataRow(host: String) -> Selector
    func filterResultRow(host: String) -> Selector
    func cancelFilterButton(isIPad: Bool) -> Selector

    var all: [Selector] { get }
}

struct WebsiteDataSelectors: WebsiteDataSelectorsSet {
    private enum IDs {
        static let websiteDataOther = "Website Data"
        static let clearAllCell     = "ClearAllWebsiteData"
        static let clearAllLabel    = "Clear All Website Data"
        static let searchResults    = "Search results"
        static let showMoreCell     = "ShowMoreWebsiteData"
        static let exampleLabel     = "example.com"
        static let circleImageId    = "circle"
        static let dataManagement   = "Data Management"
        static let settings         = "Settings"
        static let backButton       = "BackButton"
        static let doneButton       = "Done"
    }

    let TABLE_WEBSITE_DATA = Selector.tableOtherById(
        IDs.websiteDataOther,
        description: "Main Website Data table",
        groups: ["settings"]
    )

    let CELL_CLEAR_ALL = Selector.cellById(
        IDs.clearAllCell,
        description: "Cell 'ClearAllWebsiteData'",
        groups: ["settings"]
    )

    let ALERT_OK_BUTTON = Selector.buttonByLabel(
        "OK",
        description: "Confirmation button in clear data alert",
        groups: ["settings"]
    )

    let BUTTON_DATA_MANAGEMENT = Selector.buttonByLabel(
        IDs.dataManagement,
        description: "Back button from Website Data to Data Management screen",
        groups: ["settings"]
    )

    let BUTTON_SETTINGS = Selector.buttonByLabel(
        IDs.settings,
        description: "Back button to Settings screen",
        groups: ["settings"]
    )

    // On iPhone Duo the back button is in a toolbar, with no label
    let BUTTON_BACK = Selector.buttonId(
        IDs.backButton,
        description: "iPhone Duo back button to the previous Settings screen",
        groups: ["settings"]
    )

    let NAVBAR_DATA_MANAGEMENT = Selector.navigationBarByTitle(
        IDs.dataManagement,
        description: "Data Management screen navigation bar",
        groups: ["settings"]
    )

    let BUTTON_DONE = Selector.buttonByLabel(
        IDs.doneButton,
        description: "Done button to exit Settings",
        groups: ["settings"]
    )

    let CELL_SHOW_MORE = Selector.cellById(
        IDs.showMoreCell,
        description: "Show more website data cell",
        groups: ["settings", "websitedata"]
    )

    let CLEAR_ONE_ITEM_LABEL = Selector.staticTextInTablesByLabel(
        String(format: .SettingsClearSelectedWebsiteDataButton, "1"),
        description: "Clear button label when one site is selected",
        groups: ["settings", "websitedata"]
    )

    let FILTER_SITES_FIELD = Selector.searchFieldByIdOrLabel(
        .SettingsFilterSitesSearchLabel,
        description: "Search field that filters the Website Data list",
        groups: ["settings", "websitedata"]
    )

    let FILTER_RESULTS_TABLE = Selector.tableIdOrLabel(
        IDs.searchResults,
        description: "Table with the filtered sites",
        groups: ["settings", "websitedata"]
    )

    var FILTER_RESULT_SITE_CELLS: Selector {
        Selector.element(
            .cell,
            in: FILTER_RESULTS_TABLE,
            matching: NSPredicate(format: "identifier != %@", IDs.clearAllCell),
            value: IDs.searchResults,
            description: "Site rows in the filtered list, without the clear button row",
            groups: ["settings", "websitedata"]
        )
    }

    let EXAMPLE_CONTAINS = Selector.staticTextLabelContains(
        IDs.exampleLabel,
        description: "any staticText containing 'example.com'",
        groups: ["settings", "websitedata"]
    )

    let CIRCLE_IMAGE_ANYWHERE = Selector.imageById(
        IDs.circleImageId,
        description: "circle image id anywhere",
        groups: ["settings", "websitedata"]
    )

    @MainActor
    func clearAllLabel(in app: XCUIApplication) -> XCUIElement {
        app.tables.cells[IDs.clearAllCell].staticTexts[IDs.clearAllLabel]
    }

    @MainActor
    func circleImageInsideCells(_ app: XCUIApplication) -> XCUIElement {
        return app.cells.images.matching(identifier: IDs.circleImageId).firstMatch
    }

    /// Scoped to `tables` on purpose: Settings is presented as a form sheet, so an unscoped `app.cells`
    /// query also matches homepage collection view cells sitting behind the modal.
    @MainActor
    func websiteDataRowImages(_ app: XCUIApplication) -> XCUIElementQuery {
        return app.tables.cells.buttons.images
    }

    func websiteDataRow(host: String) -> Selector {
        Selector.staticTextInTablesByLabel(
            host,
            description: "Website Data row for \(host)",
            groups: ["settings", "privacy"]
        )
    }

    func filterResultRow(host: String) -> Selector {
        Selector.cellContainingStaticText(
            host,
            in: FILTER_RESULTS_TABLE,
            description: "Filtered row for \(host)",
            groups: ["settings", "websitedata"]
        )
    }

    func cancelFilterButton(isIPad: Bool) -> Selector {
        let label: String
        if #available(iOS 26, *) {
            label = isIPad ? "Clear text" : "close"
        } else {
            label = "Cancel"
        }
        return Selector.buttonByLabel(
            label,
            description: "Button that removes the Website Data filter",
            groups: ["settings", "websitedata"]
        )
    }

    var all: [Selector] {
        [
            TABLE_WEBSITE_DATA, CELL_CLEAR_ALL, ALERT_OK_BUTTON,
            BUTTON_DATA_MANAGEMENT, BUTTON_SETTINGS, BUTTON_BACK, NAVBAR_DATA_MANAGEMENT, BUTTON_DONE,
            CELL_SHOW_MORE, CLEAR_ONE_ITEM_LABEL, FILTER_SITES_FIELD, FILTER_RESULTS_TABLE,
            FILTER_RESULT_SITE_CELLS, EXAMPLE_CONTAINS,
            CIRCLE_IMAGE_ANYWHERE
        ]
    }
}
