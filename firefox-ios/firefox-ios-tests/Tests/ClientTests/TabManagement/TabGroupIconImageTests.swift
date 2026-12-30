// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit
import XCTest
@testable import Client

final class TabGroupIconImageTests: XCTestCase {
    private let symbolFallbacks = [
        (preferred: "rectangle.portrait.on.rectangle.portrait.angled.fill",
         fallback: "rectangle.fill.on.rectangle.angled.fill"),
        (preferred: "soccerball", fallback: "sportscourt.fill"),
        (preferred: "popcorn.fill", fallback: "film.fill"),
        (preferred: "dumbbell.fill", fallback: "figure.walk"),
        (preferred: "party.popper.fill", fallback: "wand.and.stars"),
        (preferred: "camera.macro", fallback: "leaf.fill"),
        (preferred: "sparkles.2", fallback: "sparkles"),
        (preferred: "headphones.over.ear", fallback: "headphones"),
        (preferred: "wallet.bifold.fill", fallback: "wallet.pass.fill")
    ]

    func testImage_withAcornIcon_usesItsNamedAsset() throws {
        let expected = try XCTUnwrap(UIImage(named: StandardImageIdentifiers.Large.homeFill))
        let icon = TabGroupIcon.acorn(StandardImageIdentifiers.Large.homeFill)

        let result = icon.image

        XCTAssertEqual(result.pngData(), expected.pngData())
        XCTAssertEqual(result.renderingMode, .alwaysTemplate)
    }

    func testImage_withUnknownAcornIcon_usesDefaultAsset() throws {
        let expected = try XCTUnwrap(UIImage(named: StandardImageIdentifiers.Large.tabStackFill))
        let icon = TabGroupIcon.acorn("unavailable-tab-group-asset")

        let result = icon.image

        XCTAssertEqual(result.pngData(), expected.pngData())
        XCTAssertEqual(icon, .acorn("unavailable-tab-group-asset"))
    }

    func testSystemImageName_withSymbolOutsidePicker_preservesName() {
        let icon = TabGroupIcon.sfSymbol("sun.max.fill")

        XCTAssertEqual(TabGroupIcon.systemImageName("sun.max.fill"), "sun.max.fill")
        XCTAssertTrue(icon.image.isSymbolImage)
    }

    func testSystemImageName_withUnknownSymbol_usesDefaultSymbol() {
        let icon = TabGroupIcon.sfSymbol("unavailable-tab-group-symbol")

        XCTAssertEqual(TabGroupIcon.systemImageName("unavailable-tab-group-symbol"), "square.stack.fill")
        XCTAssertTrue(icon.image.isSymbolImage)
    }

    func testSystemImageName_withPreferredSymbolAvailable_preservesPreferredName() {
        for symbols in symbolFallbacks {
            let name = TabGroupIcon.systemImageName(symbols.preferred) {
                [symbols.preferred, symbols.fallback].contains($0)
            }

            XCTAssertEqual(name, symbols.preferred)
        }
    }

    func testSystemImageName_withOnlyFallbackSymbolAvailable_preservesStoredIcon() {
        for symbols in symbolFallbacks {
            let name = TabGroupIcon.systemImageName(symbols.preferred, isAvailable: { $0 == symbols.fallback })

            XCTAssertEqual(name, symbols.fallback)
            XCTAssertNotNil(UIImage(systemName: symbols.fallback), "Missing fallback symbol: \(symbols.fallback)")
        }
    }

    func testSystemImageName_withNoSymbolAvailable_usesDefaultSymbol() {
        for symbols in symbolFallbacks {
            let name = TabGroupIcon.systemImageName(symbols.preferred, isAvailable: { _ in false })

            XCTAssertEqual(name, "square.stack.fill")
        }
    }
}
