// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import SwiftUI
import Common
import Shared

@available(iOS 17.0, *)
struct VPNLocationsRow: View {
    private enum UX {
        static let chevronSize: CGFloat = 20
    }

    let windowUUID: WindowUUID
    let themeManager: ThemeManager
    let viewModel: VPNSettingsViewModel
    let theme: Theme

    var body: some View {
        NavigationLink {
            VPNLocationsView(windowUUID: windowUUID, themeManager: themeManager, viewModel: viewModel)
        } label: {
            HStack(spacing: VPNHelpers.UX.rowSpacing) {
                Text(String.VPN.Settings.LocationTitle)
                    .font(FXFontStyles.Regular.body.scaledSwiftUIFont())
                    .foregroundStyle(theme.colors.textPrimary.color)
                Spacer()
                Text(viewModel.locationName)
                    .font(FXFontStyles.Regular.body.scaledSwiftUIFont())
                    .foregroundStyle(theme.colors.textSecondary.color)
                Image(StandardImageIdentifiers.Large.chevronRight)
                    .renderingMode(.template)
                    .resizable()
                    .frame(width: UX.chevronSize, height: UX.chevronSize)
                    .foregroundStyle(theme.colors.iconSecondary.color)
                    .flipsForRightToLeftLayoutDirection(true)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, VPNHelpers.UX.horizontalPadding)
            .padding(.vertical, VPNHelpers.UX.rowMinVerticalPadding)
            .frame(minHeight: VPNHelpers.UX.rowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isVPNConnecting)
        .accessibilityLabel(String.VPN.Settings.LocationTitle)
        .accessibilityValue(viewModel.locationName)
        .accessibilityIdentifier(AccessibilityIdentifiers.Settings.VPN.locationSetting)
    }
}
