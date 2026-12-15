// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import SwiftUI
import Common

/// The leading image of an `AutofillListItem`.
enum AutofillListIcon: Equatable {
    /// A single colour icon, tinted with the theme's primary icon colour.
    case symbol(String)
    /// A full colour image such as a card vendor logo, shown in a larger slot.
    case logo(String)
}

/// A row of an `AutofillList`. Rows without an `action` can't be tapped.
struct AutofillListItem {
    let icon: AutofillListIcon
    let title: String
    let description: String?
    /// Spoken by VoiceOver instead of the title and description. Use accessibility attributes such as
    /// `accessibilitySpeechSpellsOutCharacters` to fine tune how it's read.
    let a11yLabel: AttributedString
    let a11yIdentifier: String
    let action: (() -> Void)?
}

/// An island style list following the Acorn iOS list component, as tall as its rows.
struct AutofillList: View {
    private enum UX {
        static let iconSize: CGFloat = 24
        static let logoSize: CGFloat = 40
        static let iconTitleSpacing: CGFloat = 16
        static let horizontalPadding: CGFloat = 16
        static let verticalPadding: CGFloat = 12
        static let textSpacing: CGFloat = 2
        static let dividerHeight: CGFloat = 0.5
        static var cornerRadius: CGFloat {
            if #available(iOS 26.0, *) { return 26 }
            return 10
        }
    }

    let items: [AutofillListItem]
    let theme: Theme

    /// Every row uses the same icon slot so titles line up, sized for logos if any row shows one.
    private var iconSlotSize: CGFloat {
        Self.iconSlotSize(for: items)
    }

    private static func iconSlotSize(for items: [AutofillListItem]) -> CGFloat {
        let hasLogo = items.contains {
            if case .logo = $0.icon { return true }
            return false
        }
        return hasLogo ? UX.logoSize : UX.iconSize
    }

    /// The width of the icon column, including the spacing to the titles. Content below the list is indented by
    /// it to line up with the titles.
    static func iconColumnWidth(for items: [AutofillListItem]) -> CGFloat {
        iconSlotSize(for: items) + UX.iconTitleSpacing
    }

    private var colors: ThemeColourPalette {
        theme.colors
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Color(colors.borderPrimary)
                        .frame(height: UX.dividerHeight)
                        .padding(.leading, UX.horizontalPadding + Self.iconColumnWidth(for: items))
                }
                row(for: item)
            }
        }
        .background(Color(colors.layer2))
        .clipShape(RoundedRectangle(cornerRadius: UX.cornerRadius, style: .continuous))
    }

    @ViewBuilder
    private func iconView(for icon: AutofillListIcon) -> some View {
        switch icon {
        case .symbol(let name):
            Image(decorative: name)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: UX.iconSize, height: UX.iconSize)
                .foregroundColor(Color(colors.iconPrimary))
        case .logo(let name):
            Image(decorative: name)
                .renderingMode(.original)
                .resizable()
                .aspectRatio(contentMode: .fit)
        }
    }

    private func row(for item: AutofillListItem) -> some View {
        Button {
            item.action?()
        } label: {
            HStack(spacing: UX.iconTitleSpacing) {
                iconView(for: item.icon)
                    .frame(width: iconSlotSize, height: iconSlotSize)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: UX.textSpacing) {
                    Text(item.title)
                        .font(.body)
                        .foregroundColor(Color(colors.textPrimary))
                    if let description = item.description {
                        Text(description)
                            .font(.subheadline)
                            .foregroundColor(Color(colors.textSecondary))
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, UX.horizontalPadding)
            .padding(.vertical, UX.verticalPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(AutofillListRowButtonStyle(highlightColor: Color(colors.layer5Hover)))
        .disabled(item.action == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(item.a11yLabel))
        .accessibilityIdentifier(item.a11yIdentifier)
        .accessibilityAddTraits(item.action == nil ? [] : .isButton)
        .accessibilityRemoveTraits(item.action == nil ? .isButton : [])
    }
}

private struct AutofillListRowButtonStyle: ButtonStyle {
    let highlightColor: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? highlightColor : Color.clear)
    }
}
