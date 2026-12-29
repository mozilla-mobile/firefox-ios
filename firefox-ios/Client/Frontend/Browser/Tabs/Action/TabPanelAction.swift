// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Redux
import Common

struct MoveTabData {
    let originIndex: Int
    let destinationIndex: Int
    let isPrivate: Bool
}

struct TabPanelViewAction: Action {
    let windowUUID: WindowUUID
    let actionType: ActionType
    let panelType: TabTrayPanelType?
    let isPrivateModeActive: Bool?
    let urlRequest: URLRequest?
    let tabUUID: TabUUID?
    let selectedTabIndex: Int?
    let moveTabData: MoveTabData?
    let toastType: ToastType?
    let shareSheetURL: URL?
    let deleteTabPeriod: TabsDeletionPeriod?

    init(panelType: TabTrayPanelType?,
         isPrivateModeActive: Bool? = nil,
         urlRequest: URLRequest? = nil,
         tabUUID: TabUUID? = nil,
         selectedTabIndex: Int? = nil,
         moveTabData: MoveTabData? = nil,
         toastType: ToastType? = nil,
         shareSheetURL: URL? = nil,
         deleteTabPeriod: TabsDeletionPeriod? = nil,
         windowUUID: WindowUUID,
         actionType: ActionType) {
        self.windowUUID = windowUUID
        self.actionType = actionType
        self.panelType = panelType
        self.isPrivateModeActive = isPrivateModeActive
        self.urlRequest = urlRequest
        self.tabUUID = tabUUID
        self.selectedTabIndex = selectedTabIndex
        self.moveTabData = moveTabData
        self.toastType = toastType
        self.shareSheetURL = shareSheetURL
        self.deleteTabPeriod = deleteTabPeriod
    }
}

enum TabPanelViewActionType: ActionType {
    case tabPanelDidLoad
    case tabPanelWillAppear
    case closeTab
    case closeAllTabs
    case cancelCloseAllTabs
    case confirmCloseAllTabs
    case deleteTabsOlderThan
    case moveTab
    case learnMorePrivateMode
    case selectTab
    case prefetchScreenshots
}

struct TabPanelMiddlewareAction: Action {
    let windowUUID: WindowUUID
    let actionType: ActionType
    let tabDisplayModel: TabDisplayModel?
    let toastType: ToastType??
    let scrollBehavior: TabScrollBehavior?

    init(tabDisplayModel: TabDisplayModel? = nil,
         toastType: ToastType? = nil,
         scrollBehavior: TabScrollBehavior? = nil,
         windowUUID: WindowUUID,
         actionType: ActionType) {
        self.windowUUID = windowUUID
        self.actionType = actionType
        self.tabDisplayModel = tabDisplayModel
        self.toastType = toastType
        self.scrollBehavior = scrollBehavior
    }
}

enum TabPanelMiddlewareActionType: ActionType {
    case didLoadTabPanel
    case willAppearTabPanel
    case didChangeTabPanel
    case refreshTabs
    case scrollToTab
}

struct ScreenshotAction: Action {
    let windowUUID: WindowUUID
    let actionType: ActionType
    let tab: Tab

    init(windowUUID: WindowUUID, tab: Tab, actionType: any ActionType) {
        self.windowUUID = windowUUID
        self.actionType = actionType
        self.tab = tab
    }
}

enum ScreenshotActionType: ActionType {
    case screenshotTaken
    case screenshotRestored
}

// MARK: Modernizing actions
enum TabPanelViewModernAction: ModernAction {
    case addNewTab(ofType: TabsDisplayViewPanelType)
}

/// Picking tabs in the tab tray's selection mode, kept in `TabsPanelState`.
enum TabSelectionAction: ModernAction, Equatable {
    case startSelection
    /// Selects or deselects one of the shown tabs.
    case toggleTab(TabUUID)
    /// Selects every shown tab, or deselects all of them when any is selected.
    case toggleAllTabs
    case endSelection
}

/// Tab group changes requested from the tab tray, applied to the window's tab manager by `TabManagerMiddleware`.
enum TabGroupsAction: ModernAction, Equatable {
    /// Shows the group, or All Tabs when nil.
    case selectTabGroup(TabGroupID?, source: TabGroupsTelemetry.SwitchSource)
    /// Creates a group with the tabs, or with a new tab opening `url` when there are none.
    case createTabGroup(name: String,
                        icon: TabGroupIcon,
                        color: CodableColor,
                        tabIDs: [TabUUID],
                        url: URL? = nil,
                        source: TabGroupsTelemetry.CreationSource)
    case updateTabGroup(TabGroupID, name: String, icon: TabGroupIcon, color: CodableColor)
    case moveTab(TabUUID, toGroup: TabGroupID?, source: TabGroupsTelemetry.MoveSource)
    /// Moves the tabs picked in selection mode, then shows the group they moved to.
    case moveSelectedTabs([TabUUID], toGroup: TabGroupID?)
    /// Opens a link in a new tab of the group, or of All Tabs when nil, and shows it.
    case openURLInTabGroup(URL, groupID: TabGroupID?)
    /// Closes the tabs, or only those last used before the given date.
    case closeTabs([TabUUID], lastUsedBefore: Date? = nil)
    case ungroupTabGroup(TabGroupID)
    case deleteTabGroup(TabGroupID)
}

// MARK: ModernAction Payload Types
