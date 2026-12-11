// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI
import UIKit
import XCTest

@testable import Client

final class TabGroupsTrayBarTests: XCTestCase {
    func testTopPadding_onlyAddsSpaceInCompactHeight() {
        XCTAssertEqual(TabGroupsTrayBarMetrics.topPadding(for: UITraitCollection(verticalSizeClass: .compact)),
                       TabGroupsTrayBarMetrics.compactHeightTopPadding)
        XCTAssertEqual(TabGroupsTrayBarMetrics.topPadding(for: UITraitCollection(verticalSizeClass: .regular)), 0)
    }

    func testSelectionLabels_withNoSelection_promptAndSelectAll() {
        let model = makeViewModel(selectedTabCount: 0)

        XCTAssertEqual(model.selectionToggleTitle, String.TabGroups.SelectAll)
        XCTAssertEqual(model.selectionReviewTitle, String.TabGroups.SelectTabsPrompt)
        XCTAssertFalse(model.hasSelectedTabs)
    }

    func testSelectionLabels_withPartialSelection_showCountAndDeselectAll() {
        let model = makeViewModel(selectedTabCount: 2)

        XCTAssertEqual(model.selectionToggleTitle, String.TabGroups.DeselectAll)
        XCTAssertEqual(model.selectionReviewTitle, String(format: String.TabGroups.ShowSelections, "2"))
        XCTAssertTrue(model.hasSelectedTabs)
    }

    func testActiveTint_onlyUsesGroupTintWhenGroupSelected() {
        var model = makeViewModel()
        model.groupColor = .orange
        XCTAssertEqual(model.activeTint, model.colors.emphasis)

        let groupedModel = makeViewModel(isGroupSelected: true, groupColor: .orange)
        XCTAssertEqual(groupedModel.activeTint, .orange)
    }

    func testThemedColors_novaUsesTabGroupGlassTintAndDefaultGroupForeground() {
        let themes: [any Theme] = [NovaLightTheme(), NovaDarkTheme()]
        for theme in themes {
            let colors = TabGroupsTrayBarViewModel.Colors.themed(theme, isDefaultGroup: true)

            XCTAssertEqual(colors.glassTint, Color(theme.colors.layerTabGroupGlassTint))
            XCTAssertEqual(colors.onEmphasis, Color(theme.colors.iconPrimary))
            XCTAssertEqual(TabGroupsTrayBarViewModel.Colors.themed(theme).onEmphasis, Color(theme.colors.iconOnColor))
        }
    }

    func testThemedColors_classicUsesExistingLayerFallback() {
        let theme = LightTheme()

        let colors = TabGroupsTrayBarViewModel.Colors.themed(theme)

        XCTAssertEqual(colors.glassTint, Color(theme.colors.layer2))
        XCTAssertEqual(colors.onEmphasis, Color(theme.colors.iconOnColor))
    }

    @MainActor
    func testNativeToolbar_hostedGlassRowExposesButtonsInPanelOrder() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Native glass toolbars require iOS 26.") }
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        toolbar.update(viewModel: makeViewModel(), usesGlassButtons: true)
        let row = try XCTUnwrap(toolbar.makeHostedItems().compactMap {
            $0.customView as? TabGroupsTrayNativeToolbar.GlassRow
        }.first)

        let buttons = try accessibleButtons(in: row)

        XCTAssertEqual(buttons.compactMap(\.accessibilityIdentifier), ["tabGroupsTray.addTab",
                                                                       "tabGroupsTray.panel.privateTabs",
                                                                       "tabGroupsTray.panel.tabs",
                                                                       "tabGroupsTray.panel.syncedTabs",
                                                                       "tabGroupsTray.done"])
        for button in buttons {
            XCTAssertTrue(button.isAccessibilityElement, button.accessibilityIdentifier ?? "Toolbar button")
        }
    }

    @MainActor
    func testNativeToolbar_fallbackHidesSharedBackgroundOnlyAroundPanelSelector() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Shared toolbar backgrounds require iOS 26.") }
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        toolbar.update(viewModel: makeViewModel(), usesGlassButtons: false)
        let panel = try XCTUnwrap(toolbar.items.first { $0.customView === toolbar.panelSelector })
        let add = try XCTUnwrap(toolbar.items.first { $0.accessibilityIdentifier == "tabGroupsTray.addTab" })
        let done = try XCTUnwrap(toolbar.items.first { $0.accessibilityIdentifier == "tabGroupsTray.done" })

        XCTAssertTrue(panel.hidesSharedBackground)
        XCTAssertFalse(add.hidesSharedBackground)
        XCTAssertFalse(done.hidesSharedBackground)
    }

    @MainActor
    func testNativeToolbar_glassPanelUsesOneEffectAndRoutesSelectedPanelActions() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Native glass toolbars require iOS 26.") }
        var receivedAction: TabGroupsTrayBarAction?
        let toolbar = TabGroupsTrayNativeToolbar { receivedAction = $0 }
        let model = makeViewModel()
        toolbar.update(viewModel: model, usesGlassButtons: true)
        let panel = try glassPanel(in: toolbar)
        let item = try XCTUnwrap(toolbar.items.first { $0.customView === panel })
        let panels: [TabTrayPanelType] = [.privateTabs, .tabs, .syncedTabs]
        let identifiers = ["tabGroupsTray.panel.privateTabs", "tabGroupsTray.panel.tabs", "tabGroupsTray.panel.syncedTabs"]
        let titles = panels.map(\.label)

        XCTAssertEqual(toolbar.items.count, 5)
        XCTAssertTrue(item.hidesSharedBackground)
        XCTAssertTrue(try XCTUnwrap(panel.effect as? UIGlassEffect).isInteractive)
        XCTAssertEqual(panel.buttons.count, 3)
        XCTAssertEqual(panel.buttons.compactMap(\.accessibilityIdentifier), identifiers)
        XCTAssertEqual(panel.buttons.map(\.isSelected), [false, true, false])
        XCTAssertFalse(toolbar.items.contains { $0.customView === toolbar.panelSelector })
        for (index, button) in panel.buttons.enumerated() {
            XCTAssertEqual(button.configuration?.title, titles[index])
            XCTAssertEqual(button.accessibilityLabel, titles[index])
            let font = try XCTUnwrap(button.titleLabel?.font)
            XCTAssertEqual(font.pointSize, UIFontMetrics(forTextStyle: .subheadline).scaledValue(for: 15), accuracy: 0.01)
            XCTAssertEqual(font.fontName, UIFont.systemFont(ofSize: 15, weight: index == 1 ? .semibold : .medium).fontName)
            XCTAssertEqual(button.titleLabel?.adjustsFontForContentSizeCategory, true)
            button.sendActions(for: .touchUpInside)
            XCTAssertEqual(receivedAction, .selectPanel(panels[index]))
        }

        toolbar.update(viewModel: makeViewModel(selectedPanel: .privateTabs), usesGlassButtons: true)
        XCTAssertEqual(try glassPanel(in: toolbar).buttons.map(\.isSelected), [true, false, false])
        toolbar.update(viewModel: makeViewModel(selectedPanel: .syncedTabs), usesGlassButtons: true)
        XCTAssertEqual(try glassPanel(in: toolbar).buttons.map(\.isSelected), [false, false, true])
    }

    @MainActor
    func testNativeToolbar_glassPanelFillsAvailableWidthAndRestoresIntrinsicSizing() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Native glass toolbars require iOS 26.") }
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        toolbar.update(viewModel: makeViewModel(), usesGlassButtons: true)
        let panel = try glassPanel(in: toolbar)
        let intrinsicWidth = panel.intrinsicContentSize.width
        let reservedWidth: CGFloat = 2 * (48 + 12)
        let availableWidths: [CGFloat] = [393, 600]

        for availableWidth in availableWidths {
            toolbar.updateLayout(availableWidth: availableWidth)
            toolbar.update(viewModel: makeViewModel(), usesGlassButtons: true)

            XCTAssertEqual(panel.preferredWidth, availableWidth - reservedWidth)
            XCTAssertEqual(panel.intrinsicContentSize.width, availableWidth - reservedWidth, accuracy: 0.5)
        }
        toolbar.updateLayout(availableWidth: nil)

        XCTAssertNil(panel.preferredWidth)
        XCTAssertEqual(panel.intrinsicContentSize.width, intrinsicWidth, accuracy: 0.5)
    }

    @MainActor
    func testNativeToolbar_availableWidthResizesPanelAndRestoresIntrinsicFallback() {
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        toolbar.update(viewModel: makeViewModel(), usesGlassButtons: false)
        let intrinsicWidth = toolbar.panelSelector.bounds.width
        let reservedWidth = 2 * (TabGroupsTrayBarMetrics.buttonSize + 12)

        let availableWidths: [CGFloat] = [393, 600, 600]
        for availableWidth in availableWidths {
            toolbar.updateLayout(availableWidth: availableWidth)

            XCTAssertEqual(toolbar.panelSelector.bounds.width, availableWidth - reservedWidth, accuracy: 0.5)
        }

        let unavailableWidths: [CGFloat?] = [nil, 0, reservedWidth]
        for unavailableWidth in unavailableWidths {
            toolbar.updateLayout(availableWidth: 393)
            toolbar.updateLayout(availableWidth: unavailableWidth)

            XCTAssertEqual(toolbar.panelSelector.bounds.width, intrinsicWidth, accuracy: 0.5)
        }
    }

    @MainActor
    func testNativeToolbar_modelUpdatesKeepFlatControlsUntilHostedItemsAreRequested() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Native glass toolbars require iOS 26.") }
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        let model = makeViewModel()
        toolbar.update(viewModel: model, usesGlassButtons: true)
        let hostedItems = toolbar.makeHostedItems()
        let row = try XCTUnwrap(hostedItems.compactMap {
            $0.customView as? TabGroupsTrayNativeToolbar.GlassRow
        }.first)
        let controls = toolbar.items.compactMap(\.customView)
        XCTAssertEqual(controls.count, 3)
        XCTAssertTrue(controls.allSatisfy { $0.superview === row })
        let flatHost = UIView()
        controls.forEach { flatHost.addSubview($0) }

        toolbar.update(viewModel: model, usesGlassButtons: true)

        XCTAssertTrue(controls.allSatisfy { $0.superview === flatHost })
        let restoredItems = toolbar.makeHostedItems()
        let restoredRow = try XCTUnwrap(restoredItems.compactMap {
            $0.customView as? TabGroupsTrayNativeToolbar.GlassRow
        }.first)
        XCTAssertTrue(controls.allSatisfy { $0.superview === restoredRow })
    }

    @MainActor
    func testNativeToolbar_glassEndButtonsRouteActionsAndRestoreFallback() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Native glass toolbars require iOS 26.") }
        var receivedAction: TabGroupsTrayBarAction?
        let toolbar = TabGroupsTrayNativeToolbar { receivedAction = $0 }
        let model = makeViewModel()
        toolbar.update(viewModel: model, usesGlassButtons: true)
        let identifiers = ["tabGroupsTray.addTab", "tabGroupsTray.done"]
        let labels = [model.addTabAccessibilityLabel, model.doneAccessibilityLabel]
        let actions: [TabGroupsTrayBarAction] = [.addTab, .done]

        for (index, identifier) in identifiers.enumerated() {
            let item = try XCTUnwrap(toolbar.items.first { $0.accessibilityIdentifier == identifier })
            let button = try glassButton(in: item)
            XCTAssertTrue(item.hidesSharedBackground)
            XCTAssertEqual(button.accessibilityLabel, labels[index])
            XCTAssertNotNil(button.configuration)
            button.sendActions(for: .touchUpInside)
            XCTAssertEqual(receivedAction, actions[index])
        }
        toolbar.update(viewModel: model, usesGlassButtons: false)

        for identifier in identifiers {
            let item = try XCTUnwrap(toolbar.items.first { $0.accessibilityIdentifier == identifier })
            XCTAssertNil(item.customView)
            XCTAssertFalse(item.hidesSharedBackground)
        }
    }

    @MainActor
    func testNativeToolbar_syncActionUsesLeadingSlotAndRestoresAddTab() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Native glass toolbars require iOS 26.") }
        var receivedAction: TabGroupsTrayBarAction?
        let toolbar = TabGroupsTrayNativeToolbar { receivedAction = $0 }
        let model = makeViewModel(selectedPanel: .syncedTabs)
        toolbar.update(viewModel: model, usesGlassButtons: true, syncTabsTitle: "Refresh")
        let syncItem = try XCTUnwrap(toolbar.items.first)
        let leadingButton = try glassButton(in: syncItem)

        XCTAssertEqual(toolbar.makeHostedItems().count, 3)
        XCTAssertEqual(leadingButton.accessibilityIdentifier, AccessibilityIdentifiers.TabTray.syncTabsButton)
        XCTAssertEqual(leadingButton.accessibilityLabel, "Refresh")
        leadingButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(receivedAction, .syncTabs)

        let tabsModel = makeViewModel()
        toolbar.update(viewModel: tabsModel, usesGlassButtons: true)
        let addItem = try XCTUnwrap(toolbar.items.first)
        let addButton = try glassButton(in: addItem)

        XCTAssertEqual(addButton.accessibilityIdentifier, "tabGroupsTray.addTab")
        XCTAssertEqual(addButton.accessibilityLabel, tabsModel.addTabAccessibilityLabel)
        addButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(receivedAction, .addTab)
    }

    @MainActor
    func testNativeToolbar_plainSyncActionUsesLeadingSlot() throws {
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        toolbar.update(viewModel: makeViewModel(selectedPanel: .syncedTabs),
                       usesGlassButtons: false,
                       syncTabsTitle: "Refresh")

        let item = try XCTUnwrap(toolbar.items.first)
        XCTAssertEqual(item.accessibilityIdentifier, AccessibilityIdentifiers.TabTray.syncTabsButton)
        XCTAssertEqual(item.accessibilityLabel, "Refresh")
        XCTAssertNil(item.customView)
    }

    @MainActor
    func testNativeToolbar_defaultGroupKeepsPlainDoneVisibleAndProminentFillNeutral() throws {
        let themes: [any Theme] = [NovaLightTheme(), NovaDarkTheme()]
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        for theme in themes {
            var model = makeViewModel(isGroupSelected: true, groupColor: Color(theme.colors.tabGroupNoColor))
            model.colors = .themed(theme, isDefaultGroup: true)
            toolbar.update(viewModel: model, usesGlassButtons: false)
            let done = try XCTUnwrap(toolbar.items.first { $0.accessibilityIdentifier == "tabGroupsTray.done" })

            XCTAssertEqual(done.tintColor, UIColor(Color(theme.colors.iconPrimary)))

            if #available(iOS 26.0, *) {
                toolbar.update(viewModel: model, usesGlassButtons: true)
                let button = try glassButton(in: done)
                XCTAssertEqual(button.configuration?.baseBackgroundColor, UIColor(Color(theme.colors.tabGroupNoColor)))
            }
        }
    }

    @MainActor
    func testNativeToolbar_keepsTabsSegmentStableAndRoutesPanelActions() {
        var receivedAction: TabGroupsTrayBarAction?
        let toolbar = TabGroupsTrayNativeToolbar { receivedAction = $0 }
        toolbar.update(viewModel: makeViewModel(), usesGlassButtons: false)

        XCTAssertEqual(toolbar.items.count, 5)
        XCTAssertEqual(toolbar.panelSelector.titleForSegment(at: 1), String.TabsTray.TabsSelectorNormalTabsTitle)
        XCTAssertEqual(toolbar.panelSelector.selectedSegmentIndex, 1)

        toolbar.panelSelector.selectedSegmentIndex = 0
        toolbar.panelSelector.sendActions(for: .valueChanged)
        XCTAssertEqual(receivedAction, .selectPanel(.privateTabs))

        toolbar.panelSelector.selectedSegmentIndex = 2
        toolbar.panelSelector.sendActions(for: .valueChanged)
        XCTAssertEqual(receivedAction, .selectPanel(.syncedTabs))
    }

    @MainActor
    func testNativeToolbar_fallbackSegmentsFitAtAccessibilityTextSize() {
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        traits.performAsCurrent {
            toolbar.update(viewModel: makeViewModel(),
                           usesGlassButtons: false)
        }

        let availableWidth = 393 - 2 * (TabGroupsTrayBarMetrics.buttonSize + 16)
        XCTAssertLessThanOrEqual(toolbar.panelSelector.bounds.width, availableWidth)
    }

    @MainActor
    func testNativeToolbar_selectionReviewDisablesAtZeroAndRestoresStandardItems() throws {
        var receivedAction: TabGroupsTrayBarAction?
        let toolbar = TabGroupsTrayNativeToolbar { receivedAction = $0 }
        toolbar.update(viewModel: makeViewModel(selectedTabCount: 0), usesGlassButtons: false)

        XCTAssertEqual(toolbar.items.count, 3)
        let reviewButton = try XCTUnwrap(toolbar.items.first {
            $0.accessibilityIdentifier == "tabGroupsTray.showSelections"
        })
        XCTAssertFalse(reviewButton.isEnabled)

        toolbar.update(viewModel: makeViewModel(selectedTabCount: 2), usesGlassButtons: false)
        XCTAssertTrue(reviewButton.isEnabled)
        XCTAssertEqual(reviewButton.title, String(format: String.TabGroups.ShowSelections, "2"))
        let action = try XCTUnwrap(reviewButton.action)
        UIApplication.shared.sendAction(action, to: reviewButton.target, from: reviewButton, for: nil)
        XCTAssertEqual(receivedAction, .showSelections)

        toolbar.update(viewModel: makeViewModel(), usesGlassButtons: false)
        XCTAssertEqual(toolbar.items.count, 5)
        XCTAssertFalse(toolbar.items.contains(reviewButton))

        if #available(iOS 26.0, *) {
            toolbar.update(viewModel: makeViewModel(selectedTabCount: 0), usesGlassButtons: true)
            XCTAssertFalse(try XCTUnwrap(reviewButton.customView as? UIButton).isEnabled)
            XCTAssertTrue(reviewButton.hidesSharedBackground)
            toolbar.update(viewModel: makeViewModel(selectedTabCount: 2), usesGlassButtons: true)
            let button = try XCTUnwrap(reviewButton.customView as? UIButton)
            let title = String(format: String.TabGroups.ShowSelections, "2")
            XCTAssertTrue(button.isEnabled)
            XCTAssertEqual(button.configuration?.title, title)
            XCTAssertEqual(button.accessibilityLabel, title)
            XCTAssertEqual(button.accessibilityIdentifier, "tabGroupsTray.showSelections")
            receivedAction = nil
            button.sendActions(for: .touchUpInside)
            XCTAssertEqual(receivedAction, .showSelections)
            toolbar.update(viewModel: makeViewModel(selectedTabCount: 2), usesGlassButtons: false)
            XCTAssertNil(reviewButton.customView)
            XCTAssertFalse(reviewButton.hidesSharedBackground)
            toolbar.update(viewModel: makeViewModel(), usesGlassButtons: true)
            XCTAssertFalse(toolbar.items.contains(reviewButton))
        }
    }

    @MainActor
    func testRender_topBarAndControlLabelsForUngroupedAndGroupedTabs() {
        var groupModel = makeViewModel(isGroupSelected: true, groupColor: .orange)
        groupModel.groupIcon = .sfSymbol("house.fill")
        let models = [makeViewModel(), makeViewModel(isGroupSelected: true), groupModel]

        for model in models {
            let view = render(TabGroupsTrayTopBar(viewModel: model) { _ in } destinationControl: {
                TabGroupsDestinationControlLabel(viewModel: model)
            } moreControl: {
                TabGroupsMoreControlLabel(color: model.colors.primaryText, glassTint: model.colors.glassTint)
            } selectionControls: {
                EmptyView()
            })

            XCTAssertFalse(view.subviews.isEmpty)
        }
    }

    @MainActor
    func testRender_selectionHeaderWithAndWithoutSelectedTabs() {
        for count in [0, 3] {
            let model = makeViewModel(selectedTabCount: count)
            let view = render(TabGroupsTrayTopBar(viewModel: model) { _ in } destinationControl: {
                EmptyView()
            } moreControl: {
                EmptyView()
            } selectionControls: {
                TabGroupsSelectionActionLabel(title: model.selectionReviewTitle)
            })

            XCTAssertFalse(view.subviews.isEmpty)
        }
    }

    @MainActor
    func testRender_selectedTabsSheet() {
        let model = makeViewModel(isGroupSelected: true, groupColor: .orange)
        let view = render(TabGroupsSelectedTabsSheet(selectedTabCount: 2,
                                                     colors: model.colors,
                                                     tint: model.activeTint,
                                                     onDone: {}) {
            Text("Tabs")
        })

        XCTAssertFalse(view.subviews.isEmpty)
    }

    @MainActor
    @available(iOS 26.0, *)
    private func accessibleButtons(in row: TabGroupsTrayNativeToolbar.GlassRow) throws -> [UIButton] {
        let containers = try XCTUnwrap(row.accessibilityElements as? [UIView])
        return try containers.flatMap { try XCTUnwrap($0.accessibilityElements as? [UIButton]) }
    }

    @MainActor
    @available(iOS 26.0, *)
    private func glassButton(in item: UIBarButtonItem) throws -> UIButton {
        let container = try XCTUnwrap(item.customView as? TabGroupsTrayNativeToolbar.GlassButtonContainer)
        return container.button
    }

    @MainActor
    @available(iOS 26.0, *)
    private func glassPanel(in toolbar: TabGroupsTrayNativeToolbar) throws -> TabGroupsTrayGlassPanel {
        try XCTUnwrap(toolbar.items.compactMap { $0.customView as? TabGroupsTrayGlassPanel }.first)
    }

    private func makeViewModel(
        isGroupSelected: Bool = false,
        groupColor: Color? = nil,
        selectedPanel: TabTrayPanelType = .tabs,
        selectedTabCount: Int? = nil
    ) -> TabGroupsTrayBarViewModel {
        TabGroupsTrayBarViewModel(destinationTitle: "20 Tabs",
                                  isGroupSelected: isGroupSelected,
                                  selectedPanel: selectedPanel,
                                  doneAccessibilityLabel: String.TabGroups.Accessibility.DoneButton,
                                  addTabAccessibilityLabel: String.TabGroups.Accessibility.NewTabButton,
                                  finishSelectionAccessibilityLabel: String.TabGroups.Accessibility.DoneButton,
                                  groupColor: groupColor,
                                  selectedTabCount: selectedTabCount)
    }
}
