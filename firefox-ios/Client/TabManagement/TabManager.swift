// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import WebKit
import TabDataStore

enum TabManagerConstants {
    static let tabScreenshotNamespace = "TabManagerScreenshots"
}

enum TabsDeletionPeriod: String {
    case oneDay, oneWeek, oneMonth
}

// MARK: - TabManager protocol
@MainActor
protocol TabManager: AnyObject {
    var tabGroupManager: (any TabGroupManaging)? { get }
    nonisolated var windowUUID: WindowUUID { get }
    var isRestoringTabs: Bool { get }
    var tabRestoreHasFinished: Bool { get }
    var recentlyAccessedNormalTabs: [Tab] { get }

    var selectedTab: Tab? { get }

    var tabs: [Tab] { get }
    var normalTabs: [Tab] { get }
    var privateTabs: [Tab] { get }

    subscript(webView: WKWebView) -> Tab? { get }

    // MARK: - Tab Groups
    /// The group this window shows, or nil for All Tabs. It follows the selected normal tab.
    var selectedTabGroupID: TabGroupID? { get }
    /// The groups this window lists: the groups of its normal tabs, and the selected group.
    /// With multi-window Tab Groups, also the groups other open windows hold.
    var tabGroups: [TabGroup] { get }
    /// With multi-window Tab Groups, the groups other open windows hold. Only the window holding a group can show it.
    var tabGroupsHeldByOtherWindows: [HostedTabGroup] { get }
    /// The normal tabs of the selected group, or the ungrouped normal tabs for All Tabs.
    var tabsInSelectedTabGroup: [Tab] { get }
    /// The tabs browsed alongside the selected tab: the private tabs, or the normal tabs of its group.
    var tabsInCurrentGroup: [Tab] { get }
    /// The number of normal tabs shown in All Tabs.
    var ungroupedTabCount: Int { get }
    /// The groups other open windows hold, with the window holding each.
    func tabGroupsInOtherWindows() -> [HostedTabGroup]
    /// The other open window holding the group, always nil without multi-window Tab Groups.
    func otherWindowHolding(_ groupID: TabGroupID) -> WindowUUID?
    /// The group of a normal tab, or nil when the tab is private or its group is not in the loaded catalog.
    func tabGroupID(of tab: Tab) -> TabGroupID?
    /// The group of one of this window's normal tabs.
    func tabGroupID(for tabID: TabUUID) -> TabGroupID?
    /// Whether tabs can move to the group, which is always true for All Tabs.
    func canMoveTabs(toGroup groupID: TabGroupID?) -> Bool
    /// The group a new normal tab joins: the group of `parent`, else of the selected normal tab, else the selected group.
    func groupIDForNewTab(after parent: Tab?) -> TabGroupID?
    /// Closes this window's tabs in the group, then removes the group.
    func deleteTabGroup(_ groupID: TabGroupID) throws
    /// Moves this window's tabs in the group to All Tabs, then removes the group.
    func ungroupTabGroup(_ groupID: TabGroupID) throws
    /// Shows the group, or All Tabs when nil. With `selectingTab`, also selects the tab last used there, or a new one.
    func selectTabGroup(_ groupID: TabGroupID?, selectingTab: Bool)
    /// Creates a group with the given normal tabs and shows it. Returns nil when the name is blank.
    @discardableResult
    func createTabGroup(name: String, icon: TabGroupIcon, color: CodableColor, tabIDs: [TabUUID]) -> TabGroupID?
    func updateTabGroup(_ groupID: TabGroupID, name: String, icon: TabGroupIcon, color: CodableColor)
    /// Moves normal tabs to the group, or to All Tabs when nil. The selected tab takes its new group along.
    func moveTabs(_ tabIDs: [TabUUID], toGroup groupID: TabGroupID?)

    // MARK: - Add/Remove Delegate
    func addDelegate(_ delegate: TabManagerDelegate)
    func setNavigationDelegate(_ delegate: WKNavigationDelegate)
    func removeDelegate(_ delegate: TabManagerDelegate, completion: (() -> Void)?)

    // MARK: - Select Tab
    /// Selects the given tab as the active tab.
    ///
    /// - Parameters:
    ///   - tab: The tab to select.
    ///   - previous: The tab to treat as the previously selected tab..
    ///   - immediatePreservation: When `true`, tab state is persisted synchronously instead of being deferred.
    ///   - updateLastExecutedTime: Whether this selection counts as using the tab.
    func selectTab(_ tab: Tab?, previous: Tab?, immediatePreservation: Bool, updateLastExecutedTime: Bool)

    // MARK: - Add Tab

    /// Add tabs for a list of URLs
    /// - Parameters:
    ///   - urls: The list of URL to create tabs with
    ///   - zombie: Whether the webviews should be created right away or not,
    ///   only set to false if you need to select the tab right away
    ///   - shouldSelectTab: Whether the last tab from the urls added should be selected or not
    ///   - isPrivate: Whether the tabs should be created in private mode or not
    func addTabsForURLs(_ urls: [URL], zombie: Bool, shouldSelectTab: Bool, isPrivate: Bool)

    /// Add a tab in the tabs array
    /// - Parameters:
    ///   - request: The request created
    ///   - afterTab: Place the new tab after this tab, can be nil to create the tab at the end of the tabs array
    ///   - zombie: Whether the webview should be created right away or not,
    ///   only set to false if you need to select the tab right away
    ///   - isPrivate: whether the tabs should be created in private mode or not
    ///   - groupID: The group identifier, or nil for an ungrouped tab
    /// - Returns: The newly created tab
    @discardableResult
    func addTab(_ request: URLRequest?,
                afterTab: Tab?,
                zombie: Bool,
                isPrivate: Bool,
                groupID: TabGroupID?) -> Tab

    // MARK: - Remove tab

    /// Remove tab option using tabUUID. With Tab Groups, a closed selected tab is replaced from its group.
    /// - Parameter tabUUID: UUID from the tab
    func removeTab(_ tabUUID: TabUUID)

    /// Remove all tabs indicating if is on private mode or not
    /// - Parameter isPrivateMode: Is private mode enabled or not
    func removeAllTabs(isPrivateMode: Bool)

    /// Removes all tabs matching the urls, used when other clients request to close tabs on this device.
    func removeTabs(by urls: [URL])
    func removeTabs(_ tabs: [Tab])

    /// Remove normal tabs older than a certain period of time
    func removeNormalTabsOlderThan(period: TabsDeletionPeriod, currentDate: Date)

    // MARK: Get Tab
    func getTabForUUID(uuid: TabUUID) -> Tab?
    func getTabForURL(_ url: URL) -> Tab?

    // MARK: - Window merging

    /// Persists the live session state (back/forward history) of every tab in this window and
    /// returns the serialized tab data, used when merging this window's tabs into another window.
    /// Private tabs are included only when the user's "close private tabs" setting is disabled,
    /// matching the behaviour applied when the window would otherwise be closed.
    /// - Returns: the tab data for every tab that should move to the destination window.
    func tabDataForWindowMerge() -> [TabData]

    /// Appends tabs from other windows' merged data into this window. The tabs are created as
    /// zombies (no webview until selected) and keep their original UUIDs, so their history is
    /// restored from the tab session store on selection. Tabs whose UUID already exists are skipped.
    /// - Parameter tabDataList: the tab data collected from the other windows being merged.
    func addTabs(fromWindowMergeData tabDataList: [TabData])

    /// The groups of this window's tabs, to move with them into another window.
    func tabGroupDataForWindowMerge() -> [TabGroupData]

    /// Adds the groups of tabs moved here from another window. Call it before adding the tabs.
    func addTabGroups(fromWindowMergeData tabGroupData: [TabGroupData])

    /// Empties this window's tab list after its tabs were copied into another window by
    /// `tabDataForWindowMerge()`. The tabs' session data and screenshots are deliberately left on
    /// disk because the destination window's tabs now reference them by the same UUIDs. Called
    /// before the merged-away window is closed so that a save triggered on the way down writes an
    /// empty tab list rather than resurrecting tabs that have already moved.
    @MainActor
    func discardTabsMovedToAnotherWindow()

    // MARK: Other Tab Actions
    func clearAllTabsHistory()
    func reorderTabs(isPrivate privateMode: Bool, fromIndex visibleFromIndex: Int, toIndex visibleToIndex: Int)
    func reorderTabs(_ orderedTabIDs: [TabUUID])
    /// Persists the current tab state to disk.
    ///
    /// Should only be called after tab restore has finished. When `immediate` is `true`,
    /// the save is forced synchronously — use this for time-sensitive cases such as
    /// backgrounding the app or switching to another app. When `false`, the save may
    /// be deferred, suitable for llower-priority updates such as opening, closing,
    /// or switching between tabs during normal browsing.
    ///
    /// - Parameter immediate: Whether the tab data should be saved immediately (`true`)
    ///   or can be deferred (`false`).
    func preserveTabs(immediate: Bool)

    /// Commits the pending changes to the persistent store.
    func commitChanges()

    func notifyCurrentTabDidFinishLoading()

    func restoreTabs()

    /// Starts with a fresh tab instead of restoring, and overwrites the saved tabs so they aren't restored later.
    func skipTabRestore()

    func expireLoginAlerts()

    func addPopupForParentTab(profile: Profile, parentTab: Tab, configuration: WKWebViewConfiguration) -> Tab
    func tabDidSetScreenshot(_ tab: Tab)
    func offloadBackgroundWebViews() async

    /// Stops in-flight loads and discards every webview, the selected tab's included, ahead of
    /// a `proxyConfigurations` change (e.g. on VPN toggle). Webviews hold the pre-change
    /// connection pool, so they have to bee closed and have inflight requests cancelled
    /// for the new proxy to take effect.
    func tearDownWebViewsForProxyChange() async

    /// Rebuilds the selected tab's webview against a fresh `WKWebViewConfiguration` once the new
    /// proxy stack is in place, restoring the session saved during teardown so the tab keeps its
    /// back/forward list across the change.
    func restoreSelectedTabForProxyChange()

    /// ADR 0008: load `tab`'s screenshot from disk if it isn't already in memory. Intended for
    /// just-in-time loading driven by the tab tray's prefetch data source. No-op if the tab
    /// already has a screenshot.
    func restoreScreenshot(for tab: Tab)
}

extension TabManager {
    func selectTab(_ tab: Tab?,
                   previous: Tab? = nil,
                   immediatePreservation: Bool = false,
                   updateLastExecutedTime: Bool = true) {
        selectTab(tab,
                  previous: previous,
                  immediatePreservation: immediatePreservation,
                  updateLastExecutedTime: updateLastExecutedTime)
    }

    func preserveTabs(immediate: Bool = false) {
        preserveTabs(immediate: immediate)
    }

    /// Adds a tab to the group a new tab joins, see `groupIDForNewTab(after:)`.
    @discardableResult
    func addTab(_ request: URLRequest? = nil,
                afterTab: Tab? = nil,
                zombie: Bool = false,
                isPrivate: Bool = false
    ) -> Tab {
        addTab(request,
               afterTab: afterTab,
               zombie: zombie,
               isPrivate: isPrivate,
               groupID: isPrivate ? nil : groupIDForNewTab(after: afterTab))
    }

    @discardableResult
    func addTab(_ request: URLRequest? = nil,
                afterTab: Tab? = nil,
                zombie: Bool = false,
                isPrivate: Bool = false,
                groupID: TabGroupID?
    ) -> Tab {
        addTab(request,
               afterTab: afterTab,
               zombie: zombie,
               isPrivate: isPrivate,
               groupID: groupID)
    }

    func addTabsForURLs(_ urls: [URL], zombie: Bool, shouldSelectTab: Bool = true, isPrivate: Bool = false) {
        addTabsForURLs(urls, zombie: zombie, shouldSelectTab: shouldSelectTab, isPrivate: isPrivate)
    }

    @discardableResult
    func createTabGroup(name: String,
                        icon: TabGroupIcon = TabGroup.defaultIcon,
                        color: CodableColor = TabGroup.defaultColor,
                        tabIDs: [TabUUID] = []) -> TabGroupID? {
        createTabGroup(name: name, icon: icon, color: color, tabIDs: tabIDs)
    }
}
