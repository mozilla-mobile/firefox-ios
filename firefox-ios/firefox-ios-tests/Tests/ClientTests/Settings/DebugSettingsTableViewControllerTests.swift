// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common
@testable import Client

@MainActor
final class DebugSettingsTableViewControllerTests: XCTestCase {
    private var delegate: MockSettingsFlowDelegate!

    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
        delegate = MockSettingsFlowDelegate()
    }

    override func tearDown() async throws {
        delegate = nil
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testSections_matchNativeCollationAndIndex() {
        let subject = createSubject()
        subject.settings = subject.generateSettings()
        let collation = UILocalizedIndexedCollation.current()
        let titles = subject.settings.compactMap { $0.title?.string }

        XCTAssertEqual(subject.tableView.style, .plain)
        XCTAssertFalse(titles.isEmpty)
        XCTAssertEqual(titles, collation.sectionTitles.filter { titles.contains($0) })
        XCTAssertEqual(subject.sectionIndexTitles(for: subject.tableView), titles)
        for (index, section) in subject.settings.enumerated() {
            let rowTitles = section.children.compactMap { $0.title?.string }
            XCTAssertEqual(rowTitles, rowTitles.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
            let destination = subject.tableView(subject.tableView,
                                                sectionForSectionIndexTitle: titles[index],
                                                at: index)
            XCTAssertEqual(destination, index)
        }
    }

    func testSearch_filtersCaseInsensitivelyAndRestoresOptionsWhenCleared() {
        let subject = createSubject()
        subject.loadViewIfNeeded()
        subject.reloadView()
        let originalTitles = subject.settings.flatMap(\.children).compactMap { $0.title?.string }
        subject.searchBar.text = "  REMOTE SETTINGS  "
        subject.reloadView()

        let titles = subject.settings.flatMap(\.children).compactMap { $0.title?.string }
        XCTAssertTrue(titles.contains("Remote Settings Server"))
        XCTAssertTrue(titles.contains("Force Remote Settings Sync"))
        XCTAssertLessThan(titles.count, originalTitles.count)
        XCTAssertNil(subject.sectionIndexTitles(for: subject.tableView))

        subject.searchBar.text = ""
        subject.reloadView()
        XCTAssertEqual(subject.settings.flatMap(\.children).compactMap { $0.title?.string }, originalTitles)
        XCTAssertNotNil(subject.sectionIndexTitles(for: subject.tableView))
    }

    #if MOZ_CHANNEL_beta || MOZ_CHANNEL_developer
    func testSearch_includesInstallationAndVPNAlertOptions() {
        let subject = createSubject()
        subject.loadViewIfNeeded()
        let cases = [
            ("installation", ["View installation details", "Test installation flow"]),
            ("vpn", [
                "VPN: Show Failure Alert",
                "VPN: Show Data Limit Alert",
                "VPN: Simulate Quota Exceeded on Next Rotation",
                "VPN: Show Location Unavailable Alert",
                "VPN: Show Connection Failed Alert",
                "VPN: Fail Next Connection",
                "VPN: Fall Back on Next Location Switch",
                "VPN: Show Status Pill on Next Foreground"
            ])
        ]
        for (query, expectedTitles) in cases {
            subject.searchBar.text = query
            subject.reloadView()

            let titles = subject.settings.flatMap(\.children).compactMap { $0.title?.string }
            for title in expectedTitles {
                XCTAssertTrue(titles.contains(title), "Missing search result: \(title)")
            }
        }
    }
    #endif

    func testSearch_noMatchesShowsEmptyState() {
        let subject = createSubject()
        subject.loadViewIfNeeded()
        subject.searchBar.text = "no matching debug setting"
        subject.reloadView()

        XCTAssertTrue(subject.settings.isEmpty)
        XCTAssertEqual((subject.tableView.backgroundView as? UILabel)?.text, "No results")
    }

    func testFilterAndSort_matchesAccentsAndStatusAndOmitsHiddenRows() {
        let subject = createSubject()
        subject.loadViewIfNeeded()
        let rows = [
            Setting(title: NSAttributedString(string: "Zulu")),
            Setting(title: NSAttributedString(string: "Éclair")),
            StatusSetting(title: NSAttributedString(string: "Alpha")),
            InvisibleSetting(title: NSAttributedString(string: "Hidden"))
        ]
        let section = SettingSection(title: NSAttributedString(string: "Options"), children: rows)
        XCTAssertEqual(subject.filterAndSort([section]).flatMap(\.children).compactMap { $0.title?.string },
                       ["Alpha", "Éclair", "Zulu"])

        subject.searchBar.text = "eclair"
        XCTAssertEqual(subject.filterAndSort([section]).flatMap(\.children).count, 1)

        subject.searchBar.text = "staging"
        let results = subject.filterAndSort([section])
        XCTAssertEqual(results.first?.title?.string, "Options")
        XCTAssertEqual(results.first?.children.first?.title?.string, "Alpha")
    }

    func testCoordinatedActions_callExistingRoutes() {
        let subject = createSubject()

        subject.pressedExperiments()
        subject.pressedFirefoxSuggest()
        subject.pressedOpenFiftyTabs()
        subject.pressedDebugFeatureFlags()

        XCTAssertEqual(delegate.showExperimentsCalled, 1)
        XCTAssertEqual(delegate.showFirefoxSuggestCalled, 1)
        XCTAssertEqual(delegate.debugTestTabsCount, 50)
        XCTAssertEqual(delegate.showDebugFeatureFlagsCalled, 1)
    }

    func testAddShortcuts_recordsTwentyDistinctSites() async throws {
        let profile = makeProfile()
        let notificationCenter = try XCTUnwrap(profile.mockNotificationCenter as? MockNotificationCenter)
        let sitesUpdated = expectation(description: "Twenty visits saved")
        sitesUpdated.expectedFulfillmentCount = 20
        notificationCenter.postCalled = { name in
            if name == .TopSitesUpdated {
                sitesUpdated.fulfill()
            }
        }
        let subject = DebugSettingsTableViewController(profile: profile,
                                                       tabManager: MockTabManager(),
                                                       parentCoordinator: delegate)

        subject.pressedAddShortcuts()

        await fulfillment(of: [sitesUpdated], timeout: 5)
        let result = await profile.places.getTopFrecentSiteInfos(limit: 20, thresholdOption: .none).asyncValue
        let sites = try XCTUnwrap(result.successValue)
        XCTAssertEqual(Set(sites.map(\.url)).count, 20)
    }

    func testFeatureFlags_searchesAndSortsExistingSections() {
        let subject = FeatureFlagsDebugViewController(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        subject.loadViewIfNeeded()
        subject.reloadView()
        for section in subject.settings {
            let titles = section.children.compactMap { $0.title?.string }
            XCTAssertEqual(titles, titles.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        }
        subject.searchBar.text = "background audio"
        subject.reloadView()

        XCTAssertTrue(subject.settings.flatMap(\.children).contains { $0.title?.string == "Background Audio" })
    }

    private func createSubject() -> DebugSettingsTableViewController {
        let subject = DebugSettingsTableViewController(profile: makeProfile(),
                                                       tabManager: MockTabManager(),
                                                       parentCoordinator: delegate)
        trackForMemoryLeaks(subject)
        return subject
    }
}

private class StatusSetting: Setting {
    override var status: NSAttributedString? { NSAttributedString(string: "Staging") }
}

private class InvisibleSetting: Setting {
    override var hidden: Bool { true }
}
