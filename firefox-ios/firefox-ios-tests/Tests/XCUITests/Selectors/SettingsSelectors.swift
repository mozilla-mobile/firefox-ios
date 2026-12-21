// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

protocol SettingsSelectorsSet {
    var SETTINGS_TABLE: Selector { get }
    var MAIN_SETTINGS_TABLE: Selector { get }
    var DONE_BUTTON: Selector { get }
    var SETTINGS_TITLE: Selector { get }

    // Privacy Options
    var AUTOFILLS_PASSWORDS_CELL: Selector { get }
    var CLEAR_DATA_CELL: Selector { get }
    var CLOSE_PRIVATE_TABS_SWITCH: Selector { get }
    var CONTENT_BLOCKER_CELL: Selector { get }
    var NOTIFICATIONS_CELL: Selector { get }
    var PRIVACY_POLICY_CELL: Selector { get }

    // Autofill & Password Options
    var LOGINS_CELL: Selector { get }
    var CREDIT_CARDS_CELL: Selector { get }
    var ADDRESS_CELL: Selector { get }
    var CLEAR_PRIVATE_DATA_CELL: Selector { get }
    var WEBSITE_DATA_CELL: Selector { get }
    var ALERT_OK_BUTTON: Selector { get }

    // Display / Theme
    var DISPLAY_THEME_CELL: Selector { get }
    var AUTOMATIC_THEME_BUTTON: Selector { get }
    var DARK_THEME_BUTTON: Selector { get }
    var LIGHT_THEME_BUTTON: Selector { get }
    var APPEARANCE_NAVIGATION_BAR: Selector { get }
    var DARK_MODE_TOGGLE: Selector { get }

    // General
    var NEW_TAB_CELL: Selector { get }
    var TITLE: Selector { get }
    var NAVIGATIONBAR: Selector { get }
    var CONNECT_SETTING: Selector { get }
    var TABLE: Selector { get }

    // Browsing
    var BROWSING_LINKS_SECTION: Selector { get }
    var BLOCK_POPUPS_SWITCH: Selector { get }
    var TOOLBAR_CELL: Selector { get }
    var HOMEPAGE_CELL: Selector { get }
    var BOTTOM_TOOLBAR_BUTTON: Selector { get }
    var TOP_TOOLBAR_BUTTON: Selector { get }
    var NAVIGATION_TOOLBAR_HOME_BUTTON: Selector { get }
    var NAVIGATION_TOOLBAR_NEW_TAB_BUTTON: Selector { get }
    var DEFAULT_BROWSER_CELL: Selector { get }
    var SEARCH_CELL: Selector { get }
    var BROWSING_CELL_TITLE: Selector { get }
    var BLOCK_IMAGES_SWITCH_TITLE: Selector { get }
    var AD_BLOCKER_SWITCH: Selector { get }

    // Send Data
    var SEND_TECHNICAL_DATA_SWITCH: Selector { get }
    var SEND_CRASH_REPORTS_SWITCH: Selector { get }

    // Translation
    var TRANSLATION_CELL_TITLE: Selector { get }

    // Page Summaries
    var SUMMARIZE_CELL: Selector { get }
    var QUICK_ANSWERS_CELL: Selector { get }
    func quickAnswersCellStatus(_ status: String) -> Selector
    var GENERAL_SECTION_HEADER: Selector { get }

    var NO_IMAGE_MODE_STATUS_SWITCH: Selector { get }

    func ALL_CELLS() -> [Selector]

    var all: [Selector] { get }
}

struct SettingsSelectors: SettingsSelectorsSet {
    private enum IDs {
        static let autofillsPasswordsTitle = AccessibilityIdentifiers.Settings.AutofillsPasswords.title
        static let clearDataTitle = AccessibilityIdentifiers.Settings.ClearData.title
        static let closePrivateTabsTitle = AccessibilityIdentifiers.Settings.ClosePrivateTabs.title
        static let contentBlockerTitle = AccessibilityIdentifiers.Settings.ContentBlocker.title
        static let notificationsTitle = AccessibilityIdentifiers.Settings.Notifications.title
        static let privacyPolicyTitle = AccessibilityIdentifiers.Settings.PrivacyPolicy.title
        static let loginsTitle = AccessibilityIdentifiers.Settings.Logins.title
        static let creditCardsTitle = AccessibilityIdentifiers.Settings.CreditCards.title
        static let addressTitle = AccessibilityIdentifiers.Settings.Address.title
        static let browsingLinks = AccessibilityIdentifiers.Settings.Browsing.links
        static let blockPopUps = AccessibilityIdentifiers.Settings.Browsing.blockPopUps
        static let title = AccessibilityIdentifiers.Settings.title
        static let navigationBarItem = AccessibilityIdentifiers.Settings.navigationBarItem
        static let connectSetting = AccessibilityIdentifiers.Settings.ConnectSetting.title
        static let settingTitle = "Settings"
        static let mainSettingsTable = AccessibilityIdentifiers.Settings.tableViewController
        static let toolbarCellSettings = AccessibilityIdentifiers.Settings.SearchBar.searchBarSetting
        static let homepageCell = AccessibilityIdentifiers.Settings.Homepage.homeSettings
        static let bottomToolbarButton = AccessibilityIdentifiers.Settings.SearchBar.bottomSetting
        static let topToolbarButton = AccessibilityIdentifiers.Settings.SearchBar.topSetting
        static let navigationToolbarHomeButton = AccessibilityIdentifiers.Settings.NavigationToolbar.homeButton
        static let navigationToolbarNewTabButton = AccessibilityIdentifiers.Settings.NavigationToolbar.newTabButton
        static let darkModeToggle = AccessibilityIdentifiers.Settings.Appearance.darkModeToggle
        static let defaultBrowserSettings = AccessibilityIdentifiers.Settings.DefaultBrowser.defaultBrowser
        static let searchCellTitle = AccessibilityIdentifiers.Settings.Search.title
        static let browsingCellTitle = AccessibilityIdentifiers.Settings.Browsing.title
        static let blockImages = AccessibilityIdentifiers.Settings.BlockImages.title
        // Mirrors PrefsKeys.BlockAds, used as the switch identifier
        static let adBlockerSwitch = "blockAds"
        static let noImageModeStatus = "NoImageModeStatus"
        static let translationCellTitle = AccessibilityIdentifiers.Settings.Translation.title
        static let summarizeCell = AccessibilityIdentifiers.Settings.Summarize.title
        static let quickAnswersCell = AccessibilityIdentifiers.Settings.QuickAnswers.title
        static let generalSectionHeader = "GENERAL"
        static let sendTechnicalData = AccessibilityIdentifiers.Settings.SendData.sendTechnicalDataTitle
        static let sendCrashReports = AccessibilityIdentifiers.Settings.SendData.sendCrashReportsTitle
    }

    // Core Element Selector
    let SETTINGS_TABLE = Selector.firstTable(
        description: "Main settings table view (first table in hierarchy)",
        groups: ["settings"]
    )

    let MAIN_SETTINGS_TABLE = Selector.tableIdOrLabel(
        IDs.mainSettingsTable,
        description: "Main settings table, matched by its identifier",
        groups: ["settings"]
    )

    let DONE_BUTTON = Selector.buttonId(
        "Done",
        description: "Done button to close settings",
        groups: ["settings"]
    )

    let SETTINGS_TITLE = Selector.staticTextId(
        IDs.settingTitle,
        description: "Settings Screen Title Label",
        groups: ["settings"]
    )

    // Privacy Options (general settings)
    let AUTOFILLS_PASSWORDS_CELL = Selector.staticTextId(
        IDs.autofillsPasswordsTitle,
        description: "Autofill and Passwords settings cell",
        groups: ["settings", "privacy"]
    )

    let CLEAR_DATA_CELL = Selector.staticTextId(
        IDs.clearDataTitle,
        description: "Clear Data settings cell",
        groups: ["settings", "privacy"]
    )

    let CLOSE_PRIVATE_TABS_SWITCH = Selector.staticTextId(
        IDs.closePrivateTabsTitle,
        description: "Close Private Tabs switch label",
        groups: ["settings", "privacy"]
    )

    let CONTENT_BLOCKER_CELL = Selector.staticTextId(
        IDs.contentBlockerTitle,
        description: "Content Blocker settings cell",
        groups: ["settings", "privacy"]
    )

    let NOTIFICATIONS_CELL = Selector.tableCellById(
        IDs.notificationsTitle,
        description: "Notifications settings cell",
        groups: ["settings", "privacy"]
    )

    let PRIVACY_POLICY_CELL = Selector.staticTextId(
        IDs.privacyPolicyTitle,
        description: "Privacy Policy settings cell",
        groups: ["settings", "privacy"]
    )

    // Autofill & Password Options (sub-menu)
    let LOGINS_CELL = Selector.staticTextId(
        IDs.loginsTitle,
        description: "Logins settings cell",
        groups: ["settings", "autofill"]
    )

    let CREDIT_CARDS_CELL = Selector.staticTextId(
        IDs.creditCardsTitle,
        description: "Credit Cards settings cell",
        groups: ["settings", "autofill"]
    )

    let ADDRESS_CELL = Selector.staticTextId(
        IDs.addressTitle,
        description: "Addresses settings cell",
        groups: ["settings", "autofill"]
    )

    let CLEAR_PRIVATE_DATA_CELL = Selector.tableCellById(
        "ClearPrivateData",
        description: "Cell to initiate clearing private data",
        groups: ["settings", "privacy"]
    )

    let WEBSITE_DATA_CELL = Selector.tableCellById(
        AccessibilityIdentifiers.Settings.ClearData.websiteDataSection,
        description: "Data Management cell that opens Website Data",
        groups: ["settings", "privacy"]
    )

    let ALERT_OK_BUTTON = Selector.buttonId(
        "OK",
        description: "OK button on confirmation alert",
        groups: ["alert"]
    )

    // Display / Theme
    let DISPLAY_THEME_CELL = Selector.tableCellById(
        AccessibilityIdentifiers.Settings.Theme.title,
        description: "Display Theme settings cell",
        groups: ["settings", "theme"]
    )

    let AUTOMATIC_THEME_BUTTON = Selector.buttonId(
        AccessibilityIdentifiers.Settings.Appearance.automaticThemeView,
        description: "Automatic theme selection button",
        groups: ["settings", "theme"]
    )

    let DARK_THEME_BUTTON = Selector.buttonId(
        AccessibilityIdentifiers.Settings.Appearance.darkThemeView,
        description: "Dark theme selection button",
        groups: ["settings", "theme"]
    )

    let LIGHT_THEME_BUTTON = Selector.buttonId(
        AccessibilityIdentifiers.Settings.Appearance.lightThemeView,
        description: "Light theme selection button",
        groups: ["settings", "theme"]
    )

    let APPEARANCE_NAVIGATION_BAR = Selector.navigationBarByIdOrLabel(
        "Appearance",
        description: "Appearance settings navigation bar",
        groups: ["settings", "theme"]
    )

    // A switch from iOS 17, a button below it
    let DARK_MODE_TOGGLE = Selector.anyElementById(
        IDs.darkModeToggle,
        description: "Website dark mode toggle in Appearance settings",
        groups: ["settings", "theme"]
    )

    let NEW_TAB_CELL = Selector.tableCellById(
        "NewTab",
        description: "Cell for New Tab option in Settings",
        groups: ["settings"]
    )

    let TITLE = Selector.buttonId(
        IDs.title,
        description: "Settings Title",
        groups: ["settings"]
    )

    let NAVIGATIONBAR = Selector.buttonId(
        IDs.navigationBarItem,
        description: "Navigation Bar Item",
        groups: ["settings"]
    )

    let CONNECT_SETTING = Selector.cellById(
        IDs.connectSetting,
        description: "Connect Settings",
        groups: ["settings"]
    )

    let TABLE = Selector.tableFirstMatch(
        description: "Main Settings table",
        groups: ["settings"]
    )

    let BROWSING_LINKS_SECTION = Selector.tableOtherById(
        IDs.browsingLinks,
        description: "Browsing Links section in Settings table",
        groups: ["settings", "browsing"]
    )

    let BLOCK_POPUPS_SWITCH = Selector.switchById(
        IDs.blockPopUps,
        description: "Switch for 'Block Pop-Ups' in Settings → Browsing",
        groups: ["settings", "browsing"]
    )

    let HOMEPAGE_CELL = Selector.tableCellById(
        IDs.homepageCell,
        description: "Homepage setting",
        groups: ["settings"]
    )

    let TOOLBAR_CELL = Selector.tableCellById(
        IDs.toolbarCellSettings,
        description: "Toolbar Search Bar Setting",
        groups: ["settings"]
    )

    let BOTTOM_TOOLBAR_BUTTON = Selector.buttonId(
        IDs.bottomToolbarButton,
        description: "Bottom toolbar setting button",
        groups: ["settings"]
    )

    let TOP_TOOLBAR_BUTTON = Selector.buttonId(
        IDs.topToolbarButton,
        description: "Top toolbar setting button",
        groups: ["settings"]
    )

    let NAVIGATION_TOOLBAR_HOME_BUTTON = Selector.buttonId(
        IDs.navigationToolbarHomeButton,
        description: "Home option of the navigation toolbar middle button setting",
        groups: ["settings"]
    )

    let NAVIGATION_TOOLBAR_NEW_TAB_BUTTON = Selector.buttonId(
        IDs.navigationToolbarNewTabButton,
        description: "New Tab option of the navigation toolbar middle button setting",
        groups: ["settings"]
    )

    let DEFAULT_BROWSER_CELL = Selector.tableCellById(
        IDs.defaultBrowserSettings,
        description: "Default browser cell in Settings",
        groups: ["settings"]
    )

    let SEARCH_CELL = Selector.tableCellById(
        IDs.searchCellTitle,
        description: "Search settings cell",
        groups: ["settings"]
    )

    let BROWSING_CELL_TITLE = Selector.tableCellById(
        IDs.browsingCellTitle,
        description: "Browsing settings cell",
        groups: ["settings", "browsing"]
    )

    let BLOCK_IMAGES_SWITCH_TITLE = Selector.anyId(
        IDs.blockImages,
        description: "Block Images switch in Browsing settings",
        groups: ["settings", "browsing"]
    )

    let AD_BLOCKER_SWITCH = Selector.switchById(
        IDs.adBlockerSwitch,
        description: "Ad Blocker switch in Browsing settings",
        groups: ["settings", "browsing"]
    )

    let NO_IMAGE_MODE_STATUS_SWITCH = Selector.anyId(
        IDs.noImageModeStatus,
        description: "No Image Mode Status switch",
        groups: ["settings"]
    )

    let TRANSLATION_CELL_TITLE = Selector.tableCellById(
        IDs.translationCellTitle,
        description: "Translation settings cell",
        groups: ["settings", "translation"]
    )

    let SUMMARIZE_CELL = Selector.tableCellById(
        IDs.summarizeCell,
        description: "Page Summaries settings cell",
        groups: ["settings", "summarizer"]
    )

    let QUICK_ANSWERS_CELL = Selector.tableCellById(
        IDs.quickAnswersCell,
        description: "Quick Answers settings cell",
        groups: ["settings", "quick_answers"]
    )

    func quickAnswersCellStatus(_ status: String) -> Selector {
        Selector.staticTextByExactLabel(
            status,
            in: QUICK_ANSWERS_CELL,
            description: "'\(status)' status on the right of the Quick Answers settings cell",
            groups: ["settings", "quick_answers"]
        )
    }

    private let SEND_TECHNICAL_DATA_CELL = Selector.tableCellById(
        IDs.sendTechnicalData,
        description: "Send Technical and Interaction Data settings cell",
        groups: ["settings", "send data"]
    )

    private let SEND_CRASH_REPORTS_CELL = Selector.tableCellById(
        IDs.sendCrashReports,
        description: "Automatically Send Crash Reports settings cell",
        groups: ["settings", "send data"]
    )

    var SEND_TECHNICAL_DATA_SWITCH: Selector {
        Selector.element(.switch,
                         in: SEND_TECHNICAL_DATA_CELL,
                         value: IDs.sendTechnicalData,
                         description: "Switch in the Send Technical and Interaction Data settings cell",
                         groups: ["settings", "send data"])
    }

    var SEND_CRASH_REPORTS_SWITCH: Selector {
        Selector.element(.switch,
                         in: SEND_CRASH_REPORTS_CELL,
                         value: IDs.sendCrashReports,
                         description: "Switch in the Automatically Send Crash Reports settings cell",
                         groups: ["settings", "send data"])
    }

    let GENERAL_SECTION_HEADER = Selector.staticTextInTablesByLabel(
        IDs.generalSectionHeader,
        description: "General section header in Settings",
        groups: ["settings"]
    )

    func ALL_CELLS() -> [Selector] {
        let s = AccessibilityIdentifiers.Settings.self
        return [
            Selector.tableCellById(s.DefaultBrowser.defaultBrowser,
                                   description: "Default Browser setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.ConnectSetting.title,
                                   description: "Connect setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.Search.title,
                                   description: "Search setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.NewTab.title,
                                   description: "New Tab setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.Homepage.homeSettings,
                                   description: "Homepage setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.Browsing.title,
                                   description: "Browsing setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.Theme.title,
                                   description: "Theme setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.AppIconSelection.settingsRowTitle,
                                   description: "App Icon row",
                                   groups: ["settings"]),
            Selector.tableCellById(s.Siri.title,
                                   description: "Siri setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.AutofillsPasswords.title,
                                   description: "Autofills/Passwords setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.ClearData.title,
                                   description: "Clear Data setting",
                                   groups: ["settings"]),
            Selector.switchByIdOrLabel(s.ClosePrivateTabs.title,
                                       description: "Close Private Tabs switch",
                                       groups: ["settings"]),
            Selector.tableCellById(s.ContentBlocker.title,
                                   description: "Content Blocker setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.Notifications.title,
                                   description: "Notifications setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.PrivacyPolicy.title,
                                   description: "Privacy Policy setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.SendFeedback.title,
                                   description: "Send Feedback setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.ShowIntroduction.title,
                                   description: "Show Introduction setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.SendData.sendTechnicalDataTitle,
                                   description: "Send Technical Data setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.SendData.sendDailyUsagePingTitle,
                                   description: "Send Daily Usage Ping setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.SendData.sendCrashReportsTitle,
                                   description: "Send Crash Reports setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.SendData.studiesTitle,
                                   description: "Studies setting",
                                   groups: ["settings"]),
            Selector.tableCellById(s.Version.title,
                                   description: "Version cell",
                                   groups: ["settings"]),
            Selector.tableCellById(s.Help.title,
                                   description: "Help cell",
                                   groups: ["settings"]),
            Selector.tableCellById(s.RateOnAppStore.title,
                                   description: "Rate App Store cell",
                                   groups: ["settings"]),
            Selector.tableCellById(s.Licenses.title,
                                   description: "Licenses cell",
                                   groups: ["settings"]),
            Selector.tableCellById(s.YourRights.title,
                                   description: "Your Rights cell",
                                   groups: ["settings"])
        ]
    }

    var all: [Selector] {
        [SETTINGS_TABLE, MAIN_SETTINGS_TABLE, DONE_BUTTON, SETTINGS_TITLE, AUTOFILLS_PASSWORDS_CELL, CLEAR_DATA_CELL,
         CLOSE_PRIVATE_TABS_SWITCH, CONTENT_BLOCKER_CELL, NOTIFICATIONS_CELL,
         PRIVACY_POLICY_CELL, LOGINS_CELL, CREDIT_CARDS_CELL, ADDRESS_CELL,
         CLEAR_PRIVATE_DATA_CELL, WEBSITE_DATA_CELL, ALERT_OK_BUTTON, NEW_TAB_CELL, TITLE, TABLE, BROWSING_LINKS_SECTION,
         NAVIGATIONBAR, CONNECT_SETTING, BLOCK_POPUPS_SWITCH, TOOLBAR_CELL, BOTTOM_TOOLBAR_BUTTON, TOP_TOOLBAR_BUTTON,
         HOMEPAGE_CELL, NAVIGATION_TOOLBAR_HOME_BUTTON, NAVIGATION_TOOLBAR_NEW_TAB_BUTTON, DEFAULT_BROWSER_CELL,
         SEARCH_CELL, BROWSING_CELL_TITLE, BLOCK_IMAGES_SWITCH_TITLE, AD_BLOCKER_SWITCH, NO_IMAGE_MODE_STATUS_SWITCH,
         TRANSLATION_CELL_TITLE, SUMMARIZE_CELL, QUICK_ANSWERS_CELL, GENERAL_SECTION_HEADER, APPEARANCE_NAVIGATION_BAR,
         DARK_MODE_TOGGLE, SEND_TECHNICAL_DATA_SWITCH, SEND_CRASH_REPORTS_SWITCH]
    }
}
