// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import TabDataStore
import Common
import Shared
import WebKit

import protocol Storage.DiskImageStore

final class TabManagerImplementation: NSObject,
                                      TabManager,
                                      FeatureFlaggable,
                                      TabRestorerDelegate {
    let tabGroupManager: (any TabGroupManaging)?
    private var isWindowClosed = false
    private var isOpeningTabGroup = false
    private var hasVersionedWindowMerge = false
    private var orderedTabSaveTask: Task<Void, Never>?
    private var tabGroupOpenTask: Task<WindowUUID, Error>?
    // Do not reintroduce tabs closed while an asynchronous restore is reading its saved snapshot.
    private var closedTabIDsDuringRestore = Set<TabUUID>()
    let windowUUID: WindowUUID

    var tabEventWindowResponseType: TabEventHandlerWindowResponseType { return .singleWindow(windowUUID) }
    var isRestoringTabs = false
    var notificationCenter: NotificationProtocol
    private(set) var tabs: [Tab] {
        didSet {
            // Invalidate cache on every mutation to keep it always updated.
            tabsInternalCache = nil
        }
    }

    private var tabsInternalCache: (normal: [Tab], private: [Tab])?

    var isDeeplinkOptimizationRefactorEnabled: Bool {
        return featureFlagsProvider.isEnabled(.deeplinkOptimizationRefactor)
    }

    var count: Int {
        return tabs.count
    }

    var selectedTab: Tab? {
        if !(0..<count ~= selectedIndex) {
            return nil
        }
        return tabs[selectedIndex]
    }

    var normalTabs: [Tab] { tabSplit().normal }
    var privateTabs: [Tab] { tabSplit().private }

    /// The non-persistent data store is shared across all windows so private tabs can share cookies.
    /// It must only be cleared once no window has any private tabs left open.
    private var hasNoPrivateTabsAcrossWindows: Bool {
        windowManager.allWindowTabManagers().allSatisfy { $0.privateTabs.isEmpty }
    }

    var recentlyAccessedNormalTabs: [Tab] {
        var eligibleTabs = normalTabs

        eligibleTabs = eligibleTabs.filter { tab in
            if tab.lastKnownUrl == nil {
                return false
            } else if let lastKnownUrl = tab.lastKnownUrl {
                if lastKnownUrl.absoluteString.hasPrefix("internal://") { return false }
                return true
            }
            return tab.isURLStartingPage
        }

        eligibleTabs = SponsoredContentFilterUtility().filterSponsoredTabs(from: eligibleTabs)

        // sort the tabs chronologically
        eligibleTabs = eligibleTabs.sorted { $0.lastExecutedTime > $1.lastExecutedTime }

        return eligibleTabs
    }

    private let logger: Logger
    nonisolated private let tabDataStore: TabDataStore
    private let tabSessionStore: TabSessionStore
    nonisolated private let imageStore: DiskImageStore?
    private let windowManager: WindowManager
    private let themeManager: ThemeManager
    private let windowIsNew: Bool
    /// Whether tab restore is skipped and the window starts with a single new tab, as UI tests do by default.
    private let shouldSkipSessionRestore: Bool
    private let profile: Profile
    private weak var navigationDelegate: WKNavigationDelegate?
    private var tabsTelemetry = TabsTelemetry()
    private var delegates = [WeakTabManagerDelegate]()
    var tabRestoreHasFinished = false
    private(set) var selectedIndex: Int = -1

    private lazy var tabConfigurationProvider = {
        return TabConfigurationProvider(profile: profile, tabManager: self)
    }()

    private var selectedTabUUID: UUID? {
        guard let selectedTab = self.selectedTab,
              let uuid = UUID(uuidString: selectedTab.tabUUID) else {
            return nil
        }

        return uuid
    }

    private var shouldClearPrivateTabs: Bool {
        // FXIOS-9519: By default if no bool value is set we close the private tabs and mark it true
        return profile.prefs.boolForKey(PrefsKeys.Settings.closePrivateTabs) ?? true
    }

    init(profile: Profile,
         imageStore: DiskImageStore = AppContainer.shared.resolve(),
         logger: Logger = DefaultLogger.shared,
         uuid: ReservedWindowUUID,
         tabDataStore: TabDataStore? = nil,
         tabGroupManager: (any TabGroupManaging)? = nil,
         isTabGroupsEnabled: Bool = TabGroupsFeatureFlag.isEnabled,
         tabSessionStore: TabSessionStore = DefaultTabSessionStore(),
         notificationCenter: NotificationProtocol = NotificationCenter.default,
         windowManager: WindowManager = AppContainer.shared.resolve(),
         themeManager: ThemeManager = AppContainer.shared.resolve(),
         tabs: [Tab] = [],
         shouldSkipSessionRestore: Bool = AppConstants.isRunningUITests && !AppConstants.isSessionRestoreEnabledForTests
    ) {
        let dataStore =  tabDataStore ?? DefaultTabDataStore(logger: logger, fileManager: DefaultTabFileManager())
        self.tabDataStore = dataStore
        self.tabGroupManager = isTabGroupsEnabled
            ? tabGroupManager ?? AppContainer.shared.resolve((any TabGroupManaging)?.self)
            : nil
        self.tabSessionStore = tabSessionStore
        self.imageStore = imageStore
        self.notificationCenter = notificationCenter
        self.windowManager = windowManager
        self.themeManager = themeManager
        self.windowIsNew = uuid.isNew
        self.shouldSkipSessionRestore = shouldSkipSessionRestore
        self.windowUUID = uuid.uuid
        self.profile = profile
        self.logger = logger
        self.tabs = tabs

        super.init()
        tabs.forEach { self.tabGroupManager?.registerTab($0) }

        GlobalTabEventHandlers.configure(with: profile)

        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: [
                UIApplication.willResignActiveNotification,
                .TabMimeTypeDidSet,
                .BlockPopup,
                .AutoPlayChanged
            ])
    }

    deinit {
        logger.log("TabManager deallocating (window: \(windowUUID))", level: .info, category: .lifecycle)
    }

    subscript(index: Int) -> Tab? {
        if index >= tabs.count {
            return nil
        }
        return tabs[index]
    }

    subscript(webView: WKWebView) -> Tab? {
        for tab in tabs where tab.webView === webView {
            return tab
        }

        return nil
    }

    /// Single O(n) pass that splits `tabs` into normal and private lists.
    /// Result is cached until the next `tabs` mutation.
    private func tabSplit() -> (normal: [Tab], private: [Tab]) {
        if let cached = tabsInternalCache { return cached }
        var normalTabs = [Tab]()
        var privateTabs = [Tab]()
        normalTabs.reserveCapacity(tabs.count)
        for tab in tabs {
            if tab.isPrivate {
                privateTabs.append(tab)
            } else {
                normalTabs.append(tab)
            }
        }
        let result = (normal: normalTabs, private: privateTabs)
        tabsInternalCache = result
        return result
    }

    // MARK: - Add/Remove Delegate
    func removeDelegate(_ delegate: any TabManagerDelegate, completion: (() -> Void)?) {
        for index in 0 ..< delegates.count {
            let del = delegates[index]
            if delegate === del.get() || del.get() == nil {
                delegates.remove(at: index)
                return
            }
        }
        completion?()
    }

    func addDelegate(_ delegate: TabManagerDelegate) {
        delegates.append(WeakTabManagerDelegate(value: delegate))
    }

    func setNavigationDelegate(_ delegate: WKNavigationDelegate) {
        navigationDelegate = delegate
    }

    // MARK: - Tab Groups
    /// Loads shared groups and hydrates tabs in windows using the same group manager.
    /// Successful retries also hydrate tabs restored without group data.
    func restoreTabGroupMembership() async throws {
        guard let tabGroupManager else { return }
        try await tabGroupManager.restore()
        var managers = windowManager.allWindowTabManagers()
        if !isWindowClosed, !managers.contains(where: { $0 === self }) { managers.append(self) }
        for manager in managers where manager.tabGroupManager === tabGroupManager {
            manager.tabs.forEach { tabGroupManager.registerTab($0) }
        }
        guard !isWindowClosed else { throw TabGroupManager.GroupError.closedWindow }
    }

    @discardableResult
    func openTabGroup(_ groupID: TabGroupID) async throws -> WindowUUID {
        guard let tabGroupManager else { return windowUUID }
        try await restoreTabGroupMembership()
        let previousOpen = tabGroupOpenTask
        let opening = Task { @MainActor in
            _ = try? await previousOpen?.value
            guard !isWindowClosed else { throw TabGroupManager.GroupError.closedWindow }
            return try await restoreClosedTabGroup(groupID, using: tabGroupManager)
        }
        tabGroupOpenTask = opening
        return try await opening.value
    }

    private func restoreClosedTabGroup(_ groupID: TabGroupID,
                                       using tabGroupManager: any TabGroupManaging) async throws -> WindowUUID {
        try await tabGroupManager.openGroup(groupID, in: windowUUID) { [self] in
            guard !isRestoringTabs else { throw TabGroupManager.GroupError.tabsNotLoaded }
            isOpeningTabGroup = true
            defer {
                isOpeningTabGroup = false
                if !isWindowClosed { preserveTabs(immediate: true) }
            }
            await orderedTabSaveTask?.value
            guard !isWindowClosed else {
                await persistWindowData(windowDataForSaving(), forced: true)
                throw TabGroupManager.GroupError.closedWindow
            }
            let members = tabGroupManager.tabIDs(in: groupID)
            let memberIDs = members.compactMap(UUID.init(uuidString:))
            guard memberIDs.count == members.count else { throw TabGroupManager.GroupError.invalidTab }
            guard !memberIDs.isEmpty else { return }
            let destination = WindowData(id: windowUUID,
                                         activeTabId: selectedTabUUID ?? memberIDs[0],
                                         tabData: generateTabDataForSaving())
            let result = try await tabDataStore.moveTabs(withIDs: memberIDs, to: destination)
            if let error = result.cleanupError {
                logger.log("Could not remove moved tab records from previous windows",
                           level: .warning,
                           category: .tabs,
                           extra: ["error": error.telemetryDescription])
            }
            let restored = result.tabs
            let unadmitted = isWindowClosed ? restored : []
            if !isWindowClosed { appendRestoredTabs(restored) }
            await preserveReopenedTabs(unadmitted, fallbackTabID: memberIDs[0])
            if isWindowClosed {
                // Closing during the save may have added tabs absent from its snapshot.
                await preserveReopenedTabs(unadmitted, fallbackTabID: memberIDs[0])
                throw TabGroupManager.GroupError.closedWindow
            }
        }
    }

    private func preserveReopenedTabs(_ restored: [TabData], fallbackTabID: UUID) async {
        let current = generateTabDataForSaving()
        let currentIDs = Set(current.map(\.id))
        let window = WindowData(id: windowUUID,
                                activeTabId: selectedTabUUID ?? fallbackTabID,
                                tabData: current + restored.filter { !currentIDs.contains($0.id) })
        await tabDataStore.saveWindowData(window: window, forced: true)
    }

    func deleteTabGroup(_ groupID: TabGroupID) async throws {
        guard let tabGroupManager else { return }
        try await restoreTabGroupMembership()
        try await tabGroupManager.deleteGroup(groupID) { tabIDs in
            let memberIDs = Set(tabIDs)
            try await tabDataStore.removeTabs(withIDs: Set(memberIDs.compactMap(UUID.init(uuidString:))))
            var managers = windowManager.allWindowTabManagers()
            if !managers.contains(where: { $0 === self }) { managers.append(self) }
            for manager in managers {
                manager.removeTabsFromDeletedGroup(withIDs: memberIDs)
            }
        }
    }

    func removeTabsFromDeletedGroup(withIDs memberIDs: Set<TabUUID>) {
        guard tabGroupManager != nil, !isWindowClosed else { return }
        if isRestoringTabs { closedTabIDsDuringRestore.formUnion(memberIDs) }
        let tabsToRemove = normalTabs.filter { memberIDs.contains($0.tabUUID) }
        guard !tabsToRemove.isEmpty else { return }
        let previous = selectedTab
        removeTabs(tabsToRemove)
        if let previous, tabs.contains(where: { $0 === previous }) {
            if selectedTab !== previous { selectTab(previous, previous: previous) }
        } else {
            let ungroupedTabs = normalTabs.filter { $0.groupID == nil }
            selectTab(mostRecentTab(inTabs: ungroupedTabs) ?? addTab(), previous: previous)
        }
    }

    func prepareForWindowClose() {
        guard let tabGroupManager, !isWindowClosed else { return }
        isWindowClosed = true
        normalTabs.forEach { saveSessionData(forTab: $0) }
        tabGroupManager.reorderTabs(normalTabs.map(\.tabUUID), in: windowUUID)
        tabGroupManager.closeWindow(windowUUID)
        if isRestoringTabs {
            isRestoringTabs = false
            closedTabIDsDuringRestore.removeAll()
            tabRestoreHasFinished = true
            AppEventQueue.completed(.tabRestoration(windowUUID))
        }
    }

    private func restoreTabGroups() async {
        do {
            try await restoreTabGroupMembership()
        } catch {
            guard !isWindowClosed else { return }
            logger.log("Could not restore tab groups: \(error)", level: .warning, category: .tabs)
        }
    }

    /// Prunes stale membership only after accounting for all live and saved tabs.
    /// An incomplete or changing inventory leaves membership untouched.
    private func reconcileGroupMembership(restoredTabIDs: Set<TabUUID>) async {
        guard let tabGroupManager, tabGroupManager.isLoaded, !isWindowClosed else { return }
        let snapshot = tabGroupManager.groups
        let knownTabIDs = restoredTabIDs.union(liveWindowTabIDs())
        let allMembersAreKnown = snapshot.allSatisfy { group in
            group.tabIDs.allSatisfy { knownTabIDs.contains($0) }
        }
        guard !allMembersAreKnown else { return }
        let windowIDs = Set(tabDataStore.fetchWindowDataUUIDs())
        guard let savedTabIDs = try? await tabDataStore.fetchSavedTabIDs() else { return }
        var tabIDs = Set(savedTabIDs.map(\.uuidString))
        guard windowIDs == Set(tabDataStore.fetchWindowDataUUIDs()),
              snapshot == tabGroupManager.groups, !isWindowClosed else { return }
        tabIDs.formUnion(restoredTabIDs)
        tabIDs.formUnion(liveWindowTabIDs())
        tabGroupManager.reconcileMembership(with: tabIDs)
    }

    private func liveWindowTabIDs() -> Set<TabUUID> {
        var tabIDs = Set(tabs.map(\.tabUUID))
        for manager in windowManager.allWindowTabManagers() {
            tabIDs.formUnion(manager.tabs.map(\.tabUUID))
        }
        return tabIDs
    }

    private func removeGroupMembership(for tabID: TabUUID) {
        guard let tabGroupManager else { return }
        if isRestoringTabs {
            closedTabIDsDuringRestore.insert(tabID)
        }
        tabGroupManager.removeTab(tabID)
    }

    // MARK: - Remove Tab
    func removeTab(_ tabUUID: TabUUID) {
        guard let index = tabs.firstIndex(where: { $0.tabUUID == tabUUID }) else {
            if isRestoringTabs {
                // Group-enabled restore can receive closes before admitting grouped or ungrouped tabs.
                removeGroupMembership(for: tabUUID)
            }
            return
        }

        let tab = tabs[index]
        removeTab(tab, flushToDisk: true)
        updateSelectedTabAfterRemovalOf(tab, deletedIndex: index)
    }

    func removeTabs(_ tabs: [Tab]) {
        for tab in tabs {
            removeTab(tab, flushToDisk: false)
        }
        commitChanges()
    }

    func removeTabs(by urls: [URL]) {
        let urls = Set(urls)
        let tabsToRemove = normalTabs.filter { tab in
            guard let url = tab.url else { return false }
            return urls.contains(url)
        }
        for tab in tabsToRemove {
            removeTab(tab.tabUUID)
        }
    }

    func removeAllTabs(isPrivateMode: Bool) {
        let currentModeTabs = tabs.filter { $0.isPrivate == isPrivateMode }

        // Scroll position for most tabs has been stored via session data when we navigate away,
        // but we need to save the selected tabs session data to persist scroll position
        saveSessionData(forTab: selectedTab)

        for tab in currentModeTabs {
            // Remove each tab without persisting changes
            removeTab(tab, flushToDisk: false)
            if tab == currentModeTabs.last {
                // Select tab calls preserve tabs so we don't need to call it again
                if tab.isPrivate,
                   let mostRecentTab = mostRecentTab(inTabs: normalTabs) {
                    // We remove all private tabs so select most recent normal tab
                    selectTab(mostRecentTab, immediatePreservation: true)
                } else {
                    // For normal tabs create a new tab and select it
                    selectTab(addTab(), immediatePreservation: true)
                }
            }
        }
    }

    /// Remove a tab, will notify delegate of the tab removal
    /// - Parameters:
    ///   - tab: the tab to remove
    ///   - flushToDisk: Will store changes if true, and update selected index
    private func removeTab(_ tab: Tab, flushToDisk: Bool) {
        guard let removalIndex = tabs.firstIndex(where: { $0 === tab }) else {
            logger.log("Could not find index of tab to remove",
                       level: .warning,
                       category: .tabs,
                       description: "Tab count: \(count)")
            return
        }

        // Save the tab's session state before closing it and losing the webView
        if flushToDisk {
            saveSessionData(forTab: tab)
        }

        tab.cancelDocumentDownload()
        let prevCount = count
        // Bulk closes also use this admitted-tab removal path.
        removeGroupMembership(for: tab.tabUUID)
        tabs.remove(at: removalIndex)
        assert(count == prevCount - 1, "Make sure the tab count was actually removed")
        if count != prevCount - 1 {
            logger.log("Make sure the tab count was actually removed",
                       level: .warning,
                       category: .tabs)
        }

        // We're closing the tab in the UI, and remove the tabs from the tabmanager.tabs array right away
        // so everything is kept in sync. But the actual closure of the Tab object is asynchronous [FXIOS-15339].
        Task {
            await tab.close()
        }

        // Notify of tab removal
        self.delegates.forEach {
            $0.get()?.tabManager(self, didRemoveTab: tab, isRestoring: !self.tabRestoreHasFinished)
        }
        TabEvent.post(.didClose, for: tab)

        if tab.isPrivate, hasNoPrivateTabsAcrossWindows {
            tabConfigurationProvider.endPrivateBrowsingSession()
        }

        if flushToDisk {
            // Only preserve tabs if restore has finished
            if tabRestoreHasFinished {
                logger.log("Preserve tabs started", level: .debug, category: .tabs)
                preserveTabs(forced: true)
            }
            saveSessionData(forTab: selectedTab)
        }
    }

    func removeNormalTabsOlderThan(period: TabsDeletionPeriod, currentDate: Date) {
        let calendar = Calendar.current
        let cutoffDate: Date
        switch period {
        case .oneDay:
            cutoffDate = calendar.date(byAdding: .day, value: -1, to: currentDate) ?? currentDate
        case .oneWeek:
            cutoffDate = calendar.date(byAdding: .day, value: -7, to: currentDate) ?? currentDate
        case .oneMonth:
            cutoffDate = calendar.date(byAdding: .month, value: -1, to: currentDate) ?? currentDate
        }

        let tabsToRemove = normalTabs.filter { tab in
            let lastUsed = Date.fromTimestamp(tab.lastExecutedTime)
            return lastUsed <= cutoffDate
        }

        guard !tabsToRemove.isEmpty else { return }

        let previouslySelectedTab = selectedTab
        let selectedTabWillBeRemoved = previouslySelectedTab.map { selectedTab in
            tabsToRemove.contains { $0 === selectedTab }
        } ?? false

        for tab in tabsToRemove {
            // Remove each tab without persisting changes
            removeTab(tab, flushToDisk: false)
        }

        if normalTabs.isEmpty {
            selectTab(addTab())
        } else if selectedTabWillBeRemoved {
            selectTab(mostRecentTab(inTabs: normalTabs))
        } else {
            selectTab(previouslySelectedTab)
        }

        commitChanges()
    }

    // MARK: - Add Tab
    func addTab(_ request: URLRequest?, afterTab: Tab?, isPrivate: Bool, groupID: TabGroupID? = nil) -> Tab {
        return addTab(request,
                      afterTab: afterTab,
                      flushToDisk: true,
                      zombie: false,
                      isPrivate: isPrivate,
                      groupID: groupID)
    }

    @discardableResult
    func addTab(_ request: URLRequest? = nil,
                afterTab: Tab? = nil,
                zombie: Bool = false,
                isPrivate: Bool = false,
                groupID: TabGroupID? = nil
    ) -> Tab {
        return addTab(request,
                      afterTab: afterTab,
                      flushToDisk: true,
                      zombie: zombie,
                      isPrivate: isPrivate,
                      groupID: groupID)
    }

    func addTabsForURLs(_ urls: [URL], zombie: Bool, shouldSelectTab: Bool = true, isPrivate: Bool = false) {
        if urls.isEmpty {
            return
        }

        var tab: Tab?
        for url in urls {
            tab = addTab(URLRequest(url: url), flushToDisk: false, zombie: zombie, isPrivate: isPrivate)
        }

        if shouldSelectTab {
            // Select the most recent.
            selectTab(tab)
        }

        // Okay now notify that we bulk-loaded so we can adjust counts and animate changes.
        delegates.forEach { $0.get()?.tabManagerDidAddTabs(self) }

        // Flush.
        commitChanges()
    }

    /// Internal tab manager function to configure and add a new tab
    /// - Parameters:
    ///   - request: The URL request to create the new tab with, if nil it won't load the URL inside the webview right away.
    ///   Useful when restoring tabs.
    ///   - afterTab: Will create the new tab after this tab, if nil it will append the tab at the end of the tabs array
    ///   - flushToDisk: Will save session data and persist tabs data to disk if true
    ///   - zombie: Whether it should create the webview right away for this tab or not
    ///   - isPrivate: Whether the tab should be created in private mode or not
    ///   - groupID: The group identifier, or nil for an ungrouped tab
    /// - Returns: the newly created tab
    private func addTab(_ request: URLRequest? = nil,
                        afterTab: Tab? = nil,
                        flushToDisk: Bool,
                        zombie: Bool,
                        isPrivate: Bool = false,
                        groupID: TabGroupID? = nil,
                        deferAdmission: Bool = false
    ) -> Tab {
        let tab = Tab(profile: profile,
                      isPrivate: isPrivate,
                      groupID: groupID,
                      windowUUID: windowUUID)
        configureTab(tab,
                     request: request,
                     afterTab: afterTab,
                     flushToDisk: flushToDisk,
                     zombie: zombie,
                     deferAdmission: deferAdmission)
        return tab
    }

    // MARK: - Get Tab
    func getTabForUUID(uuid: TabUUID) -> Tab? {
        let filterdTabs = tabs.filter { tab -> Bool in
            tab.tabUUID == uuid
        }
        return filterdTabs.first
    }

    func getTabForURL(_ url: URL) -> Tab? {
        return tabs.first(where: { $0.webView?.url == url })
    }

    // MARK: - Restore tabs

    func restoreTabs() {
        assert(Thread.isMainThread)

        if isDeeplinkOptimizationRefactorEnabled {
            startRestoreTabs()
        } else {
            legacyRestoreTabs()
        }
    }

    private func legacyRestoreTabs() {
        guard !isRestoringTabs, tabs.isEmpty else {
            logger.log("No restore tabs running",
                       level: .debug,
                       category: .tabs)
            return
        }

        logger.log("Tabs restore started with empty tabs; \(tabs.isEmpty), crashed at last launch is \(logger.crashedLastLaunch)",
                   level: .debug,
                   category: .tabs)

        guard !shouldSkipSessionRestore else {
            finishSkippedRestore()
            logger.log("Skipping legacy tab restore; isTest: \(AppConstants.isRunningUITests), launchTest: \(AppConstants.isSessionRestoreEnabledForTests)", level: .warning, category: .tabs)
            return
        }

        isRestoringTabs = true
        AppEventQueue.started(.tabRestoration(windowUUID))

        startLegacyRestoreTabsTask()
    }

    /// Snapshot-and-merge restore path used when the deeplink-optimization refactor is enabled.
    /// Captures any pre-existing tabs (e.g. a deeplink tab added before restore ran), delegates
    /// the actual restoration to `TabRestorer`, then merges the snapshot back into the
    /// `tabs` array so deeplink tabs always land last. Guarded by `isRestoringTabs` to prevent
    /// concurrent re-entry while a restore is in flight.
    private func startRestoreTabs() {
        guard !isRestoringTabs, !tabRestoreHasFinished else {
            logger.log("Tab restore already in progress or has already been ran.",
                       level: .warning,
                       category: .tabs)
            return
        }

        logger.log("Tabs restore started using TabRestorer; pre-restore tab count: \(tabs.count), crashed at last launch is \(logger.crashedLastLaunch)",
                   level: .debug,
                   category: .tabs)

        guard !shouldSkipSessionRestore else {
            finishSkippedRestore()

            // swiftlint:disable line_length
            logger.log("Skipping tab restore; isTest: \(AppConstants.isRunningUITests), launchTest: \(AppConstants.isSessionRestoreEnabledForTests)", level: .warning, category: .tabs)
            // swiftlint:enable line_length

            return
        }

        isRestoringTabs = true
        AppEventQueue.started(.tabRestoration(windowUUID))

        let preRestoreTabs = tabs
        let restorer = DefaultTabRestorer(
            delegate: self,
            tabDataStore: tabDataStore,
            shouldClearPrivateTabs: shouldClearPrivateTabs,
            windowIsNew: windowIsNew,
            logger: logger
        )

        Task { @MainActor in
            let shouldRestoreTabGroups = tabGroupManager != nil
            if shouldRestoreTabGroups {
                await restoreTabGroups()
                guard !isWindowClosed else { return }
            }
            let result = await restorer.restoreTabs(for: windowUUID)
            if shouldRestoreTabGroups {
                await reconcileGroupMembership(restoredTabIDs: Set(result.restoredTabs.map(\.tabUUID)))
            }
            guard !isWindowClosed else { return }
            applyRestorationResult(result, preRestoreTabs: shouldRestoreTabGroups ? tabs : preRestoreTabs)
            TabErrorTelemetryHelper.shared.validateTabCountAfterRestoringTabs(windowUUID)
            logger.log("Tabs restore ended using TabRestorer", level: .debug, category: .tabs)
            logger.log("Normal tabs count; \(normalTabs.count), Private tabs count; \(privateTabs.count)",
                       level: .debug,
                       category: .tabs)
        }
    }

    /// Starts the window fresh when restore is skipped. The window must still persist its tabs afterwards,
    /// otherwise every tab opened in this session is lost on the next launch.
    private func finishSkippedRestore() {
        ensureAtLeastOneSelectedTab()
        tabRestoreHasFinished = true
        signalTabRestorationSkipped()
    }

    func skipTabRestore() {
        assert(Thread.isMainThread)
        guard !isRestoringTabs, !tabRestoreHasFinished else { return }

        logger.log("Skipping tab restore and clearing saved tabs", level: .info, category: .tabs)
        finishSkippedRestore()
        preserveTabs(forced: true)
    }

    /// Releases `AppEventQueue` waiters when no restore will run, otherwise deeplink routes are stranded.
    private func signalTabRestorationSkipped() {
        let event = AppEvent.tabRestoration(windowUUID)
        guard !AppEventQueue.activityIsCompleted(event) else { return }

        AppEventQueue.started(event)
        AppEventQueue.completed(event)
    }

    private func ensureAtLeastOneSelectedTab() {
        guard tabs.isEmpty else { return }
        let newTab = addTab()
        selectTab(newTab)
    }

    private func updateSelectedTabAfterRemovalOf(_ removedTab: Tab, deletedIndex: Int) {
        assert(Thread.isMainThread)
        // If the currently selected tab has been deleted, try to select the next most reasonable tab.
        if deletedIndex == selectedIndex {
            // First, check if the user has closed the last viable tab of the current browsing mode: private or normal.
            // If so, handle this gracefully (i.e. close the last private tab should open the most recent normal tab).
            let viableTabs = removedTab.isPrivate
                                 ? privateTabs
                                 : normalTabs
            guard !viableTabs.isEmpty else {
                // If the selected tab is closed, and is private browsing, try to select a recent normal tab. For all
                // other cases, open a new normal tab.
                if removedTab.isPrivate,
                   let mostRecentTab = mostRecentTab(inTabs: normalTabs) {
                    selectTab(mostRecentTab, previous: removedTab)
                } else {
                    selectTab(addTab(), previous: removedTab)
                }
                return
            }
            if let mostRecentViableTab = mostRecentTab(inTabs: viableTabs), mostRecentViableTab == removedTab.parent {
                // 1. Try to select the most recently used viable tab, if it's the removed tab's parent.
                selectTab(mostRecentViableTab, previous: removedTab)
            } else if let rightOrLeftTab = findRightOrLeftTab(
                forRemovedTab: removedTab,
                withDeletedIndex: deletedIndex
            ) {
                // 2. Try to select an array neighbour of the same tab type
                selectTabInternal(
                    rightOrLeftTab,
                    previous: removedTab,
                    immediatePreservation: false,
                    updateLastExecutedTime: false
                )
            } else {
                // 3. If there are no suitable tabs to select, create a new normal tab.
                selectTab(addTab(), previous: removedTab)
            }
        } else if deletedIndex < selectedIndex {
            // If we delete a tab in the `tabs` array that's ahead of the selected tab, we need to shift our index.
            // The selected tab itself hasn't actually changed; reselect it to call code paths related to saving, etc.
            if let selectedTab = tabs[safe: selectedIndex - 1] {
                selectTab(selectedTab, previous: selectedTab)
            } else {
                assertionFailure("This should not happen, we should always be able to get the selected tab again.")
                selectTab(addTab())
            }
        }
    }

    private func startLegacyRestoreTabsTask() {
        Task { @MainActor in
            let shouldRestoreTabGroups = tabGroupManager != nil
            if shouldRestoreTabGroups {
                await restoreTabGroups()
                guard !isWindowClosed else { return }
            }
            // Only attempt a tab data store fetch if we know we should have tabs on disk (ignore new windows)
            let windowData: WindowData? = windowIsNew ? nil : await tabDataStore.fetchWindowData(uuid: windowUUID)
            if shouldRestoreTabGroups {
                let restoredTabIDs = Set(windowData?.tabData.map { $0.id.uuidString } ?? [])
                await reconcileGroupMembership(restoredTabIDs: restoredTabIDs)
            }
            guard !isWindowClosed else { return }
            legacyBuildTabRestore(window: windowData)
            TabErrorTelemetryHelper.shared.validateTabCountAfterRestoringTabs(windowUUID)
            logger.log("Tabs restore ended after fetching window data", level: .debug, category: .tabs)
            logger.log("Normal tabs count; \(normalTabs.count), Private tabs count; \(privateTabs.count)", level: .debug, category: .tabs)
        }
    }

    private func legacyBuildTabRestore(window: WindowData?) {
        defer { finishTabRestoration() }

        let nonPrivateTabs = window?.tabData.filter { !$0.isPrivate }

        guard let windowData = window else {
            // Always make sure there is a single normal tab
            // Note: this is where the first tab in a newly-created browser window will be added
            legacyGenerateEmptyTab()
            logger.log("Not restoring tabs because there is no window data.",
                       level: .warning,
                       category: .tabs)
            return
        }

        guard let nonPrivateTabs,
              !nonPrivateTabs.isEmpty else {
            // Always make sure there is a single normal tab
            // Note: this is where the first tab in a newly-created browser window will be added
            legacyGenerateEmptyTab()
            logger.log("Not restoring tabs because there is no tab data on the window data.",
                       level: .warning,
                       category: .tabs)
            return
        }

        legacyGenerateTabs(from: windowData)
        cleanUpUnusedScreenshots()
        cleanUpTabSessionData()

        for delegate in delegates {
            delegate.get()?.tabManagerDidRestoreTabs(self)
        }
    }

    /// Creates the webview so needs to live on the main thread
    private func legacyGenerateTabs(from windowData: WindowData) {
        // Clear in memory tabs for tab restore
        let liveTabs = tabGroupManager == nil ? [] : tabs
        let liveIDs = Set(liveTabs.map(\.tabUUID))
        tabs = [Tab]()
        let filteredTabs = legacyFilterTabs(from: windowData,
                                            clearPrivateTabs: shouldClearPrivateTabs)
            .filter { !liveIDs.contains($0.id.uuidString) }
        var tabToSelect = liveTabs.first { $0.tabUUID == windowData.activeTabId.uuidString }

        for tabData in filteredTabs {
            let newTab = legacyConfigureNewTab(with: tabData)
            if windowData.activeTabId == tabData.id {
                tabToSelect = newTab
            }
        }

        tabs.append(contentsOf: liveTabs)
        logger.log("There was \(filteredTabs.count) tabs restored",
                   level: .debug,
                   category: .tabs)
        handleTabSelectionAfterRestore(tabToSelect: tabToSelect)
    }

    /// Applies the output of `TabRestorer` to this manager's state, merging `preRestoreTabs`
    /// (tabs added before restoration ran, e.g. a deeplink tab) at the end of the array so they
    /// always land last. Picks a selected tab from the restoration result when available, falling
    /// back to the most recent normal tab or a freshly created one.
    private func applyRestorationResult(_ result: TabRestorationResult, preRestoreTabs: [Tab]) {
        defer { finishTabRestoration() }

        let liveIDs = Set(preRestoreTabs.map(\.tabUUID))
        let restoredTabs: [Tab]
        if let tabGroupManager {
            restoredTabs = result.restoredTabs.filter {
                !liveIDs.contains($0.tabUUID) && !closedTabIDsDuringRestore.contains($0.tabUUID)
                    && tabGroupManager.canRestoreTab($0.tabUUID, in: windowUUID)
            }
        } else {
            restoredTabs = result.restoredTabs
        }
        tabs = restoredTabs + preRestoreTabs

        // Notify delegates of tabs restore before selecting a tab due to tab.tabDelegate assignment
        for delegate in delegates {
            delegate.get()?.tabManagerDidRestoreTabs(self)
        }

        let selectionTabs = tabGroupManager == nil ? result.restoredTabs : tabs
        let tabToSelect: Tab? = result.selectedTabUUID.flatMap { uuid in
            selectionTabs.first(where: { $0.tabUUID == uuid })
        }
        handleTabSelectionAfterRestore(tabToSelect: tabToSelect)

        cleanUpUnusedScreenshots()
        cleanUpTabSessionData()
    }

    private func finishTabRestoration() {
        let tabsWereClosed = !closedTabIDsDuringRestore.isEmpty
        isRestoringTabs = false
        closedTabIDsDuringRestore.removeAll()
        tabRestoreHasFinished = true
        if tabGroupManager != nil, tabsWereClosed { preserveTabs(immediate: true) }
        AppEventQueue.completed(.tabRestoration(windowUUID))
    }

    private func legacyConfigureNewTab(with tabData: TabData) -> Tab? {
        let newTab = addTab(flushToDisk: false,
                            zombie: true,
                            isPrivate: tabData.isPrivate,
                            deferAdmission: tabGroupManager != nil)
        populateTab(newTab, from: tabData)
        if let tabGroupManager {
            tabGroupManager.registerTab(newTab)
            notifyDelegatesDidAddTab(newTab, placeNextToParentTab: false)
        }
        restoreScreenshot(for: newTab)
        return newTab
    }

    /// Copies persisted `TabData` onto a `Tab`. Shared by the legacy restore path (after `addTab`)
    /// and the deeplink-optimization restore path (after a bare `Tab` init in `createTab`).
    private func populateTab(_ tab: Tab, from tabData: TabData) {
        tab.url = URL(string: tabData.siteUrl)
        tab.lastTitle = tabData.title
        tab.faviconURL = tabData.faviconURL
        tab.tabUUID = tabData.id.uuidString
        tab.screenshotUUID = tabData.id
        tab.firstCreatedTime = tabData.createdAtTime.toTimestamp()
        tab.lastExecutedTime = tabData.lastUsedTime.toTimestamp()
        if let documentSession = tabData.temporaryDocumentSession {
            tab.restoreTemporaryDocumentSession(documentSession)
        }

        if tab.url == nil {
            logger.log("Tab restored has empty URL. tabID: \(tabData.id.uuidString), lastUsedTime: \(tabData.lastUsedTime)",
                       level: .debug,
                       category: .tabs)
        }
    }

    private func handleTabSelectionAfterRestore(tabToSelect: Tab?) {
        assert(Thread.isMainThread)
        if let tabToSelect {
            selectTab(tabToSelect)
        } else {
            // If `tabToSelect` is nil after restoration, force selection of the most recent normal tab if one exists.
            guard let mostRecentTab = mostRecentTab(inTabs: normalTabs) else {
                selectTab(addTab())
                return
            }

            selectTab(mostRecentTab)
        }
    }

    /// Builds a zombie `Tab` from persisted `TabData` without mutating `tabs` or notifying delegates.
    /// Used by `TabRestorer` through `TabRestorerDelegate` in the deeplink-optimization restore path;
    /// the returned tabs are collected into a `TabRestorationResult` and applied via `applyRestorationResult`.
    func createTab(with tabData: TabData) -> Tab {
        let tab = Tab(profile: profile, isPrivate: tabData.isPrivate, windowUUID: windowUUID)
        populateTab(tab, from: tabData)
        if !isWindowClosed, !closedTabIDsDuringRestore.contains(tab.tabUUID) {
            tabGroupManager?.registerTab(tab)
        }
        // Setting those here since `configureTab` applies those on the legacy path. Inlined here because the
        // deeplink-optimization path intentionally bypasses `addTab` / `configureTab`.
        tab.navigationDelegate = navigationDelegate
        tab.nightMode = NightModeHelper.isActivated()
        tab.noImageMode = NoImageModeHelper.isActivated(profile.prefs)
        return tab
    }

    private func legacyFilterTabs(from windowData: WindowData, clearPrivateTabs: Bool) -> [TabData] {
        var savedTabs = windowData.tabData
        if let tabGroupManager {
            savedTabs = savedTabs.filter {
                !closedTabIDsDuringRestore.contains($0.id.uuidString)
                    && tabGroupManager.canRestoreTab($0.id.uuidString, in: windowUUID)
            }
        }
        if clearPrivateTabs {
            savedTabs = savedTabs.filter { !$0.isPrivate }
        }
        return savedTabs
    }

    /// Creates the webview so needs to live on the main thread
    private func legacyGenerateEmptyTab() {
        let newTab = addTab()
        selectTab(newTab)
    }

    func restoreScreenshot(for tab: Tab) {
        loadScreenshotFromDisk(for: tab) { [weak self] shouldReload in
            guard shouldReload else { return }
            Task { @MainActor [weak self] in
                self?.dispatchDidSetScreenshotAction(for: tab)
                self?.dispatchScreenshotRestoredAction(for: tab)
            }
        }
    }

    /// Loads `tab.screenshot` from disk in the background and fires `onComplete` when done.
    /// `onComplete` may run on a background thread, so callers must hop to the main thread
    /// themselves before touching UI or main-actor state.
    private func loadScreenshotFromDisk(for tab: Tab, onComplete: @escaping (_ shouldReload: Bool) -> Void) {
        guard tab.screenshot == nil else {
            onComplete(false)
            return
        }
        Task { [weak tab, weak self] in
            guard let tab else {
                onComplete(false)
                return
            }
            do {
                let screenshot = try await self?.imageStore?.getImageForKey(tab.tabUUID)
                tab.setScreenshot(screenshot)
            } catch {
                self?.logger.log("Failed to restore screenshot: \(error)", level: .warning, category: .tabs)
                tab.setScreenshot(nil)
            }
            onComplete(tab.screenshot != nil)
        }
    }

    // MARK: - Configuration

    private func blockPopUpDidChange() {
        assert(Thread.isMainThread)
        let allowPopups = !(profile.prefs.boolForKey(PrefsKeys.KeyBlockPopups) ?? true)
        // Each tab may have its own configuration, so we should tell each of them in turn.
        for tab in tabs {
            tab.webView?.configuration.preferences.javaScriptCanOpenWindowsAutomatically = allowPopups
        }
        // The default tab configurations also need to change.
        tabConfigurationProvider.updateAllowsPopups(allowPopups)
    }

    private func autoPlayDidChange() {
        assert(Thread.isMainThread)
        let mediaType = AutoplayAccessors.getMediaTypesRequiringUserActionForPlayback(profile.prefs)
        // https://developer.apple.com/documentation/webkit/wkwebviewconfiguration
        // The web view incorporates our configuration settings only at creation time; we cannot change
        //  those settings dynamically later. So this change will apply to new webviews only.
        tabConfigurationProvider.updateMediaTypesRequiringUserActionForPlayback(mediaType)
    }

    /// After a tab becomes selected, eagerly load its screenshot and those of its
    /// immediate neighbours so the toolbar swipe preview and the tab tray have what they need (ADR 0008).
    /// Dispatches `didSetTabScreenshot` once, after all three screenshots are loaded (screenshot loading is asynchronous).
    @MainActor
    private func preloadScreenshotsAroundSelectedTab() {
        guard let selectedTab else { return }
        let currentTabs = TabGroupsSessionStore.tabsForSelectedTab(in: self)
        guard let selectedIndex = currentTabs.firstIndex(of: selectedTab) else { return }

        let radius = 1
        let tabsToLoad = (-radius...radius).compactMap { currentTabs[safe: selectedIndex + $0] }
        let group = DispatchGroup()
        for tab in tabsToLoad {
            group.enter()
            loadScreenshotFromDisk(for: tab) { _ in
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            guard let self, let selectedTab = self.selectedTab else { return }
            self.dispatchDidSetScreenshotAction(for: selectedTab)
        }
    }

    // MARK: - Redux
    @MainActor
    private func dispatchDidSetScreenshotAction(for tab: Tab) {
        guard selectedTab === tab else { return }
        let currentTabs = TabGroupsSessionStore.tabsForSelectedTab(in: self)
        guard let index = currentTabs.firstIndex(of: tab) else { return }

        store.dispatch(
            ToolbarModernAction.didSetTabScreenshot(
                previousTabScreenshot: currentTabs[safe: index-1]?.screenshot,
                nextTabScreenshot: currentTabs[safe: index+1]?.screenshot
            ),
            forWindowUUID: windowUUID
        )
    }

    /// Notifies the tab tray that a lazily-loaded screenshot has settled in memory so the
    /// affected cell can reload. Only needed when the deeplink-optimization flag is enabled.
    @MainActor
    private func dispatchScreenshotRestoredAction(for tab: Tab) {
        guard isDeeplinkOptimizationRefactorEnabled else { return }
        store.dispatch(
            ScreenshotAction(
                windowUUID: windowUUID,
                tab: tab,
                actionType: ScreenshotActionType.screenshotRestored
            )
        )
    }

    // MARK: - Save tabs

    func preserveTabs(immediate: Bool) {
        // Only preserve tabs after the restore has finished
        guard tabRestoreHasFinished else { return }

        logger.log("Preserve tabs started", level: .debug, category: .tabs)
        preserveTabs(forced: immediate)
    }

    private func preserveTabs(forced: Bool) {
        guard tabGroupManager != nil || hasVersionedWindowMerge else {
            Task { @MainActor in
                await persistWindowData(windowDataForSaving(), forced: forced)
            }
            return
        }
        guard !isOpeningTabGroup else { return }
        tabGroupManager?.reorderTabs(normalTabs.map(\.tabUUID), in: windowUUID)
        let snapshot = windowDataForSaving()
        let previousSave = orderedTabSaveTask
        orderedTabSaveTask = Task { @MainActor in
            await previousSave?.value
            await persistWindowData(snapshot, forced: forced)
        }
    }

    private func windowDataForSaving() -> WindowData {
        // FIXME FXIOS-10059 TabManagerImplementation's preserveTabs is called with a nil selectedTab
        WindowData(id: windowUUID,
                   activeTabId: selectedTabUUID ?? UUID(),
                   tabData: generateTabDataForSaving())
    }

    private func persistWindowData(_ windowData: WindowData, forced: Bool) async {
        await tabDataStore.saveWindowData(window: windowData, forced: forced)
        do {
            try await tabGroupManager?.savePendingChanges()
        } catch {
            logger.log("Could not save tab groups: \(error)", level: .warning, category: .tabs)
        }

        // Save simple tabs, used by widget extension
        windowManager.performMultiWindowAction(.saveSimpleTabs)

        logger.log("Preserve tabs ended", level: .debug, category: .tabs)
        TabErrorTelemetryHelper.shared.recordTabCountAfterPreservingTabs(windowUUID)
    }

    private func generateTabDataForSaving() -> [TabData] {
        var tabsToSave = tabs
        if shouldClearPrivateTabs {
            tabsToSave = normalTabs
        }

        let tabData = tabsToSave.map { tab in
            let tabId =  UUID(uuidString: tab.tabUUID) ?? UUID()
            if tab.url == nil {
                logger.log("Tab has empty tab.URL for saving for tab id \(tabId). It was last used \(Date.fromTimestamp(tab.lastExecutedTime))",
                           level: .debug,
                           category: .tabs)
            }

            // Never persist a raw internal error-page URL as a tab's restorable siteUrl,
            // substitute the original failing URL so restoration points at the real site.
            let persistedUrl: URL?
            if let tabUrl = tab.url, let internalUrl = InternalURL(tabUrl), internalUrl.isErrorPage {
                persistedUrl = internalUrl.originalURLFromErrorPage
            } else {
                persistedUrl = tab.url
            }

            return TabData(id: tabId,
                           title: tab.lastTitle,
                           siteUrl: persistedUrl?.absoluteString ?? tab.lastKnownUrl?.absoluteString ?? "",
                           faviconURL: tab.faviconURL,
                           isPrivate: tab.isPrivate,
                           lastUsedTime: Date.fromTimestamp(tab.lastExecutedTime),
                           createdAtTime: Date.fromTimestamp(tab.firstCreatedTime),
                           temporaryDocumentSession: tab.getTemporaryDocumentsSession())
        }

        let logInfo: String
        let windowCount = windowManager.windows.count
        let totalTabCount =
        (windowCount > 1 ? windowManager.allWindowTabManagers().map({ $0.normalTabs.count }).reduce(0, +) : 0)
        logInfo = (windowCount == 1) ? "(1 window [\(windowUUID)])" : "(of \(totalTabCount) total tabs across \(windowCount) windows)"
        logger.log("Tab manager is preserving \(tabData.count) tabs \(logInfo)", level: .debug, category: .tabs)

        return tabData
    }

    func commitChanges() {
        preserveTabs()
        saveSessionData(forTab: selectedTab)
    }

    func notifyCurrentTabDidFinishLoading() {
        delegates.forEach {
            $0.get()?.tabManagerTabDidFinishLoading()
        }
    }

    private func saveSessionData(forTab tab: Tab?) {
        guard let tab = tab,
              let tabSession = tab.webView?.interactionState as? Data,
              let tabID = UUID(uuidString: tab.tabUUID)
        else { return }

        self.tabSessionStore.saveTabSession(tabID: tabID, sessionData: tabSession)
    }

    // MARK: - Window merging

    func tabDataForWindowMerge() -> [TabData] {
        // Persist the live session state (back/forward history) of every tab that currently has a
        // webview, so that once the tabs are recreated in the destination window their history can
        // be restored from the tab session store (keyed by tab UUID). Tabs without a live webview
        // already have their session persisted on disk from when they were last active.
        for tab in tabs {
            guard let sessionData = tab.webView?.interactionState as? Data,
                  let tabID = UUID(uuidString: tab.tabUUID)
            else { continue }
            tabSessionStore.saveTabSession(tabID: tabID, sessionData: sessionData)
        }
        return generateTabDataForSaving()
    }

    func addTabs(fromWindowMergeData tabDataList: [TabData]) {
        let movedIDs = Set(tabDataList.map { $0.id.uuidString })
        if !tabDataList.isEmpty {
            let tracked = tabDataStore.prepareForWindowMerge(tabIDs: Set(tabDataList.map(\.id)), to: windowUUID)
            hasVersionedWindowMerge = hasVersionedWindowMerge || tracked
        }
        tabGroupManager?.moveGroupsForWindowMerge(movedIDs, to: windowUUID)
        appendRestoredTabs(tabDataList)
    }

    private func appendRestoredTabs(_ tabDataList: [TabData]) {
        var existingUUIDs = Set(tabs.map { $0.tabUUID })
        var didAddTab = false
        for tabData in tabDataList where !existingUUIDs.contains(tabData.id.uuidString) {
            let tab = createTab(with: tabData)
            tabs.append(tab)
            existingUUIDs.insert(tab.tabUUID)
            restoreScreenshot(for: tab)
            delegates.forEach {
                $0.get()?.tabManager(self,
                                     didAddTab: tab,
                                     placeNextToParentTab: false,
                                     isRestoring: !tabRestoreHasFinished)
            }
            didAddTab = true
        }

        guard didAddTab else { return }

        // Keep the current selection; merged tabs are appended as zombies. Notifying delegates
        // refreshes the tab tray, and commitChanges persists the now-merged window to disk.
        delegates.forEach { $0.get()?.tabManagerDidAddTabs(self) }
        commitChanges()
    }

    func discardTabsMovedToAnotherWindow() {
        guard !tabs.isEmpty else { return }

        tabs = []
        selectedIndex = -1

        // No Tab.close(), `.didClose` or screenshot/session cleanup: these tabs moved rather than
        // closed, and the destination window reuses their UUIDs, so their on-disk data must survive.
        delegates.forEach { $0.get()?.tabManagerDidRemoveAllTabs(self, toast: nil) }

        // Replaces the tab list any already-scheduled save still holds, which would otherwise be
        // written after this point and bring the moved tabs back.
        preserveTabs(forced: true)
    }

    private func saveAllTabData() {
        // Only preserve tabs after the restore has finished
        guard tabRestoreHasFinished, let tab = selectedTab, let url = tab.url else { return }
        // Skip a plain Firefox Home tab with no navigation history, but still save when home was
        // reached by navigating back/forward, otherwise restoration replays the stale forward URL
        // instead of the home page the user left on.
        let webView = tab.webView
        let hasNavigationHistory = (webView?.canGoBack ?? false) || (webView?.canGoForward ?? false)
        guard !url.isFxHomeUrl || hasNavigationHistory else { return }

        saveSessionData(forTab: tab)
        preserveTabs(forced: true)
    }

    // MARK: - Select Tab

    /// This function updates the selectedIndex.
    /// Note: it is safe to call this with `tab` and `previous` as the same tab, for use in the case
    /// where the index of the tab has changed (such as after deletion).
    func selectTab(_ tab: Tab?,
                   previous: Tab? = nil,
                   immediatePreservation: Bool = false,
                   updateLastExecutedTime: Bool = true) {
        selectTabInternal(
            tab,
            previous: previous,
            immediatePreservation: immediatePreservation,
            updateLastExecutedTime: updateLastExecutedTime
        )
    }

    private func selectTabInternal(
        _ tab: Tab?,
        previous: Tab?,
        immediatePreservation: Bool,
        updateLastExecutedTime: Bool
    ) {
        assert(Thread.isMainThread)
        // Fallback everywhere to selectedTab if no previous tab
        let previous = previous ?? selectedTab
        previous?.pauseDocumentDownload()
        guard let tab = tab,
              let tabUUID = UUID(uuidString: tab.tabUUID)
        else {
            logger.log("Selected tab doesn't exist",
                       level: .debug,
                       category: .tabs)
            return
        }

        let url = tab.url

        logger.log("Select tab",
                   level: .info,
                   category: .tabs)
        // Before moving to a new tab save the current tab session data in order to preserve things like scroll position
        saveSessionData(forTab: selectedTab)

        willSelectTab(url)

        // Make sure to wipe the private tabs if the user has the pref turned on and there are private tabs to remove
        if shouldClearPrivateTabs, !tab.isPrivate && !privateTabs.isEmpty {
            removeAllPrivateTabs()
        }

        selectedIndex = tabs.firstIndex(of: tab) ?? -1
        preserveTabs(immediate: immediatePreservation)

        let sessionData = fetchTabSession(for: tab, tabID: tabUUID)
        selectTabWithSession(
            tab: tab,
            sessionData: sessionData,
            updateLastExecutedTime: updateLastExecutedTime
        )

        themeManager.setPrivateTheme(isOn: tab.isPrivate, for: windowUUID)

        let action = PrivateModeAction(isPrivate: tab.isPrivate,
                                       windowUUID: windowUUID,
                                       actionType: PrivateModeActionType.setPrivateModeTo)
        store.dispatch(action)

        tab.resumeDocumentDownload()
        didSelectTab(url)
        updateMenuItemsForSelectedTab()
        if isDeeplinkOptimizationRefactorEnabled {
            preloadScreenshotsAroundSelectedTab()
        } else {
            dispatchDidSetScreenshotAction(for: tab)
        }
        // Broadcast updates for any listeners
        delegates.forEach {
            $0.get()?.tabManager(
                self,
                didSelectedTabChange: tab,
                previousTab: previous,
                isRestoring: !tabRestoreHasFinished
            )
        }

        if let tab = previous {
            TabEvent.post(.didLoseFocus, for: tab)
        }
        if let tab = selectedTab {
            TabEvent.post(.didGainFocus, for: tab)
        }
        // Note: we setup last session private case as the session is tied to user's selected
        // tab but there are times when tab manager isn't available and we need to know
        // users's last state (Private vs Regular)
        UserDefaults.standard.set(selectedTab?.isPrivate ?? false,
                                  forKey: PrefsKeys.LastSessionWasPrivate)
    }

    private func removeAllPrivateTabs() {
        // reset the selectedTabIndex if we are on a private tab because we will be removing it.
        if selectedTab?.isPrivate ?? false {
            selectedIndex = -1
        }
        privateTabs.forEach { tab in
            // We're closing the tab in the UI, and remove the tabs from the tabmanager.tabs array right away
            // so everything is kept in sync. But the actual closure of the Tab object is asynchronous [FXIOS-15339].
            Task {
                await tab.close()
            }
            delegates.forEach { $0.get()?.tabManager(self, didRemoveTab: tab, isRestoring: false) }
        }

        tabs = normalTabs

        if hasNoPrivateTabsAcrossWindows {
            tabConfigurationProvider.endPrivateBrowsingSession()
        }
    }

    private func willSelectTab(_ url: URL?) {
        tabsTelemetry.startTabSwitchMeasurement()
    }

    private func didSelectTab(_ url: URL?) {
        tabsTelemetry.stopTabSwitchMeasurement()
        let isNativeErrorPage = featureFlagsProvider.isEnabled(.nativeErrorPage)

        // If app starts with error url, first homepage appears and
        // then error page is loaded. To directly load error page
        // isNativeErrorPage flag is added. If native error page flag enabled
        // then isNativeErrorPage = true.

        let action = GeneralBrowserAction(selectedTabURL: url,
                                          isPrivateBrowsing: selectedTab?.isPrivate ?? false,
                                          isNativeErrorPage: isNativeErrorPage,
                                          windowUUID: windowUUID,
                                          actionType: GeneralBrowserActionType.updateSelectedTab)
        store.dispatch(action)
    }

    private func fetchTabSession(for tab: Tab, tabID: UUID) -> Data? {
        let hasLiveSelectedTab = selectedTab === tab && tab.webView != nil
        return hasLiveSelectedTab ? nil : tabSessionStore.fetchTabSession(tabID: tabID)
    }

    private func selectTabWithSession(
        tab: Tab,
        sessionData: Data?,
        updateLastExecutedTime: Bool
    ) {
        MainActor.assertIsolated("Expected to be called only on main actor.")
        let configuration = tabConfigurationProvider.configuration(isPrivate: tab.isPrivate).webViewConfiguration
        selectedTab?.createWebview(with: sessionData, configuration: configuration)

        if updateLastExecutedTime {
            selectedTab?.lastExecutedTime = Date.now()
        }
    }

    // MARK: - TabEventHandler
    func tabDidSetScreenshot(_ tab: Tab) {
        guard tab.screenshot != nil else {
            // Remove screenshot from image store so we can use favicon
            // when a screenshot isn't available for the associated tab url
            removeScreenshot(tab: tab)
            return
        }

        storeScreenshot(tab: tab)
    }

    func storeScreenshot(tab: Tab) {
        guard let screenshot = tab.screenshot else { return }

        let tabUUID = tab.tabUUID
        Task {
            do {
                try await imageStore?.saveImageForKey(tabUUID, image: screenshot)
            } catch {
                logger.log("storing screenshot failed with error: \(error)", level: .warning, category: .redux)
            }
        }
    }

    private func removeScreenshot(tab: Tab) {
        let tabUUID = tab.tabUUID
        Task {
            await imageStore?.deleteImageForKey(tabUUID)
        }
    }

    private func cleanUpUnusedScreenshots() {
        // Clean up any screenshots that are no longer associated with a tab. The image store is
        // shared by every window, so it must be pruned against all of them (see liveTabUUIDs).
        let openWindowsTabUUIDs = openWindowsTabUUIDs()
        let imageStore = imageStore
        let tabDataStore = tabDataStore
        Task {
            let liveTabUUIDs = await Self.liveTabUUIDs(including: openWindowsTabUUIDs, tabDataStore: tabDataStore)
            try? await imageStore?.clearAllScreenshotsExcluding(liveTabUUIDs)
        }
    }

    private func cleanUpTabSessionData() {
        // The tab session store is shared by every window, so it must be pruned against all of
        // them (see liveTabUUIDs).
        let openWindowsTabUUIDs = openWindowsTabUUIDs()
        let tabSessionStore = tabSessionStore
        let tabDataStore = tabDataStore
        Task {
            let liveTabUUIDs = await Self.liveTabUUIDs(including: openWindowsTabUUIDs, tabDataStore: tabDataStore)
            await tabSessionStore.deleteUnusedTabSessionData(keeping: liveTabUUIDs.compactMap { UUID(uuidString: $0) })
        }
    }

    private func openWindowsTabUUIDs() -> Set<String> {
        var uuids = Set(tabs.map { $0.tabUUID })
        uuids.formUnion(tabGroupManager?.persistedTabIDs.map { $0.uuidString } ?? [])
        // This window may not be registered with the WindowManager yet during its own restore.
        for tabManager in windowManager.allWindowTabManagers() {
            uuids.formUnion(tabManager.tabs.map { $0.tabUUID })
        }
        return uuids
    }

    /// The tab UUIDs that must be kept in the process-wide screenshot and tab session stores.
    ///
    /// Both stores are shared by every window but are pruned per window, so a window that offered
    /// only its own tabs would delete the screenshots and browsing history of every other window —
    /// including tabs that had just been moved into another window by a window merge. Windows that
    /// are saved but not open yet (or still restoring) are read back from disk for the same reason.
    private static func liveTabUUIDs(including openWindowsTabUUIDs: Set<String>,
                                     tabDataStore: TabDataStore) async -> Set<String> {
        var uuids = openWindowsTabUUIDs
        for uuid in tabDataStore.fetchWindowDataUUIDs() {
            guard let windowData = await tabDataStore.fetchWindowData(uuid: uuid) else { continue }
            uuids.formUnion(windowData.tabData.map { $0.id.uuidString })
        }
        return uuids
    }

    func clearAllTabsHistory() {
        assert(Thread.isMainThread)
        guard let selectedTab = selectedTab, let url = selectedTab.url else { return }

        for tab in tabs where tab !== selectedTab {
            tab.clearAndResetTabHistory()
        }
        let tabToSelect: Tab
        if url.isFxHomeUrl {
            tabToSelect = addTab(PrivilegedRequest(url: url) as URLRequest,
                                 afterTab: selectedTab,
                                 isPrivate: selectedTab.isPrivate,
                                 groupID: selectedTab.groupID)
        } else {
            let request = URLRequest(url: url)
            tabToSelect = addTab(request,
                                 afterTab: selectedTab,
                                 isPrivate: selectedTab.isPrivate,
                                 groupID: selectedTab.groupID)
        }
        selectTab(tabToSelect)
        removeTab(selectedTab.tabUUID)
        let tabSessionStore = tabSessionStore
        Task {
            await tabSessionStore.deleteUnusedTabSessionData(keeping: [])
        }
    }

    func reorderTabs(isPrivate privateMode: Bool, fromIndex visibleFromIndex: Int, toIndex visibleToIndex: Int) {
        let currentTabs = privateMode ? privateTabs : normalTabs

        guard visibleFromIndex < currentTabs.count, visibleToIndex < currentTabs.count else { return }

        let fromIndex = tabs.firstIndex(of: currentTabs[visibleFromIndex]) ?? tabs.count - 1
        let toIndex = tabs.firstIndex(of: currentTabs[visibleToIndex]) ?? tabs.count - 1

        let previouslySelectedTab = selectedTab

        tabs.insert(tabs.remove(at: fromIndex), at: toIndex)

        if let previouslySelectedTab = previouslySelectedTab,
           let previousSelectedIndex = tabs.firstIndex(of: previouslySelectedTab) {
            selectedIndex = previousSelectedIndex
        }

        tabGroupManager?.reorderTabs(normalTabs.map(\.tabUUID), in: windowUUID)
        commitChanges()
    }

    func reorderTabs(_ orderedTabIDs: [TabUUID]) {
        guard let tabGroupManager, tabGroupManager.isLoaded, !isRestoringTabs, !isWindowClosed else { return }
        let requestedIDs = Set(orderedTabIDs)
        let indices = tabs.indices.filter { requestedIDs.contains(tabs[$0].tabUUID) }
        guard !orderedTabIDs.isEmpty, requestedIDs.count == orderedTabIDs.count,
              indices.count == orderedTabIDs.count else { return }
        let members = indices.map { tabs[$0] }
        guard orderedTabIDs != members.map(\.tabUUID) else { return }
        let groupID = tabGroupManager.groupID(for: members[0].tabUUID)
        guard members.allSatisfy({
            !$0.isPrivate && $0.groupID == groupID && tabGroupManager.groupID(for: $0.tabUUID) == groupID
        }) else { return }
        if let groupID, tabGroupManager.activeWindow(for: groupID) != windowUUID { return }
        let tabsByID = Dictionary(uniqueKeysWithValues: members.map { ($0.tabUUID, $0) })
        let orderedTabs = orderedTabIDs.compactMap { tabsByID[$0] }
        let previousSelection = selectedTab
        var reorderedTabs = tabs
        for (index, tab) in zip(indices, orderedTabs) {
            reorderedTabs[index] = tab
        }
        tabs = reorderedTabs
        if let previousSelection,
           let previousSelectedIndex = tabs.firstIndex(of: previousSelection) {
            selectedIndex = previousSelectedIndex
        }
        tabGroupManager.reorderTabs(normalTabs.map(\.tabUUID), in: windowUUID)
        commitChanges()
    }

    func expireLoginAlerts() {
        for tab in tabs {
            tab.expireLoginAlert()
        }
    }

    func offloadBackgroundWebViews() async {
        let backgroundTabsWithWebViews = tabs.filter { $0.webView != nil && $0 !== selectedTab }
        logger.log("Offloading WebViews for \(backgroundTabsWithWebViews.count) background tabs",
                   level: .info,
                   category: .tabs)
        // Sending telemetry for all webviews alive, even the selected tab one
        tabsTelemetry.trackMemoryWarningOffload(
            tabCount: tabs.count,
            webViewCount: backgroundTabsWithWebViews.count + 1
        )
        for tab in backgroundTabsWithWebViews {
            await tab.offloadWebView()
        }
    }

    func tearDownWebViewsForProxyChange() async {
        let liveTabs = tabs.filter { $0.webView != nil }
        logger.log("Tearing down \(liveTabs.count) webviews ahead of proxy change",
                   level: .info,
                   category: .tabs)

        // Save selected tab session state before loading a blank page and offloading webviews
        saveSessionData(forTab: selectedTab)

        for tab in liveTabs {
            await tab.loadBlankPage()
            await tab.offloadWebView()
        }
    }

    func restoreSelectedTabForProxyChange() {
        guard let selectedTab,
              let tabUUID = UUID(uuidString: selectedTab.tabUUID)
        else { return }

        selectTabWithSession(
            tab: selectedTab,
            sessionData: tabSessionStore.fetchTabSession(tabID: tabUUID),
            updateLastExecutedTime: true
        )
    }

    func addPopupForParentTab(profile: any Profile, parentTab: Tab, configuration: WKWebViewConfiguration) -> Tab {
        assert(Thread.isMainThread)
        let popup = Tab(profile: profile,
                        isPrivate: parentTab.isPrivate,
                        groupID: parentTab.groupID,
                        windowUUID: windowUUID)
        // Configure the tab for the child popup webview. In this scenario we need to be sure to pass along
        // the specific `configuration` that we are given by the WKUIDelegate callback, since if we do not
        // use this configuration WebKit will throw an exception.
        popup.requiredPopupConfiguration = configuration
        configureTab(popup,
                     request: nil,
                     afterTab: parentTab,
                     flushToDisk: true,
                     zombie: false,
                     isPopup: true)

        return popup
    }

    /// Note: Inserts AND configures the given tab.
    private func configureTab(
        _ tab: Tab,
        request: URLRequest?,
        afterTab parent: Tab? = nil,
        flushToDisk: Bool,
        zombie: Bool,
        isPopup: Bool = false,
        deferAdmission: Bool = false
    ) {
        assert(Thread.isMainThread)
        // If network is not available webView(_:didCommit:) is not going to be called
        // We should set request url in order to show url in url bar even no network
        tab.url = request?.url
        var placeNextToParentTab = false
        if parent == nil || parent?.isPrivate != tab.isPrivate {
            tabs.append(tab)
        } else if let parent = parent, var insertIndex = tabs.firstIndex(of: parent) {
            placeNextToParentTab = true
            insertIndex += 1

            tab.parent = parent
            tabs.insert(tab, at: insertIndex)
        }

        if !deferAdmission {
            tabGroupManager?.registerTab(tab)
            notifyDelegatesDidAddTab(tab, placeNextToParentTab: placeNextToParentTab)
        }

        // Create the webview right away for tabs that are not zombies
        if !zombie {
            let configuration = tabConfigurationProvider.configuration(isPrivate: tab.isPrivate).webViewConfiguration
            tab.createWebview(configuration: configuration)
        }
        tab.navigationDelegate = navigationDelegate

        if let request = request {
            tab.loadRequest(request)
        } else if !isPopup {
            let newTabChoice = NewTabAccessors.getNewTabPage(profile.prefs)
            tab.newTabPageType = newTabChoice
            switch newTabChoice {
            case .homePage:
                // We definitely have a homepage if we've got here
                // (so we can safely dereference it).
                let url = NewTabHomePageAccessors.getHomePage(profile.prefs)!
                tab.loadRequest(URLRequest(url: url))
            case .blankPage:
                break
            default:
                // The common case, where the NewTabPage enum defines
                // one of the about:home pages.
                if let url = newTabChoice.url {
                    tab.loadRequest(PrivilegedRequest(url: url) as URLRequest)
                    tab.url = url
                }
            }
        }

        tab.nightMode = NightModeHelper.isActivated()
        tab.noImageMode = NoImageModeHelper.isActivated(profile.prefs)

        if flushToDisk {
            commitChanges()
        }
    }

    private func notifyDelegatesDidAddTab(_ tab: Tab, placeNextToParentTab: Bool) {
        delegates.forEach {
            $0.get()?.tabManager(self,
                                 didAddTab: tab,
                                 placeNextToParentTab: placeNextToParentTab,
                                 isRestoring: !tabRestoreHasFinished)
        }
    }

    func findRightOrLeftTab(forRemovedTab removedTab: Tab, withDeletedIndex deletedIndex: Int) -> Tab? {
        // We know the fomer index of the removed tab in the full `tabs` array. However, if we want to get the closest
        // neighbouring tab of the same type, we need to map this index into a subarray containing only tabs of that type.
        //
        // Example:
        //          An array with private tabs (P) and normal tabs (N) is as follows. The
        //          deleted index is 7, indicating normal tab N5 was previously removed.
        //          [P1, P2, N1, N2, N3, N4, P3, N5, N6, P4]
        //                                       ^ deletedIndex is 7
        //
        //          We can map this deletedIndex to an index into a filtered subarray containing only normal tabs.
        //          To do this, we count the number of normal tabs in the `tabs` array in the range 0..<deletedIndex.
        //          In this case, there are two: A1 and A2.
        //
        //          [N1, N2, N3, N4, _, N6]
        //                           ^ deletedIndex mapped to subarray of normal tabs is 4
        //
        let arraySlice = tabs[0..<deletedIndex]

        // Get the count of similar tabs on left side of the array
        let mappedDeletedIndex = arraySlice.count(where: { removedTab.isSameTypeAs($0) })
        let filteredTabs = tabs.filter({ removedTab.isSameTypeAs($0) })

        // Now that we know at which index in the subarray the removedTab was removed, we can look for its nearest left or
        // right neighbours of the same type. This code checks the right tab first, then the left tab.
        // Note: Use safe index into arrays to protect against out of bounds errors (e.g. deletedIndex is 0).
        return filteredTabs[safe: mappedDeletedIndex] ?? filteredTabs[safe: mappedDeletedIndex - 1]
    }

    // MARK: - Update Menu Items
    private func updateMenuItemsForSelectedTab() {
        guard let selectedTab,
              var menuItems = UIMenuController.shared.menuItems
        else { return }

        if selectedTab.mimeType == MIMEType.PDF {
            // Iterate in reverse order to avoid index out of range errors when removing items
            for index in stride(from: menuItems.count - 1, through: 0, by: -1) {
                if menuItems[index].action == MenuHelperWebViewModel.selectorSearchWith ||
                    menuItems[index].action == MenuHelperWebViewModel.selectorFindInPage {
                    menuItems.remove(at: index)
                }
            }
        } else if !menuItems.contains(where: {
            $0.title == .MenuHelperSearchWithFirefox ||
            $0.title == .MenuHelperFindInPage
        }) {
            let searchItem = UIMenuItem(
                title: .MenuHelperSearchWithFirefox,
                action: MenuHelperWebViewModel.selectorSearchWith
            )
            let findInPageItem = UIMenuItem(
                title: .MenuHelperFindInPage,
                action: MenuHelperWebViewModel.selectorFindInPage
            )
            menuItems.append(contentsOf: [searchItem, findInPageItem])
        }
        UIMenuController.shared.menuItems = menuItems
    }
}

// MARK: - Notifiable
extension TabManagerImplementation: Notifiable {
    func handleNotifications(_ notification: Notification) {
        let name = notification.name
        let notificationWindowUUID = notification.windowUUID
        ensureMainThread {
            switch name {
            case UIApplication.willResignActiveNotification:
                self.saveAllTabData()
            case .TabMimeTypeDidSet:
                guard self.windowUUID == notificationWindowUUID else { return }
                self.updateMenuItemsForSelectedTab()
            case .BlockPopup:
                self.blockPopUpDidChange()
            case .AutoPlayChanged:
                self.autoPlayDidChange()
            default:
                break
            }
        }
    }
}

// MARK: - WindowSimpleTabsProvider
extension TabManagerImplementation: WindowSimpleTabsProvider {
    func windowSimpleTabs() -> [TabUUID: SimpleTab] {
        // FIXME possibly also related FXIOS-10059 TabManagerImplementation's preserveTabs is called with a nil selectedTab
        let windowData = WindowData(id: windowUUID,
                                    activeTabId: self.selectedTabUUID ?? UUID(),
                                    tabData: self.generateTabDataForSaving())
        return SimpleTab.convertToSimpleTabs(windowData.tabData)
    }
}
