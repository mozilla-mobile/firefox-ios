// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI
import XCTest

@testable import Client

@MainActor
final class TabGroupsDestinationMenuTests: XCTestCase {
    func testMenuIcons_areAvailableFromAppLibrary() {
        for name in [StandardImageIdentifiers.Large.newTabGroup, StandardImageIdentifiers.Large.deviceMobileGradient] {
            XCTAssertNotNil(UIImage(named: name), name)
        }
    }

    func testNewGroupIcon_supportsTemplateTinting() throws {
        let image = try XCTUnwrap(UIImage(named: StandardImageIdentifiers.Large.newTabGroup))

        XCTAssertEqual(image.renderingMode, .alwaysTemplate)
    }

    func testDestinations_withGroups_preservesOrderAndOmitsPrivateTabs() {
        let ungroupedTitle = String(format: .TabGroups.UngroupedTabsTitle, 20.formatted())
        let destinations: [TabGroupsPickerViewModel.Destination] = [
            .init(id: "mobile", title: ungroupedTitle, kind: .device),
            .init(id: "houses", title: "Houses", kind: .group),
            .init(id: "private", title: "Private", kind: .privateTabs),
            .init(id: "trip", title: "Japan Trip", kind: .group)
        ]
        let subject = createSubject(destinations: destinations)

        XCTAssertEqual(subject.viewModel.switcherDestinations.map(\.id), ["mobile", "houses", "trip"])
        XCTAssertEqual(subject.viewModel.switcherDestinations.map(\.title), [ungroupedTitle, "Houses", "Japan Trip"])
    }

    func testDestinations_withNoGroups_containsUngroupedCountOnly() {
        let ungroupedTitle = String(format: .TabGroups.UngroupedTabsTitle, 1.formatted())
        let subject = createSubject(destinations: [.init(id: "mobile", title: ungroupedTitle, kind: .device)])

        XCTAssertEqual(subject.viewModel.switcherDestinations.count, 1)
        XCTAssertEqual(subject.viewModel.switcherDestinations.first?.title, ungroupedTitle)
    }

    func testSelection_reportsCurrentDestinationAndDispatchesChosenDestination() {
        var actions: [TabGroupsPickerAction] = []
        let subject = createSubject(selectedDestinationID: "houses", onAction: { actions.append($0) })

        XCTAssertEqual(subject.selection.wrappedValue, "houses")

        subject.selection.wrappedValue = "mobile"

        XCTAssertEqual(actions, [.selectDestination(id: "mobile")])
    }

    func testRender_withUngroupedTabsAndGroupsSelected() {
        let destinations: [TabGroupsPickerViewModel.Destination] = [
            .init(id: "mobile", title: "20 Tabs", kind: .device),
            .init(id: "houses", title: "Houses", kind: .group, icon: .sfSymbol("house.fill"), color: .blue),
            .init(id: "trip", title: "Japan Trip", kind: .group)
        ]

        for selectedDestinationID in ["mobile", "houses"] {
            let view = render(createSubject(destinations: destinations, selectedDestinationID: selectedDestinationID))

            XCTAssertFalse(view.subviews.isEmpty)
        }
    }

    private func createSubject(destinations: [TabGroupsPickerViewModel.Destination] = [],
                               selectedDestinationID: String = "mobile",
                               onAction: @escaping (TabGroupsPickerAction) -> Void = { _ in })
    -> TabGroupsDestinationMenuView<Text> {
        let model = TabGroupsPickerViewModel(
            accentColor: .accentColor,
            destinations: destinations,
            selectedDestinationID: selectedDestinationID
        )
        return TabGroupsDestinationMenuView(viewModel: model, onAction: onAction) {
            Text(verbatim: "Tab Groups")
        }
    }
}
