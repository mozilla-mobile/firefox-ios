// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import XCTest
@testable import TabDataStore

final class WindowDataTests: XCTestCase {
    private let windowID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private let tabID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

    func testDecode_windowSavedBeforeTabGroups_hasNoGroups() throws {
        let data = Data("""
        {
            "id": "\(windowID.uuidString)",
            "activeTabId": "\(tabID.uuidString)",
            "tabData": []
        }
        """.utf8)

        let window = try JSONDecoder().decode(WindowData.self, from: data)

        XCTAssertEqual(window.id, windowID)
        XCTAssertEqual(window.activeTabId, tabID)
        XCTAssertEqual(window.tabGroupData, [])
    }

    func testEncodeThenDecode_preservesGroups() throws {
        let groups = [makeGroup(title: "Work"), makeGroup(title: "Travel", darkColor: nil)]
        let window = WindowData(id: windowID, activeTabId: tabID, tabData: [], tabGroupData: groups)

        let decoded = try JSONDecoder().decode(WindowData.self, from: JSONEncoder().encode(window))

        XCTAssertEqual(decoded.id, windowID)
        XCTAssertEqual(decoded.activeTabId, tabID)
        XCTAssertEqual(decoded.tabGroupData, groups)
    }

    func testInit_withoutGroups_hasNoGroups() {
        let window = WindowData(id: windowID, activeTabId: tabID, tabData: [])

        XCTAssertEqual(window.tabGroupData, [])
    }

    private func makeGroup(title: String,
                           darkColor: TabGroupData.Color? = TabGroupData.Color(red: 0.1,
                                                                               green: 0.2,
                                                                               blue: 0.5,
                                                                               alpha: 1)) -> TabGroupData {
        TabGroupData(id: UUID(),
                     title: title,
                     lightColor: TabGroupData.Color(red: 0.2, green: 0.4, blue: 0.9, alpha: 1),
                     darkColor: darkColor,
                     icon: TabGroupData.Icon(style: "sfSymbol", name: "star"))
    }
}
