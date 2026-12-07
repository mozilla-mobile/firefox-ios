// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import SwiftUI
import Common
import Shared

@available(iOS 17.0, *)
struct VPNUsageBar: View {
    private enum UX {
        static let spacing: CGFloat = 8
        static let topPadding: CGFloat = 12
        static let bottomPadding: CGFloat = 16
        static let barHeight: CGFloat = 8
        static let trackShadowOpacity: CGFloat = 0.04
        static let trackShadowRadius: CGFloat = 2
        static let trackShadowYOffset: CGFloat = 4
    }

    let viewModel: VPNSettingsViewModel
    let theme: Theme

    private var displayedFraction: Double {
        VPNHelpers.displayedUsageFraction(
            usedDataInGB: viewModel.usedDataInGB,
            dataLimitInGB: viewModel.dataLimitInGB
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: UX.spacing) {
            HStack(alignment: .lastTextBaseline) {
                Text(String.VPN.Settings.DataLimitTitle)
                    .font(FXFontStyles.Regular.body.scaledSwiftUIFont())
                    .foregroundStyle(theme.colors.textPrimary.color)
                Spacer()
                Text(VPNHelpers.usageText(
                    usedDataInGB: viewModel.usedDataInGB,
                    dataLimitInGB: viewModel.dataLimitInGB
                ))
                    .font(FXFontStyles.Regular.callout.scaledSwiftUIFont())
                    .foregroundStyle(theme.colors.textSecondary.color)
            }
            Capsule()
                .fill(theme.colors.layer1.color.shadow(.inner(
                    color: .black.opacity(UX.trackShadowOpacity),
                    radius: UX.trackShadowRadius,
                    y: UX.trackShadowYOffset
                )))
                .frame(height: UX.barHeight)
                .overlay {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(VPNHelpers.progressColor(usageFraction: viewModel.usageFraction, theme: theme))
                            .frame(width: proxy.size.width * displayedFraction)
                    }
                }
        }
        .padding(.horizontal, VPNHelpers.UX.horizontalPadding)
        .padding(.top, UX.topPadding)
        .padding(.bottom, UX.bottomPadding)
    }
}
