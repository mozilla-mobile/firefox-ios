// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

@MainActor
enum TabGroupColorPalette {
    struct Option: Identifiable {
        let id: String
        let localizedName: String
        let colorToken: KeyPath<ThemeColourPalette, UIColor>
        let gradientToken: KeyPath<ThemeColourPalette, Gradient>

        let color: CodableColor

        @MainActor
        init(id: String,
             localizedName: String,
             colorToken: KeyPath<ThemeColourPalette, UIColor>,
             gradientToken: KeyPath<ThemeColourPalette, Gradient>) {
            self.id = id
            self.localizedName = localizedName
            self.colorToken = colorToken
            self.gradientToken = gradientToken
            self.color = TabGroupColorPalette.storedColor(for: colorToken)
        }
    }

    static let defaultID = "default"
    static let defaultColor = options[0].color
    private static let lightColors = NovaLightTheme().colors
    private static let darkColors = NovaDarkTheme().colors

    static let options: [Option] = [
        Option(id: defaultID,
               localizedName: String.TabGroups.ColorNames.Default,
               colorToken: \.tabGroupNoColor,
               gradientToken: \.gradientTabBorderNoColor),
        Option(id: "red",
               localizedName: String.TabGroups.ColorNames.Red,
               colorToken: \.tabGroupRed,
               gradientToken: \.gradientTabBorderRed),
        Option(id: "orange",
               localizedName: String.TabGroups.ColorNames.Orange,
               colorToken: \.tabGroupOrange,
               gradientToken: \.gradientTabBorderOrange),
        Option(id: "yellow",
               localizedName: String.TabGroups.ColorNames.Yellow,
               colorToken: \.tabGroupYellow,
               gradientToken: \.gradientTabBorderYellow),
        Option(id: "green",
               localizedName: String.TabGroups.ColorNames.Green,
               colorToken: \.tabGroupGreen,
               gradientToken: \.gradientTabBorderGreen),
        Option(id: "cyan",
               localizedName: String.TabGroups.ColorNames.Cyan,
               colorToken: \.tabGroupCyan,
               gradientToken: \.gradientTabBorderCyan),
        Option(id: "blue",
               localizedName: String.TabGroups.ColorNames.Blue,
               colorToken: \.tabGroupBlue,
               gradientToken: \.gradientTabBorderBlue),
        Option(id: "purple",
               localizedName: String.TabGroups.ColorNames.Purple,
               colorToken: \.tabGroupPurple,
               gradientToken: \.gradientTabBorderPurple),
        Option(id: "pink",
               localizedName: String.TabGroups.ColorNames.Pink,
               colorToken: \.tabGroupPink,
               gradientToken: \.gradientTabBorderPink),
        Option(id: "gray",
               localizedName: String.TabGroups.ColorNames.Gray,
               colorToken: \.tabGroupGrey,
               gradientToken: \.gradientTabBorderGrey)
    ]

    static func color(for saved: CodableColor, theme: any Theme) -> UIColor {
        guard theme.isNova, let option = option(for: saved) else {
            let traits = UITraitCollection(userInterfaceStyle: theme.type.getInterfaceStyle())
            return saved.uiColor.resolvedColor(with: traits)
        }
        return theme.colors[keyPath: option.colorToken]
    }

    static func borderGradient(for saved: CodableColor, theme: any Theme) -> Gradient {
        guard theme.isNova, let option = option(for: saved) else {
            let resolved = color(for: saved, theme: theme)
            return Gradient(colors: [resolved, resolved])
        }
        return theme.colors[keyPath: option.gradientToken]
    }

    static func isDefault(_ saved: CodableColor) -> Bool { optionID(for: saved) == defaultID }

    static func optionID(for saved: CodableColor) -> String? { option(for: saved)?.id }

    private static func option(for saved: CodableColor) -> Option? {
        options.first { $0.color == saved }
    }

    private static func storedColor(for token: KeyPath<ThemeColourPalette, UIColor>) -> CodableColor {
        let light = lightColors[keyPath: token]
        let dark = darkColors[keyPath: token]
        let color = UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        }
        guard let stored = CodableColor(uiColor: color) else {
            preconditionFailure("Tab group color tokens must resolve to sRGB.")
        }
        return stored
    }
}

extension TabGroupColorPalette {
    private static let borderGradientAngle: CGFloat = 95.54 * .pi / 180
    private static let borderGradientLocations: [CGFloat] = [0.2068, 0.7934]

    /// Draws a tab card's border gradient. With Tab Groups it follows the designs: almost left to right,
    /// with each color held near its own end. Otherwise it runs corner to corner.
    static func borderGradientImage(size: CGSize, colors: [CGColor]) -> UIImage {
        let usesDesignGeometry = TabGroupsFeatureFlag.isEnabled && colors.count == borderGradientLocations.count
        var start = CGPoint.zero
        var end = CGPoint(x: size.width, y: size.height)
        if usesDesignGeometry {
            let direction = CGVector(dx: sin(borderGradientAngle), dy: -cos(borderGradientAngle))
            let halfLength = (abs(size.width * direction.dx) + abs(size.height * direction.dy)) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            start = CGPoint(x: center.x - direction.dx * halfLength, y: center.y - direction.dy * halfLength)
            end = CGPoint(x: center.x + direction.dx * halfLength, y: center.y + direction.dy * halfLength)
        }
        return UIGraphicsImageRenderer(size: size).image { context in
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                            colors: colors as CFArray,
                                            locations: usesDesignGeometry ? borderGradientLocations : nil) else { return }
            context.cgContext.drawLinearGradient(gradient, start: start, end: end, options: [])
        }
    }
}
