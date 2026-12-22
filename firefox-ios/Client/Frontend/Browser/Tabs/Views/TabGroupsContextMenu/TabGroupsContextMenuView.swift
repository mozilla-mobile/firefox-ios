// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import SwiftUI

struct TabGroupsContextMenuView: View {
    private enum UX {
        static let selectTabsImage = "checkmark.circle"
        static let shareGroupImage = "square.and.arrow.up"
        static let closeImage = "xmark"
        static let editGroupImage = "pencil"
        static let ungroupImage = "square.on.square.intersection.dashed"
        static let deleteGroupImage = "trash"
    }

    let viewModel: TabGroupsContextMenuViewModel
    let onAction: (TabGroupsContextMenuAction) -> Void

    var body: some View {
        Menu {
            Section {
                if viewModel.showsGroupActions {
                    groupQuickActions
                    Divider()
                }
                actionButton(.selectTabs,
                             title: .TabGroups.ManagementMenu.SelectTabs,
                             image: UX.selectTabsImage,
                             id: AccessibilityIdentifiers.TabGroups.ContextMenu.selectTabs)
                if viewModel.showsGroupActions {
                    actionButton(.shareGroup,
                                 title: .TabGroups.ManagementMenu.ShareGroup,
                                 image: UX.shareGroupImage,
                                 id: AccessibilityIdentifiers.TabGroups.ContextMenu.shareGroup)
                }
            } header: {
                if !viewModel.showsGroupActions {
                    Text(viewModel.manageTitle)
                }
            }
            .tint(nil)
            closeActions
                .tint(nil)
        } label: {
            TabGroupsMoreControlLabel(color: viewModel.colors.primaryText)
        }
        .tabGroupsMoreGlass(fallbackTint: viewModel.colors.glassTint)
        .accessibilityLabel(viewModel.moreAccessibilityLabel)
        .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.ContextMenu.more)
    }

    private var closeActions: some View {
        Section {
            Menu {
                ForEach(TabGroupsTabAge.allCases, id: \.self) { age in
                    actionButton(.closeTabsOlderThan(age),
                                 title: age.title,
                                 image: nil,
                                 id: AccessibilityIdentifiers.TabGroups.ContextMenu.closeTabsOlderThan(age.rawValue))
                }
            } label: {
                Label(String.TabGroups.ManagementMenu.CloseTabsOlderThan, systemImage: UX.closeImage)
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.ContextMenu.closeOlderTabs)
            actionButton(.closeTabs,
                         title: viewModel.closeTabsTitle,
                         image: UX.closeImage,
                         id: AccessibilityIdentifiers.TabGroups.ContextMenu.closeTabs,
                         role: .destructive)
        }
    }

    @ViewBuilder
    private var groupQuickActions: some View {
        if #available(iOS 16.4, *) {
            ControlGroup {
                groupButtons
            } label: {
                Text(viewModel.manageTitle)
            }
            .controlGroupStyle(.menu)
            .labelStyle(.titleAndIcon)
        } else {
            Section {
                groupButtons
            } header: {
                Text(viewModel.manageTitle)
            }
        }
    }

    @ViewBuilder
    private var groupButtons: some View {
        actionButton(.customizeGroup,
                     title: .TabGroups.ManagementMenu.EditGroup,
                     image: UX.editGroupImage,
                     id: AccessibilityIdentifiers.TabGroups.ContextMenu.customizeGroup)
        actionButton(.ungroup,
                     title: .TabGroups.ManagementMenu.Ungroup,
                     image: UX.ungroupImage,
                     id: AccessibilityIdentifiers.TabGroups.ContextMenu.ungroup)
        actionButton(.deleteGroup,
                     title: .TabGroups.ManagementMenu.DeleteGroup,
                     image: UX.deleteGroupImage,
                     id: AccessibilityIdentifiers.TabGroups.ContextMenu.deleteGroup,
                     role: .destructive)
    }

    private func actionButton(_ action: TabGroupsContextMenuAction,
                              title: String,
                              image: String?,
                              id: String,
                              role: ButtonRole? = nil) -> some View {
        Button(role: role) {
            guard TabGroupsFeatureFlag.isEnabled else { return }
            onAction(action)
        } label: {
            if let image {
                Label(title, systemImage: image)
            } else {
                Text(title)
            }
        }
        .accessibilityIdentifier(id)
    }
}
