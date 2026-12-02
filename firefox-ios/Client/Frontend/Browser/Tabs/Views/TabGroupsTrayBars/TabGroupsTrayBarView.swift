// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI

private enum UX {
    static let destinationHorizontalInset: CGFloat = 50
    static let barHorizontalPadding: CGFloat = 16
    static let labelSpacing: CGFloat = 8
    static let labelHorizontalPadding: CGFloat = 12
    static let selectionSpacing: CGFloat = 10
    static let disabledOpacity: CGFloat = 0.5
    static let groupIconSize: CGFloat = 24
    static let chevronSize: CGFloat = 8
    static let chevronBackgroundSize: CGFloat = 20
    static let tintedChevronBackgroundOpacity: CGFloat = 0.2
    static let moreIconSize: CGFloat = 22
    static let doneIconSize: CGFloat = 24
    static let glassLabelVerticalInset: CGFloat = -5
    static let glassLabelHorizontalInsetIOS26: CGFloat = -10
    static let glassLabelHorizontalInsetIOS27: CGFloat = -5
}

struct TabGroupsTrayTopBar<DestinationControl: View, MoreControl: View, SelectionControls: View>: View {
    let viewModel: TabGroupsTrayBarViewModel
    let onAction: (TabGroupsTrayBarAction) -> Void
    private let destinationControl: DestinationControl
    private let moreControl: MoreControl
    private let selectionControls: SelectionControls

    init(viewModel: TabGroupsTrayBarViewModel,
         onAction: @escaping (TabGroupsTrayBarAction) -> Void,
         @ViewBuilder destinationControl: () -> DestinationControl,
         @ViewBuilder moreControl: () -> MoreControl,
         @ViewBuilder selectionControls: () -> SelectionControls) {
        self.viewModel = viewModel
        self.onAction = onAction
        self.destinationControl = destinationControl()
        self.moreControl = moreControl()
        self.selectionControls = selectionControls()
    }

    var body: some View {
        Group {
            if viewModel.selectedTabCount != nil {
                selectionHeader
            } else {
                ZStack {
                    HStack {
                        Spacer()
                        moreControl
                    }
                    destinationControl
                        .padding(.horizontal, UX.destinationHorizontalInset)
                }
            }
        }
        .padding(.horizontal, UX.barHorizontalPadding)
        .frame(minHeight: TabGroupsTrayBarMetrics.topHeight)
    }

    private var selectionHeader: some View {
        HStack(spacing: UX.selectionSpacing) {
            Button(viewModel.selectionToggleTitle) {
                onAction(.toggleSelectAll)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(viewModel.colors.primaryText)
            .padding(.horizontal, UX.labelHorizontalPadding)
            .frame(minHeight: TabGroupsTrayBarMetrics.buttonSize)
            .tabGroupsGlass(in: Capsule(), fallbackTint: viewModel.colors.glassTint)
            .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.Tray.toggleSelectAll)

            Spacer(minLength: 0)

            selectionControls
                .disabled(!viewModel.hasSelectedTabs)
                .opacity(viewModel.hasSelectedTabs ? 1 : UX.disabledOpacity)
                .tabGroupsGlass(in: Capsule(), fallbackTint: viewModel.colors.glassTint)

            TabGroupsTrayDoneButton(viewModel: viewModel,
                                    accessibilityLabel: viewModel.finishSelectionAccessibilityLabel,
                                    identifier: AccessibilityIdentifiers.TabGroups.Tray.finishSelection) {
                onAction(.finishSelection)
            }
        }
        .buttonStyle(.plain)
    }
}

struct TabGroupsDestinationControlLabel: View {
    @ScaledMetric(relativeTo: .body)
    private var iconSize: CGFloat = UX.groupIconSize
    @ScaledMetric(relativeTo: .body)
    private var chevronSize: CGFloat = UX.chevronSize
    @ScaledMetric(relativeTo: .body)
    private var chevronBackgroundSize: CGFloat = UX.chevronBackgroundSize
    let viewModel: TabGroupsTrayBarViewModel

    private var isTinted: Bool { viewModel.isGroupSelected && viewModel.groupColor != nil }
    private var foreground: Color { isTinted ? viewModel.colors.onEmphasis : viewModel.colors.primaryText }
    private var chevronColor: Color { isTinted ? viewModel.colors.onEmphasis : viewModel.colors.secondaryText }
    private var chevronBackground: Color {
        isTinted
            ? viewModel.colors.onEmphasis.opacity(UX.tintedChevronBackgroundOpacity)
            : viewModel.colors.chevronFill
    }

    var body: some View {
        HStack(spacing: UX.labelSpacing) {
            if viewModel.isGroupSelected {
                Image(uiImage: (viewModel.groupIcon ?? TabGroup.defaultIcon).image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: iconSize, height: iconSize)
                    .accessibilityHidden(true)
            } else {
                Image(StandardImageIdentifiers.Large.deviceMobileGradient)
                    .renderingMode(.original)
                    .accessibilityHidden(true)
            }
            Text(viewModel.destinationTitle)
                .font(.body)
                .lineLimit(1)
                .truncationMode(.middle)
            Image(StandardImageIdentifiers.ExtraSmall.chevronDown)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: chevronSize, height: chevronSize)
                .foregroundStyle(chevronColor)
                .frame(width: chevronBackgroundSize, height: chevronBackgroundSize)
                .background(chevronBackground, in: Circle())
                .accessibilityHidden(true)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, UX.labelHorizontalPadding)
        .frame(minHeight: TabGroupsTrayBarMetrics.buttonSize)
        .contentShape(Capsule())
        .tabGroupsMenuGlassLabel()
        .accessibilityElement(children: .combine)
    }
}

struct TabGroupsMoreControlLabel: View {
    let color: Color

    var body: some View {
        Image(StandardImageIdentifiers.Large.moreHorizontalRound)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: UX.moreIconSize, height: UX.moreIconSize)
            .foregroundStyle(color)
            .frame(width: TabGroupsTrayBarMetrics.buttonSize, height: TabGroupsTrayBarMetrics.buttonSize)
            .contentShape(Circle())
            .tabGroupsMenuGlassLabel()
            .accessibilityHidden(true)
    }
}

struct TabGroupsSelectionActionLabel: View {
    let title: String
    var color = Color(uiColor: .label)

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, UX.labelHorizontalPadding)
            .frame(minHeight: TabGroupsTrayBarMetrics.buttonSize)
            .contentShape(Rectangle())
    }
}

struct TabGroupsTrayDoneButton: View {
    let viewModel: TabGroupsTrayBarViewModel
    let accessibilityLabel: String
    let identifier: String
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Image(StandardImageIdentifiers.Large.checkmark)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: UX.doneIconSize, height: UX.doneIconSize)
                .foregroundStyle(viewModel.colors.onEmphasis)
                .frame(width: TabGroupsTrayBarMetrics.buttonSize, height: TabGroupsTrayBarMetrics.buttonSize)
                .tabGroupsDoneStyle(tint: viewModel.activeTint)
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(identifier)
    }
}

extension View {
    /// The destination switcher's glass. Apply it to the switcher's menu, not its label, so the menu
    /// opens out of and closes back into the capsule.
    @ViewBuilder
    func tabGroupsDestinationGlass(_ viewModel: TabGroupsTrayBarViewModel) -> some View {
        let tint = viewModel.isGroupSelected ? viewModel.groupColor : nil
        if #available(iOS 26.0, *) {
            tabGroupsMenuGlass(shape: .capsule, tint: tint ?? Color(uiColor: .tertiarySystemFill))
        } else {
            tabGroupsGlass(in: Capsule(), tint: tint, fallbackTint: tint == nil ? viewModel.colors.glassTint : nil)
        }
    }

    /// The overflow button's glass. Like the switcher's, it belongs on the menu rather than its label.
    @ViewBuilder
    func tabGroupsMoreGlass(fallbackTint: Color?) -> some View {
        if #available(iOS 26.0, *) {
            tabGroupsMenuGlass(shape: .circle, tint: nil)
        } else {
            tabGroupsGlass(in: Circle(), fallbackTint: fallbackTint)
        }
    }

    /// Cancels the padding the glass button style adds around a label at `.small` control size, so a
    /// menu wearing `tabGroupsDestinationGlass` or `tabGroupsMoreGlass` keeps its label's size. iOS 27
    /// adds less horizontal padding than iOS 26.
    @ViewBuilder
    func tabGroupsMenuGlassLabel() -> some View {
        if #available(iOS 27.0, *) {
            padding(.horizontal, UX.glassLabelHorizontalInsetIOS27).padding(.vertical, UX.glassLabelVerticalInset)
        } else if #available(iOS 26.0, *) {
            padding(.horizontal, UX.glassLabelHorizontalInsetIOS26).padding(.vertical, UX.glassLabelVerticalInset)
        } else {
            self
        }
    }

    @available(iOS 26.0, *)
    private func tabGroupsMenuGlass(shape: ButtonBorderShape, tint: Color?) -> some View {
        buttonStyle(.glassProminent)
            .buttonBorderShape(shape)
            .controlSize(.small)
            .tint(tint ?? Color(uiColor: TabGroupsTrayBarViewModel.Colors.untintedGlassFill))
    }

    @ViewBuilder
    func tabGroupsGlass<S: Shape>(in shape: S, tint: Color? = nil, fallbackTint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            let fill = Color(uiColor: TabGroupsTrayBarViewModel.Colors.untintedGlassFill)
            glassEffect(.regular.tint(tint ?? fill).interactive(), in: shape)
        } else if let tint = tint ?? fallbackTint {
            background(tint, in: shape)
        } else {
            background(.regularMaterial, in: shape)
        }
    }

    @ViewBuilder
    func tabGroupsDoneStyle(tint: Color) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.tint(tint).interactive(), in: Circle())
        } else {
            background(tint, in: Circle())
        }
    }
}
