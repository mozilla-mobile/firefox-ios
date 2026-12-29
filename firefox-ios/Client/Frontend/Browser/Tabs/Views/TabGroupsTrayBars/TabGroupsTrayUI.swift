// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI

enum TabGroupsTrayUIAction {
    case bar(TabGroupsTrayBarAction)
    case picker(TabGroupsPickerAction)
    case menu(TabGroupsContextMenuAction)
    case closeSelectedTabs
    case moveSelectedTabs(to: TabGroupID?)
    case closeAllPrivateTabs
}

/// The tab tray's top bar with Tab Groups: the group switcher, the panel menus and the selection controls.
@MainActor
struct TabGroupsTrayUI {
    let model: TabGroupsTrayBarViewModel
    let telemetry: TabGroupsTelemetry
    let menuModel: TabGroupsContextMenuViewModel
    let pickerModel: TabGroupsPickerViewModel
    let privateTabCount: Int
    let onAction: (TabGroupsTrayUIAction) -> Void

    private var privateTabsMenu: some View {
        Menu {
            Button(role: .destructive) {
                onAction(.closeAllPrivateTabs)
            } label: {
                Label(String(format: .TabGroups.CloseAllTabs, privateTabCount.formatted()), systemImage: "xmark")
            }
            .disabled(privateTabCount == 0)
            .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.ContextMenu.closeTabs)
            .tint(nil)
        } label: {
            TabGroupsMoreControlLabel(color: model.colors.primaryText)
        }
        .tabGroupsMoreGlass(fallbackTint: model.colors.glassTint)
        .accessibilityLabel(String.LegacyAppMenu.Toolbar.TabTrayDeleteMenuButtonAccessibilityLabel)
        .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.ContextMenu.more)
    }

    private var selectionControls: some View {
        HStack(spacing: 0) {
            Menu {
                Button(role: .destructive) {
                    onAction(.closeSelectedTabs)
                } label: {
                    Label(String(format: String.TabsTray.TabTrayCloseTabsTitle, (model.selectedTabCount ?? 0).formatted()),
                          systemImage: "xmark")
                }
            } label: {
                TabGroupsSelectionActionLabel(title: String.TabGroups.CloseSelectionButton, color: model.colors.primaryText)
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.Tray.closeSelectedTabs)
            selectionMoveMenu
        }
    }

    @ViewBuilder
    private var selectionMoveMenu: some View {
        let destinations = pickerModel.switcherDestinations
        let menu = Menu {
            Section(String(format: String.TabGroups.MoveTabsToTitle, (model.selectedTabCount ?? 0).formatted())) {
                selectionMoveDestinations(destinations.filter { $0.kind == .device })
            }
            Section {
                selectionMoveDestinations(destinations.filter { $0.kind != .device })
            }
            Section {
                Button {
                    onAction(.bar(.createGroupFromSelection))
                } label: {
                    Label(String.TabGroups.NewTabGroupMenu, image: StandardImageIdentifiers.Large.newTabGroup)
                }
            }
        } label: {
            TabGroupsSelectionActionLabel(title: String.TabGroups.MoveSelectionButton, color: model.colors.primaryText)
        }
        .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.Tray.moveSelectionToGroup)
        menu.menuActionDismissBehavior(.enabled)
    }

    func header() -> AnyView {
        let header = TabGroupsTrayTopBar(viewModel: model, onAction: { onAction(.bar($0)) }) {
            if model.selectedPanel == .tabs {
                TabGroupsDestinationMenuView(viewModel: pickerModel, onAction: { onAction(.picker($0)) }) {
                    TabGroupsDestinationControlLabel(viewModel: model)
                }
                .tabGroupsDestinationGlass(model)
                // The native menu consumes the tap on release, so observe the initial press.
                .simultaneousGesture(LongPressGesture(minimumDuration: 0).onEnded { _ in
                    telemetry.menuTapped()
                })
            }
        } moreControl: {
            if model.selectedPanel == .privateTabs {
                privateTabsMenu
            } else {
                TabGroupsContextMenuView(viewModel: menuModel, onAction: { onAction(.menu($0)) })
            }
        } selectionControls: {
            selectionControls
        }
        return AnyView(header)
    }

    private func selectionMoveDestinations(_ destinations: [TabGroupsPickerViewModel.Destination]) -> some View {
        ForEach(destinations) { destination in
            Toggle(isOn: Binding(get: {
                pickerModel.selectedDestinationID == destination.id
            }, set: { isSelected in
                guard isSelected else { return }
                onAction(.moveSelectedTabs(to: destination.kind == .device ? nil : UUID(uuidString: destination.id)))
            })) {
                Label {
                    Text(destination.title)
                } icon: {
                    if let icon = destination.icon {
                        Image(uiImage: icon.badgeImage(color: UIColor(destination.color ?? model.activeTint)))
                            .renderingMode(.original)
                    } else {
                        Image(StandardImageIdentifiers.Large.deviceMobileGradient)
                            .renderingMode(.original)
                    }
                }
            }
        }
    }
}
