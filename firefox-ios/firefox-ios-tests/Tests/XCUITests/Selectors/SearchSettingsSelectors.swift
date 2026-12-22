// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Localizations
import Shared
import XCTest

protocol SearchSettingsSelectorsSet {
    var NAVBAR: Selector { get }
    var BACK_BUTTON_iOS26: Selector { get }
    var BACK_BUTTON: Selector { get }
    var TRENDING_SEARCH_SWITCH: Selector { get }
    var RECENT_SEARCH_SWITCH: Selector { get }
    var DEFAULT_SEARCH_ENGINE_NAVBAR: Selector { get }
    var DEFAULT_SEARCH_ENGINE_SECTION_TITLE: Selector { get }
    var DEFAULT_SEARCH_ENGINE_ROW: Selector { get }
    var GOOGLE_LENS_ROW: Selector { get }
    var GOOGLE_LENS_FOOTNOTE: Selector { get }
    var ALTERNATIVE_SEARCH_ENGINES_SECTION_TITLE: Selector { get }
    var ADD_SEARCH_ENGINE_ROW: Selector { get }
    var EDIT_BUTTON: Selector { get }
    var DONE_BUTTON: Selector { get }
    var ENGINE_PICKER_CANCEL_BUTTON: Selector { get }
    var SETTINGS_TABLE: Selector { get }
    var DELETE_ENGINE_CONFIRM_BUTTON: Selector { get }
    var CUSTOM_ENGINE_TITLE_FIELD: Selector { get }
    var CUSTOM_ENGINE_URL_FIELD: Selector { get }
    var CUSTOM_ENGINE_SAVE_BUTTON: Selector { get }
    var CUSTOM_ENGINE_PASTE_OPTION: Selector { get }
    var CUSTOM_ENGINE_PASTE_BANNER: Selector { get }
    var CUSTOM_ENGINE_FORM_ERROR_ALERT: Selector { get }
    var CUSTOM_ENGINE_FORM_ERROR_MESSAGE: Selector { get }
    var SHOW_SEARCH_SUGGESTIONS_SWITCH: Selector { get }
    var SHOW_IN_PRIVATE_SESSIONS_SWITCH: Selector { get }
    var SEARCH_BROWSING_HISTORY_SWITCH: Selector { get }
    var SEARCH_BOOKMARKS_SWITCH: Selector { get }
    var SEARCH_SYNCED_TABS_SWITCH: Selector { get }
    var SUGGESTIONS_FROM_THE_WEB_SWITCH: Selector { get }
    var SUGGESTIONS_FROM_SPONSORS_SWITCH: Selector { get }
    var LEARN_MORE_ABOUT_FIREFOX_SUGGEST_ROW: Selector { get }
    /// Title and description the 'Suggestions from Sponsors' row is expected to display, in the
    /// single string the app folds them into for accessibility.
    var SUGGESTIONS_FROM_SPONSORS_DISPLAYED_TEXT: String { get }
    var SUGGESTIONS_FROM_THE_WEB_DISPLAYED_TEXT: String { get }
    /// The 'Search Browsing History' row has no description, so its accessibility label is the title alone.
    var SEARCH_BROWSING_HISTORY_DISPLAYED_TEXT: String { get }
    func searchEngineRow(named engineName: String) -> Selector
    func alternativeSearchEngineRow(named engineName: String) -> Selector
    func deleteEngineButton(named engineName: String) -> Selector
    var all: [Selector] { get }
}

struct SearchSettingsSelectors: SearchSettingsSelectorsSet {
    private enum IDs {
        static let navBar                   = AccessibilityIdentifiers.Settings.Search.searchNavigationBar
        static let trendingSearchesSwitch   = AccessibilityIdentifiers.Settings.Search.showTrendingSearchesSwitch
        static let recentSearchesSwitch     = AccessibilityIdentifiers.Settings.Search.showRecentSearchesSwitch
        static let backButtoniOS26          = AccessibilityIdentifiers.Settings.Search.backButtoniOS26
        static let backButton               = AccessibilityIdentifiers.Settings.Search.backButton
        static let defaultSearchEngineNavBar = "Default Search Engine"
        static let defaultSearchEngineSectionTitle = "Default Search Engine"
        static let defaultSearchEngineRow = String.Settings.Search.AccessibilityLabels.DefaultSearchEngine
        static let googleLensRow = String.Settings.Search.GoogleLens.Title
        static let googleLensFootnote = String.Settings.Search.GoogleLens.Footnote
        static let alternativeSearchEnginesSectionTitle = "Alternative Search Engines"
        static let addSearchEngineRow          = AccessibilityIdentifiers.Settings.Search.customEngineViewButton
        static let editButton                  = String.SettingsSearchEditButton
        static let doneButton                  = String.SettingsSearchDoneButton
        static let enginePickerCancelButton    = String.SearchEnginePickerCancel
        static let deleteEngineConfirmButton   = AccessibilityIdentifiers.Settings.Search.deleteButton
        static let customEngineTitleField      = "customEngineTitle"
        static let customEngineUrlField        = "customEngineUrl"
        static let customEngineSaveButton      = "customEngineSaveButton"
        static let pasteOption                 = "Paste"
        static let pasteBanner                 = "pasted from"
        static let customEngineFormErrorTitle   = String.CustomEngineFormErrorTitle
        static let customEngineFormErrorMessage = String.CustomEngineFormErrorMessage
        static let showSearchSuggestionsSwitch = AccessibilityIdentifiers.Settings.Search.showSearchSuggestions
        static let showInPrivateSessionsSwitch =
            AccessibilityIdentifiers.Settings.Search.showPrivateModeSearchSuggestionsSwitch
        static let searchBrowsingHistorySwitch =
            AccessibilityIdentifiers.Settings.Search.showBrowsingHistorySuggestionsSwitch
        static let searchBookmarksSwitch       = AccessibilityIdentifiers.Settings.Search.showBookmarksSuggestionsSwitch
        static let searchSyncedTabsSwitch      = AccessibilityIdentifiers.Settings.Search.showSyncedTabsSuggestionsSwitch
        static let suggestionsFromTheWebSwitch =
            AccessibilityIdentifiers.Settings.Search.showNonSponsoredSuggestionsSwitch
        static let suggestionsFromSponsorsSwitch =
            AccessibilityIdentifiers.Settings.Search.showSponsoredSuggestionsSwitch
        static let learnMoreAboutFirefoxSuggestRow = "Learn more about Firefox Suggest"
        static let suggestionsFromSponsorsTitle = String.Settings.Search.Suggest.ShowSponsoredSuggestionsTitle
        static let suggestionsFromSponsorsDescription = String.localizedStringWithFormat(
            .Settings.Search.Suggest.ShowSponsoredSuggestionsDescription,
            AppName.shortName.rawValue
        )
        static let suggestionsFromTheWebTitle = String.Settings.Search.Suggest.ShowNonSponsoredSuggestionsTitle
        static let suggestionsFromTheWebDescription = String.localizedStringWithFormat(
            .Settings.Search.Suggest.ShowNonSponsoredSuggestionsDescription,
            AppName.shortName.rawValue
        )
        static let searchBrowsingHistoryTitle = String.Settings.Search.Suggest.SearchBrowsingHistory
    }

    let NAVBAR = Selector.navigationBarId(
        IDs.navBar,
        description: "Search settings navigation bar",
        groups: ["settings", "search"]
    )

    let BACK_BUTTON_iOS26 = Selector.buttonId(
        IDs.backButtoniOS26,
        description: "Search settings back button for iOS 26",
        groups: ["settings", "search"]
    )

    let BACK_BUTTON = Selector.buttonByLabel(
        IDs.backButton,
        description: "Search settings back button (< iOS 26)",
        groups: ["settings", "search"]
    )

    let TRENDING_SEARCH_SWITCH = Selector.switchById(
        IDs.trendingSearchesSwitch,
        description: "Switch for 'Enable Trending Searches' in Settings → Search",
        groups: ["settings", "search", "trending searches"]
    )

    let RECENT_SEARCH_SWITCH = Selector.switchById(
        IDs.recentSearchesSwitch,
        description: "Switch for 'Enable Recent Searches' in Settings → Search",
        groups: ["settings", "search", "recent searches"]
    )

    let DEFAULT_SEARCH_ENGINE_NAVBAR = Selector.navigationBarId(
        IDs.defaultSearchEngineNavBar,
        description: "Default Search Engine navigation bar (appears when selecting engine)",
        groups: ["settings", "search"]
    )

    let DEFAULT_SEARCH_ENGINE_SECTION_TITLE = Selector.staticTextByExactLabel(
        IDs.defaultSearchEngineSectionTitle,
        description: "Section title for the default search engine on Settings → Search",
        groups: ["settings", "search"]
    )

    // The row's value is the default engine's name.
    let DEFAULT_SEARCH_ENGINE_ROW = Selector.cellByLabel(
        IDs.defaultSearchEngineRow,
        description: "Row showing the default search engine on Settings → Search, which opens the engine picker",
        groups: ["settings", "search"]
    )

    // The toggle has no identifier, and the row's label is the title followed by its description.
    let GOOGLE_LENS_ROW = Selector.cellLabelBeginsWith(
        IDs.googleLensRow,
        description: "Google Lens toggle row on Settings → Search, shown only while Google is the default engine",
        groups: ["settings", "search"]
    )

    let GOOGLE_LENS_FOOTNOTE = Selector.staticTextByExactLabel(
        IDs.googleLensFootnote,
        description: "Footnote under the Google Lens toggle on Settings → Search",
        groups: ["settings", "search"]
    )

    let ALTERNATIVE_SEARCH_ENGINES_SECTION_TITLE = Selector.staticTextByExactLabel(
        IDs.alternativeSearchEnginesSectionTitle,
        description: "Section title for alternative search engines on Settings → Search",
        groups: ["settings", "search"]
    )

    let ADD_SEARCH_ENGINE_ROW = Selector.tableCellById(
        IDs.addSearchEngineRow,
        description: "Add Search Engine row on Settings → Search",
        groups: ["settings", "search"]
    )

    var EDIT_BUTTON: Selector {
        Selector.element(
            .button,
            in: NAVBAR,
            matching: NSPredicate(format: "label == %@", IDs.editButton),
            value: IDs.editButton,
            description: "Edit button in the Search settings navigation bar",
            groups: ["settings", "search"]
        )
    }

    var DONE_BUTTON: Selector {
        Selector.element(
            .button,
            in: NAVBAR,
            matching: NSPredicate(format: "label == %@", IDs.doneButton),
            value: IDs.doneButton,
            description: "Done button replacing Edit in the Search settings navigation bar while editing",
            groups: ["settings", "search"]
        )
    }

    var ENGINE_PICKER_CANCEL_BUTTON: Selector {
        Selector.element(
            .button,
            in: DEFAULT_SEARCH_ENGINE_NAVBAR,
            matching: NSPredicate(format: "label == %@", IDs.enginePickerCancelButton),
            value: IDs.enginePickerCancelButton,
            description: "Cancel button of the default search engine picker",
            groups: ["settings", "search"]
        )
    }

    let SETTINGS_TABLE = Selector.firstTable(
        description: "Table on Settings → Search",
        groups: ["settings", "search"]
    )

    let DELETE_ENGINE_CONFIRM_BUTTON = Selector.buttonByLabel(
        IDs.deleteEngineConfirmButton,
        description: "Delete button revealed on a custom search engine row in edit mode",
        groups: ["settings", "search"]
    )

    let CUSTOM_ENGINE_TITLE_FIELD = Selector.anyElementById(
        IDs.customEngineTitleField,
        description: "Title text view on the Add Search Engine screen",
        groups: ["settings", "search", "custom engine"]
    )

    let CUSTOM_ENGINE_URL_FIELD = Selector.anyElementById(
        IDs.customEngineUrlField,
        description: "URL text view on the Add Search Engine screen",
        groups: ["settings", "search", "custom engine"]
    )

    let CUSTOM_ENGINE_SAVE_BUTTON = Selector.buttonId(
        IDs.customEngineSaveButton,
        description: "Save button on the Add Search Engine screen",
        groups: ["settings", "search", "custom engine"]
    )

    // The edit callout item is a menu item, a button or a static text depending on the iOS version.
    let CUSTOM_ENGINE_PASTE_OPTION = Selector.anyIdOrLabel(
        IDs.pasteOption,
        description: "Paste option of the edit callout on the Add Search Engine screen",
        groups: ["settings", "search", "custom engine"]
    )

    let CUSTOM_ENGINE_PASTE_BANNER = Selector.staticTextLabelContains(
        IDs.pasteBanner,
        description: "System banner shown after the app reads the pasteboard",
        groups: ["settings", "search", "custom engine"]
    )

    let CUSTOM_ENGINE_FORM_ERROR_ALERT = Selector.alertByTitle(
        IDs.customEngineFormErrorTitle,
        description: "Alert shown when the Add Search Engine form is invalid",
        groups: ["settings", "search", "custom engine"]
    )

    let CUSTOM_ENGINE_FORM_ERROR_MESSAGE = Selector.staticTextByExactLabel(
        IDs.customEngineFormErrorMessage,
        description: "Message of the invalid Add Search Engine form alert",
        groups: ["settings", "search", "custom engine"]
    )

    let SHOW_SEARCH_SUGGESTIONS_SWITCH = Selector.switchById(
        IDs.showSearchSuggestionsSwitch,
        description: "Switch for 'Show Search Suggestions' on Settings → Search",
        groups: ["settings", "search"]
    )

    let SHOW_IN_PRIVATE_SESSIONS_SWITCH = Selector.switchById(
        IDs.showInPrivateSessionsSwitch,
        description: "Switch for 'Show in Private Sessions' on Settings → Search",
        groups: ["settings", "search"]
    )

    let SEARCH_BROWSING_HISTORY_SWITCH = Selector.switchById(
        IDs.searchBrowsingHistorySwitch,
        description: "Switch for 'Search Browsing History' on Settings → Search",
        groups: ["settings", "search", "firefox suggest"]
    )

    let SEARCH_BOOKMARKS_SWITCH = Selector.switchById(
        IDs.searchBookmarksSwitch,
        description: "Switch for 'Search Bookmarks' on Settings → Search",
        groups: ["settings", "search", "firefox suggest"]
    )

    let SEARCH_SYNCED_TABS_SWITCH = Selector.switchById(
        IDs.searchSyncedTabsSwitch,
        description: "Switch for 'Search Synced Tabs' on Settings → Search",
        groups: ["settings", "search", "firefox suggest"]
    )

    let SUGGESTIONS_FROM_THE_WEB_SWITCH = Selector.switchById(
        IDs.suggestionsFromTheWebSwitch,
        description: "Switch for 'Suggestions from the Web' on Settings → Search",
        groups: ["settings", "search", "firefox suggest"]
    )

    let SUGGESTIONS_FROM_SPONSORS_SWITCH = Selector.switchById(
        IDs.suggestionsFromSponsorsSwitch,
        description: "Switch for 'Suggestions from Sponsors' on Settings → Search",
        groups: ["settings", "search", "firefox suggest"]
    )

    let SUGGESTIONS_FROM_SPONSORS_DISPLAYED_TEXT =
        "\(IDs.suggestionsFromSponsorsTitle), \(IDs.suggestionsFromSponsorsDescription)"

    let SUGGESTIONS_FROM_THE_WEB_DISPLAYED_TEXT =
        "\(IDs.suggestionsFromTheWebTitle), \(IDs.suggestionsFromTheWebDescription)"

    let SEARCH_BROWSING_HISTORY_DISPLAYED_TEXT = IDs.searchBrowsingHistoryTitle

    let LEARN_MORE_ABOUT_FIREFOX_SUGGEST_ROW = Selector.staticTextInTablesByLabel(
        IDs.learnMoreAboutFirefoxSuggestRow,
        description: "'Learn more about Firefox Suggest' row on Settings → Search",
        groups: ["settings", "search", "firefox suggest"]
    )

    func searchEngineRow(named engineName: String) -> Selector {
        Selector.staticTextInTablesByLabel(
            engineName,
            description: "Row for '\(engineName)' search engine on Settings → Search",
            groups: ["settings", "search"]
        )
    }

    /// Alternative engine rows have no label, so a row is found through the name text it contains. Only rows
    /// with a switch match, which leaves out the default engine row that also shows the engine name.
    func alternativeSearchEngineRow(named engineName: String) -> Selector {
        Selector.switchCellContainingStaticText(
            engineName,
            description: "Alternative search engine row for '\(engineName)' on Settings → Search",
            groups: ["settings", "search"]
        )
    }

    /// Below iOS 17 the edit-mode delete control is labelled "Delete <name>" instead of "Remove <name>".
    func deleteEngineButton(named engineName: String) -> Selector {
        let label: String
        if #available(iOS 17, *) {
            label = "Remove \(engineName)"
        } else {
            label = "Delete \(engineName)"
        }
        return Selector.buttonByLabel(
            label,
            description: "Edit-mode delete control of the '\(engineName)' search engine row",
            groups: ["settings", "search"]
        )
    }

    var all: [Selector] {
        [
            NAVBAR, BACK_BUTTON_iOS26, BACK_BUTTON, TRENDING_SEARCH_SWITCH, RECENT_SEARCH_SWITCH,
            DEFAULT_SEARCH_ENGINE_NAVBAR, DEFAULT_SEARCH_ENGINE_SECTION_TITLE, DEFAULT_SEARCH_ENGINE_ROW, GOOGLE_LENS_ROW,
            GOOGLE_LENS_FOOTNOTE,
            ALTERNATIVE_SEARCH_ENGINES_SECTION_TITLE,
            ADD_SEARCH_ENGINE_ROW, EDIT_BUTTON, DONE_BUTTON, ENGINE_PICKER_CANCEL_BUTTON, SETTINGS_TABLE,
            DELETE_ENGINE_CONFIRM_BUTTON, CUSTOM_ENGINE_TITLE_FIELD,
            CUSTOM_ENGINE_URL_FIELD, CUSTOM_ENGINE_SAVE_BUTTON, CUSTOM_ENGINE_PASTE_OPTION, CUSTOM_ENGINE_PASTE_BANNER,
            CUSTOM_ENGINE_FORM_ERROR_ALERT, CUSTOM_ENGINE_FORM_ERROR_MESSAGE, SHOW_SEARCH_SUGGESTIONS_SWITCH,
            SHOW_IN_PRIVATE_SESSIONS_SWITCH,
            SEARCH_BROWSING_HISTORY_SWITCH, SEARCH_BOOKMARKS_SWITCH, SEARCH_SYNCED_TABS_SWITCH,
            SUGGESTIONS_FROM_THE_WEB_SWITCH, SUGGESTIONS_FROM_SPONSORS_SWITCH, LEARN_MORE_ABOUT_FIREFOX_SUGGEST_ROW
        ]
    }
}
