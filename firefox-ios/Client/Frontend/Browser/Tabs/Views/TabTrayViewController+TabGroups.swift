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

    private var tabGroupsState: TabsPanelState? {
        normalTabsView?.tabsState
    }

    private var shownTabIDs: [TabUUID] {
        (tabGroupsState?.tabsInSelectedTabGroup ?? []).map(\.tabUUID)
    }

    private var orderedSelectedTabIDs: [TabUUID] {
        let selectedIDs = tabGroupsState?.selectedTabIDs ?? []
        return (tabGroupsState?.tabs ?? []).map(\.tabUUID).filter { selectedIDs.contains($0) }
    }

    var tabGroupShareURLs: [URL] {
        (tabGroupsState?.tabsInSelectedTabGroup ?? []).compactMap { $0.url?.displayURL }
    }

    private func tabDisplayView(for panelType: TabTrayPanelType) -> TabDisplayView? {
        childPanelControllers.compactMap { $0.topViewController as? TabDisplayPanelViewController }
            .first { $0.panelType == panelType }?.tabDisplayView
    }

    func setupTabGroupsUI() {
        guard usesTabGroups, tabGroupsTopHost == nil else { return }
        for panelType in [TabTrayPanelType.tabs, .privateTabs] {
            tabDisplayView(for: panelType)?.onStateChange = { [weak self] in self?.refreshTabGroupsUI() }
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
        guard let topHost = tabGroupsTopHost else { return }
        let selectedPanel = tabTrayState.selectedPanel
        let group = tabGroupsState?.selectedTabGroup
        let groupTabCount = tabGroupsState?.tabsInSelectedTabGroup.count ?? 0
        let selectedCount = selectedPanel == .tabs && tabGroupsState?.isSelectingTabs == true
            ? tabGroupsState?.selectedTabIDs.count : nil
        let theme = retrieveTheme()
        let isDefaultGroup = group.map { TabGroupColorPalette.isDefault($0.color) } == true
        let colors = TabGroupsTrayBarViewModel.Colors.themed(
            theme, isDefaultGroup: selectedPanel == .tabs && isDefaultGroup)
        let countTitle = tabGroupsCountTitle(groupTabCount)
        let model = TabGroupsTrayBarViewModel(
            destinationTitle: group?.title ?? countTitle,
            isGroupSelected: group != nil && selectedPanel == .tabs,
            selectedPanel: selectedPanel,
            doneAccessibilityLabel: String.TabGroups.Accessibility.DoneButton,
            addTabAccessibilityLabel: String.TabGroups.Accessibility.NewTabButton,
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
                                           telemetry: tabGroupsTelemetry,
                                           menuModel: menuModel,
                                           pickerModel: makeTabGroupsPickerModel(),
                                           privateTabCount: tabDisplayView(for: .privateTabs)?.tabsState.tabs.count ?? 0,
                                           onAction: { [weak self] in self?.handleTabGroupsTrayUIAction($0) }).header()
        let profile: Profile = AppContainer.shared.resolve()
        let canSync = selectedPanel == .syncedTabs && profile.hasSyncableAccount()
        tabGroupsNativeToolbar?.update(viewModel: model, syncTabsTitle: canSync ? syncTabsTitle : nil)
        updateToolbarItems()
        topHost.view.isHidden = tabTrayState.isSyncTabsPanel
        if let selectionView = tabGroupsSelectionDisplayView, let state = tabGroupsState {
            selectionView.applyTheme(theme: theme)
            selectionView.updateDisplayedTabs(from: state)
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
            deleteTabsButtonTapped()
        }
    }

    func handleTabGroupsBarAction(_ action: TabGroupsTrayBarAction) {
        switch action {
        case .addTab:
            if tabTrayState.selectedPanel == .syncedTabs { didSelectSection(panelType: .tabs) }
            newTabButtonTapped()
        case .syncTabs:
            syncTabsTapped()
        case .selectPanel(let panel):
            store.dispatch(TabSelectionAction.endSelection, forWindowUUID: windowUUID)
            let panelType: TabTrayPanelType = switch panel {
            case .tabs: .tabs
            case .privateTabs: .privateTabs
            case .syncedTabs: .syncedTabs
            }
            didSelectSection(panelType: panelType)
        case .done:
            doneButtonTapped()
        case .finishSelection:
            store.dispatch(TabSelectionAction.endSelection, forWindowUUID: windowUUID)
        case .toggleSelectAll:
            store.dispatch(TabSelectionAction.toggleAllTabs, forWindowUUID: windowUUID)
        case .showSelections:
            showSelectedTabs()
        case .createGroupFromSelection:
            let ids = orderedSelectedTabIDs
            if !ids.isEmpty { showGroupEditor(tabIDs: ids, source: .tabSelected) }
        }
    }

    private func closeSelectedTabs() {
        let orderedIDs = orderedSelectedTabIDs
        guard !orderedIDs.isEmpty else { return }
        store.dispatch(TabSelectionAction.endSelection, forWindowUUID: windowUUID)
        store.dispatch(TabGroupsAction.closeTabs(orderedIDs), forWindowUUID: windowUUID)
    }

    func moveSelectedTabs(to groupID: TabGroupID?) {
        let orderedIDs = orderedSelectedTabIDs
        guard tabGroupsState?.selectedTabGroupID != groupID, !orderedIDs.isEmpty else { return }
        store.dispatch(TabSelectionAction.endSelection, forWindowUUID: windowUUID)
        store.dispatch(TabGroupsAction.moveSelectedTabs(orderedIDs, toGroup: groupID), forWindowUUID: windowUUID)
    }

    private func showSelectedTabs() {
        guard let state = tabGroupsState, !state.selectedTabIDs.isEmpty else { return }
        let theme = retrieveTheme()
        let displayView = TabDisplayView(panelType: .tabs, state: state, windowUUID: windowUUID)
        displayView.showsOnlySelectedTabs = true
        displayView.applyTheme(theme: theme)
        displayView.updateDisplayedTabs(from: state)
        tabGroupsSelectionDisplayView = displayView
        let group = state.selectedTabGroup
        let colors = TabGroupsTrayBarViewModel.Colors.themed(
            theme, isDefaultGroup: group.map { TabGroupColorPalette.isDefault($0.color) } == true)
        let tint = group.map { Color(TabGroupColorPalette.color(for: $0.color, theme: theme)) } ?? colors.emphasis
        tabGroupsSelectionHost = navigationHandler?.showSelectedTabs(
            selectedTabsSheet(displayView: displayView, colors: colors, tint: tint))
    }

    private func selectedTabsSheet(displayView: TabDisplayView,
                                   colors: TabGroupsTrayBarViewModel.Colors,
                                   tint: Color) -> AnyView {
        AnyView(TabGroupsSelectedTabsSheet(selectedTabCount: tabGroupsState?.selectedTabIDs.count ?? 0,
                                           colors: colors,
                                           tint: tint,
                                           onDone: { [weak self] in self?.navigationHandler?.dismissSelectedTabs() }) {
            TabGroupsSelectedTabsContent(displayView: displayView)
        })
    }

    private func makeTabGroupsPickerModel() -> TabGroupsPickerViewModel {
        let theme = retrieveTheme()
        let state = tabGroupsState
        let ungroupedCount = normalTabsView?.ungroupedTabCount ?? 0
        let ungroupedID = TabGroupsPickerViewModel.ungroupedDestinationID
        let destinations: [TabGroupsPickerViewModel.Destination] = [
            .init(id: ungroupedID, title: tabGroupsCountTitle(ungroupedCount), kind: .device)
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
            selectedDestinationID: state?.selectedTabGroupID?.uuidString ?? ungroupedID)
    }

    private func handleTabGroupsPickerAction(_ action: TabGroupsPickerAction) {
        switch action {
        case .selectDestination(let id):
            selectTabGroup(id == TabGroupsPickerViewModel.ungroupedDestinationID ? nil : UUID(uuidString: id))
        case .createEmptyGroup:
            showGroupEditor()
        }
    }

    func selectTabGroup(_ groupID: TabGroupID?) {
        let action = TabGroupsAction.selectTabGroup(groupID, source: .tabGroupsMenu)
        store.dispatch(action, forWindowUUID: windowUUID)
    }

    private func showGroupEditor(group: TabGroup? = nil,
                                 tabIDs: [TabUUID] = [],
                                 source: TabGroupsTelemetry.CreationSource = .tabGroupsMenu) {
        navigationHandler?.showTabGroupEditor(group: group) { [weak self] name, icon, color in
            guard let self else { return }
            let action: TabGroupsAction = if let group {
                .updateTabGroup(group.id, name: name, icon: icon, color: color)
            } else {
                .createTabGroup(name: name,
                                icon: icon,
                                color: color,
                                tabIDs: tabIDs,
                                source: source)
            }
            store.dispatch(TabSelectionAction.endSelection, forWindowUUID: self.windowUUID)
            store.dispatch(action, forWindowUUID: self.windowUUID)
        }
    }

    func handleTabGroupsMenuAction(_ action: TabGroupsContextMenuAction) {
        let group = tabGroupsState?.selectedTabGroup
        switch action {
        case .selectTabs:
            store.dispatch(TabSelectionAction.startSelection, forWindowUUID: windowUUID)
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
            guard group != nil else { return }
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
        let action: TabGroupsAction = kind == .ungroup ? .ungroupTabGroup(groupID) : .deleteTabGroup(groupID)
        store.dispatch(action, forWindowUUID: windowUUID)
    }
}

private struct TabGroupsSelectedTabsContent: UIViewRepresentable {
    let displayView: TabDisplayView
    func makeUIView(context: Context) -> TabDisplayView { displayView }
    func updateUIView(_ uiView: TabDisplayView, context: Context) {}
}
