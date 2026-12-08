// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import SwiftUI
import Common
import Shared

@available(iOS 17.0, *)
struct VPNSettingsContentView: View {
    private enum UX {
        static let topPadding: CGFloat = 16
        static let sectionSpacing: CGFloat = 12
        static let titleSpacing: CGFloat = 2
        static let textBottomPadding: CGFloat = 4
        static let descriptionLineHeight: CGFloat = 21
    }

    let theme: Theme
    // needed only for the Learn More button navigation
    weak var viewController: VPNSettingsViewController?
    @AccessibilityFocusState private var isTitleFocused: Bool

    private var descriptionLineSpacing: CGFloat {
        max(0, UX.descriptionLineHeight - FXFontStyles.Regular.callout.scaledFont().lineHeight)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: UX.sectionSpacing) {
            VPNGlobeView(theme: theme)
            VStack(alignment: .leading, spacing: UX.titleSpacing) {
                Text(String.VPN.Settings.Title)
                    .font(FXFontStyles.Bold.title2.scaledSwiftUIFont())
                    .foregroundStyle(theme.colors.textPrimary.color)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isTitleFocused)
                    .accessibilityIdentifier(AccessibilityIdentifiers.Settings.VPN.heading)
                VStack(alignment: .leading, spacing: descriptionLineSpacing) {
                    Text(String.VPN.Settings.Description)
                        .font(FXFontStyles.Regular.callout.scaledSwiftUIFont())
                        .foregroundStyle(theme.colors.textSecondary.color)
                        .accessibilityIdentifier(AccessibilityIdentifiers.Settings.VPN.description)
                        .lineSpacing(descriptionLineSpacing)
                    Button {
                        viewController?.learnMoreTapped()
                    } label: {
                        Text(String.VPN.Settings.LearnMore)
                            .font(FXFontStyles.Regular.callout.scaledSwiftUIFont())
                            .foregroundStyle(theme.colors.textAccent.color)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AccessibilityIdentifiers.Settings.VPN.learnMoreButton)
                    .accessibilityRemoveTraits(.isButton)
                    .accessibilityAddTraits(.isLink)
                }
            }
            .padding(.bottom, UX.textBottomPadding)
        }
        .padding(.top, UX.topPadding)
        .padding(.horizontal, VPNHelpers.UX.horizontalPadding)
        .padding(.bottom, UX.sectionSpacing)
        .onAppear { isTitleFocused = true }
    }
}
