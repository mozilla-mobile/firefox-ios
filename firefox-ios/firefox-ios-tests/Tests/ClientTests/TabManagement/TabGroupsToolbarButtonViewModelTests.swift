// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common
import UIKit

@testable import Client

final class TabGroupsToolbarButtonViewModelTests: TabManagerTestsBase {
    override func setUp() async throws {
        try await super.setUp()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in
            TabGroupsFeature(variables)
        }
        try await super.tearDown()
    }

    // MARK: - configure

    @MainActor
    func testConfigure_withoutButtonState_preservesAction() {
        let action = makeTabsAction()

        XCTAssertEqual(TabGroupsToolbarButtonViewModel.configure(action, buttonState: nil), action)
    }

    @MainActor
    func testConfigure_withNonTabsAction_preservesAction() {
        let action = ToolbarActionConfiguration(actionType: .menu,
                                                iconName: "menu",
                                                isEnabled: true,
                                                a11yLabel: "Menu",
                                                a11yId: "menu")

        XCTAssertEqual(configure(action, tabCount: 2), action)
    }

    @MainActor
    func testConfigure_withPrivateBadge_preservesAction() {
        let action = makeTabsAction(badgeImageName: "privateMode")

        XCTAssertEqual(configure(action, tabCount: 1, group: TabGroup(title: "Work")), action)
    }

    @MainActor
    func testConfigure_withoutSelectedGroup_usesUnbadgedThumbnailStack() {
        let screenshot = UIImage(systemName: "globe")
        let action = makeTabsAction(previousTabScreenshot: screenshot, nextTabScreenshot: screenshot)

        let configured = configure(action, tabCount: 2)

        XCTAssertNil(configured.iconName)
        XCTAssertTrue(configured.usesFramedTabThumbnails)
        XCTAssertNil(configured.bottomLeadingBadgeImage)
        XCTAssertNil(configured.bottomLeadingBadgeShadowColor)
        XCTAssertEqual(configured.numberOfTabs, 2)
        XCTAssertEqual(configured.largeContentTitle, largeContentTitle(for: 2))
        XCTAssertEqual(configured.previousTabScreenshot, screenshot)
        XCTAssertEqual(configured.nextTabScreenshot, screenshot)
        XCTAssertEqual(configured.cacheId, action.cacheId)
        XCTAssertEqual(configured.a11yLabel, action.a11yLabel)
    }

    @MainActor
    func testConfigure_withSelectedGroup_addsCachedBadge() {
        let group = TabGroup(title: "Work", icon: .sfSymbol("bag.fill"))
        let action = makeTabsAction()

        let configured = configure(action, tabCount: 1, group: group)
        let repeated = configure(action, tabCount: 1, group: group)

        XCTAssertEqual(configured.numberOfTabs, 1)
        XCTAssertNotNil(configured.bottomLeadingBadgeImage)
        XCTAssertEqual(configured.bottomLeadingBadgeShadowColor, group.color.uiColor)
        XCTAssertEqual(repeated, configured)
        XCTAssertTrue(repeated.bottomLeadingBadgeImage === configured.bottomLeadingBadgeImage)
        XCTAssertTrue(repeated.bottomLeadingBadgeShadowColor === configured.bottomLeadingBadgeShadowColor)
    }

    @MainActor
    func testConfigure_withPresetColor_usesThemeTokensForBadgeShadow() throws {
        let color = try XCTUnwrap(TabGroupColorPalette.options.first { $0.id == "blue" }).color
        let group = TabGroup(title: "Work", color: color)

        let configured = configure(makeTabsAction(), tabCount: 1, group: group)
        let shadowColor = try XCTUnwrap(configured.bottomLeadingBadgeShadowColor)
        let asset = try XCTUnwrap(configured.bottomLeadingBadgeImage?.imageAsset)

        XCTAssertNotEqual(asset.image(with: UITraitCollection(userInterfaceStyle: .light)).pngData(),
                          asset.image(with: UITraitCollection(userInterfaceStyle: .dark)).pngData())
        let themes: [any Theme] = [NovaLightTheme(), NovaDarkTheme()]
        for theme in themes {
            let traits = UITraitCollection(userInterfaceStyle: theme.type.getInterfaceStyle())
            let actualComponents = try XCTUnwrap(shadowColor.resolvedColor(with: traits).cgColor.components)
            let expectedComponents = try XCTUnwrap(theme.colors.tabGroupBlue.cgColor.components)
            XCTAssertEqual(actualComponents.count, expectedComponents.count)
            for (actualComponent, expectedComponent) in zip(actualComponents, expectedComponents) {
                XCTAssertEqual(actualComponent, expectedComponent, accuracy: 0.000_001)
            }
        }
    }

    @MainActor
    func testConfigure_whenGroupIconOrColorChanges_updatesBadge() throws {
        let blue = try XCTUnwrap(TabGroupColorPalette.options.first { $0.id == "blue" }).color
        let red = try XCTUnwrap(TabGroupColorPalette.options.first { $0.id == "red" }).color
        var group = TabGroup(title: "Work", color: blue, icon: .sfSymbol("bag.fill"))
        let action = makeTabsAction()
        let original = configure(action, tabCount: 1, group: group)

        group.icon = .sfSymbol("house.fill")
        let changedIcon = configure(action, tabCount: 1, group: group)
        group.color = red
        let changedColor = configure(action, tabCount: 1, group: group)

        XCTAssertNotEqual(changedIcon.bottomLeadingBadgeImage?.pngData(), original.bottomLeadingBadgeImage?.pngData())
        XCTAssertNotEqual(changedColor.bottomLeadingBadgeImage?.pngData(), changedIcon.bottomLeadingBadgeImage?.pngData())
        XCTAssertEqual(changedColor.bottomLeadingBadgeShadowColor.flatMap { CodableColor(uiColor: $0) }, red)
    }

    @MainActor
    func testConfigure_withZeroTabs_usesZeroCountTitle() {
        let configured = configure(makeTabsAction(), tabCount: 0)

        XCTAssertEqual(configured.numberOfTabs, 0)
        XCTAssertEqual(configured.largeContentTitle, largeContentTitle(for: 0))
    }

    @MainActor
    func testConfigure_withCountCrossing99_updatesOverflowTitleAndKeepsBadge() {
        let group = TabGroup(title: "Work")
        let action = makeTabsAction()

        let overflow = configure(action, tabCount: 100, group: group)
        let regular = configure(action, tabCount: 99, group: group)

        XCTAssertEqual(overflow.largeContentTitle, .Toolbars.TabsButtonOverflowLargeContentTitle)
        XCTAssertEqual(regular.largeContentTitle, largeContentTitle(for: 99))
        XCTAssertTrue(regular.bottomLeadingBadgeImage === overflow.bottomLeadingBadgeImage)
    }

    // MARK: - TabGroupsToolbarButtonState

    @MainActor
    func testButtonState_withoutGroupManagerOrFlag_isNil() {
        let groups = TabGroupManager()
        groups.load([])
        let groupedManager = createSubject(tabs: generateTabs(count: 1), groupManager: groups)

        XCTAssertNil(TabGroupsToolbarButtonState(tabManager: createSubject()))

        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        XCTAssertNil(TabGroupsToolbarButtonState(tabManager: groupedManager))
    }

    @MainActor
    func testButtonState_usesSelectedGroupAndCountsOnlyItsTabs() throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 3)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [tabs[0].tabUUID, tabs[2].tabUUID]))

        let grouped = try XCTUnwrap(TabGroupsToolbarButtonState(tabManager: manager))
        manager.selectTabGroup(nil, selectingTab: false)
        let ungrouped = try XCTUnwrap(TabGroupsToolbarButtonState(tabManager: manager))

        XCTAssertEqual(grouped.tabCount, 2)
        XCTAssertEqual(grouped.selectedGroup?.id, groupID)
        XCTAssertEqual(ungrouped.tabCount, 1)
        XCTAssertNil(ungrouped.selectedGroup)
    }

    @MainActor
    func testButtonState_whenGroupIsRemovedWithoutChangingTabCount_dropsTheGroup() throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 2)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [tabs[0].tabUUID]))
        let groupedState = try XCTUnwrap(TabGroupsToolbarButtonState(tabManager: manager))

        try manager.ungroupTabGroup(groupID)
        let ungroupedState = try XCTUnwrap(TabGroupsToolbarButtonState(tabManager: manager))

        XCTAssertEqual(manager.normalTabs.count, 2)
        XCTAssertEqual(groupedState.selectedGroup?.id, groupID)
        XCTAssertNil(ungroupedState.selectedGroup)
        XCTAssertNotEqual(ungroupedState, groupedState)
    }

    // MARK: - Helpers

    @MainActor
    private func configure(_ action: ToolbarActionConfiguration,
                           tabCount: Int,
                           group: TabGroup? = nil) -> ToolbarActionConfiguration {
        let buttonState = TabGroupsToolbarButtonState(tabCount: tabCount, selectedGroup: group)
        return TabGroupsToolbarButtonViewModel.configure(action, buttonState: buttonState)
    }

    private func makeTabsAction(badgeImageName: String? = nil,
                                previousTabScreenshot: UIImage? = nil,
                                nextTabScreenshot: UIImage? = nil) -> ToolbarActionConfiguration {
        return ToolbarActionConfiguration(actionType: .tabs,
                                          iconName: "tabCount",
                                          badgeImageName: badgeImageName,
                                          numberOfTabs: 3,
                                          isEnabled: true,
                                          largeContentTitle: largeContentTitle(for: 3),
                                          previousTabScreenshot: previousTabScreenshot,
                                          nextTabScreenshot: nextTabScreenshot,
                                          a11yLabel: "Tabs",
                                          a11yId: "tabs")
    }

    private func largeContentTitle(for count: Int) -> String {
        return String(format: .Toolbars.TabsButtonLargeContentTitle, NSNumber(value: count))
    }
}
