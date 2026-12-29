// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Glean

struct TabGroupsTelemetry {
    enum CreationSource: String {
        case tabTrayIconLongPress = "tab_tray_icon_long_press"
        case tabSelected = "tab_selected"
        case tabGroupsMenu = "tab_groups_menu"
        case openInTabGroup = "open_in_tab_group"

        var moveSource: MoveSource {
            switch self {
            case .tabTrayIconLongPress: .tabSelectorLongPress
            case .tabSelected: .selectedAndMoved
            case .tabGroupsMenu, .openInTabGroup: .tabGroupsMenu
            }
        }
    }

    enum SwitchSource: String {
        case tabTrayIconLongPress = "tab_tray_icon_long_press"
        case tabGroupsMenu = "tab_groups_menu"
    }

    enum MoveSource: String {
        case selectedAndMoved = "selected_and_moved"
        case tabGroupsMenu = "tab_groups_menu"
        case tabSelectorLongPress = "tab_selector_long_press"
    }

    enum DeletionSource: String {
        case allTabsMovedOut = "all_tabs_moved_out"
        case threeDotMenuSetting = "three_dot_menu_setting"
    }

    private typealias Metrics = GleanMetrics.TabGroups
    private let gleanWrapper: GleanWrapper

    init(gleanWrapper: GleanWrapper = DefaultGleanWrapper()) {
        self.gleanWrapper = gleanWrapper
    }

    func editorOpened(isEditing: Bool) {
        gleanWrapper.recordEvent(for: isEditing ? Metrics.editFlowStarted : Metrics.creationFlowStarted)
    }

    func editorCancelled(isEditing: Bool) {
        gleanWrapper.recordEvent(for: isEditing ? Metrics.editFlowCancelled : Metrics.creationFlowCancelled)
    }

    func created(source: CreationSource, customized: Bool) {
        gleanWrapper.recordEvent(for: Metrics.created, extras: Metrics.CreatedExtra(source: source.rawValue))
        if customized {
            gleanWrapper.recordEvent(for: Metrics.customizedInCreation)
        }
    }

    func edited() {
        gleanWrapper.recordEvent(for: Metrics.edited)
    }

    func switched(source: SwitchSource) {
        gleanWrapper.recordEvent(for: Metrics.switched, extras: Metrics.SwitchedExtra(source: source.rawValue))
    }

    func menuTapped() {
        gleanWrapper.recordEvent(for: Metrics.tabGroupsMenuTapped)
    }

    func ungrouped() {
        gleanWrapper.recordEvent(for: Metrics.ungrouped)
    }

    func deletionFlowStarted() {
        gleanWrapper.recordEvent(for: Metrics.deletionFlowStarted)
    }

    func deletionFlowCancelled() {
        gleanWrapper.recordEvent(for: Metrics.deletionFlowCancelled)
    }

    func deleted(source: DeletionSource) {
        gleanWrapper.recordEvent(for: Metrics.deleted, extras: Metrics.DeletedExtra(source: source.rawValue))
    }

    func shared() {
        gleanWrapper.recordEvent(for: Metrics.shared)
    }

    @MainActor
    func recordMoves(_ moves: Moves, in manager: TabManager, source: MoveSource) {
        var previousGroups = Set<TabGroupID>()
        for (tab, previous) in moves.tabs where manager.tabGroupID(of: tab) != previous {
            gleanWrapper.recordEvent(for: Metrics.tabMoved, extras: Metrics.TabMovedExtra(source: source.rawValue))
            if let previous {
                previousGroups.insert(previous)
            }
        }
        guard !previousGroups.isEmpty else { return }
        previousGroups.subtract(manager.normalTabs.compactMap(manager.tabGroupID(of:)))
        for _ in previousGroups {
            deleted(source: .allTabsMovedOut)
        }
    }

    @MainActor
    struct Moves {
        fileprivate let tabs: [(Tab, TabGroupID?)]

        init(_ tabIDs: [TabUUID], in manager: TabManager) {
            guard !tabIDs.isEmpty else {
                tabs = []
                return
            }
            let requested = Set(tabIDs)
            tabs = manager.normalTabs.compactMap { tab in
                guard requested.contains(tab.tabUUID) else { return nil }
                return (tab, manager.tabGroupID(of: tab))
            }
        }
    }
}
