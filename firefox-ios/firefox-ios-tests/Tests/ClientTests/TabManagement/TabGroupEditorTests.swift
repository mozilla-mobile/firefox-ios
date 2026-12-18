// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit
import XCTest

@testable import Client

@MainActor
final class TabGroupEditorTests: XCTestCase {
    func testSave_withBlankName_doesNotSave() {
        for name in ["", " ", "\n\t "] {
            let subject = createSubject(name: name) { _, _, _ in
                XCTFail("A group requires a nonblank name")
            }

            subject.save()
        }
    }

    func testSave_trimsNameAndPreservesCustomIconAndColor() {
        let icon = TabGroupIcon.sfSymbol("sun.max.fill")
        let color = CodableColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 0.4)
        var savedName: String?
        var savedIcon: TabGroupIcon?
        var savedColor: CodableColor?
        let subject = createSubject(name: " \nRoad Trip\t ", icon: icon, color: color) {
            savedName = $0
            savedIcon = $1
            savedColor = $2
        }

        subject.save()

        XCTAssertEqual(savedName, "Road Trip")
        XCTAssertEqual(savedIcon, icon)
        XCTAssertEqual(savedColor, color)
    }

    func testSave_withoutSelectingIcon_usesDefaultPickerIcon() {
        var savedIcon: TabGroupIcon?
        let subject = createSubject(name: "Work") { _, icon, _ in
            savedIcon = icon
        }

        subject.save()

        XCTAssertEqual(savedIcon, .acorn(StandardImageIdentifiers.Large.tabStackFill))
        XCTAssertEqual(savedIcon, TabGroupEditorView.iconOptions.first?.icon)
    }

    func testSave_withSelectedAcornIcon_preservesAssetIdentity() {
        let icon = TabGroupIcon.acorn(StandardImageIdentifiers.Large.homeFill)
        var savedIcon: TabGroupIcon?
        let subject = createSubject(name: "Home", icon: icon) { _, icon, _ in
            savedIcon = icon
        }

        subject.save()

        XCTAssertEqual(savedIcon, icon)
    }

    func testIconOptions_matchApprovedOrderAndHaveAccessibleNames() {
        let options = TabGroupEditorView.iconOptions

        XCTAssertEqual(options.map(\.id), [
            "tabStackFillLarge", "listFillLarge", "dataClearanceFillLarge", "bookmarkFillLarge", "lightningFillLarge",
            "heartFillLarge", "sponsoredStarFillLarge", "lightbulbFillLarge", "cloudFillLarge", "smileyFillLarge",
            "pawPrintFillLarge", "homeFillLarge", "briefcaseFillLarge", "graduationCapFillLarge", "bookFillLarge",
            "planeFillLarge", "carFillLarge", "mapFillLarge", "shoppingCartFillLarge", "walletFillLarge",
            "popcornFillLarge", "soccerBallLarge", "barbellFillLarge", "videoGameControllerFillLarge", "listenToPageLarge",
            "paletteFillLarge", "imageFillLarge", "flowerFillLarge", "hammerFillLarge", "usersFillLarge",
            "bedFillLarge", "whatsNewFillLarge", "partyPopperFillLarge", "activityLarge", "chartFillLarge"
        ])
        XCTAssertTrue(options.allSatisfy { !$0.localizedName.isEmpty })
        XCTAssertEqual(Set(options.map(\.localizedName)).count, options.count)
        XCTAssertEqual(options.first { $0.id == StandardImageIdentifiers.Large.soccerBall }?.localizedName,
                       String.TabGroups.IconNames.Field)
        for option in options {
            let image = UIImage(named: option.id)
            XCTAssertNotNil(image, option.id)
            XCTAssertEqual(option.icon.image.pngData(), image?.pngData(), option.id)
        }
    }

    func testPickerColor_withDefaultColor_usesContrastingNeutralForCurrentTheme() {
        let themes: [(theme: any Theme, expectedColor: UIColor)] = [
            (NovaLightTheme(), NovaLightTheme().colors.iconSecondary),
            (NovaDarkTheme(), NovaDarkTheme().colors.iconPrimary),
            (NovaNightModeTheme(), NovaNightModeTheme().colors.iconPrimary)
        ]

        for (theme, expectedColor) in themes {
            let subject = createSubject(theme: theme)
            let color = subject.pickerColor(for: TabGroupColorPalette.defaultColor)

            XCTAssertEqual(CodableColor(uiColor: color), CodableColor(uiColor: expectedColor))
            XCTAssertNotEqual(CodableColor(uiColor: color), CodableColor(uiColor: theme.colors.layer1))
        }
    }

    func testPickerColor_withPresetAndCustomColors_preservesBothAppearances() throws {
        let preset = try XCTUnwrap(TabGroupColorPalette.options.first { $0.id == "blue" })
        let custom = try XCTUnwrap(CodableColor(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? .cyan : .orange
        }))
        let themes: [any Theme] = [NovaLightTheme(), NovaDarkTheme()]

        for theme in themes {
            let subject = createSubject(theme: theme)

            for color in [preset.color, custom] {
                XCTAssertEqual(CodableColor(uiColor: subject.pickerColor(for: color)),
                               CodableColor(uiColor: TabGroupColorPalette.color(for: color, theme: theme)))
            }
        }
    }

    func testBadgeImage_withAcornIcon_tintsGlyphInBothAppearances() throws {
        let color = try XCTUnwrap(TabGroupColorPalette.options.first { $0.id == "blue" }?.color.uiColor)
        let image = TabGroupIcon.acorn(StandardImageIdentifiers.Large.bookmarkFill).badgeImage(color: color)
        let asset = try XCTUnwrap(image.imageAsset)

        for style in [UIUserInterfaceStyle.light, .dark] {
            try assertBadgeGlyph(asset.image(with: UITraitCollection(userInterfaceStyle: style)), equals: 255)
        }
    }

    func testBadgeImage_withAdaptiveColor_preservesBothAppearances() throws {
        let color = UIColor { traits in
            traits.userInterfaceStyle == .dark ? .cyan : .red
        }

        let image = TabGroupIcon.sfSymbol("house.fill").badgeImage(color: color)
        let asset = try XCTUnwrap(image.imageAsset)
        let light = asset.image(with: UITraitCollection(userInterfaceStyle: .light))
        let dark = asset.image(with: UITraitCollection(userInterfaceStyle: .dark))

        XCTAssertEqual(image.size, CGSize(width: 20, height: 20))
        XCTAssertEqual(image.renderingMode, .alwaysOriginal)
        XCTAssertNotEqual(light.pngData(), dark.pngData())
    }

    func testBadgeImage_withColoredPresets_usesWhiteGlyphInBothAppearances() throws {
        for option in TabGroupColorPalette.options where option.id != TabGroupColorPalette.defaultID {
            let image = TabGroupIcon.sfSymbol("square.fill").badgeImage(color: option.color.uiColor)
            let asset = try XCTUnwrap(image.imageAsset)

            for style in [UIUserInterfaceStyle.light, .dark] {
                try assertBadgeGlyph(asset.image(with: UITraitCollection(userInterfaceStyle: style)), equals: 255)
            }
        }
    }

    func testBadgeImage_withOpaqueColors_choosesContrastingGlyph() throws {
        for (background, expected) in [(UIColor.black, UInt8(255)), (.white, 0), (.blue, 255), (.yellow, 0)] {
            let image = TabGroupIcon.sfSymbol("square.fill").badgeImage(color: background)

            try assertBadgeGlyph(image, equals: expected)
        }
    }

    func testBadgeImage_withDefaultColor_choosesContrastingGlyphInBothAppearances() throws {
        let image = TabGroupIcon.sfSymbol("square.fill").badgeImage(color: TabGroupColorPalette.defaultColor.uiColor)
        let asset = try XCTUnwrap(image.imageAsset)

        try assertBadgeGlyph(asset.image(with: UITraitCollection(userInterfaceStyle: .light)), equals: 0)
        try assertBadgeGlyph(asset.image(with: UITraitCollection(userInterfaceStyle: .dark)), equals: 255)
    }

    func testBadgeImage_withTranslucentColor_accountsForBackdrop() throws {
        let color = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.3)
                : UIColor.black.withAlphaComponent(0.3)
        }
        let image = TabGroupIcon.sfSymbol("square.fill").badgeImage(color: color)
        let asset = try XCTUnwrap(image.imageAsset)

        try assertBadgeGlyph(asset.image(with: UITraitCollection(userInterfaceStyle: .light)), equals: 0)
        try assertBadgeGlyph(asset.image(with: UITraitCollection(userInterfaceStyle: .dark)), equals: 255)
    }

    func testRender_newAndEditedGroupsInEachTheme() throws {
        let blue = try XCTUnwrap(TabGroupColorPalette.options.first { $0.id == "blue" }?.color)
        let states: [(theme: any Theme, color: CodableColor)] = [
            (NovaLightTheme(), TabGroupColorPalette.defaultColor),
            (NovaLightTheme(), blue),
            (NovaDarkTheme(), TabGroupColorPalette.defaultColor),
            (LightTheme(), blue)
        ]

        for (index, state) in states.enumerated() {
            // A rendered editor outlives the leak check in its test window, so these managers are not tracked.
            let subject = TabGroupEditorView(windowUUID: .XCTestDefaultUUID,
                                             themeManager: MockThemeManager(currentTheme: state.theme),
                                             name: index == 0 ? "" : "Houses",
                                             color: state.color,
                                             isEditing: index > 0,
                                             onCancel: {},
                                             onSave: { _, _, _ in })

            XCTAssertFalse(render(subject).subviews.isEmpty)
        }
    }

    private func assertBadgeGlyph(_ image: UIImage,
                                  equals value: UInt8,
                                  file: StaticString = #filePath,
                                  line: UInt = #line) throws {
        let cgImage = try XCTUnwrap(image.cgImage, file: file, line: line)
        let center = CGRect(x: cgImage.width / 2, y: cgImage.height / 2, width: 1, height: 1)
        let cropped = try XCTUnwrap(cgImage.cropping(to: center), file: file, line: line)
        var pixel = [UInt8](repeating: 0, count: 4)
        try pixel.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress,
                                                  width: 1,
                                                  height: 1,
                                                  bitsPerComponent: 8,
                                                  bytesPerRow: 4,
                                                  space: CGColorSpaceCreateDeviceRGB(),
                                                  bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
                                                    | CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        XCTAssertEqual(Array(pixel.prefix(3)), [value, value, value], file: file, line: line)
        XCTAssertEqual(pixel[3], 255, file: file, line: line)
    }

    private func createSubject(name: String = "",
                               icon: TabGroupIcon = TabGroup.defaultIcon,
                               color: CodableColor = TabGroupColorPalette.defaultColor,
                               theme: any Theme = NovaLightTheme(),
                               onSave: @escaping (String, TabGroupIcon, CodableColor) -> Void = { _, _, _ in },
                               file: StaticString = #filePath,
                               line: UInt = #line) -> TabGroupEditorView {
        let themeManager = MockThemeManager(currentTheme: theme)
        trackForMemoryLeaks(themeManager, file: file, line: line)
        return TabGroupEditorView(windowUUID: .XCTestDefaultUUID,
                                  themeManager: themeManager,
                                  name: name,
                                  icon: icon,
                                  color: color,
                                  onCancel: {},
                                  onSave: onSave)
    }
}
