// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import SwiftUI
import Common

/// A row of an `AutofillList`. Rows without an `action` can't be tapped.
struct AutofillListItem {
    let iconName: String
    let title: String
    let description: String?
    let a11yLabel: String
    let a11yIdentifier: String
    let action: (() -> Void)?
}

/// An island style list following the Acorn iOS list component, as tall as its rows.
struct AutofillList: View {
    private struct UX {
        static let iconSize: CGFloat = 24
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

    let windowUUID: WindowUUID
    let items: [AutofillListItem]
    @Environment(\.themeManager)
    var themeManager
    @State private var theme: Theme?

    private var colors: ThemeColourPalette {
        (theme ?? themeManager.getCurrentTheme(for: windowUUID)).colors
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Color(colors.borderPrimary)
                        .frame(height: UX.dividerHeight)
                        .padding(.leading, UX.horizontalPadding + UX.iconSize + UX.iconTitleSpacing)
                }
                row(for: item)
            }
        }
        .background(Color(colors.layer2))
        .clipShape(RoundedRectangle(cornerRadius: UX.cornerRadius, style: .continuous))
        .onAppear {
            theme = themeManager.getCurrentTheme(for: windowUUID)
        }
        .onReceive(NotificationCenter.default.publisher(for: .ThemeDidChange)) { notification in
            guard let uuid = notification.windowUUID, uuid == windowUUID else { return }
            theme = themeManager.getCurrentTheme(for: windowUUID)
        }
    }

    private func row(for item: AutofillListItem) -> some View {
        Button {
            item.action?()
        } label: {
            HStack(spacing: UX.iconTitleSpacing) {
                Image(item.iconName)
                    .renderingMode(.template)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: UX.iconSize, height: UX.iconSize)
                    .foregroundColor(Color(colors.iconPrimary))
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
        .accessibilityLabel(item.a11yLabel)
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
