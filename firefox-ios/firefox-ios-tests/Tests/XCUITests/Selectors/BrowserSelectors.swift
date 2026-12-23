// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import XCTest

protocol BrowserSelectorsSet {
    var ADDRESS_BAR: Selector { get }
    var SEARCH_ENGINE_LOGO: Selector { get }
    var DOWNLOADS_TOAST_BUTTON: Selector { get }
    var BACK_BUTTON: Selector { get }
    var MENU_BUTTON: Selector { get }
    var STATIC_TEXT_MOZILLA: Selector { get }
    var STATIC_TEXT_EXAMPLE_DOMAIN: Selector { get }
    var CLEAR_TEXT_BUTTON: Selector { get }
    var CANCEL_BUTTON_URL_BAR: Selector { get }
    var PRIVATE_BROWSING: Selector { get }
    var CANCEL_BUTTON: Selector { get }
    var LINK_RESERVED_TLD_NAMES: Selector { get }
    var BOOK_OF_MOZILLA_TEXT: Selector { get }
    var BOOK_OF_MOZILLA_VERSE_TEXT: Selector { get }
    var COOKIE_STATUS_LOGGED_IN: Selector { get }
    var COOKIE_STATUS_LOGGED_OUT: Selector { get }
    var ADDRESSTOOLBAR_LOCKICON: Selector { get }
    var ADDRESSTOOLBAR_LOCKICON_OFF: Selector { get }
    var TOPTABS_COLLECTIONVIEW: Selector { get }
    var MICROSURVEY_CLOSE_BUTTON: Selector { get }
    var BOOK_OF_MOZILLA_TEXT_IN_TABLE: Selector { get }
    var SAVE_BUTTON: Selector { get }
    var CLIPBOARD_TOAST: Selector { get }
    var BOOKMARK_SAVED_TOAST: Selector { get }
    var PRIVATE_MODE_HOMEPAGE_TITLE: Selector { get }
    var PRIVATE_MODE_HOMEPAGE_BODY: Selector { get }
    var PRIVATE_MODE_HOMEPAGE_LINK: Selector { get }
    /// Copy the private homepage card is expected to show, pinned in English because the test plans
    /// fix the language to en-US. Sourcing it from the app's own strings would compare it to itself.
    var PRIVATE_MODE_HOMEPAGE_TITLE_TEXT_EN: String { get }
    var PRIVATE_MODE_HOMEPAGE_BODY_TEXT_EN: String { get }
    var SEARCH_SETTINGS_BUTTON: Selector { get }
    var SPONSORED_LABEL: Selector { get }
    var FIREFOX_SUGGEST_HEADER: Selector { get }
    var KEYBOARD_GO_BUTTON: Selector { get }
    var ADDRESS_BAR_EDIT_MENU_PASTE: Selector { get }
    var OPEN_DESIGNATED_URL_BUTTON: Selector { get }
    var ADDRESS_BAR_CONTEXT_MENU: Selector { get }
    var CONTEXT_MENU_PASTE_AND_GO: Selector { get }
    var CONTEXT_MENU_PASTE: Selector { get }
    var CONTEXT_MENU_COPY_ADDRESS: Selector { get }
    var VPN_ONBOARDING_CLOSE_BUTTON: Selector { get }
    var TEXT_SELECTION_MENU_SELECT_ALL: Selector { get }
    var TEXT_SELECTION_MENU_COPY: Selector { get }
    var TEXT_SELECTION_MENU_SHARE: Selector { get }
    var TEXT_SELECTION_MENU_MORE: Selector { get }
    var TEXT_SELECTION_MENU_SEARCH_WITH_FIREFOX: Selector { get }
    var TEXT_SELECTION_MENU_FIND_IN_PAGE: Selector { get }
    var ADDRESS_BAR_LEADING_SKELETON: Selector { get }
    var ADDRESS_BAR_TRAILING_SKELETON: Selector { get }
    var WEB_VIEW: Selector { get }
    var WEB_VIEW_IMAGE: Selector { get }
    var PROGRESS_INDICATOR: Selector { get }
    func linkElement(named name: String) -> Selector
    func linkPreview(named preview: String) -> Selector
    func webPageElement(with text: String) -> Selector
    func webPageTextContaining(_ text: String) -> Selector
    func suggestionRow(titled title: String) -> Selector
    func suggestResultTitle(beginningWith prefix: String) -> Selector
    func suggestResultRow(titleBeginningWith prefix: String) -> Selector
    func webViewText(_ text: String) -> Selector
    func webViewElement(_ type: XCUIElement.ElementType, labeled label: String) -> Selector
    var all: [Selector] { get }
}

struct BrowserSelectors: BrowserSelectorsSet {
    private enum IDs {
        static let addressBar = AccessibilityIdentifiers.Browser.AddressToolbar.searchTextField
        static let searchEngineLogo = AccessibilityIdentifiers.Browser.AddressToolbar.searchEngine
        static let backButton = AccessibilityIdentifiers.Toolbar.backButton
        static let menuButton = "Menu"
        static let clearTextLabel = "Clear text"
        static let downloadLabel = "Downloads"
        static let cancelButtonUrlBar = AccessibilityIdentifiers.Browser.UrlBar.cancelButton
        static let privateBrowsingLabel = "Private Browsing"
        static let cancelButton = "Cancel"
        static let reservedTLDNames = "Reserved Top Level DNS Names"
        static let AddressToolbar_LockIcon = AccessibilityIdentifiers.Browser.AddressToolbar.lockIcon
        static let AddressToolbar_LockIcon_Off = AccessibilityIdentifiers.Browser.AddressToolbar.lockIconOff
        static let topTabsCollectionView = AccessibilityIdentifiers.Browser.TopTabs.collectionView
        static let microsurveyCloseButton = AccessibilityIdentifiers.Microsurvey.Prompt.closeButton
        static let saveButton = "Save"
        static let clipboardToast = "Fennec pasted from CoreSimulatorBridge"
        static let bookmarkSavedToast = "Saved in"
        static let privateModeHomepageTitle = AccessibilityIdentifiers.PrivateMode.Homepage.title
        static let privateModeHomepageBody = AccessibilityIdentifiers.PrivateMode.Homepage.body
        static let privateModeHomepageLink = AccessibilityIdentifiers.PrivateMode.Homepage.link
        static let privateModeHomepageTitleTextEN = "Leave no traces on this device"
        // The app name stays interpolated, as it is the build channel rather than the copy that sets it
        static let privateModeHomepageBodyTextEN = "\(AppName.shortName.rawValue) deletes your cookies, "
            + "history, and site data when you close all your private tabs."
        static let bookOfMozilla = "The Book of Mozilla"
        static let bookOfMozillaVerseText = "And the beast shall come forth"
        static let cookieStatusLoggedIn = "LOGGED_IN"
        static let cookieStatusLoggedOut = "LOGGED_OUT"
        static let searchSettingsButton = "Search Settings"
        static let sponsoredLabel = "Sponsored"
        static let firefoxSuggestHeader = "Firefox Suggest"
        static let keyboardGoButton = "Go"
        // In-page button of the test-window-open-on-tap fixture
        static let openDesignatedURLButton = "Open designated URL"
        static let contextMenuPasteAndGo = AccessibilityIdentifiers.Photon.pasteAndGoAction
        static let contextMenuPaste = AccessibilityIdentifiers.Photon.pasteAction
        static let contextMenuCopyAddress = AccessibilityIdentifiers.Photon.copyAddressAction
    }

    let ADDRESS_BAR = Selector.textFieldId(
        IDs.addressBar,
        description: "Browser address bar",
        groups: ["browser"]
    )

    let SEARCH_ENGINE_LOGO = Selector.imageId(
        IDs.searchEngineLogo,
        description: "Search engine logo in the address toolbar",
        groups: ["browser"]
    )

    let DOWNLOADS_TOAST_BUTTON = Selector.buttonByLabel(
        IDs.downloadLabel,
        description: "Button in the toast/notification to go to downloads list",
        groups: ["browser", "downloads"]
    )

    let BACK_BUTTON = Selector.buttonId(
        IDs.backButton,
        description: "Back button",
        groups: ["browser"]
    )

    let MENU_BUTTON = Selector.buttonByLabel(
        IDs.menuButton,
        description: "Browser menu button",
        groups: ["browser"]
    )

    let STATIC_TEXT_MOZILLA = Selector.staticTextLabelContains(
        "Mozilla",
        description: "Any static text containing 'Mozilla'",
        groups: ["browser"]
    )

    let STATIC_TEXT_EXAMPLE_DOMAIN = Selector.staticTextByExactLabel(
        TestLabels.exampleDomain,
        description: "Static text 'Example Domain'",
        groups: ["browser"]
    )

    let CLEAR_TEXT_BUTTON = Selector.buttonByLabel(
        IDs.clearTextLabel,
        description: "Clear text button in URL bar",
        groups: ["browser"]
    )

    let CANCEL_BUTTON_URL_BAR = Selector.buttonId(
        IDs.cancelButtonUrlBar,
        description: "Cancel Button in the Url Bar",
        groups: ["browser"]
    )

    let PRIVATE_BROWSING = Selector.staticTextId(
        IDs.privateBrowsingLabel,
        description: "Private Browsing Label",
        groups: ["browser"]
    )

    let CANCEL_BUTTON = Selector.buttonId(
        IDs.cancelButton,
        description: "Cancel Button",
        groups: ["browser"]
    )

    let LINK_RESERVED_TLD_NAMES = Selector.linkById(
        IDs.reservedTLDNames,
        description: "Link to RFC 2606 (Reserved Top Level DNS Names) on the example domains test page",
        groups: ["browser", "webview"]
    )

    let BOOK_OF_MOZILLA_TEXT = Selector.staticTextByExactLabel(
        IDs.bookOfMozilla,
        description: "StaticText 'The Book of Mozilla' within table",
        groups: ["browser", "visualCheck"]
    )

    // The "The Book of Mozilla" heading sits below the fold, and the accessibility tree only exposes
    // the visible part of a web page, so the opening verse is what identifies this page on screen.
    let BOOK_OF_MOZILLA_VERSE_TEXT = Selector.staticTextLabelContains(
        IDs.bookOfMozillaVerseText,
        description: "Opening verse of the Mozilla book test page",
        groups: ["browser", "webview"]
    )

    let COOKIE_STATUS_LOGGED_IN = Selector.staticTextLabelContains(
        IDs.cookieStatusLoggedIn,
        description: "Logged in status on the cookie test page",
        groups: ["browser", "webview"]
    )

    let COOKIE_STATUS_LOGGED_OUT = Selector.staticTextLabelContains(
        IDs.cookieStatusLoggedOut,
        description: "Logged out status on the cookie test page",
        groups: ["browser", "webview"]
    )

    let ADDRESSTOOLBAR_LOCKICON = Selector.buttonId(
        IDs.AddressToolbar_LockIcon,
        description: "Lock Icon on the Address toolbar",
        groups: ["browser"]
    )

    let ADDRESSTOOLBAR_LOCKICON_OFF = Selector.buttonId(
        IDs.AddressToolbar_LockIcon_Off,
        description: "Lock Icon OFF on the Address toolbar",
        groups: ["browser"]
    )

    let TOPTABS_COLLECTIONVIEW = Selector.collectionViewIdOrLabel(
        IDs.topTabsCollectionView,
        description: "Collection View of Top tabs",
        groups: ["browser"]
    )

    let MICROSURVEY_CLOSE_BUTTON = Selector.buttonId(
        IDs.microsurveyCloseButton,
        description: "Microsurvey close button",
        groups: ["browser", "microsurvey"]
    )

    let BOOK_OF_MOZILLA_TEXT_IN_TABLE = Selector.staticTextInTablesByLabel(
        "The Book of Mozilla",
        description: "StaticText 'The Book of Mozilla' within table",
        groups: ["browser", "visualCheck"]
    )

    let SAVE_BUTTON = Selector.buttonByLabel(
        IDs.saveButton,
        description: "Save button for bookmarks and general actions",
        groups: ["browser", "bookmarks"]
    )

    let CLIPBOARD_TOAST = Selector.staticTextByLabel(
        IDs.clipboardToast,
        description: "Clipboard paste notification toast from simulator",
        groups: ["browser", "system"]
    )

    let BOOKMARK_SAVED_TOAST = Selector.staticTextLabelContains(
        IDs.bookmarkSavedToast,
        description: "Toast notification shown after a page is saved as a bookmark",
        groups: ["browser", "bookmarks"]
    )

    let PRIVATE_MODE_HOMEPAGE_LINK = Selector.anyElementById(
        IDs.privateModeHomepageLink,
        description: "\"Who might be able to see my activity?\" link on the private homepage",
        groups: ["browser", "private_browsing"]
    )

    let PRIVATE_MODE_HOMEPAGE_TITLE = Selector.staticTextId(
        IDs.privateModeHomepageTitle,
        description: "Private mode homepage title message",
        groups: ["browser", "private-mode"]
    )

    let PRIVATE_MODE_HOMEPAGE_BODY = Selector.staticTextId(
        IDs.privateModeHomepageBody,
        description: "Private mode homepage body message",
        groups: ["browser", "private-mode"]
    )

    let PRIVATE_MODE_HOMEPAGE_TITLE_TEXT_EN = IDs.privateModeHomepageTitleTextEN

    let PRIVATE_MODE_HOMEPAGE_BODY_TEXT_EN = IDs.privateModeHomepageBodyTextEN

    let SEARCH_SETTINGS_BUTTON = Selector.buttonByLabel(
        IDs.searchSettingsButton,
        description: "'Search Settings' button in the search suggestions scroll view",
        groups: ["browser", "search"]
    )

    let SPONSORED_LABEL = Selector.staticTextId(
        IDs.sponsoredLabel,
        description: "'Sponsored' label on a sponsored search suggestion",
        groups: ["browser", "search"]
    )

    let FIREFOX_SUGGEST_HEADER = Selector.tableOtherById(
        IDs.firefoxSuggestHeader,
        description: "'Firefox Suggest' section header in the address bar suggestions",
        groups: ["browser", "search"]
    )

    let KEYBOARD_GO_BUTTON = Selector.buttonByLabel(
        IDs.keyboardGoButton,
        description: "'Go' return key on the keyboard while editing the address bar",
        groups: ["browser", "keyboard"]
    )

    let OPEN_DESIGNATED_URL_BUTTON = Selector.buttonByLabel(
        IDs.openDesignatedURLButton,
        description: "In-page button that opens the designated URL in a new tab",
        groups: ["browser", "webview"]
    )

    let ADDRESS_BAR_EDIT_MENU_PASTE = Selector.menuItemOrButtonByLabel(
        "Paste",
        description: "Paste button in the address bar edit callout",
        groups: ["browser"]
    )

    // MARK: - Address bar long press menu

    // The UIMenu has no identifier of its own, so it counts as open once any of its options is shown.
    let ADDRESS_BAR_CONTEXT_MENU = Selector(
        strategy: .predicate(NSPredicate(
            format: "elementType == %d AND identifier IN %@",
            XCUIElement.ElementType.button.rawValue,
            [IDs.contextMenuPasteAndGo, IDs.contextMenuPaste, IDs.contextMenuCopyAddress]
        )),
        value: IDs.contextMenuPaste,
        description: "Context menu presented by long pressing the address bar",
        groups: ["browser", "addressBarContextMenu"]
    )

    let CONTEXT_MENU_PASTE_AND_GO = Selector.cellButtonById(
        IDs.contextMenuPasteAndGo,
        description: "'Paste & Go' option in the address bar long press menu",
        groups: ["browser", "addressBarContextMenu"]
    )

    let CONTEXT_MENU_PASTE = Selector.cellButtonById(
        IDs.contextMenuPaste,
        description: "'Paste' option in the address bar long press menu",
        groups: ["browser", "addressBarContextMenu"]
    )

    let CONTEXT_MENU_COPY_ADDRESS = Selector.cellButtonById(
        IDs.contextMenuCopyAddress,
        description: "'Copy Address' option in the address bar long press menu",
        groups: ["browser", "addressBarContextMenu"]
    )

    let VPN_ONBOARDING_CLOSE_BUTTON = Selector.buttonId(
        AccessibilityIdentifiers.VPNOnboardingSheet.closeButton,
        description: "Close button on the VPN onboarding sheet",
        groups: ["browser", "vpn"]
    )

    let TEXT_SELECTION_MENU_SELECT_ALL = Selector.menuItemOrButtonByLabel(
        "Select All",
        description: "'Select All' option in the text selection menu",
        groups: ["browser", "textSelectionMenu"]
    )

    let TEXT_SELECTION_MENU_COPY = Selector.menuItemOrButtonByLabel(
        "Copy",
        description: "'Copy' option in the text selection menu",
        groups: ["browser", "textSelectionMenu"]
    )

    let TEXT_SELECTION_MENU_SHARE = Selector.menuItemOrButtonByLabel(
        "Share…",
        description: "'Share…' option in the web page text selection menu",
        groups: ["browser", "textSelectionMenu"]
    )

    // iOS 15 pages the menu with a menu item; later versions use a "Forward" arrow button, named "Next Page" on iOS 27.
    // The toolbar's Forward button shares that label, so it is excluded by identifier.
    let TEXT_SELECTION_MENU_MORE = Selector.buttonByLabelOrMenuItemId(
        ["Forward", "Next Page"],
        excludingButtonId: AccessibilityIdentifiers.Toolbar.forwardButton,
        menuItemId: "show.next.items.menu.button",
        description: "Arrow showing the next page of the web page text selection menu",
        groups: ["browser", "textSelectionMenu"]
    )

    let TEXT_SELECTION_MENU_SEARCH_WITH_FIREFOX = Selector.menuItemOrButtonByLabel(
        "Search with Firefox",
        description: "'Search with Firefox' option in the web page text selection menu",
        groups: ["browser", "textSelectionMenu"]
    )

    let TEXT_SELECTION_MENU_FIND_IN_PAGE = Selector.menuItemOrButtonByLabel(
        "Find in Page",
        description: "'Find in Page' option in the web page text selection menu",
        groups: ["browser", "textSelectionMenu"]
    )

    let ADDRESS_BAR_LEADING_SKELETON = Selector.anyElementById(
        AccessibilityIdentifiers.Browser.AddressToolbar.leadingSkeleton,
        description: "Previous tab's address bar peeking beside the bottom address bar",
        groups: ["browser", "swipingTabs"]
    )

    let ADDRESS_BAR_TRAILING_SKELETON = Selector.anyElementById(
        AccessibilityIdentifiers.Browser.AddressToolbar.trailingSkeleton,
        description: "Next tab's address bar peeking beside the bottom address bar",
        groups: ["browser", "swipingTabs"]
    )

    let WEB_VIEW = Selector.webView(
        description: "Web view showing the current page",
        groups: ["browser"]
    )

    var WEB_VIEW_IMAGE: Selector {
        Selector.element(
            .image,
            in: WEB_VIEW,
            value: "image",
            description: "Image in the web view",
            groups: ["browser", "webview"]
        )
    }

    let PROGRESS_INDICATOR = Selector.elementType(
        .progressIndicator,
        description: "Page load progress indicator",
        groups: ["browser"]
    )

    func linkElement(named name: String) -> Selector {
        Selector.linkById(
            name,
            description: "Web link named \(name)",
            groups: ["browser", "webview"]
        )
    }

    func linkPreview(named preview: String) -> Selector {
        Selector.staticTextByExactLabel(
            preview,
            description: "Long-press link preview label",
            groups: ["browser", "webview"]
        )
    }

    func webPageElement(with text: String) -> Selector {
        Selector.staticTextByExactLabel(
            text,
            description: "Web page text",
            groups: ["browser", "webview"]
        )
    }

    /// Matches by substring, as iOS 27 merges inline text such as "from" or "cloud" into the label of its paragraph.
    func webPageTextContaining(_ text: String) -> Selector {
        Selector.staticTextLabelContains(
            text,
            description: "Web page text containing '\(text)'",
            groups: ["browser", "webview"]
        )
    }

    /// Unlike `webPageElement(with:)`, only matches inside the web view, as iPad tab titles can repeat page text.
    func webViewText(_ text: String) -> Selector {
        Selector.staticTextByExactLabel(
            text,
            in: WEB_VIEW,
            description: "Text '\(text)' in the web view",
            groups: ["browser", "webview"]
        )
    }

    /// Matches an element of `type` inside the web view by its label, identifier or placeholder,
    /// as web form fields often have no label and are only named by their placeholder.
    func webViewElement(_ type: XCUIElement.ElementType, labeled label: String) -> Selector {
        Selector.element(
            type,
            in: WEB_VIEW,
            matching: NSPredicate(format: "label == %@ OR identifier == %@ OR placeholderValue == %@", label, label, label),
            value: label,
            description: "\(type) '\(label)' in the web view",
            groups: ["browser", "webview"]
        )
    }

    func suggestResultTitle(beginningWith prefix: String) -> Selector {
        Selector.staticTextLabelBeginsWith(
            prefix,
            description: "Firefox Suggest result title starting with '\(prefix)'",
            groups: ["browser", "search"]
        )
    }

    func suggestResultRow(titleBeginningWith prefix: String) -> Selector {
        Selector.cellContainingStaticText(
            beginningWith: prefix,
            in: Selector.elementType(.table, description: "Any table"),
            description: "Firefox Suggest row whose title starts with '\(prefix)'",
            groups: ["browser", "search"]
        )
    }

    func suggestionRow(titled title: String) -> Selector {
        Selector.staticTextInTablesByLabel(
            title,
            description: "Address bar suggestion row titled '\(title)'",
            groups: ["browser", "search"]
        )
    }

    var all: [Selector] { [ADDRESS_BAR, SEARCH_ENGINE_LOGO, DOWNLOADS_TOAST_BUTTON, BACK_BUTTON,
                           MENU_BUTTON, STATIC_TEXT_MOZILLA, STATIC_TEXT_EXAMPLE_DOMAIN,
                           CLEAR_TEXT_BUTTON, CANCEL_BUTTON_URL_BAR, PRIVATE_BROWSING, CANCEL_BUTTON,
                           LINK_RESERVED_TLD_NAMES, BOOK_OF_MOZILLA_TEXT, BOOK_OF_MOZILLA_VERSE_TEXT,
                           ADDRESSTOOLBAR_LOCKICON, ADDRESSTOOLBAR_LOCKICON_OFF,
                           TOPTABS_COLLECTIONVIEW, MICROSURVEY_CLOSE_BUTTON, BOOK_OF_MOZILLA_TEXT_IN_TABLE,
                           SAVE_BUTTON, CLIPBOARD_TOAST, PRIVATE_MODE_HOMEPAGE_TITLE,
                           PRIVATE_MODE_HOMEPAGE_BODY, PRIVATE_MODE_HOMEPAGE_LINK,
                           ADDRESS_BAR_EDIT_MENU_PASTE, SEARCH_SETTINGS_BUTTON, SPONSORED_LABEL, FIREFOX_SUGGEST_HEADER,
                           KEYBOARD_GO_BUTTON, OPEN_DESIGNATED_URL_BUTTON, ADDRESS_BAR_CONTEXT_MENU,
                           CONTEXT_MENU_PASTE_AND_GO, CONTEXT_MENU_PASTE,
                           CONTEXT_MENU_COPY_ADDRESS, VPN_ONBOARDING_CLOSE_BUTTON,
                           TEXT_SELECTION_MENU_SELECT_ALL, TEXT_SELECTION_MENU_COPY, TEXT_SELECTION_MENU_SHARE,
                           TEXT_SELECTION_MENU_MORE, TEXT_SELECTION_MENU_SEARCH_WITH_FIREFOX,
                           TEXT_SELECTION_MENU_FIND_IN_PAGE, ADDRESS_BAR_LEADING_SKELETON,
                           ADDRESS_BAR_TRAILING_SKELETON, WEB_VIEW, WEB_VIEW_IMAGE, PROGRESS_INDICATOR,
                           COOKIE_STATUS_LOGGED_IN, COOKIE_STATUS_LOGGED_OUT]
    }
}
