// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI

extension View {
    /// Full width, text only button in the accent color, for a low emphasis action next to a primary button.
    public func tertiaryButtonStyle(theme: Theme) -> some View {
        self.buttonStyle(TertiaryButtonStyle(theme: theme))
    }
}

/// The Acorn "Tertiary" button: a bold label in the accent color, without background or border.
public struct TertiaryButtonStyle: ButtonStyle {
    private enum UX {
        static let verticalPadding: CGFloat = 12
        static let horizontalPadding: CGFloat = 16
        static let pressedOpacity: CGFloat = 0.6
        static let minimumHeight: CGFloat = 44
    }

    @Environment(\.isEnabled) private var isEnabled
    let theme: Theme

    public init(theme: Theme) {
        self.theme = theme
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(FXFontStyles.Bold.headline.scaledSwiftUIFont())
            .foregroundStyle(isEnabled ? theme.colors.textAccent.color : theme.colors.textDisabled.color)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, UX.verticalPadding)
            .padding(.horizontal, UX.horizontalPadding)
            .frame(minHeight: UX.minimumHeight)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? UX.pressedOpacity : 1)
    }
}
