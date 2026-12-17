// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// The saved form of a tab group, kept in its window's `WindowData`. Tabs join a group through `TabData.groupID`.
public struct TabGroupData: Codable, Equatable, Sendable {
    /// An sRGB color.
    public struct Color: Codable, Equatable, Sendable {
        public let red: Double
        public let green: Double
        public let blue: Double
        public let alpha: Double

        public init(red: Double, green: Double, blue: Double, alpha: Double) {
            self.red = red
            self.green = green
            self.blue = blue
            self.alpha = alpha
        }
    }

    /// An icon, saved by style and name so that styles this version does not know still decode.
    public struct Icon: Codable, Equatable, Sendable {
        public let style: String
        public let name: String

        public init(style: String, name: String) {
            self.style = style
            self.name = name
        }
    }

    public let id: UUID
    public let title: String
    public let lightColor: Color
    public let darkColor: Color?
    public let icon: Icon

    public init(id: UUID, title: String, lightColor: Color, darkColor: Color?, icon: Icon) {
        self.id = id
        self.title = title
        self.lightColor = lightColor
        self.darkColor = darkColor
        self.icon = icon
    }
}
