// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import XCTest

@testable import Client

@MainActor
final class ClearPrivateDataTableViewControllerTests: XCTestCase {
    private let togglesSection = 1
    private let clearButtonSection = 2
    private let featureFlags = MockNimbusFeatureFlags()
    private var profile: MockProfile!

    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
        profile = makeProfile()
    }

    override func tearDown() async throws {
        profile = nil
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testClearButton_withDefaultToggles_isNotDimmed() {
        let subject = createSubject()

        let clearButton = clearButtonCell(subject)

        XCTAssertEqual(titleColor(clearButton), subject.currentTheme().colors.textCritical)
    }

    func testClearButton_afterTurningOffAllToggles_isDimmed() {
        let subject = createSubject()
        let clearButton = clearButtonCell(subject)

        setAllToggles(subject, isOn: false)

        XCTAssertEqual(titleColor(clearButton), subject.currentTheme().colors.textDisabled)
    }

    func testClearButton_afterTurningAToggleBackOn_isNotDimmed() {
        let subject = createSubject()
        let clearButton = clearButtonCell(subject)
        setAllToggles(subject, isOn: false)

        setToggle(subject, row: 0, isOn: true)

        XCTAssertEqual(titleColor(clearButton), subject.currentTheme().colors.textCritical)
    }

    func testClearButton_whenDimmed_staysDimmedAfterThemeIsApplied() {
        let subject = createSubject()
        let clearButton = clearButtonCell(subject)
        setAllToggles(subject, isOn: false)

        clearButton.applyTheme(theme: subject.currentTheme())

        XCTAssertEqual(titleColor(clearButton), subject.currentTheme().colors.textDisabled)
    }

    func testClearButton_whenOpenedWithAllTogglesOff_isDimmed() {
        let toggleCount = createSubject().tableView.numberOfRows(inSection: togglesSection)
        profile.prefs.setObject([Bool](repeating: false, count: toggleCount), forKey: "clearprivatedata.toggles")
        let subject = createSubject()

        let clearButton = clearButtonCell(subject)

        XCTAssertEqual(titleColor(clearButton), subject.currentTheme().colors.textDisabled)
    }

    // MARK: - Helpers

    private func createSubject() -> ClearPrivateDataTableViewController {
        featureFlags.enabledFlags = []
        let availability = BrowserDataTransferAvailability(
            featureFlags: featureFlags,
            isOperatingSystemSupported: true,
            isEligibleBuild: true,
            registeredActivityTypes: Set(BrowserDataTransferDirection.allCases.map(\.activityType)),
            implementedDirections: Set(BrowserDataTransferDirection.allCases)
        )
        let subject = ClearPrivateDataTableViewController(
            profile: profile,
            tabManager: MockTabManager(),
            browserDataTransferAvailability: availability
        )
        subject.loadViewIfNeeded()
        trackForMemoryLeaks(subject)
        return subject
    }

    private func clearButtonCell(_ subject: ClearPrivateDataTableViewController) -> ThemedTableViewCell {
        let cell = subject.tableView(subject.tableView, cellForRowAt: IndexPath(row: 0, section: clearButtonSection))
        return cell as? ThemedTableViewCell ?? ThemedTableViewCell()
    }

    private func setAllToggles(_ subject: ClearPrivateDataTableViewController, isOn: Bool) {
        for row in 0..<subject.tableView.numberOfRows(inSection: togglesSection) {
            setToggle(subject, row: row, isOn: isOn)
        }
    }

    private func setToggle(_ subject: ClearPrivateDataTableViewController, row: Int, isOn: Bool) {
        let cell = subject.tableView(subject.tableView, cellForRowAt: IndexPath(row: row, section: togglesSection))
        guard let toggle = cell.accessoryView as? UISwitch else {
            XCTFail("Missing toggle at row \(row)")
            return
        }
        toggle.isOn = isOn
        toggle.sendActions(for: .valueChanged)
    }

    private func titleColor(_ cell: UITableViewCell) -> UIColor? {
        let title = cell.contentView.subviews
            .compactMap { $0 as? UILabel }
            .first { $0.text == .SettingsClearPrivateDataClearButton }
        return title?.textColor
    }
}
