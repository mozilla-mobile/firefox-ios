// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import TabDataStore
import XCTest
@testable import Client

final class TabGroupIconTests: XCTestCase {
    func testEncodeDecode_withAcornIcon_preservesAssetIdentity() throws {
        let expected = TabGroupIcon.acorn(StandardImageIdentifiers.Large.homeFill)

        let data = try JSONEncoder().encode(expected)
        let result = try JSONDecoder().decode(TabGroupIcon.self, from: data)

        XCTAssertEqual(result, expected)
    }

    func testEncode_withAcornIcon_storesKindAndName() throws {
        let data = try JSONEncoder().encode(TabGroupIcon.acorn(StandardImageIdentifiers.Large.homeFill))

        let result = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String: String]])

        XCTAssertEqual(result, ["acorn": ["_0": "homeFillLarge"]])
    }

    func testEncodeDecode_withUnknownAcornAsset_preservesName() throws {
        let expected = TabGroupIcon.acorn("futureIconLarge")

        let data = try JSONEncoder().encode(expected)
        let result = try JSONDecoder().decode(TabGroupIcon.self, from: data)

        XCTAssertEqual(result, expected)
    }

    func testEncodeDecode_withSFSymbol_preservesIcon() throws {
        let expected = TabGroupIcon.sfSymbol("house.fill")

        let data = try JSONEncoder().encode(expected)
        let result = try JSONDecoder().decode(TabGroupIcon.self, from: data)

        XCTAssertEqual(result, expected)
    }

    func testEncode_withSFSymbol_storesKindAndName() throws {
        let data = try JSONEncoder().encode(TabGroupIcon.sfSymbol("house.fill"))

        let result = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String: String]])

        XCTAssertEqual(result, ["sfSymbol": ["_0": "house.fill"]])
    }

    func testDecode_withUnknownKind_throwsDecodingError() {
        let data = Data(#"{"futureKind":{"_0":"house.fill"}}"#.utf8)

        XCTAssertThrowsError(try JSONDecoder().decode(TabGroupIcon.self, from: data)) { error in
            XCTAssertTrue(error is DecodingError)
        }
    }

    func testEncodeDecode_withUnknownSymbolName_preservesName() throws {
        let expected = TabGroupIcon.sfSymbol("future.symbol.name")

        let data = try JSONEncoder().encode(expected)
        let result = try JSONDecoder().decode(TabGroupIcon.self, from: data)

        XCTAssertEqual(result, expected)
    }

    func testInit_withoutIcon_defaultsToAcornTabsIcon() {
        let subject = TabGroup(title: "Work")

        XCTAssertEqual(subject.icon, .acorn(StandardImageIdentifiers.Large.tabStackFill))
    }

    func testTabGroupData_roundTripsGroup() {
        let group = TabGroup(title: "Work",
                             color: CodableColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 0.4),
                             icon: .sfSymbol("star"))

        XCTAssertEqual(TabGroup(data: group.data), group)
    }

    func testTabGroupData_roundTripsAcornIcon() {
        let icon = TabGroupIcon.acorn(StandardImageIdentifiers.Large.homeFill)

        XCTAssertEqual(TabGroupIcon(data: icon.data), icon)
    }

    func testInitFromTabGroupData_withUnknownIconStyle_usesDefaultIcon() {
        let data = TabGroupData(id: UUID(),
                                title: "Work",
                                lightColor: TabGroupData.Color(red: 0.1, green: 0.2, blue: 0.3, alpha: 1),
                                darkColor: nil,
                                icon: TabGroupData.Icon(style: "futureStyle", name: "star"))

        XCTAssertEqual(TabGroup(data: data).icon, TabGroup.defaultIcon)
    }
}
