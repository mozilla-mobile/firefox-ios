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

    @MainActor
    func testConfigure_withoutGroupManager_preservesAction() {
        let manager = createSubject()
        let windowUUID = manager.windowUUID
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 1,
                                                isEnabled: true,
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")

        register(manager)
        XCTAssertEqual(TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID), action)
    }

    @MainActor
    func testConfigure_withSelectedGroup_usesThumbnailStackAndAddsBadge() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 3)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let ids = tabs.map(\.tabUUID)
        let windowUUID = manager.windowUUID
        register(manager)
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 3,
                                                isEnabled: true,
                                                largeContentTitle: String(format: .Toolbars.TabsButtonLargeContentTitle,
                                                                          NSNumber(value: 3)),
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")

        let ungrouped = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)
        XCTAssertNil(ungrouped.iconName)
        XCTAssertTrue(ungrouped.usesFramedTabThumbnails)
        XCTAssertNil(ungrouped.bottomLeadingBadgeImage)

        manager.createTabGroup(name: "Work", icon: .sfSymbol("bag.fill"), tabIDs: [ids[0]])
        let configured = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        XCTAssertNil(configured.actionLabel)
        XCTAssertNil(configured.iconName)
        XCTAssertEqual(configured.numberOfTabs, 1)
        XCTAssertEqual(configured.largeContentTitle,
                       String(format: .Toolbars.TabsButtonLargeContentTitle, NSNumber(value: 1)))
        XCTAssertNotNil(configured.bottomLeadingBadgeImage)
        XCTAssertEqual(configured.bottomLeadingBadgeShadowColor, manager.tabGroups.first?.color.uiColor)
        XCTAssertEqual(configured.a11yLabel, action.a11yLabel)

        let repeated = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        XCTAssertEqual(repeated, configured)
        XCTAssertTrue(repeated.bottomLeadingBadgeImage === configured.bottomLeadingBadgeImage)
        XCTAssertTrue(repeated.bottomLeadingBadgeShadowColor === configured.bottomLeadingBadgeShadowColor)

        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        XCTAssertEqual(TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID), action)
    }

    @MainActor
    func testConfigure_withoutCustomGroups_usesUnbadgedThumbnailStack() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 2)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let windowUUID = manager.windowUUID
        register(manager)
        let screenshot = UIImage(systemName: "globe")
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 2,
                                                isEnabled: true,
                                                previousTabScreenshot: screenshot,
                                                nextTabScreenshot: screenshot,
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")

        let configured = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        XCTAssertTrue(manager.tabGroups.isEmpty)
        XCTAssertNil(configured.iconName)
        XCTAssertTrue(configured.usesFramedTabThumbnails)
        XCTAssertNil(configured.bottomLeadingBadgeImage)
        XCTAssertNil(configured.bottomLeadingBadgeShadowColor)
        XCTAssertEqual(configured.numberOfTabs, 2)
        XCTAssertEqual(configured.previousTabScreenshot, screenshot)
        XCTAssertEqual(configured.nextTabScreenshot, screenshot)
        XCTAssertEqual(configured.largeContentTitle,
                       String(format: .Toolbars.TabsButtonLargeContentTitle, NSNumber(value: 2)))

        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        XCTAssertEqual(TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID), action)
    }

    @MainActor
    func testConfigure_withPresetColor_usesThemeTokensForBadgeShadow() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 1)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let windowUUID = manager.windowUUID
        register(manager)
        let color = try XCTUnwrap(TabGroupColorPalette.options.first { $0.id == "blue" }).color
        let ids = tabs.map(\.tabUUID)
        manager.createTabGroup(name: "Work", color: color, tabIDs: ids)
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 1,
                                                isEnabled: true,
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")

        let configured = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)
        let shadowColor = try XCTUnwrap(configured.bottomLeadingBadgeShadowColor)
        let repeated = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)
        let asset = try XCTUnwrap(repeated.bottomLeadingBadgeImage?.imageAsset)

        XCTAssertTrue(repeated.bottomLeadingBadgeImage === configured.bottomLeadingBadgeImage)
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
    func testConfigure_whenGroupIconOrColorChanges_updatesBadge() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 1)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let windowUUID = manager.windowUUID
        register(manager)
        let blue = try XCTUnwrap(TabGroupColorPalette.options.first { $0.id == "blue" }).color
        let red = try XCTUnwrap(TabGroupColorPalette.options.first { $0.id == "red" }).color
        let ids = tabs.map(\.tabUUID)
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work",
                                                           icon: .sfSymbol("bag.fill"),
                                                           color: blue,
                                                           tabIDs: ids))
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 1,
                                                isEnabled: true,
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")
        let original = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        manager.updateTabGroup(groupID, name: "Work", icon: .sfSymbol("house.fill"), color: blue)
        let changedIcon = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        XCTAssertNotEqual(changedIcon, original)
        XCTAssertFalse(changedIcon.bottomLeadingBadgeImage === original.bottomLeadingBadgeImage)
        XCTAssertNotEqual(changedIcon.bottomLeadingBadgeImage?.pngData(), original.bottomLeadingBadgeImage?.pngData())

        manager.updateTabGroup(groupID, name: "Work", icon: .sfSymbol("house.fill"), color: red)
        let changedColor = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        XCTAssertNotEqual(changedColor, changedIcon)
        XCTAssertFalse(changedColor.bottomLeadingBadgeImage === changedIcon.bottomLeadingBadgeImage)
        XCTAssertNotEqual(changedColor.bottomLeadingBadgeImage?.pngData(), changedIcon.bottomLeadingBadgeImage?.pngData())
        XCTAssertEqual(changedColor.bottomLeadingBadgeShadowColor.flatMap { CodableColor(uiColor: $0) }, red)
    }

    @MainActor
    func testNeedsRedraw_whenDrawnGroupIsRemovedWithoutChangingTabCount() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 2)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let windowUUID = manager.windowUUID
        register(manager)
        let ids = tabs.map(\.tabUUID)
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [ids[0]]))
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 2,
                                                isEnabled: true,
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")
        XCTAssertNotNil(TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID).bottomLeadingBadgeImage)
        XCTAssertFalse(TabGroupsToolbarButtonViewModel.needsRedraw(for: windowUUID))

        try manager.ungroupTabGroup(groupID)

        XCTAssertEqual(manager.normalTabs.count, 2)
        XCTAssertTrue(TabGroupsToolbarButtonViewModel.needsRedraw(for: windowUUID))
        XCTAssertNil(TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID).bottomLeadingBadgeImage)
        XCTAssertFalse(TabGroupsToolbarButtonViewModel.needsRedraw(for: windowUUID))
    }

    @MainActor
    func testNeedsRedraw_whenDrawnGroupIconChanges() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 1)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let windowUUID = manager.windowUUID
        register(manager)
        let ids = tabs.map(\.tabUUID)
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", icon: .sfSymbol("bag.fill"), tabIDs: ids))
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 1,
                                                isEnabled: true,
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")
        _ = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        manager.updateTabGroup(groupID, name: "Renamed", icon: .sfSymbol("bag.fill"), color: groups.groups[0].color)
        XCTAssertFalse(TabGroupsToolbarButtonViewModel.needsRedraw(for: windowUUID))

        manager.updateTabGroup(groupID, name: "Renamed", icon: .sfSymbol("house.fill"), color: groups.groups[0].color)
        XCTAssertTrue(TabGroupsToolbarButtonViewModel.needsRedraw(for: windowUUID))
    }

    @MainActor
    func testNeedsRedraw_isFalseWhenGroupBadgeIsNotDrawn() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 1)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let windowUUID = manager.windowUUID
        register(manager)
        let ids = tabs.map(\.tabUUID)
        let privateAction = ToolbarActionConfiguration(actionType: .tabs,
                                                       iconName: "tabCount",
                                                       badgeImageName: "privateMode",
                                                       numberOfTabs: 1,
                                                       isEnabled: true,
                                                       a11yLabel: "Private Tabs",
                                                       a11yId: "tabs")
        _ = TabGroupsToolbarButtonViewModel.configure(privateAction, for: windowUUID)

        manager.createTabGroup(name: "Work", tabIDs: ids)

        XCTAssertFalse(TabGroupsToolbarButtonViewModel.needsRedraw(for: windowUUID))
    }

    @MainActor
    func testConfigure_withScreenshotButton_preservesScreenshotsAndUsesGroupCount() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 3)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let windowUUID = manager.windowUUID
        register(manager)
        let ids = tabs.map(\.tabUUID)
        manager.createTabGroup(name: "Work", tabIDs: [ids[0], ids[1]])
        let screenshot = UIImage(systemName: "globe")
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: nil,
                                                numberOfTabs: 3,
                                                isEnabled: true,
                                                largeContentTitle: String(format: .Toolbars.TabsButtonLargeContentTitle,
                                                                          NSNumber(value: 3)),
                                                previousTabScreenshot: screenshot,
                                                nextTabScreenshot: screenshot,
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")

        let configured = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        XCTAssertNil(configured.iconName)
        XCTAssertEqual(configured.numberOfTabs, 2)
        XCTAssertEqual(configured.largeContentTitle,
                       String(format: .Toolbars.TabsButtonLargeContentTitle, NSNumber(value: 2)))
        XCTAssertEqual(configured.previousTabScreenshot, screenshot)
        XCTAssertEqual(configured.nextTabScreenshot, screenshot)
        XCTAssertNotNil(configured.bottomLeadingBadgeImage)
        XCTAssertEqual(configured.cacheId, action.cacheId)
    }

    @MainActor
    func testConfigure_withPrivateBadge_doesNotAddGroupBadge() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 1)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let windowUUID = manager.windowUUID
        register(manager)
        let ids = tabs.map(\.tabUUID)
        manager.createTabGroup(name: "Work", tabIDs: ids)
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                badgeImageName: "privateMode",
                                                numberOfTabs: 1,
                                                isEnabled: true,
                                                largeContentTitle: String(format: .Toolbars.TabsButtonLargeContentTitle,
                                                                          NSNumber(value: 1)),
                                                a11yLabel: "Private Tabs",
                                                a11yId: "tabs")

        XCTAssertEqual(TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID), action)
    }

    @MainActor
    func testToolbarCountsOnlyMobileTabs() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 3)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let ids = tabs.map(\.tabUUID)
        let windowUUID = manager.windowUUID
        register(manager)
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 3,
                                                isEnabled: true,
                                                largeContentTitle: String(format: .Toolbars.TabsButtonLargeContentTitle,
                                                                          NSNumber(value: 3)),
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")
        manager.createTabGroup(name: "Work", tabIDs: [ids[0], ids[2]])
        manager.selectTabGroup(nil, selectingTab: false)

        let configured = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        XCTAssertEqual(configured.numberOfTabs, 1)
        XCTAssertEqual(configured.largeContentTitle,
                       String(format: .Toolbars.TabsButtonLargeContentTitle, NSNumber(value: 1)))
        XCTAssertNil(configured.iconName)
        XCTAssertTrue(configured.usesFramedTabThumbnails)
        XCTAssertNil(configured.bottomLeadingBadgeImage)
    }

    @MainActor
    func testConfigure_withNoUngroupedTabs_usesZeroCountTitle() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 1)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let windowUUID = manager.windowUUID
        register(manager)
        let ids = tabs.map(\.tabUUID)
        manager.createTabGroup(name: "Work", tabIDs: ids)
        manager.selectTabGroup(nil, selectingTab: false)
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 1,
                                                isEnabled: true,
                                                largeContentTitle: String(format: .Toolbars.TabsButtonLargeContentTitle,
                                                                          NSNumber(value: 1)),
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")

        let configured = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        XCTAssertEqual(configured.numberOfTabs, 0)
        XCTAssertEqual(configured.largeContentTitle,
                       String(format: .Toolbars.TabsButtonLargeContentTitle, NSNumber(value: 0)))
    }

    @MainActor
    func testConfigure_withGroupCountCrossing99_updatesOverflowTitle() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 101)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let windowUUID = manager.windowUUID
        register(manager)
        let ids = tabs.map(\.tabUUID)
        manager.createTabGroup(name: "Work", tabIDs: Array(ids.prefix(100)))
        let action = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 101,
                                                isEnabled: true,
                                                largeContentTitle: .Toolbars.TabsButtonOverflowLargeContentTitle,
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")

        let configured = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        XCTAssertEqual(configured.numberOfTabs, 100)
        XCTAssertEqual(configured.largeContentTitle, .Toolbars.TabsButtonOverflowLargeContentTitle)

        let group = try XCTUnwrap(manager.tabGroups.first)
        manager.updateTabGroup(group.id, name: "Personal", icon: group.icon, color: group.color)
        XCTAssertEqual(TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID), configured)

        manager.moveTabs([tabs[99].tabUUID], toGroup: nil)
        let updated = TabGroupsToolbarButtonViewModel.configure(action, for: windowUUID)

        XCTAssertEqual(updated.numberOfTabs, 99)
        XCTAssertEqual(updated.largeContentTitle,
                       String(format: .Toolbars.TabsButtonLargeContentTitle, NSNumber(value: 99)))
        XCTAssertTrue(updated.bottomLeadingBadgeImage === configured.bottomLeadingBadgeImage)
        XCTAssertTrue(updated.bottomLeadingBadgeShadowColor === configured.bottomLeadingBadgeShadowColor)
    }

    @MainActor
    func testToolbarPreviews_atEitherEnd_usesTheTwoClosestItems() throws {
        let items = ["a", "b", "c", "d"]

        let last = try XCTUnwrap(TabGroupsToolbarButtonViewModel.toolbarPreviews(around: "d", in: items))
        let first = try XCTUnwrap(TabGroupsToolbarButtonViewModel.toolbarPreviews(around: "a", in: items))
        let middle = try XCTUnwrap(TabGroupsToolbarButtonViewModel.toolbarPreviews(around: "b", in: items))

        XCTAssertEqual([last.previous, last.next], ["c", "b"])
        XCTAssertEqual([first.previous, first.next], ["c", "b"])
        XCTAssertEqual([middle.previous, middle.next], ["a", "c"])
    }

    @MainActor
    func testToolbarPreviews_withTooFewItems_leavesMissingSlotsEmpty() throws {
        let pair = try XCTUnwrap(TabGroupsToolbarButtonViewModel.toolbarPreviews(around: "b", in: ["a", "b"]))
        let single = try XCTUnwrap(TabGroupsToolbarButtonViewModel.toolbarPreviews(around: "a", in: ["a"]))

        XCTAssertEqual([pair.previous, pair.next], ["a", nil])
        XCTAssertEqual([single.previous, single.next], [nil, nil])
        XCTAssertNil(TabGroupsToolbarButtonViewModel.toolbarPreviews(around: "z", in: ["a"]))
    }

    @MainActor
    func testToolbarPreviews_withFlagDisabled_usesOnlyImmediateNeighbors() throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        let last = try XCTUnwrap(TabGroupsToolbarButtonViewModel.toolbarPreviews(around: "c", in: ["a", "b", "c"]))

        XCTAssertEqual([last.previous, last.next], ["b", nil])
    }

    @MainActor
    func testToolbarPreviewTabs_atEndOfGroup_ignoresTabsOutsideTheGroup() throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 4)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        manager.createTabGroup(name: "Work", tabIDs: [tabs[0].tabUUID, tabs[2].tabUUID])
        tabs[0].setScreenshot(UIImage())
        tabs[1].setScreenshot(UIImage())
        manager.selectTab(tabs[2])

        let previews = try XCTUnwrap(TabGroupsToolbarButtonViewModel.toolbarPreviewTabs(in: manager))

        XCTAssertTrue(previews.previous === tabs[0])
        XCTAssertNil(previews.next)
    }

    @MainActor
    private func register(_ manager: TabManager) {
        let windowManager: WindowManager = AppContainer.shared.resolve()
        windowManager.newBrowserWindowConfigured(AppWindowInfo(tabManager: manager), uuid: manager.windowUUID)
    }
}
