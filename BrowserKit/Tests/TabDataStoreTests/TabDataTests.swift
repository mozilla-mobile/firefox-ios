// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import XCTest
@testable import TabDataStore

final class TabDataTests: XCTestCase {
    private let tabID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private let groupID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

    func testDecode_recordSavedBeforeTabGroups_hasNoGroupID() throws {
        let data = Data("""
        {
            "id": "\(tabID.uuidString)",
            "title": "Saved",
            "siteUrl": "https://example.com",
            "faviconURL": null,
            "isPrivate": false,
            "lastUsedTime": 0,
            "createdAtTime": 0,
            "temporaryDocumentSession": []
        }
        """.utf8)

        let tabData = try JSONDecoder().decode(TabData.self, from: data)

        XCTAssertEqual(tabData.id, tabID)
        XCTAssertEqual(tabData.siteUrl, "https://example.com")
        XCTAssertNil(tabData.groupID)
    }

    func testEncodeThenDecode_preservesGroupID() throws {
        let tabData = makeTabData(groupID: groupID)

        let decoded = try JSONDecoder().decode(TabData.self, from: JSONEncoder().encode(tabData))

        XCTAssertEqual(decoded.groupID, groupID)
    }

    func testEncodeThenDecode_withinWindowData_preservesGroupIDPerTab() throws {
        let ungroupedID = UUID()
        let window = WindowData(id: UUID(),
                                activeTabId: tabID,
                                tabData: [makeTabData(groupID: groupID), makeTabData(id: ungroupedID)])

        let decoded = try JSONDecoder().decode(WindowData.self, from: JSONEncoder().encode(window))

        XCTAssertEqual(decoded.tabData.map(\.id), [tabID, ungroupedID])
        XCTAssertEqual(decoded.tabData.map(\.groupID), [groupID, nil])
    }

    private func makeTabData(id: UUID? = nil, groupID: UUID? = nil) -> TabData {
        TabData(id: id ?? tabID,
                title: "Saved",
                siteUrl: "https://example.com",
                faviconURL: nil,
                isPrivate: false,
                lastUsedTime: Date(timeIntervalSince1970: 0),
                createdAtTime: Date(timeIntervalSince1970: 0),
                temporaryDocumentSession: [:],
                groupID: groupID)
    }
}
