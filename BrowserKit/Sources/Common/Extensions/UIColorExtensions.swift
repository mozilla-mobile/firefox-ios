// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import SwiftUI
import UIKit

extension UIColor {
    private struct ColorComponents {
        public var red: CGFloat
        public var green: CGFloat
        public var blue: CGFloat
        public var alpha: CGFloat
    }

    public convenience init(colorString: String) {
        var colorInt: UInt64 = 0
        Scanner(string: colorString).scanHexInt64(&colorInt)
        self.init(rgb: (Int) (colorInt))
    }

    public var hexString: String {
        let colorRef = cgColor.components
        let r = colorRef?[0] ?? 0
        let g = colorRef?[1] ?? 0
        let b = ((colorRef?.count ?? 0) > 2 ? colorRef?[2] : g) ?? 0
        let a = cgColor.alpha

        var color = String(format: "#%02lX%02lX%02lX",
                           lroundf(Float(r * 255)),
                           lroundf(Float(g * 255)),
                           lroundf(Float(b * 255)))
        if a < 1 {
            color += String(format: "%02lX", lroundf(Float(a)))
        }

        return color
    }

    private var components: ColorComponents {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return ColorComponents(red: red, green: green, blue: blue, alpha: alpha)
    }

    public var color: Color {
        return Color(self)
    }
}

extension UIColor {
    /// Use this for glass buttons and translucent UI elements to ensure optimal contrast
    /// and readability on backgrounds that adapt to content behind them. The color inverts
    /// based on the current interface style (dark mode uses light label, light mode uses dark label)
    public static let invertedLabel = UIColor { traitCollection in
        return traitCollection.userInterfaceStyle == .dark
        ? .label.resolvedColor(
            with: UITraitCollection(userInterfaceStyle: .light)
        )
        : .label.resolvedColor(
            with: UITraitCollection(userInterfaceStyle: .dark)
        )
    }

    /// Dynamic text color that resolves to primary text color for the current interface style.
    /// Use this when text needs to transition with UIKit's adaptive color resolution, such as labels in pinned
    /// headers moving over system material or changing backdrop content.
    public static let adaptiveTextPrimary = UIColor { traitCollection in
        if traitCollection.userInterfaceStyle == .dark {
            return DarkTheme().colors.textPrimary
        } else {
            return LightTheme().colors.textPrimary
        }
    }
}

extension UIColor {
    /// Inverts the color's R, G, and B channels and leaves alpha untouched.
    public var inverted: UIColor {
        var r: CGFloat = 0.0
        var g: CGFloat = 0.0
        var b: CGFloat = 0.0
        var a: CGFloat = 0.0

        self.getRed(&r, green: &g, blue: &b, alpha: &a)

        return UIColor(red: (1 - r), green: (1 - g), blue: (1 - b), alpha: a)
    }

    /// Converts a color to greyscale, leaving alpha channel untouched.
    public var greyscale: UIColor {
        var white: CGFloat = 0
        var alpha: CGFloat = 0

        guard self.getWhite(&white, alpha: &alpha) else { return .black }

        return UIColor(white: white, alpha: alpha)
    }
}
