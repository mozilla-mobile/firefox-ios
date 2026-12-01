// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
@testable import MenuKit

@MainActor
final class MenuSectionTests: XCTestCase {
    func testAsRegularSection_shouldNotBeHorizontalTabsSection() {
        let section = MenuSection(isHorizontalTabsSection: true, options: createOptions(count: 4))

        XCTAssertFalse(section.asRegularSection().isHorizontalTabsSection)
    }

    func testAsRegularSection_shouldKeepOptionsAndOtherProperties() {
        let section = MenuSection(
            isHorizontalTabsSection: true,
            groupA11yLabel: "Library",
            isExpanded: false,
            isHomepage: true,
            options: createOptions(count: 4)
        )

        let regularSection = section.asRegularSection()

        XCTAssertEqual(regularSection.groupA11yLabel, "Library")
        XCTAssertEqual(regularSection.isExpanded, false)
        XCTAssertTrue(regularSection.isHomepage)
        XCTAssertEqual(regularSection.options, section.options)
    }

    func testAsRegularSection_shouldShowOneMenuCellPerOption() {
        let tableView = UITableView()
        tableView.register(MenuCell.self, forCellReuseIdentifier: MenuCell.cellIdentifier)
        let helper = MenuTableViewHelper(tableView: tableView)
        let section = MenuSection(isHorizontalTabsSection: true, options: createOptions(count: 4))

        helper.updateData([section.asRegularSection()], theme: nil, isBannerVisible: false)
        helper.reload()

        XCTAssertEqual(helper.numberOfRowsInSection(0), 4)
        for row in 0..<4 {
            XCTAssertTrue(helper.cellForRowAt(tableView, IndexPath(row: row, section: 0)) is MenuCell)
        }
    }

    func testAsRegularSection_shouldRunActionOfSelectedRow() {
        var tappedOptions = [Int]()
        let tableView = UITableView()
        let helper = MenuTableViewHelper(tableView: tableView)
        let options = createOptions(count: 4) { tappedOptions.append($0) }
        let section = MenuSection(isHorizontalTabsSection: true, options: options)

        helper.updateData([section.asRegularSection()], theme: nil, isBannerVisible: false)
        helper.didSelectRowAt(tableView, IndexPath(row: 2, section: 0))

        XCTAssertEqual(tappedOptions, [2])
    }

    // MARK: - Helpers

    private func createOptions(count: Int, onTap: (@MainActor (Int) -> Void)? = nil) -> [MenuElement] {
        return (0..<count).map { index in
            MenuElement(
                title: "Option \(index)",
                iconName: "",
                isEnabled: true,
                isActive: false,
                a11yLabel: "",
                a11yHint: "",
                a11yId: "",
                action: { onTap?(index) }
            )
        }
    }
}
