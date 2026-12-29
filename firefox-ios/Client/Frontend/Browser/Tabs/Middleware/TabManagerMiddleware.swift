// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import Shared
import Account
import SiteImageView
import SummarizeKit

import enum MozillaAppServices.BookmarkRoots
import protocol Storage.BookmarksHandler
import struct Storage.ShareItem
import struct Storage.Site

@MainActor
final class TabManagerMiddleware: FeatureFlaggable, CanRemoveQuickActionBookmark {
    private let profile: Profile
    private let logger: Logger
    private let windowManager: WindowManager
    private let bookmarksSaver: BookmarksSaver
    private let summarizerNimbusUtils: SummarizerNimbusUtils
    private let summarizerConfigFactory: SummarizerConfigFactory
    private let tabGroupsTelemetry: TabGroupsTelemetry
    private let tabsPanelTelemetry: TabsPanelTelemetryProtocol
    var bookmarksHandler: BookmarksHandler

    private var isTabTrayUIExperimentsEnabled: Bool {
        return featureFlagsProvider.isEnabled(.tabTrayUIExperiments)
        && UIDevice.current.userInterfaceIdiom != .pad
    }
    private var isSummarizerEnabled: Bool {
        return summarizerNimbusUtils.isSummarizeFeatureToggledOn
    }
    private var isAppleSummarizerEnabled: Bool {
        return summarizerNimbusUtils.isAppleSummarizerEnabled()
    }
    private var isHostedSummaryEnabled: Bool {
        return summarizerNimbusUtils.isHostedSummarizerEnabled()
    }

    init(profile: Profile = AppContainer.shared.resolve(),
         logger: Logger = DefaultLogger.shared,
         windowManager: WindowManager = AppContainer.shared.resolve(),
         summarizerNimbusUtility: SummarizerNimbusUtils = DefaultSummarizerNimbusUtils(),
         summarizerConfigFactory: SummarizerConfigFactory = SummarizerMiddleware(),
         bookmarksSaver: BookmarksSaver? = nil,
         tabsPanelTelemetry: TabsPanelTelemetryProtocol = TabsPanelTelemetry(),
         tabGroupsTelemetry: TabGroupsTelemetry = TabGroupsTelemetry()
    ) {
        self.summarizerNimbusUtils = summarizerNimbusUtility
        self.summarizerConfigFactory = summarizerConfigFactory
        self.profile = profile
        self.bookmarksHandler = profile.places
        self.logger = logger
        self.windowManager = windowManager
        self.bookmarksSaver = bookmarksSaver ?? DefaultBookmarksSaver(profile: profile)
        self.tabsPanelTelemetry = tabsPanelTelemetry
        self.tabGroupsTelemetry = tabGroupsTelemetry
    }

    lazy var tabsPanelProvider: Middleware<AppState> = (legacyProvider, modernProvider)

    lazy var modernProvider: MiddlewareClosure<AppState> = { [self] state, action, windowUUID in
        if let action = action as? TabPanelViewModernAction {
            switch action {
            case .addNewTab(let type):
                tabsPanelTelemetry.newTabButtonTapped(mode: type.modeForTelemetry)
                addNewTab(withRequest: nil, isPrivate: type == .private, showOverlay: true, for: windowUUID)
                dispatchRecentlyAccessedTabsAction(forWindowUUID: windowUUID)
            }
        } else if let action = action as? TabGroupsAction {
            applyTabGroupsAction(action, state: state, windowUUID: windowUUID)
        }
    }

    lazy var legacyProvider: LegacyMiddlewareClosure<AppState> = { [self] state, action in
        if let action = action as? TabPeekAction {
            self.resolveTabPeekActions(action: action, state: state)
        } else if let action = action as? RemoteTabsPanelAction {
            self.resolveRemoteTabsPanelActions(action: action, state: state)
        } else if let action = action as? TabTrayAction {
            self.resolveTabTrayActions(action: action, state: state)
        } else if let action = action as? TabPanelViewAction {
            self.resolveTabPanelViewActions(action: action, state: state)
        } else if let action = action as? MainMenuAction {
            self.resolveMainMenuActions(with: action, appState: state)
        } else if let action = action as? ScreenshotAction {
            self.resolveScreenshotActions(action: action, state: state)
        } else if let action = action as? ShortcutsLibraryAction {
            self.resolveShortcutsLibraryActions(action: action, state: state)
        } else {
            self.resolveHomepageActions(with: action)
        }
    }

    private func resolveShortcutsLibraryActions(action: ShortcutsLibraryAction, state: AppState) {
        switch action.actionType {
        case ShortcutsLibraryActionType.switchTabToastButtonTapped:
            tabManager(for: action.windowUUID)?.selectTab(action.tab)
        default:
            break
        }
    }

    private func resolveScreenshotActions(action: ScreenshotAction, state: AppState) {
        // TODO: FXIOS-12101 this should be removed once we figure out screenshots
        guard windowManager.windows[action.windowUUID]?.tabManager != nil else {
            logger.log("Tab manager does not exist for this window, bailing from taking a screenshot.", level: .fatal, category: .tabs, extra: ["windowUUID": "\(action.windowUUID)"])
            return
        }

        switch action.actionType {
        case ScreenshotActionType.screenshotTaken:
            tabManager(for: action.windowUUID)?.tabDidSetScreenshot(action.tab)
        case ScreenshotActionType.screenshotRestored:
            // The screenshot was just loaded from disk, so we only need to refresh the tab tray
            break
        default:
            return
        }

        // Both screenshotTaken and screenshotRestored fall through here so the tab tray
        // rebinds with the new `tab.screenshot`
        guard let tabsState = state.componentState(TabsPanelState.self,
                                                   for: .tabsPanel,
                                                   window: action.windowUUID) else { return }
        triggerRefresh(uuid: action.windowUUID, isPrivate: tabsState.isPrivateMode)
    }

    private func resolveTabPeekActions(action: TabPeekAction, state: AppState) {
        guard let tabUUID = action.tabUUID else { return }
        switch action.actionType {
        case TabPeekActionType.didLoadTabPeek:
            didLoadTabPeek(tabID: tabUUID, uuid: action.windowUUID)

        case TabPeekActionType.addToBookmarks:
            let shareItem = createShareItem(with: tabUUID, and: action.windowUUID)
            addToBookmarks(shareItem)
            setBookmarkQuickActions(with: shareItem, uuid: action.windowUUID)
        case TabPeekActionType.removeBookmark:
            removeBookmark(with: tabUUID, uuid: action.windowUUID)
        case TabPeekActionType.copyURL:
            copyURL(tabID: tabUUID, uuid: action.windowUUID)

        case TabPeekActionType.closeTab:
            guard let tabsState = state.componentState(TabsPanelState.self,
                                                       for: .tabsPanel,
                                                       window: action.windowUUID) else { return }
            tabPeekCloseTab(with: tabUUID,
                            uuid: action.windowUUID,
                            isPrivate: tabsState.isPrivateMode)
        default:
            break
        }
    }

    private func resolveRemoteTabsPanelActions(action: RemoteTabsPanelAction, state: AppState) {
        switch action.actionType {
        case RemoteTabsPanelActionType.openSelectedURL:
            guard let url = action.url else { return }
            openSelectedURL(url: url, showOverlay: false, windowUUID: action.windowUUID)
        case RemoteTabsPanelActionType.closeSelectedRemoteURL:
            guard let url = action.url, let deviceId = action.targetDeviceId else { return }
            closeSelectedRemoteTab(deviceId: deviceId, url: url, windowUUID: action.windowUUID)
        case RemoteTabsPanelActionType.flushTabCommands:
            guard let deviceId = action.targetDeviceId else { return }
            flushTabCommands(deviceId: deviceId, windowUUID: action.windowUUID)
        default:
            break
        }
    }

    private func resolveTabTrayActions(action: TabTrayAction, state: AppState) {
        // Sanity check to ensure the window this action is for is still around
        // Short-term fix to avoid potential crashes where actions are processed
        // after the window scene has been torn down [FXIOS-13809]
        let windowManager: WindowManager = AppContainer.shared.resolve()
        guard windowManager.windows.keys.contains(action.windowUUID) else {
            logger.log("Window does not exist (\(action.windowUUID.uuidString.prefix(4))) for resolveTabTrayActions()",
                       level: .warning,
                       category: .tabs)
            return
        }

        switch action.actionType {
        case TabTrayActionType.tabTrayDidLoad:
            tabTrayDidLoad(for: action.windowUUID, panelType: action.panelType)

        case TabTrayActionType.changePanel:
            guard let panelType = action.panelType else { return }
            changePanel(panelType, appState: state, uuid: action.windowUUID)

        case TabTrayActionType.closePrivateTabsSettingToggled:
            preserveTabs(uuid: action.windowUUID)

        // FXIOS-11740 - This is relate to homepage actions, so if we want to break up this middleware
        // then this action should go to the homepage specific middleware.
        case TabTrayActionType.dismissTabTray, TabTrayActionType.modalSwipedToClose:
            dispatchRecentlyAccessedTabsAction(forWindowUUID: action.windowUUID)
        case TabTrayActionType.doneButtonTapped:
            tabsPanelTelemetry.doneButtonTapped(mode: action.panelType?.modeForTelemetry ?? .normal)
            dispatchRecentlyAccessedTabsAction(forWindowUUID: action.windowUUID)
        default:
            break
        }
    }

    private func resolveTabPanelViewActions(action: TabPanelViewAction, state: AppState) {
        switch action.actionType {
        case TabPanelViewActionType.tabPanelDidLoad:
            let isPrivate = action.panelType == .privateTabs
            let tabState = self.getTabsDisplayModel(
                for: isPrivate,
                uuid: action.windowUUID
            )
            let action = TabPanelMiddlewareAction(tabDisplayModel: tabState,
                                                  scrollBehavior: .scrollToSelectedTab(shouldAnimate: false),
                                                  windowUUID: action.windowUUID,
                                                  actionType: TabPanelMiddlewareActionType.didLoadTabPanel)
            store.dispatch(action)

        case TabPanelViewActionType.tabPanelWillAppear:
            let isPrivate = action.panelType == .privateTabs
            let tabState = self.getTabsDisplayModel(
                for: isPrivate,
                uuid: action.windowUUID
            )
            let action = TabPanelMiddlewareAction(tabDisplayModel: tabState,
                                                  windowUUID: action.windowUUID,
                                                  actionType: TabPanelMiddlewareActionType.willAppearTabPanel)
            store.dispatch(action)

        case TabPanelViewActionType.moveTab:
            guard let moveTabData = action.moveTabData else { return }
            moveTab(state: state, moveTabData: moveTabData, uuid: action.windowUUID)

        case TabPanelViewActionType.closeTab:
            guard let tabUUID = action.tabUUID else { return }
            closeTabFromTabPanel(with: tabUUID,
                                 uuid: action.windowUUID,
                                 isPrivate: action.panelType == .privateTabs)

        case TabPanelViewActionType.cancelCloseAllTabs:
            tabsPanelTelemetry.closeAllTabsSheetOptionSelected(
                option: .cancel,
                mode: (action.panelType ?? .tabs).modeForTelemetry
            )

        case TabPanelViewActionType.confirmCloseAllTabs:
            closeAllTabs(state: state, uuid: action.windowUUID)

        case TabPanelViewActionType.deleteTabsOlderThan:
            guard let period = action.deleteTabPeriod else { return }
            deleteNormalTabsOlderThan(period: period, uuid: action.windowUUID)

        case TabPanelViewActionType.selectTab:
            guard let tabUUID = action.tabUUID else { return }
            selectTab(
                for: tabUUID,
                uuid: action.windowUUID,
                panelType: action.panelType ?? .tabs,
                selectedTabIndex: action.selectedTabIndex
            )

        case TabPanelViewActionType.learnMorePrivateMode:
            guard let urlRequest = action.urlRequest else { return }
            didTapLearnMoreAboutPrivate(with: urlRequest, uuid: action.windowUUID)

        case TabPanelViewActionType.prefetchScreenshots:
            guard let tabUUID = action.tabUUID else { return }
            prefetchScreenshot(for: tabUUID, windowUUID: action.windowUUID)

        default:
            break
        }
    }

    /// Asks the tab manager to load the screenshot for an upcoming visible cell. The
    /// tab manager will no-op if the tab's screenshot is already in memory.
    private func prefetchScreenshot(for tabUUID: TabUUID, windowUUID: WindowUUID) {
        guard let tabManager = tabManager(for: windowUUID),
              let tab = tabManager.getTabForUUID(uuid: tabUUID) else { return }
        tabManager.restoreScreenshot(for: tab)
    }

    private func tabTrayDidLoad(for windowUUID: WindowUUID, panelType: TabTrayPanelType?) {
        let isPrivateModeActive = tabManager(for: windowUUID)?.selectedTab?.isPrivate ?? false

        // If no panelType is provided then fallback to whichever tab is currently selected
        let panelType = panelType ?? (isPrivateModeActive ? .privateTabs : .tabs)
        let tabTrayModel = self.getTabTrayModel(for: panelType, window: windowUUID)
        let action = TabTrayAction(tabTrayModel: tabTrayModel,
                                   windowUUID: windowUUID,
                                   actionType: TabTrayActionType.didLoadTabTray)
        store.dispatch(action)
    }

    private func normalTabsCountText(for windowUUID: WindowUUID) -> String {
        guard let tabManager = tabManager(for: windowUUID) else { return "" }
        return (tabManager.normalTabs.count < 100) ? tabManager.normalTabs.count.description : "\u{221E}"
    }

    private func normalTabsCountTextForTabTray(for windowUUID: WindowUUID) -> String {
        return tabManager(for: windowUUID)?.normalTabs.count.description ?? ""
    }

    private func privateTabsCountTextForTabTray(for windowUUID: WindowUUID) -> String {
        return tabManager(for: windowUUID)?.privateTabs.count.description ?? ""
    }

    private func shouldEnableDeleteTabsButton(for windowUUID: WindowUUID, isPrivateMode: Bool) -> Bool {
        guard let tabManager = tabManager(for: windowUUID) else { return false }
        let tabsCount = !isPrivateMode ? tabManager.normalTabs.count : tabManager.privateTabs.count
        return tabsCount > 0 ? true : false
    }

    private func openSelectedURL(url: URL, showOverlay: Bool, windowUUID: WindowUUID) {
        TelemetryWrapper.recordEvent(category: .action,
                                     method: .open,
                                     object: .syncTab)
        let urlRequest = URLRequest(url: url)
        self.addNewTab(withRequest: urlRequest, isPrivate: false, showOverlay: showOverlay, for: windowUUID)
    }

    private func closeSelectedRemoteTab(deviceId: String, url: URL, windowUUID: WindowUUID) {
        self.profile.addTabToCommandQueue(deviceId, url: url)
    }

    private func flushTabCommands(deviceId: String, windowUUID: WindowUUID) {
        self.profile.flushTabCommands(toDeviceId: deviceId)
    }

    /// Gets initial state for TabTrayModel includes panelType, if is on Private mode,
    /// normalTabsCountText and if syncAccount is enabled
    ///
    /// - Parameter panelType: The selected panelType
    /// - Returns: Initial state of TabTrayModel
    private func getTabTrayModel(for panelType: TabTrayPanelType, window: WindowUUID) -> TabTrayModel {
        let isPrivate = panelType == .privateTabs
        return TabTrayModel(isPrivateMode: isPrivate,
                            selectedPanel: panelType,
                            normalTabsCount: normalTabsCountTextForTabTray(for: window),
                            privateTabsCount: privateTabsCountTextForTabTray(for: window),
                            hasSyncableAccount: false,
                            enableDeleteTabsButton: shouldEnableDeleteTabsButton(for: window, isPrivateMode: isPrivate))
    }

    /// Gets initial model for TabDisplay from `TabManager`, including list of tabs and inactive tabs.
    /// - Parameter isPrivateMode: if Private mode is enabled or not
    /// - Returns:  initial model for `TabDisplayPanel`
    private func getTabsDisplayModel(for isPrivateMode: Bool,
                                     uuid: WindowUUID) -> TabDisplayModel {
        let tabs = refreshTabs(for: isPrivateMode, uuid: uuid)
        let groupedTabManager = groupedTabManager(for: uuid, isPrivateMode: isPrivateMode)
        return TabDisplayModel(
            isPrivateMode: isPrivateMode,
            tabs: tabs,
            normalTabsCount: normalTabsCountTextForTabTray(for: uuid),
            privateTabsCount: privateTabsCountTextForTabTray(for: uuid),
            enableDeleteTabsButton: shouldEnableDeleteTabsButton(for: uuid, isPrivateMode: isPrivateMode),
            tabGroups: groupedTabManager?.tabGroups ?? [],
            selectedTabGroupID: groupedTabManager?.selectedTabGroupID
        )
    }

    /// Gets the list of tabs from `TabManager` and builds the array of TabModel to use in TabDisplayView
    /// - Parameter isPrivateMode: is on Private mode or not
    /// - Returns: Array of TabModel used to configure collection view
    private func refreshTabs(for isPrivateMode: Bool, uuid: WindowUUID) -> [TabModel] {
        var tabs = [TabModel]()
        guard let tabManager = tabManager(for: uuid) else { return [] }
        let selectedTab = tabManager.selectedTab
        let groupedTabManager = groupedTabManager(for: uuid, isPrivateMode: isPrivateMode)
        let tabManagerTabs = isPrivateMode ? tabManager.privateTabs : tabManager.normalTabs
        tabManagerTabs.forEach { tab in
            let tabModel = TabModel(tabUUID: tab.tabUUID,
                                    isSelected: tab.tabUUID == selectedTab?.tabUUID,
                                    isPrivate: tab.isPrivate,
                                    isFxHomeTab: tab.isFxHomeTab,
                                    tabTitle: tab.displayTitle,
                                    url: tab.url,
                                    screenshot: tab.screenshot,
                                    hasHomeScreenshot: tab.hasHomeScreenshot,
                                    hasScreenshotOnDisk: tab.screenshotUUID != nil,
                                    groupID: groupedTabManager?.tabGroupID(of: tab))
            tabs.append(tabModel)
        }

        return tabs
    }

    // MARK: - Tab Groups

    private func applyTabGroupsAction(_ action: TabGroupsAction, state: AppState, windowUUID: WindowUUID) {
        guard let tabManager = groupedTabManager(for: windowUUID, isPrivateMode: false) else { return }
        let isBrowsingNormally = tabManager.selectedTab?.isPrivate != true
        switch action {
        case let .selectTabGroup(groupID, source):
            let previous = source == .tabTrayIconLongPress
                ? tabManager.selectedTab.flatMap(tabManager.tabGroupID(of:))
                : tabManager.selectedTabGroupID
            tabManager.selectTabGroup(groupID, selectingTab: isBrowsingNormally)
            if previous != groupID, tabManager.selectedTabGroupID == groupID {
                tabGroupsTelemetry.switched(source: source)
            }
        case let .createTabGroup(name, icon, color, tabIDs, url, source):
            let moves = TabGroupsTelemetry.Moves(tabIDs, in: tabManager)
            guard let groupID = tabManager.createTabGroup(name: name, icon: icon, color: color, tabIDs: tabIDs) else {
                return
            }
            let customized = icon != TabGroup.defaultIcon || !TabGroupColorPalette.isDefault(color)
            tabGroupsTelemetry.created(source: source, customized: customized)
            if tabIDs.isEmpty {
                let request = url.map { URLRequest(url: $0) }
                let tab = tabManager.addTab(request, afterTab: nil, zombie: false, isPrivate: false, groupID: groupID)
                if isBrowsingNormally { tabManager.selectTab(tab) }
            } else {
                tabGroupsTelemetry.recordMoves(moves, in: tabManager, source: source.moveSource)
                if isBrowsingNormally { tabManager.selectTabGroup(groupID, selectingTab: true) }
            }
        case let .updateTabGroup(groupID, name, icon, color):
            let previous = tabManager.tabGroupManager?.group(withID: groupID)
            tabManager.updateTabGroup(groupID, name: name, icon: icon, color: color)
            if let previous, let updated = tabManager.tabGroupManager?.group(withID: groupID), updated != previous {
                tabGroupsTelemetry.edited()
            }
        case let .moveTab(tabID, groupID, source):
            let moves = TabGroupsTelemetry.Moves([tabID], in: tabManager)
            tabManager.moveTabs([tabID], toGroup: groupID)
            tabGroupsTelemetry.recordMoves(moves, in: tabManager, source: source)
        case let .moveSelectedTabs(tabIDs, groupID):
            let moves = TabGroupsTelemetry.Moves(tabIDs, in: tabManager)
            tabManager.moveTabs(tabIDs, toGroup: groupID)
            tabGroupsTelemetry.recordMoves(moves, in: tabManager, source: .selectedAndMoved)
            tabManager.selectTabGroup(groupID, selectingTab: false)
            if isBrowsingNormally, let tabID = tabIDs.last, let tab = tabManager.getTabForUUID(uuid: tabID) {
                tabManager.selectTab(tab)
            }
        case let .openURLInTabGroup(url, groupID):
            guard tabManager.canMoveTabs(toGroup: groupID) else { return }
            tabManager.selectTabGroup(groupID, selectingTab: false)
            let tab = tabManager.addTab(URLRequest(url: url), isPrivate: false, groupID: groupID)
            if isBrowsingNormally { tabManager.selectTab(tab) }
        case let .closeTabs(tabIDs, lastUsedBefore):
            var tabs = tabIDs.compactMap { tabManager.getTabForUUID(uuid: $0) }
            if let cutoff = lastUsedBefore?.toTimestamp() {
                tabs = tabs.filter { $0.lastExecutedTime < cutoff }
            }
            tabManager.removeTabs(tabs)
        case .ungroupTabGroup(let groupID):
            do {
                try tabManager.ungroupTabGroup(groupID)
                tabGroupsTelemetry.ungrouped()
            } catch {
                logger.log("Could not ungroup tab group: \(error)", level: .warning, category: .tabs)
            }
        case .deleteTabGroup(let groupID):
            do {
                try tabManager.deleteTabGroup(groupID)
                tabGroupsTelemetry.deleted(source: .threeDotMenuSetting)
            } catch {
                logger.log("Could not delete tab group: \(error)", level: .warning, category: .tabs)
            }
        }
        refreshAfterTabGroupsChange(state: state, tabManager: tabManager, windowUUID: windowUUID)
    }

    private func refreshAfterTabGroupsChange(state: AppState, tabManager: TabManager, windowUUID: WindowUUID) {
        if let tabsState = state.componentState(TabsPanelState.self, for: .tabsPanel, window: windowUUID) {
            triggerRefresh(uuid: windowUUID, isPrivate: tabsState.isPrivateMode)
        }
        if tabManager.selectedTab != nil {
            let count = tabManager.tabsInCurrentGroup.count
            store.dispatch(ToolbarModernAction.numberOfTabsChanged(count: count), forWindowUUID: windowUUID)
        }
        let configuration = TabGroupsToolbarButtonConfiguration(tabManager: tabManager)
        store.dispatch(ToolbarModernAction.tabGroupsButtonChanged(configuration: configuration), forWindowUUID: windowUUID)
    }

    /// The tray shows only the selected group's tabs, so this finds the moved tab and the tab
    /// at its destination among all normal tabs.
    private func moveTabInSelectedTabGroup(_ moveTabData: MoveTabData, tabManager: TabManager) {
        let shownTabs = tabManager.tabsInSelectedTabGroup
        guard let tab = shownTabs[safe: moveTabData.originIndex],
              let destinationTab = shownTabs[safe: moveTabData.destinationIndex],
              let fromIndex = tabManager.normalTabs.firstIndex(of: tab),
              let toIndex = tabManager.normalTabs.firstIndex(of: destinationTab) else { return }
        tabManager.reorderTabs(isPrivate: false, fromIndex: fromIndex, toIndex: toIndex)
    }

    /// The window's tab manager when its normal tabs are shown in groups.
    private func groupedTabManager(for uuid: WindowUUID, isPrivateMode: Bool) -> TabManager? {
        guard TabGroupsFeatureFlag.isEnabled, !isPrivateMode else { return nil }
        return tabManager(for: uuid)
    }

    /// Creates a new tab in `TabManager` using optional `URLRequest`
    ///
    /// - Parameters:
    ///   - urlRequest: URL request to load
    ///   - isPrivate: if the tab should be created in private mode or not
    private func addNewTab(withRequest urlRequest: URLRequest?, isPrivate: Bool, showOverlay: Bool, for uuid: WindowUUID) {
        MainActor.assertIsolated("Expected to be called only on main actor.")
        // TODO: Legacy class has a guard to cancel adding new tab if dragging was enabled,
        // check if change is still needed
        guard let tabManager = tabManager(for: uuid) else { return }
        let groupID = isPrivate ? nil : tabManager.selectedTabGroupID
        let tab = tabManager.addTab(urlRequest, isPrivate: isPrivate, groupID: groupID)
        tabManager.selectTab(tab)

        let dismissAction = TabTrayAction(windowUUID: uuid,
                                          actionType: TabTrayActionType.dismissTabTray)
        store.dispatch(dismissAction)

        if !isTabTrayUIExperimentsEnabled {
            let overlayAction = GeneralBrowserAction(showOverlay: showOverlay,
                                                     windowUUID: uuid,
                                                     actionType: GeneralBrowserActionType.showOverlay)
            store.dispatch(overlayAction)
        }
    }

    /// Move tab on `TabManager` array to support drag and drop
    ///
    /// - Parameters:
    ///   - originIndex: from original position
    ///   - destinationIndex: to destination position
    private func moveTab(state: AppState,
                         moveTabData: MoveTabData,
                         uuid: WindowUUID) {
        let tabManager = tabManager(for: uuid)
        TelemetryWrapper.recordEvent(category: .action,
                                     method: .drop,
                                     object: .tab,
                                     value: .tabTray)
        if let groupedTabManager = groupedTabManager(for: uuid, isPrivateMode: moveTabData.isPrivate) {
            moveTabInSelectedTabGroup(moveTabData, tabManager: groupedTabManager)
        } else {
            tabManager?.reorderTabs(isPrivate: moveTabData.isPrivate,
                                    fromIndex: moveTabData.originIndex,
                                    toIndex: moveTabData.destinationIndex)
        }

        let model = getTabsDisplayModel(for: moveTabData.isPrivate, uuid: uuid)
        let action = TabPanelMiddlewareAction(tabDisplayModel: model,
                                              windowUUID: uuid,
                                              actionType: TabPanelMiddlewareActionType.refreshTabs)
        store.dispatch(action)
    }

    /// Async close single tab. If is the last tab the Tab Tray is dismissed and undo
    /// option is presented in Homepage
    ///
    /// - Parameters:
    ///   - tabUUID: UUID of the tab to be closed/removed
    /// - Returns: If is the last tab to be closed used to trigger dismissTabTray action
    private func closeTab(with tabUUID: TabUUID, uuid: WindowUUID, isPrivate: Bool) -> Bool {
        tabsPanelTelemetry.tabClosed(mode: isPrivate ? .private : .normal)
        guard let tabManager = tabManager(for: uuid) else { return false }
        // In non-private mode, if:
        //      A) the last normal active tab is closed, or
        //      B) the last of ALL normal tabs are closed (i.e. all tabs are inactive and closed at once),
        // then we want to close the tray.
        let isLastActiveTab = isPrivate
                            ? tabManager.privateTabs.count == 1
                            : tabManager.normalTabs.count == 1
        tabManager.removeTab(tabUUID)
        return isLastActiveTab
    }

    /// Close tab and trigger refresh
    /// - Parameter tabUUID: UUID of the tab to be closed/removed
    private func closeTabFromTabPanel(with tabUUID: TabUUID, uuid: WindowUUID, isPrivate: Bool) {
        guard let tabManager = tabManager(for: uuid) else { return }
        let shouldDismiss = closeTab(with: tabUUID, uuid: uuid, isPrivate: isPrivate)
        triggerRefresh(uuid: uuid, isPrivate: isPrivate)

        if isPrivate && tabManager.privateTabs.isEmpty {
            let didLoadAction = TabPanelViewAction(panelType: isPrivate ? .privateTabs : .tabs,
                                                   windowUUID: uuid,
                                                   actionType: TabPanelViewActionType.tabPanelDidLoad)
            store.dispatch(didLoadAction)
        } else if shouldDismiss {
            let dismissAction = TabTrayAction(windowUUID: uuid,
                                              actionType: TabTrayActionType.dismissTabTray)
            store.dispatch(dismissAction)

            addNewNormalTabIfSelectedIsPrivate(uuid: uuid)
        }
    }

    private func setBookmarkQuickActions(with shareItem: ShareItem?, uuid: WindowUUID) {
        guard let shareItem else { return }

        var userData = [QuickActionInfos.tabURLKey: shareItem.url]
        if let title = shareItem.title {
            userData[QuickActionInfos.tabTitleKey] = title
        }

        QuickActionsImplementation().addDynamicApplicationShortcutItemOfType(.openLastBookmark,
                                                                             withUserData: userData,
                                                                             toApplication: .shared)
        TelemetryWrapper.recordEvent(category: .action,
                                     method: .add,
                                     object: .bookmark,
                                     value: .tabTray)
    }

    /// Trigger refreshTabs action after a change in `TabManager`
    private func triggerRefresh(uuid: WindowUUID, isPrivate: Bool) {
        let model = getTabsDisplayModel(for: isPrivate, uuid: uuid)
        let action = TabPanelMiddlewareAction(tabDisplayModel: model,
                                              windowUUID: uuid,
                                              actionType: TabPanelMiddlewareActionType.refreshTabs)
        store.dispatch(action)
    }

    private func closeAllTabs(state: AppState, uuid: WindowUUID) {
        let tabManager = tabManager(for: uuid)
        guard let tabsState = state.componentState(TabsPanelState.self, for: .tabsPanel, window: uuid) else { return }

        tabsPanelTelemetry.closeAllTabsSheetOptionSelected(option: .all, mode: tabsState.isPrivateMode ? .private : .normal)
        tabManager?.removeAllTabs(isPrivateMode: tabsState.isPrivateMode)

        triggerRefresh(uuid: uuid, isPrivate: tabsState.isPrivateMode)

        if !tabsState.isPrivateMode {
            addNewNormalTabIfSelectedIsPrivate(uuid: uuid)
            let dismissAction = TabTrayAction(windowUUID: uuid,
                                              actionType: TabTrayActionType.dismissTabTray)
            store.dispatch(dismissAction)
        }
    }

    private func deleteNormalTabsOlderThan(period: TabsDeletionPeriod, uuid: WindowUUID) {
        tabsPanelTelemetry.deleteNormalTabsSheetOptionSelected(period: period)
        let tabManager = tabManager(for: uuid)
        tabManager?.removeNormalTabsOlderThan(period: period, currentDate: .now)

        // We are not closing the tab tray, so we need to refresh the tabs on screen
        let model = getTabsDisplayModel(for: false, uuid: uuid)
        let refreshAction = TabPanelMiddlewareAction(tabDisplayModel: model,
                                                     windowUUID: uuid,
                                                     actionType: TabPanelMiddlewareActionType.refreshTabs)
        store.dispatch(refreshAction)
    }

    /// Adds a new non-private tab if the currently selected tab is private.
    /// Used to ensure a normal tab exists when exiting or exhausting private tabs.
    /// - Parameter uuid: The window identifier.
    private func addNewNormalTabIfSelectedIsPrivate(uuid: WindowUUID) {
        let tabManager = tabManager(for: uuid)
        if let selectedTab = tabManager?.selectedTab, selectedTab.isPrivate {
            tabManager?.addTab(nil, isPrivate: false)
        }
    }

    private func didTapLearnMoreAboutPrivate(with urlRequest: URLRequest, uuid: WindowUUID) {
        addNewTab(withRequest: urlRequest, isPrivate: true, showOverlay: false, for: uuid)
    }

    private func selectTab(
        for tabUUID: TabUUID,
        uuid: WindowUUID,
        panelType: TabTrayPanelType,
        selectedTabIndex: Int?
    ) {
        let tabManager = tabManager(for: uuid)
        guard let tab = tabManager?.getTabForUUID(uuid: tabUUID) else { return }

        tabManager?.selectTab(tab)

        tabsPanelTelemetry.tabSelected(at: selectedTabIndex, mode: panelType.modeForTelemetry)

        let action = TabTrayAction(windowUUID: uuid,
                                   actionType: TabTrayActionType.dismissTabTray)
        store.dispatch(action)
    }

    private func tabManager(for uuid: WindowUUID) -> TabManager? {
        guard uuid != .unavailable, let tabManager = windowManager.tabManager(for: uuid)  else {
            assertionFailure()
            logger.log("Unexpected or unavailable window UUID for requested TabManager.", level: .fatal, category: .tabs)
            return nil
        }

        return tabManager
    }

    // MARK: - Tab Peek

    private func didLoadTabPeek(tabID: TabUUID, uuid: WindowUUID) {
        let tabManager = tabManager(for: uuid)
        let tab = tabManager?.getTabForUUID(uuid: tabID)
        let urlString = tab?.url?.saveableURL.absoluteString ?? ""

        getIsBookmarked(url: urlString, dataQueue: .main) { isBookmarked in
            // FXIOS-13228 It should be safe to assumeIsolated here because of `.main` queue above
            MainActor.assumeIsolated {
                let canBeSaved = self.canTabBeSavedToBookmarks(tab: tab, isBookmarked: isBookmarked, urlString: urlString)
                let isSyncEnabled = self.profile.hasSyncableAccount()

                let model = TabPeekModel(canTabBeSaved: canBeSaved,
                                         canTabBeRemoved: isBookmarked,
                                         canCopyURL: self.canAddCopyOption(tab: tab, urlString: urlString),
                                         isSyncEnabled: isSyncEnabled,
                                         screenshot: tab?.screenshot ?? UIImage(),
                                         accessiblityLabel: tab?.webView?.accessibilityLabel ?? "")
                let action = TabPeekAction(tabPeekModel: model,
                                           windowUUID: uuid,
                                           actionType: TabPeekActionType.loadTabPeek)
                store.dispatch(action)
            }
        }
    }

    private func canTabBeSavedToBookmarks(tab: Tab?, isBookmarked: Bool, urlString: String) -> Bool {
        guard let tab else { return false }

        // Can be saved only if it is not already bookmarked, the URL is not too long (database restriction),
        // and it is not a homepage (FxHome) tab or empty url
        return !isBookmarked && !tab.urlIsTooLong && !tab.isFxHomeTab && !urlString.isEmpty
    }

    private func canAddCopyOption(tab: Tab?, urlString: String) -> Bool {
        guard let tab else { return false }

        // the option is not available if is homepage (FxHome) tab or empty url
        return !tab.isFxHomeTab && !urlString.isEmpty
    }

    private func copyURL(tabID: TabUUID, uuid: WindowUUID) {
        let tabManager = tabManager(for: uuid)
        UIPasteboard.general.url = tabManager?.getTabForUUID(uuid: tabID)?.canonicalURL
    }

    private func tabPeekCloseTab(with tabID: TabUUID, uuid: WindowUUID, isPrivate: Bool) {
        closeTabFromTabPanel(with: tabID, uuid: uuid, isPrivate: isPrivate)
    }

    private func changePanel(_ panel: TabTrayPanelType, appState: AppState, uuid: WindowUUID) {
        tabsPanelTelemetry.tabModeSelected(mode: panel.modeForTelemetry)
        let isPrivate = panel == TabTrayPanelType.privateTabs
        let tabState = self.getTabsDisplayModel(for: isPrivate, uuid: uuid)
        if panel != .syncedTabs {
            let action = TabPanelMiddlewareAction(tabDisplayModel: tabState,
                                                  windowUUID: uuid,
                                                  actionType: TabPanelMiddlewareActionType.didChangeTabPanel)
            store.dispatch(action)
        }
    }

    // MARK: - Main menu actions
    private func resolveMainMenuActions(with action: MainMenuAction, appState: AppState) {
        switch action.actionType {
        case MainMenuActionType.tapToggleUserAgent:
            changeUserAgent(forWindow: action.windowUUID)
        case MainMenuMiddlewareActionType.requestTabInfo, MainMenuActionType.viewWillTransition:
            handleDidInstantiateViewAction(action: action)
        case MainMenuMiddlewareActionType.requestTabInfoForSiteProtectionsHeader:
            provideTabInfoForSiteProtectionsHeader(forWindow: action.windowUUID)
        case MainMenuActionType.tapAddToBookmarks:
            guard let tabID = action.tabID else { return }
            let shareItem = createShareItem(with: tabID, and: action.windowUUID)
            addToBookmarks(shareItem)

            guard let shareItem else { return }
            store.dispatch(
                GeneralBrowserAction(
                    toastType: .addBookmark(urlString: shareItem.url),
                    windowUUID: action.windowUUID,
                    actionType: GeneralBrowserActionType.showToast
                )
            )
        case MainMenuActionType.tapAddToShortcuts:
            addToShortcuts(with: action.tabID, uuid: action.windowUUID)
        case MainMenuActionType.tapRemoveFromShortcuts:
            removeFromShortcuts(with: action.tabID, uuid: action.windowUUID)

        default:
            break
        }
    }

    private func changeUserAgent(forWindow windowUUID: WindowUUID) {
        guard let selectedTab = tabManager(for: windowUUID)?.selectedTab else { return }

        if let url = selectedTab.url {
            // When the user changes user agent do the new request using the original URL
            let originalURL = InternalURL(url)?.originalURLFromErrorPage ?? url
            selectedTab.toggleChangeUserAgent(originalURL: originalURL)
            Tab.ChangeUserAgent.updateDomainList(
                forUrl: originalURL,
                isChangedUA: selectedTab.changedUserAgent,
                isPrivate: selectedTab.isPrivate
            )
        }
    }

    /// A helper struct for getting tab info for the main menu
    private struct ProfileTabInfo {
        let isBookmarked: Bool
        let isInReadingList: Bool
        let isPinned: Bool
    }

    private func provideTabInfo(forWindow windowUUID: WindowUUID, accountData: AccountData) {
        guard let selectedTab = tabManager(for: windowUUID)?.selectedTab else {
            logger.log(
                "Attempted to get `selectedTab` but it was `nil` when in shouldn't be",
                level: .fatal,
                category: .tabs
            )
            return
        }
        dispatchDefaultTabInfo(windowUUID: windowUUID, selectedTab: selectedTab, accountData: accountData)
        let isSummarizerEnabled = isSummarizerEnabled
        fetchProfileTabInfo(for: selectedTab.url) { [weak self] profileTabInfo in
            assert(Thread.isMainThread)
            if isSummarizerEnabled, !selectedTab.isFxHomeTab {
                Task {
                    guard let webView = selectedTab.webView else { return }
                    let summarizerConfig = await self?.summarizerConfigFactory.makeConfiguration(from: webView)
                    self?.dispatchTabInfo(
                        info: profileTabInfo,
                        selectedTab: selectedTab,
                        windowUUID: windowUUID,
                        accountData: accountData,
                        canSummarize: summarizerConfig != nil,
                        summarizerConfig: summarizerConfig
                    )
                    self?.provideProfileImage(forWindow: windowUUID, accountData: accountData)
                }
            } else {
                self?.dispatchTabInfo(
                    info: profileTabInfo,
                    selectedTab: selectedTab,
                    windowUUID: windowUUID,
                    accountData: accountData,
                    canSummarize: false
                )
                self?.provideProfileImage(forWindow: windowUUID, accountData: accountData)
            }
        }
    }

    @MainActor
    private func provideProfileImage(forWindow windowUUID: WindowUUID, accountData: AccountData) {
        if let iconURL = accountData.iconURL {
            GeneralizedImageFetcher().getImageFor(url: iconURL) { [weak self] image in
                ensureMainThread {
                    self?.dispatchProfileImage(
                        windowUUID: windowUUID,
                        profileImage: image
                    )
                }
            }
        }
    }

    private func dispatchDefaultTabInfo(windowUUID: WindowUUID, selectedTab: Tab, accountData: AccountData) {
        self.dispatchTabInfo(
            info: ProfileTabInfo(isBookmarked: false, isInReadingList: false, isPinned: false),
            selectedTab: selectedTab,
            windowUUID: windowUUID,
            accountData: accountData,
            canSummarize: false,
            summarizerConfig: nil
        )
    }

    private func fetchProfileTabInfo(
        for tabURL: URL?,
        dataLoadingCompletion: (@MainActor (ProfileTabInfo) -> Void)?
    ) {
        guard let tabURL = tabURL else {
            dataLoadingCompletion?(
                ProfileTabInfo(
                    isBookmarked: false,
                    isInReadingList: false,
                    isPinned: false
                )
            )
            return
        }

        let url = tabURL.saveableURL.absoluteString

        let group = DispatchGroup()
        let dataQueue = DispatchQueue.global()

        // TODO: FXIOS-13675 These should be made actually threadsafe
        nonisolated(unsafe) var isBookmarkedResult = false
        nonisolated(unsafe) var isPinnedResult = false
        nonisolated(unsafe) var isInReadingListResult = false

        group.enter()
        getIsBookmarked(url: url, dataQueue: dataQueue) { result in
            isBookmarkedResult = result
            group.leave()
        }

        group.enter()
        getIsPinned(url: url, dataQueue: dataQueue) { result in
            isPinnedResult = result
            group.leave()
        }

        group.enter()
        getIsInReadingList(url: url, dataQueue: dataQueue) { result in
            isInReadingListResult = result
            group.leave()
        }

        group.notify(queue: .main) {
            dataLoadingCompletion?(
                ProfileTabInfo(
                    isBookmarked: isBookmarkedResult,
                    isInReadingList: isInReadingListResult,
                    isPinned: isPinnedResult
                )
            )
        }
    }

    private func dispatchTabInfo(
        info: ProfileTabInfo,
        selectedTab: Tab,
        windowUUID: WindowUUID,
        accountData: AccountData,
        canSummarize: Bool,
        summarizerConfig: SummarizerConfig? = nil
    ) {
        let toolbarState = store.state.componentState(ToolbarState.self, for: .toolbar, window: windowUUID)
        let translationConfig = toolbarState?.addressToolbar.translationConfiguration
        store.dispatch(
            MainMenuAction(
                windowUUID: windowUUID,
                actionType: MainMenuActionType.updateCurrentTabInfo,
                currentTabInfo: MainMenuTabInfo(
                    tabID: selectedTab.tabUUID,
                    url: selectedTab.url,
                    canonicalURL: selectedTab.canonicalURL?.displayURL,
                    isHomepage: selectedTab.isFxHomeTab,
                    isDefaultUserAgentDesktop: UserAgent.isDesktop(ua: UserAgent.getUserAgent()),
                    hasChangedUserAgent: selectedTab.changedUserAgent,
                    zoomLevel: selectedTab.pageZoom,
                    readerModeConfiguration: ReaderModeConfiguration(
                        isAvailable: selectedTab.readerModeAvailableOrActive,
                        isActive: selectedTab.readerModeState == .active
                    ),
                    summaryIsAvailable: canSummarize,
                    summarizerConfig: summarizerConfig,
                    isBookmarked: info.isBookmarked,
                    isInReadingList: info.isInReadingList,
                    isPinned: info.isPinned,
                    accountData: accountData,
                    translationConfiguration: translationConfig
                )
            )
        )
    }

    private func dispatchProfileImage(
        windowUUID: WindowUUID,
        profileImage: UIImage?
    ) {
        store.dispatch(
            MainMenuAction(
                windowUUID: windowUUID,
                actionType: MainMenuActionType.updateProfileImage,
                accountProfileImage: profileImage
            )
        )
    }

    private func handleDidInstantiateViewAction(action: MainMenuAction) {
        let accountData = getAccountData()
        provideTabInfo(forWindow: action.windowUUID, accountData: accountData)
    }

    private func getAccountData() -> AccountData {
        let rustAccount = RustFirefoxAccounts.shared

        switch rustAccount.accountTransition {
        case .signingOut:
            return AccountData(title: .MainMenu.Account.SigningOutTitle, subtitle: nil)
        case .idle:
            break
        }

        let needsReAuth = rustAccount.accountNeedsReauth()

        if let userProfile = rustAccount.userProfile {
            let title: String = {
                return userProfile.displayName ?? userProfile.email
            }()

            let subtitle: String? = needsReAuth ?
                .MainMenu.Account.SyncErrorDescription : .MainMenu.Account.SignedInDescription

            var iconURL: URL?
            if let str = rustAccount.userProfile?.avatarUrl,
               let url = URL(string: str) {
                iconURL = url
            }

            return AccountData(title: title,
                               subtitle: subtitle,
                               needsReAuth: needsReAuth,
                               iconURL: iconURL)
        }
        return defaultAccountData()
    }

    private func defaultAccountData() -> AccountData {
        return AccountData(title: .MainMenu.Account.SignedOutTitle,
                           subtitle: .MainMenu.Account.SignedOutDescriptionV2,
                           needsReAuth: nil,
                           iconURL: nil)
    }

    private func getIsBookmarked(
        url: String,
        dataQueue: DispatchQueue,
        completion: @escaping @Sendable (Bool) -> Void
    ) {
        profile.places.isBookmarked(url: url).uponQueue(dataQueue) { result in
            completion(result.successValue ?? false)
        }
    }

    private func getIsPinned(
        url: String,
        dataQueue: DispatchQueue,
        completion: @escaping @Sendable (Bool) -> Void
    ) {
        profile.pinnedSites.isPinnedTopSite(url).uponQueue(dataQueue) { result in
            completion(result.successValue ?? false)
        }
    }

    private func getIsInReadingList(
        url: String,
        dataQueue: DispatchQueue,
        completion: @escaping @Sendable (Bool) -> Void
    ) {
        profile.readingList.getRecordWithURL(url).uponQueue(dataQueue) { result in
            completion(result.successValue != nil)
        }
    }

    private func provideTabInfoForSiteProtectionsHeader(forWindow windowUUID: WindowUUID) {
        guard let selectedTab = tabManager(for: windowUUID)?.selectedTab else {
            logger.log(
                "Attempted to get `selectedTab` but it was `nil` when in shouldn't be",
                level: .fatal,
                category: .tabs
            )
            return
        }

        let title: String
        if InternalURL(selectedTab.url)?.isErrorPage == true {
            title = selectedTab.url?.siteURL.shortDisplayString ?? ""
        } else {
            title = selectedTab.displayTitle
        }

        let subtitle: String?
        if selectedTab.url?.isReaderModeURL == true {
            subtitle = .MainMenu.SiteProtection.ReaderModeSubtitle
        } else {
            subtitle = selectedTab.url?.siteURL.baseDomain
        }

        store.dispatch(
            MainMenuAction(
                windowUUID: windowUUID,
                actionType: MainMenuActionType.updateSiteProtectionsHeader,
                siteProtectionsData: SiteProtectionsData(
                    title: title,
                    subtitle: subtitle,
                    image: selectedTab.url?.siteURL.absoluteString,
                    state: getSiteProtectionState(for: selectedTab)
                )
            )
        )
    }

    private func getSiteProtectionState(for selectedTab: Tab) -> SiteProtectionsState {
        let isContentBlockingConfigEnabled = profile.prefs.boolForKey(ContentBlockingConfig.Prefs.EnabledKey) ?? true
        guard let url = selectedTab.url?.siteURL,
              !ContentBlocker.shared.isSafelisted(url: url),
              isContentBlockingConfigEnabled else { return .off }

        if !selectedTab.isSecure {
            return .notSecure
        }

        return .on
    }

    // MARK: - Homepage Related Actions
    private func resolveHomepageActions(with action: Action) {
        switch action.actionType {
        case HomepageActionType.viewWillAppear,
            HomepageMiddlewareActionType.jumpBackInLocalTabsUpdated,
            TopTabsActionType.didTapNewTab,
            TopTabsActionType.didTapCloseTab:
            dispatchRecentlyAccessedTabsAction(forWindowUUID: action.windowUUID)
        case JumpBackInActionType.tapOnCell:
            guard let jumpBackInAction = action as? JumpBackInAction,
                  let tab = jumpBackInAction.tab else { return }
            tabManager(for: action.windowUUID)?.selectTab(tab)
        default:
            break
        }
    }

    // MARK: - Tab Manager Helper functions
    private func createShareItem(with tabID: TabUUID, and uuid: WindowUUID) -> ShareItem? {
        let tabManager = tabManager(for: uuid)
        guard let tab = tabManager?.getTabForUUID(uuid: tabID),
              let url = tab.url,
                  !url.saveableURL.absoluteString.isEmpty
        else { return nil }

        let urlToBookmark = url.saveableURL.absoluteString

        var title = tab.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty || InternalURL(url)?.isErrorPage == true {
            title = urlToBookmark
        }
        return ShareItem(url: urlToBookmark, title: title)
    }

    private func addToBookmarks(_ shareItem: ShareItem?) {
        guard let shareItem else { return }

        Task {
            await self.bookmarksSaver.createBookmark(url: shareItem.url, title: shareItem.title, position: 0)
        }

        var userData = [QuickActionInfos.tabURLKey: shareItem.url]
        if let title = shareItem.title {
            userData[QuickActionInfos.tabTitleKey] = title
        }
        QuickActionsImplementation().addDynamicApplicationShortcutItemOfType(.openLastBookmark,
                                                                             withUserData: userData,
                                                                             toApplication: .shared)
    }

    func removeBookmark(with tabID: TabUUID, uuid: WindowUUID) {
        let tabManager = tabManager(for: uuid)
        guard let tab = tabManager?.getTabForUUID(uuid: tabID),
              let url = tab.url,
                  !url.saveableURL.absoluteString.isEmpty
        else { return }

        let urlToBookmark = url.saveableURL.absoluteString

        profile.places.deleteBookmarksWithURL(url: urlToBookmark)
            .uponQueue(.main) { result in
                // FXIOS-13228 It should be safe to assumeIsolated here because of `.main` queue above
                MainActor.assumeIsolated {
                    guard result.isSuccess else { return }
                    Self.removeBookmarkShortcut(withBookmarksHandler: self.bookmarksHandler)
                }
            }
    }

    private func addToShortcuts(with tabID: TabUUID?, uuid: WindowUUID) {
        let tabManager = tabManager(for: uuid)
        guard let tabID = tabID,
              let tab = tabManager?.getTabForUUID(uuid: tabID),
              let url = tab.url?.saveableURL.absoluteString
        else { return }

        let site = Site.createBasicSite(url: url, title: tab.displayTitle)

        profile.pinnedSites.addPinnedTopSite(site)
        store.dispatch(
            TopSitesAction(
                shortcutPinnedSource: .appMenu,
                windowUUID: uuid,
                actionType: TopSitesActionType.shortcutPinned
            )
        )
    }

    private func removeFromShortcuts(with tabID: TabUUID?, uuid: WindowUUID) {
        let tabManager = tabManager(for: uuid)
        guard let tabID = tabID,
              let tab = tabManager?.getTabForUUID(uuid: tabID),
              let url = tab.url?.saveableURL.absoluteString
        else { return }

        let site = Site.createBasicSite(url: url, title: tab.displayTitle)

        profile.pinnedSites.removeFromPinnedTopSites(site)
        store.dispatch(
            TopSitesAction(
                shortcutUnpinnedSource: .appMenu,
                windowUUID: uuid,
                actionType: TopSitesActionType.shortcutUnpinned
            )
        )
    }

    private func preserveTabs(uuid: WindowUUID) {
        tabManager(for: uuid)?.preserveTabs()
    }

    /// Sends out updated recent tabs which is currently used for the homepage jumpBackIn section
    private func dispatchRecentlyAccessedTabsAction(forWindowUUID windowUUID: WindowUUID) {
        guard let tabManager = tabManager(for: windowUUID) else { return }
        let recentTabs = tabManager.recentlyAccessedNormalTabs
        store.dispatch(
            TabManagerAction(
                recentTabs: recentTabs,
                windowUUID: windowUUID,
                actionType: TabManagerMiddlewareActionType.fetchedRecentTabs
            )
        )
    }
}
