// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

protocol ToolbarSelectorsSet {
    var SETTINGS_MENU_BUTTON: Selector { get }
    var TABS_BUTTON: Selector { get }
    var NEW_TAB_BUTTON: Selector { get }
    var BACK_BUTTON: Selector { get }
    var FORWARD_BUTTON: Selector { get }
    var TABTOOLBAR_MENUBUTTON: Selector { get }
    var RELOAD_BUTTON: Selector { get }
    var SHARE_BUTTON: Selector { get }
    var HOME_BUTTON: Selector { get }
    var SEARCH_BUTTON: Selector { get }
    var TRANSLATE_BUTTON: Selector { get }
    var TRANSLATE_LOADING_BUTTON: Selector { get }
    var TRANSLATE_ACTIVE_BUTTON: Selector { get }
    var TRANSLATE_LANGUAGE_ENGLISH_OPTION: Selector { get }
    var TRANSLATE_LANGUAGE_PICKER_TITLE: Selector { get }
    var TRANSLATE_PREFERRED_LANGUAGES_OPTION: Selector { get }
    var TRANSLATE_SHOW_ORIGINAL_OPTION: Selector { get }
    func translateLanguagePickerTitle(_ title: String) -> Selector
    func translateLanguagePicker(titled title: String) -> Selector
    func translateLanguagePickerOption(_ label: String, inPickerTitled title: String) -> Selector
    func translateLanguagePickerLanguageOptions(inPickerTitled title: String) -> Selector
    var SUMMARIZE_BUTTON: Selector { get }
    var CONTEXTUAL_HINT_CLOSE_BUTTON: Selector { get }
    var GOOGLE_LENS_TIP_TITLE: Selector { get }
    var GOOGLE_LENS_BUTTON: Selector { get }
    var GOOGLE_LENS_TAKE_PHOTO_ACTION: Selector { get }
    var GOOGLE_LENS_PHOTO_LIBRARY_ACTION: Selector { get }
    var GOOGLE_LENS_MENU_ACTIONS: Selector { get }
    var SUMMARIZE_CONTEXTUAL_HINT: Selector { get }
    var all: [Selector] { get }
}

struct ToolbarSelectors: ToolbarSelectorsSet {
    private enum IDs {
        static let settingsMenuButton = AccessibilityIdentifiers.Toolbar.settingsMenuButton
        static let tabsButton = AccessibilityIdentifiers.Toolbar.tabsButton
        static let newTabButton = AccessibilityIdentifiers.Toolbar.addNewTabButton
        static let backButton = AccessibilityIdentifiers.Toolbar.backButton
        static let forwardButton = AccessibilityIdentifiers.Toolbar.forwardButton
        static let tabToolbar_MenuButton = "TabToolbar.menuButton"
        static let reloadButton = AccessibilityIdentifiers.Toolbar.reloadButton
        static let shareButton = AccessibilityIdentifiers.Toolbar.shareButton
        static let homeButton = AccessibilityIdentifiers.Toolbar.homeButton
        static let searchButton = AccessibilityIdentifiers.Toolbar.searchButton
        static let translateButton = AccessibilityIdentifiers.Toolbar.translateButton
        static let translateLoadingButton = AccessibilityIdentifiers.Toolbar.translateLoadingButton
        static let translateActiveButton = AccessibilityIdentifiers.Toolbar.translateActiveButton
        static let translateLanguageEnglishOption = "English"
        static let translateLanguagePickerTitle = String.Translations.LanguagePicker.Title
        static let translatePreferredLanguagesOption = String.Translations.LanguagePicker.PreferredLanguagesTitle
        static let translateShowOriginalOption = String.Translations.LanguagePicker.ShowOriginal
        static let summarizeButton = AccessibilityIdentifiers.Toolbar.summarizeButton
        static let summarizeContextualHint = "Tap to summarize this page. Touch and hold for Reader View."
        static let contextualHintCloseButton = "Close"
        static let googleLensTipTitle = "Search With Google Lens"
        static let googleLensButton = AccessibilityIdentifiers.Browser.AddressToolbar.googleLensButton
        static let googleLensTakePhotoAction = AccessibilityIdentifiers.Browser.AddressToolbar.googleLensTakePhotoAction
        static let googleLensPhotoLibraryAction =
            AccessibilityIdentifiers.Browser.AddressToolbar.googleLensPhotoLibraryAction
        static let googleLensIdentifierPrefix = "AddressToolbar.googleLens"
    }

    let SETTINGS_MENU_BUTTON = Selector.buttonId(
        IDs.settingsMenuButton,
        description: "Settings menu button on the toolbar",
        groups: ["toolbar"]
    )

    let TABS_BUTTON = Selector.buttonId(
        IDs.tabsButton,
        description: "Tabs button on the toolbar",
        groups: ["toolbar"]
    )

    let NEW_TAB_BUTTON = Selector.buttonId(
        IDs.newTabButton,
        description: "New Tab Button on Toolbar",
        groups: ["toolbar"]
    )

    let BACK_BUTTON = Selector.buttonId(
        IDs.backButton,
        description: "Back navigation button in the toolbar",
        groups: ["toolbar"]
    )

    let FORWARD_BUTTON = Selector.buttonId(
        IDs.forwardButton,
        description: "Forward navigation button in the toolbar",
        groups: ["toolbar"]
    )

    let TABTOOLBAR_MENUBUTTON = Selector.buttonId(
        IDs.tabToolbar_MenuButton,
        description: "TabToolbar Menu Button",
        groups: ["toolbar"]
    )

    let RELOAD_BUTTON = Selector.buttonId(
        IDs.reloadButton,
        description: "Reload button on browser toolbar",
        groups: ["browser", "toolbar"]
    )

    let SHARE_BUTTON = Selector.buttonId(
        IDs.shareButton,
        description: "Share button on browser toolbar",
        groups: ["browser", "toolbar"]
    )

    let HOME_BUTTON = Selector.buttonId(
        IDs.homeButton,
        description: "Home button in the toolbar",
        groups: ["browser", "toolbar"]
    )

    let SEARCH_BUTTON = Selector.buttonId(
        IDs.searchButton,
        description: "Search button in the navigation toolbar on the homepage",
        groups: ["toolbar"]
    )

    let TRANSLATE_BUTTON = Selector.buttonId(
        IDs.translateButton,
        description: "Translate button on browser toolbar",
        groups: ["browser", "toolbar", "translation"]
    )

    let TRANSLATE_LOADING_BUTTON = Selector.buttonId(
        IDs.translateLoadingButton,
        description: "Translate loading button on browser toolbar",
        groups: ["browser", "translation"]
    )

    let TRANSLATE_ACTIVE_BUTTON = Selector.buttonId(
        IDs.translateActiveButton,
        description: "Translate active button on browser toolbar",
        groups: ["browser", "toolbar", "translation"]
    )

    // Language option in the translation language picker action sheet, matched by its title.
    let TRANSLATE_LANGUAGE_ENGLISH_OPTION = Selector.buttonId(
        IDs.translateLanguageEnglishOption,
        description: "English option in the translation language picker",
        groups: ["translation"]
    )

    let TRANSLATE_LANGUAGE_PICKER_TITLE = Selector.staticTextByExactLabel(
        IDs.translateLanguagePickerTitle,
        description: "'Translate Page to…' title of the translation language picker",
        groups: ["translation"]
    )

    let TRANSLATE_PREFERRED_LANGUAGES_OPTION = Selector.buttonId(
        IDs.translatePreferredLanguagesOption,
        description: "'Preferred Languages…' option in the translation language picker",
        groups: ["translation"]
    )

    let TRANSLATE_SHOW_ORIGINAL_OPTION = Selector.buttonId(
        IDs.translateShowOriginalOption,
        description: "'Show Original' option in the translated-page language picker",
        groups: ["translation"]
    )

    func translateLanguagePickerTitle(_ title: String) -> Selector {
        Selector.staticTextByExactLabel(
            title,
            description: "'\(title)' title of the translation language picker",
            groups: ["translation"]
        )
    }

    func translateLanguagePicker(titled title: String) -> Selector {
        Selector.actionSheet(
            titled: title,
            description: "Translation language picker action sheet titled '\(title)'",
            groups: ["translation"]
        )
    }

    func translateLanguagePickerOption(_ label: String, inPickerTitled title: String) -> Selector {
        Selector.buttonByLabel(
            label,
            in: translateLanguagePicker(titled: title),
            description: "'\(label)' option in the translation language picker titled '\(title)'",
            groups: ["translation"]
        )
    }

    /// Every option except "Preferred Languages…" and Cancel, i.e. the target languages.
    func translateLanguagePickerLanguageOptions(inPickerTitled title: String) -> Selector {
        Selector.element(
            .button,
            in: translateLanguagePicker(titled: title),
            matching: NSPredicate(format: "NOT (label IN %@)",
                                  [IDs.translatePreferredLanguagesOption, String.CancelString]),
            value: title,
            description: "Target language options in the translation language picker titled '\(title)'",
            groups: ["translation"]
        )
    }

    let SUMMARIZE_BUTTON = Selector.buttonId(
        IDs.summarizeButton,
        description: "Summarize (lightning) button in the address bar",
        groups: ["browser", "toolbar", "summarizer"]
    )

    // The CFR has no identifier, so it is matched by its description.
    let SUMMARIZE_CONTEXTUAL_HINT = Selector.staticTextByLabel(
        IDs.summarizeContextualHint,
        description: "Contextual hint pointing at the summarize button",
        groups: ["toolbar", "summarizer"]
    )

    let CONTEXTUAL_HINT_CLOSE_BUTTON = Selector.buttonByLabel(
        IDs.contextualHintCloseButton,
        description: "The \"x\" button of the contextual hint or tip shown on the toolbar",
        groups: ["toolbar"]
    )

    let GOOGLE_LENS_TIP_TITLE = Selector.staticTextByLabel(
        IDs.googleLensTipTitle,
        description: "Title of the one-time Google Lens tip shown when the address bar is focused",
        groups: ["toolbar"]
    )

    let GOOGLE_LENS_BUTTON = Selector.buttonId(
        IDs.googleLensButton,
        description: "Google Lens button shown in the address bar while editing with no text",
        groups: ["toolbar"]
    )

    let GOOGLE_LENS_TAKE_PHOTO_ACTION = Selector.buttonId(
        IDs.googleLensTakePhotoAction,
        description: "Take Photo row of the menu opened by the Google Lens button",
        groups: ["toolbar"]
    )

    let GOOGLE_LENS_PHOTO_LIBRARY_ACTION = Selector.buttonId(
        IDs.googleLensPhotoLibraryAction,
        description: "Photo Library row of the menu opened by the Google Lens button",
        groups: ["toolbar"]
    )

    // Every row of the Google Lens menu, matched by the identifier prefix the rows share with the button.
    let GOOGLE_LENS_MENU_ACTIONS = Selector.buttonIdBeginsWith(
        IDs.googleLensIdentifierPrefix,
        excluding: IDs.googleLensButton,
        description: "All rows of the menu opened by the Google Lens button",
        groups: ["toolbar"]
    )

    var all: [Selector] { [
        SETTINGS_MENU_BUTTON,
        TABS_BUTTON,
        NEW_TAB_BUTTON,
        BACK_BUTTON,
        FORWARD_BUTTON,
        TABTOOLBAR_MENUBUTTON,
        RELOAD_BUTTON,
        SHARE_BUTTON,
        HOME_BUTTON,
        SEARCH_BUTTON,
        TRANSLATE_BUTTON,
        TRANSLATE_LOADING_BUTTON,
        TRANSLATE_ACTIVE_BUTTON,
        TRANSLATE_LANGUAGE_ENGLISH_OPTION,
        TRANSLATE_LANGUAGE_PICKER_TITLE,
        TRANSLATE_PREFERRED_LANGUAGES_OPTION,
        TRANSLATE_SHOW_ORIGINAL_OPTION,
        SUMMARIZE_BUTTON,
        SUMMARIZE_CONTEXTUAL_HINT,
        CONTEXTUAL_HINT_CLOSE_BUTTON,
        GOOGLE_LENS_TIP_TITLE,
        GOOGLE_LENS_BUTTON,
        GOOGLE_LENS_TAKE_PHOTO_ACTION,
        GOOGLE_LENS_PHOTO_LIBRARY_ACTION,
        GOOGLE_LENS_MENU_ACTIONS
    ] }
}
