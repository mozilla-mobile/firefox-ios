// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SiteImageView
import SwiftUI

/// The leading image of an `AutofillListItem`.
enum AutofillListIcon: Equatable {
    /// A single colour icon, tinted with the theme's primary icon colour.
    case symbol(String)
    /// A full colour image such as a card vendor logo.
    case logo(String)
    /// The favicon of the site with the given URL.
    case favicon(siteURLString: String)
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

enum AutofillUX {
    static let horizontalPadding: CGFloat = 16
    static var cornerRadius: CGFloat {
        if #available(iOS 26.0, *) { return 26 }
        return 10
    }
}

extension View {
    /// The rounded card which groups the content of an autofill bottom sheet.
    func autofillCard(theme: Theme) -> some View {
        background(Color(theme.colors.layer2))
            .clipShape(RoundedRectangle(cornerRadius: AutofillUX.cornerRadius, style: .continuous))
    }
}

/// An island style list following the Acorn iOS list component, as tall as its rows.
struct AutofillList: View {
    private enum UX {
        static let tileSize: CGFloat = 32
        static let tileCornerRadius: CGFloat = 8
        static let symbolSize: CGFloat = 18
        static let faviconSize: CGFloat = 20
        static let iconTitleSpacing: CGFloat = 16
        static let verticalPadding: CGFloat = 12
        static let dividerHeight: CGFloat = 0.5
    }

    let items: [AutofillListItem]
    let theme: Theme

    private var colors: ThemeColourPalette {
        theme.colors
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Color(colors.borderPrimary)
                        .frame(height: UX.dividerHeight)
                        .padding(.leading, AutofillUX.horizontalPadding + UX.tileSize + UX.iconTitleSpacing)
                        .padding(.trailing, AutofillUX.horizontalPadding)
                }
                row(for: item)
            }
        }
        .autofillCard(theme: theme)
    }

    @ViewBuilder
    private func iconView(for icon: AutofillListIcon) -> some View {
        switch icon {
        case .symbol(let name):
            Image(decorative: name)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: UX.symbolSize, height: UX.symbolSize)
                .foregroundColor(Color(colors.iconPrimary))
        case .logo(let name):
            Image(decorative: name)
                .renderingMode(.original)
                .resizable()
                .aspectRatio(contentMode: .fit)
        case .favicon(let siteURLString):
            AutofillFavicon(siteURLString: siteURLString, cornerRadius: UX.faviconSize / 2)
                .frame(width: UX.faviconSize, height: UX.faviconSize)
        }
    }

    /// Logos are shown without a tile.
    private func tileColor(for icon: AutofillListIcon) -> Color {
        if case .logo = icon { return .clear }
        return Color(colors.layer1)
    }

    private func row(for item: AutofillListItem) -> some View {
        Button {
            item.action?()
        } label: {
            HStack(spacing: UX.iconTitleSpacing) {
                iconView(for: item.icon)
                    .frame(width: UX.tileSize, height: UX.tileSize)
                    .background(tileColor(for: item.icon))
                    .clipShape(RoundedRectangle(cornerRadius: UX.tileCornerRadius, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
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
            .padding(.horizontal, AutofillUX.horizontalPadding)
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

/// A card with a single row which leads to another screen.
struct AutofillNavigationRow: View {
    private enum UX {
        static let chevronSize: CGFloat = 16
        static let verticalPadding: CGFloat = 16
    }

    let title: String
    let a11yIdentifier: String
    let theme: Theme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.body)
                    .foregroundColor(Color(theme.colors.textAccent))
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(decorative: StandardImageIdentifiers.Large.chevronRight)
                    .renderingMode(.template)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: UX.chevronSize, height: UX.chevronSize)
                    .flipsForRightToLeftLayoutDirection(true)
                    .foregroundColor(Color(theme.colors.iconSecondary))
            }
            .padding(.horizontal, AutofillUX.horizontalPadding)
            .padding(.vertical, UX.verticalPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(AutofillListRowButtonStyle(highlightColor: Color(theme.colors.layer5Hover)))
        .autofillCard(theme: theme)
        .accessibilityIdentifier(a11yIdentifier)
    }
}

private struct AutofillFavicon: UIViewRepresentable {
    let siteURLString: String
    let cornerRadius: CGFloat

    func makeUIView(context: Context) -> FaviconImageView {
        let imageView = FaviconImageView(frame: .zero)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return imageView
    }

    func updateUIView(_ imageView: FaviconImageView, context: Context) {
        imageView.setFavicon(FaviconImageViewModel(siteURLString: siteURLString,
                                                   faviconCornerRadius: cornerRadius))
    }
}

private struct AutofillListRowButtonStyle: ButtonStyle {
    let highlightColor: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? highlightColor : Color.clear)
    }
}
