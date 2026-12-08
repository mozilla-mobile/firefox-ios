// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import SwiftUI
import UIKit

extension TabTrayViewController {
    private var normalTabsView: TabDisplayView? {
        tabDisplayView(for: .tabs)
    }

    /// The normal tabs panel's state, which holds the window's tab groups.
    private var tabGroupsState: TabsPanelState? {
        normalTabsView?.sourceState
    }

    private var shownTabIDs: [TabUUID] {
        (tabGroupsState?.tabsInSelectedTabGroup ?? []).map(\.tabUUID)
    }

    var tabGroupShareURLs: [URL] {
        (tabGroupsState?.tabsInSelectedTabGroup ?? []).compactMap { $0.url?.displayURL }
    }

    private func tabDisplayView(for panelType: TabTrayPanelType) -> TabDisplayView? {
        childPanelControllers.compactMap { $0.topViewController as? TabDisplayPanelViewController }
            .first { $0.panelType == panelType }?.tabDisplayView
    }

    func setupTabGroupsUI() {
        guard TabGroupsFeatureFlag.isEnabled, usesTabGroups, tabGroupsTopHost == nil else { return }
        for panelType in [TabTrayPanelType.tabs, .privateTabs] {
            tabDisplayView(for: panelType)?.onSelectionChange = { [weak self] in self?.refreshTabGroupsUI() }
        }
        normalTabsView?.onCreateGroupForTab = { [weak self] id in
            self?.showGroupEditor(tabIDs: [id])
        }
        tabGroupsNativeToolbar = TabGroupsTrayNativeToolbar { [weak self] in self?.handleTabGroupsBarAction($0) }
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        tabGroupsTopHost = host
        addChild(host)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        let topConstraint = host.view.topAnchor.constraint(
            equalTo: view.safeAreaLayoutGuide.topAnchor,
            constant: TabGroupsTrayBarMetrics.topPadding(for: traitCollection))
        tabGroupsTopHostTopConstraint = topConstraint
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topConstraint,
            host.view.heightAnchor.constraint(greaterThanOrEqualToConstant: TabGroupsTrayBarMetrics.topHeight)
        ])
        host.didMove(toParent: self)
        refreshTabGroupsUI()
    }

    func refreshTabGroupsUI() {
        guard TabGroupsFeatureFlag.isEnabled, usesTabGroups, let topHost = tabGroupsTopHost else { return }
        let group = tabGroupsState?.selectedTabGroup
        let groupTabCount = tabGroupsState?.tabsInSelectedTabGroup.count ?? 0
        let displayView = normalTabsView
        let selectedCount = tabTrayState.selectedPanel == .tabs && displayView?.isSelectingTabs == true
            ? displayView?.selectedTabIDs.count : nil
        let theme = retrieveTheme()
        let isDefaultGroup = group.map { TabGroupColorPalette.isDefault($0.color) } == true
        let colors = TabGroupsTrayBarViewModel.Colors.themed(
            theme, isDefaultGroup: tabTrayState.selectedPanel == .tabs && isDefaultGroup)
        let selectedPanel = tabTrayState.selectedPanel
        let countTitle = tabGroupsCountTitle(groupTabCount)
        let model = TabGroupsTrayBarViewModel(
            destinationTitle: group?.title ?? countTitle,
            isGroupSelected: group != nil && selectedPanel == .tabs,
            selectedPanel: selectedPanel,
            doneAccessibilityLabel: String.TabGroups.Accessibility.DoneButton,
            addTabAccessibilityLabel: String.TabGroups.Accessibility.NewTabButton,
            finishSelectionAccessibilityLabel: String.TabGroups.Accessibility.DoneButton,
            colors: colors,
            groupIcon: group?.icon,
            groupColor: group.map { Color(TabGroupColorPalette.color(for: $0.color, theme: theme)) },
            selectedTabCount: selectedCount)
        let menuModel = TabGroupsContextMenuViewModel(
            destinationTitle: model.destinationTitle,
            showsGroupActions: group != nil,
            tabCount: groupTabCount,
            moreAccessibilityLabel: String.TabGroups.Accessibility.OptionsButton,
            colors: colors)
        topHost.rootView = TabGroupsTrayUI(model: model,
                                           menuModel: menuModel,
                                           pickerModel: makeTabGroupsPickerModel(),
                                           privateTabCount: tabDisplayView(for: .privateTabs)?.sourceState.tabs.count ?? 0,
                                           otherWindowTabGroupIDs: tabGroupsState?.otherWindowTabGroupIDs ?? [],
                                           onAction: { [weak self] in self?.handleTabGroupsTrayUIAction($0) }).header()
        let profile: Profile = AppContainer.shared.resolve()
        let canSync = selectedPanel == .syncedTabs && profile.hasSyncableAccount()
        tabGroupsNativeToolbar?.update(viewModel: model, syncTabsTitle: canSync ? syncTabsTitle : nil)
        updateToolbarItems()
        topHost.view.isHidden = tabTrayState.isSyncTabsPanel
        if let selectionView = tabGroupsSelectionDisplayView, let displayView {
            selectionView.applyTheme(theme: theme)
            selectionView.updateSelectedTabsPreview(from: displayView.sourceState)
            tabGroupsSelectionHost?.rootView = selectedTabsSheet(displayView: selectionView,
                                                                 colors: colors,
                                                                 tint: model.activeTint)
        }
    }

    private func tabGroupsCountTitle(_ count: Int) -> String {
        String(format: String.TabGroups.UngroupedTabsTitle, count.formatted())
    }

    func handleTabGroupsTrayUIAction(_ action: TabGroupsTrayUIAction) {
        switch action {
        case .bar(let action):
            handleTabGroupsBarAction(action)
        case .picker(let action):
            handleTabGroupsPickerAction(action)
        case .menu(let action):
            handleTabGroupsMenuAction(action)
        case .closeSelectedTabs:
            closeSelectedTabs()
        case .moveSelectedTabs(let groupID):
            moveSelectedTabs(to: groupID)
        case .closeAllPrivateTabs:
            guard TabGroupsFeatureFlag.isEnabled, tabTrayState.selectedPanel == .privateTabs else { return }
            requestCloseAllTabs()
        }
    }

    func handleTabGroupsBarAction(_ action: TabGroupsTrayBarAction) {
        guard TabGroupsFeatureFlag.isEnabled else { return }
        switch action {
        case .addTab:
            if tabTrayState.selectedPanel == .syncedTabs { didSelectSection(panelType: .tabs) }
            newTabButtonTapped()
        case .syncTabs:
            syncTabsTapped()
        case .selectPanel(let panel):
            normalTabsView?.isSelectingTabs = false
            let panelType: TabTrayPanelType = switch panel {
            case .tabs: .tabs
            case .privateTabs: .privateTabs
            case .syncedTabs: .syncedTabs
            }
            didSelectSection(panelType: panelType)
        case .done:
            doneButtonTapped()
        case .finishSelection:
            normalTabsView?.isSelectingTabs = false
            refreshTabGroupsUI()
        case .toggleSelectAll:
            normalTabsView?.toggleSelectionOfAllTabs()
        case .showSelections:
            showSelectedTabs()
        case .createGroupFromSelection:
            let ids = normalTabsView?.selectedTabIDs ?? []
            if !ids.isEmpty { showGroupEditor(tabIDs: Array(ids)) }
        }
    }

    private func closeSelectedTabs() {
        guard TabGroupsFeatureFlag.isEnabled, let ids = normalTabsView?.selectedTabIDs, !ids.isEmpty else { return }
        let orderedIDs = (tabGroupsState?.tabs ?? []).map(\.tabUUID).filter { ids.contains($0) }
        normalTabsView?.isSelectingTabs = false
        store.dispatch(TabGroupsAction.closeTabs(orderedIDs), forWindowUUID: windowUUID)
    }

    func moveSelectedTabs(to groupID: TabGroupID?) {
        guard TabGroupsFeatureFlag.isEnabled, tabGroupsState?.selectedTabGroupID != groupID,
              let ids = normalTabsView?.selectedTabIDs, !ids.isEmpty else { return }
        let orderedIDs = (tabGroupsState?.tabs ?? []).map(\.tabUUID).filter { ids.contains($0) }
        normalTabsView?.isSelectingTabs = false
        store.dispatch(TabGroupsAction.moveSelectedTabs(orderedIDs, toGroup: groupID), forWindowUUID: windowUUID)
    }

    private func showSelectedTabs() {
        guard let source = normalTabsView, !source.selectedTabIDs.isEmpty else { return }
        let displayView = TabDisplayView(panelType: .tabs, state: source.sourceState, windowUUID: windowUUID)
        displayView.selectionProvider = { [weak source] in source?.selectedTabIDs ?? [] }
        displayView.onToggleSelection = { [weak source] in source?.toggleTabSelection($0) }
        displayView.isSelectingTabs = true
        displayView.showsOnlySelectedTabs = true
        displayView.applyTheme(theme: retrieveTheme())
        displayView.refreshGroupFilter()
        tabGroupsSelectionDisplayView = displayView
        let theme = retrieveTheme()
        let group = tabGroupsState?.selectedTabGroup
        let colors = TabGroupsTrayBarViewModel.Colors.themed(
            theme, isDefaultGroup: group.map { TabGroupColorPalette.isDefault($0.color) } == true)
        let tint = group.map { Color(TabGroupColorPalette.color(for: $0.color, theme: theme)) } ?? colors.emphasis
        tabGroupsSelectionHost = navigationHandler?.showSelectedTabs(
            selectedTabsSheet(displayView: displayView, colors: colors, tint: tint))
    }

    private func selectedTabsSheet(displayView: TabDisplayView,
                                   colors: TabGroupsTrayBarViewModel.Colors,
                                   tint: Color) -> AnyView {
        AnyView(TabGroupsSelectedTabsSheet(selectedTabCount: normalTabsView?.selectedTabIDs.count ?? 0,
                                           colors: colors,
                                           tint: tint,
                                           onDone: { [weak self] in self?.navigationHandler?.dismissSelectedTabs() }) {
            TabGroupsSelectedTabsContent(displayView: displayView)
        })
    }

    private func makeTabGroupsPickerModel() -> TabGroupsPickerViewModel {
        let theme = retrieveTheme()
        let state = tabGroupsState
        let ungroupedCount = state?.tabs.filter { $0.groupID == nil }.count ?? 0
        let destinations: [TabGroupsPickerViewModel.Destination] = [
            .init(id: "mobile", title: tabGroupsCountTitle(ungroupedCount), kind: .device)
        ] + (state?.tabGroups ?? []).map {
            .init(id: $0.id.uuidString,
                  title: $0.title,
                  kind: .group,
                  icon: $0.icon,
                  color: Color($0.color.uiColor))
        }
        return TabGroupsPickerViewModel(
            accentColor: Color(theme.colors.actionPrimary),
            destinations: destinations,
            selectedDestinationID: state?.selectedTabGroupID?.uuidString ?? "mobile")
    }

    private func handleTabGroupsPickerAction(_ action: TabGroupsPickerAction) {
        guard TabGroupsFeatureFlag.isEnabled else { return }
        switch action {
        case .selectDestination(let id):
            selectTabGroup(id == "mobile" ? nil : UUID(uuidString: id))
        case .createEmptyGroup:
            showGroupEditor()
        }
    }

    func selectTabGroup(_ groupID: TabGroupID?) {
        guard TabGroupsFeatureFlag.isEnabled else { return }
        store.dispatch(TabGroupsAction.selectTabGroup(groupID), forWindowUUID: windowUUID)
    }

    private func showGroupEditor(group: TabGroup? = nil, tabIDs: [TabUUID] = []) {
        guard TabGroupsFeatureFlag.isEnabled else { return }
        navigationHandler?.showTabGroupEditor(group: group) { [weak self] name, icon, color in
            guard let self, TabGroupsFeatureFlag.isEnabled else { return }
            let action: TabGroupsAction = if let group {
                .updateTabGroup(group.id, name: name, icon: icon, color: color)
            } else {
                .createTabGroup(name: name, icon: icon, color: color, tabIDs: tabIDs)
            }
            self.normalTabsView?.isSelectingTabs = false
            store.dispatch(action, forWindowUUID: self.windowUUID)
        }
    }

    func handleTabGroupsMenuAction(_ action: TabGroupsContextMenuAction) {
        guard TabGroupsFeatureFlag.isEnabled else { return }
        let group = tabGroupsState?.selectedTabGroup
        switch action {
        case .selectTabs:
            normalTabsView?.isSelectingTabs = true
        case .customizeGroup:
            if let group { showGroupEditor(group: group) }
        case .closeTabs:
            store.dispatch(TabGroupsAction.closeTabs(shownTabIDs), forWindowUUID: windowUUID)
        case .closeTabsOlderThan(let age):
            let cutoff = age.dateCutoff(relativeTo: Date())
            store.dispatch(TabGroupsAction.closeTabs(shownTabIDs, lastUsedBefore: cutoff), forWindowUUID: windowUUID)
        case .ungroup:
            if let group { confirmGroupOperation(group, kind: .ungroup) }
        case .deleteGroup:
            if let group { confirmGroupOperation(group, kind: .delete) }
        case .shareGroup:
            let urls = tabGroupShareURLs
            guard !urls.isEmpty else { return }
            navigationHandler?.shareTabGroup(urls: urls, sourceView: tabGroupsTopHost?.view ?? view)
        }
        refreshTabGroupsUI()
    }

    private func confirmGroupOperation(_ group: TabGroup, kind: TabGroupsConfirmationViewModel.Kind) {
        let tabCount = tabGroupsState?.tabs.filter { $0.groupID == group.id }.count ?? 0
        let model = TabGroupsConfirmationViewModel(groupName: group.title, tabCount: tabCount, kind: kind)
        navigationHandler?.showTabGroupConfirmation(model) { [weak self] in
            self?.performGroupOperation(group.id, kind: kind)
        }
    }

    func performGroupOperation(_ groupID: TabGroupID, kind: TabGroupsConfirmationViewModel.Kind) {
        guard TabGroupsFeatureFlag.isEnabled else { return }
        let action: TabGroupsAction = kind == .ungroup ? .ungroupTabGroup(groupID) : .deleteTabGroup(groupID)
        store.dispatch(action, forWindowUUID: windowUUID)
    }
}

private struct TabGroupsSelectedTabsContent: UIViewRepresentable {
    let displayView: TabDisplayView
    func makeUIView(context: Context) -> TabDisplayView { displayView }
    func updateUIView(_ uiView: TabDisplayView, context: Context) {}
}
