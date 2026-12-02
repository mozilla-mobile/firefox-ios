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
    func testNativeToolbar_standardItemsUseThePanelAndPlainBarButtons() throws {
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        toolbar.update(viewModel: makeViewModel())

        XCTAssertEqual(toolbar.items.count, 5)
        XCTAssertEqual(toolbar.items.first?.accessibilityIdentifier, "tabGroupsTray.addTab")
        XCTAssertTrue(isPanel(toolbar.items[2].customView, of: toolbar))
        XCTAssertEqual(toolbar.items.last?.accessibilityIdentifier, "tabGroupsTray.done")
        XCTAssertTrue(toolbar.items.allSatisfy { $0.customView == nil || isPanel($0.customView, of: toolbar) })
    }

    @MainActor
    func testNativeToolbar_barButtonsRouteActions() throws {
        var receivedAction: TabGroupsTrayBarAction?
        let toolbar = TabGroupsTrayNativeToolbar { receivedAction = $0 }
        let model = makeViewModel()
        toolbar.update(viewModel: model)
        let add = try XCTUnwrap(toolbar.items.first)
        let done = try XCTUnwrap(toolbar.items.last)

        XCTAssertEqual(add.accessibilityLabel, model.addTabAccessibilityLabel)
        XCTAssertEqual(done.accessibilityLabel, model.doneAccessibilityLabel)
        send(add)
        XCTAssertEqual(receivedAction, .addTab)
        send(done)
        XCTAssertEqual(receivedAction, .done)
    }

    @MainActor
    func testNativeToolbar_syncActionUsesLeadingSlotAndRestoresAddTab() throws {
        var receivedAction: TabGroupsTrayBarAction?
        let toolbar = TabGroupsTrayNativeToolbar { receivedAction = $0 }
        toolbar.update(viewModel: makeViewModel(selectedPanel: .syncedTabs), syncTabsTitle: "Refresh")
        let syncItem = try XCTUnwrap(toolbar.items.first)

        XCTAssertEqual(syncItem.accessibilityIdentifier, AccessibilityIdentifiers.TabTray.syncTabsButton)
        XCTAssertEqual(syncItem.accessibilityLabel, "Refresh")
        send(syncItem)
        XCTAssertEqual(receivedAction, .syncTabs)

        let tabsModel = makeViewModel()
        toolbar.update(viewModel: tabsModel)
        let addItem = try XCTUnwrap(toolbar.items.first)

        XCTAssertEqual(addItem.accessibilityIdentifier, "tabGroupsTray.addTab")
        XCTAssertEqual(addItem.accessibilityLabel, tabsModel.addTabAccessibilityLabel)
        send(addItem)
        XCTAssertEqual(receivedAction, .addTab)
    }

    @MainActor
    func testNativeToolbar_doneUsesProminentGroupTintOnIOS26() throws {
        let themes: [any Theme] = [NovaLightTheme(), NovaDarkTheme()]
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        for theme in themes {
            var model = makeViewModel(isGroupSelected: true, groupColor: Color(theme.colors.tabGroupNoColor))
            model.colors = .themed(theme, isDefaultGroup: true)
            toolbar.update(viewModel: model)
            let done = try XCTUnwrap(toolbar.items.first { $0.accessibilityIdentifier == "tabGroupsTray.done" })

            if #available(iOS 26.0, *) {
                XCTAssertEqual(done.style, .prominent)
                XCTAssertEqual(done.tintColor, UIColor(Color(theme.colors.tabGroupNoColor)))
            } else {
                XCTAssertEqual(done.tintColor, UIColor(Color(theme.colors.iconPrimary)))
            }
        }
    }

    @MainActor
    func testNativeToolbar_keepsTabsSegmentStableAndRoutesPanelActions() {
        var receivedAction: TabGroupsTrayBarAction?
        let toolbar = TabGroupsTrayNativeToolbar { receivedAction = $0 }
        toolbar.update(viewModel: makeViewModel())

        XCTAssertEqual(toolbar.items.count, 5)
        XCTAssertEqual(toolbar.panelSelector.titleForSegment(at: 1), String.TabsTray.TabsSelectorNormalTabsTitle)
        XCTAssertEqual(toolbar.panelSelector.selectedSegmentIndex, 1)

        toolbar.panelSelector.selectedSegmentIndex = 0
        toolbar.panelSelector.sendActions(for: .valueChanged)
        XCTAssertEqual(receivedAction, .selectPanel(.privateTabs))

        toolbar.panelSelector.selectedSegmentIndex = 2
        toolbar.panelSelector.sendActions(for: .valueChanged)
        XCTAssertEqual(receivedAction, .selectPanel(.syncedTabs))

        toolbar.update(viewModel: makeViewModel(selectedPanel: .privateTabs))
        XCTAssertEqual(toolbar.panelSelector.selectedSegmentIndex, 0)
    }

    @MainActor
    func testNativeToolbar_segmentsFitAtAccessibilityTextSize() {
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        traits.performAsCurrent {
            toolbar.update(viewModel: makeViewModel())
        }

        let availableWidth = 393 - 2 * (TabGroupsTrayBarMetrics.buttonSize + 16)
        XCTAssertLessThanOrEqual(toolbar.panelSelector.bounds.width, availableWidth)
    }

    @MainActor
    func testNativeToolbar_panelSelectorFillsAvailableWidth() {
        let toolbar = TabGroupsTrayNativeToolbar { _ in }
        toolbar.update(viewModel: makeViewModel())
        let intrinsicWidth = toolbar.panelSelector.sizeThatFits(.zero).width
        let reservedWidth = 2 * (TabGroupsTrayBarMetrics.glassButtonSize + 2 * TabGroupsTrayBarMetrics.bottomBarInset)

        XCTAssertTrue(toolbar.updateLayout(availableWidth: 402))
        XCTAssertEqual(toolbar.panelSelector.sizeThatFits(.zero).width, 402 - reservedWidth)
        XCTAssertFalse(toolbar.updateLayout(availableWidth: 402))

        XCTAssertTrue(toolbar.updateLayout(availableWidth: reservedWidth))
        XCTAssertEqual(toolbar.panelSelector.sizeThatFits(.zero).width, intrinsicWidth)
    }

    @MainActor
    func testNativeToolbar_glassPanelRoutesActionsAndFillsAvailableWidth() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Native glass toolbars require iOS 26.") }
        var receivedAction: TabGroupsTrayBarAction?
        let toolbar = TabGroupsTrayNativeToolbar { receivedAction = $0 }
        toolbar.update(viewModel: makeViewModel())
        let item = toolbar.items[2]
        let panel = try XCTUnwrap(item.customView as? TabGroupsTrayGlassPanel)
        let panels: [TabTrayPanelType] = [.privateTabs, .tabs, .syncedTabs]

        XCTAssertFalse(item.hidesSharedBackground)
        XCTAssertNil(panel.effect)
        XCTAssertEqual(panel.intrinsicContentSize.height, TabGroupsTrayBarMetrics.panelHeight)
        XCTAssertEqual(panel.buttons.map(\.isSelected), [false, true, false])
        for (index, button) in panel.buttons.enumerated() {
            XCTAssertEqual(button.configuration?.title, panels[index].label)
            button.sendActions(for: .touchUpInside)
            XCTAssertEqual(receivedAction, .selectPanel(panels[index]))
        }
        toolbar.update(viewModel: makeViewModel(selectedPanel: .syncedTabs))
        XCTAssertEqual(panel.buttons.map(\.isSelected), [false, false, true])

        toolbar.updateLayout(availableWidth: 402)
        let reservedWidth = 2 * (TabGroupsTrayBarMetrics.glassButtonSize + 2 * TabGroupsTrayBarMetrics.bottomBarInset)
        XCTAssertEqual(panel.intrinsicContentSize.width, 402 - reservedWidth, accuracy: 0.5)
    }

    @MainActor
    func testNativeToolbar_selectionReviewDisablesAtZeroAndRestoresStandardItems() throws {
        var receivedAction: TabGroupsTrayBarAction?
        let toolbar = TabGroupsTrayNativeToolbar { receivedAction = $0 }
        toolbar.update(viewModel: makeViewModel(selectedTabCount: 0))

        XCTAssertEqual(toolbar.items.count, 3)
        let reviewButton = try XCTUnwrap(toolbar.items.first {
            $0.accessibilityIdentifier == "tabGroupsTray.showSelections"
        })
        XCTAssertFalse(reviewButton.isEnabled)
        XCTAssertNil(reviewButton.customView)

        toolbar.update(viewModel: makeViewModel(selectedTabCount: 2))
        XCTAssertTrue(reviewButton.isEnabled)
        XCTAssertEqual(reviewButton.title, String(format: String.TabGroups.ShowSelections, "2"))
        send(reviewButton)
        XCTAssertEqual(receivedAction, .showSelections)

        toolbar.update(viewModel: makeViewModel())
        XCTAssertEqual(toolbar.items.count, 5)
        XCTAssertFalse(toolbar.items.contains(reviewButton))
    }

    @MainActor
    func testRender_topBarAndControlLabelsForUngroupedAndGroupedTabs() {
        var groupModel = makeViewModel(isGroupSelected: true, groupColor: .orange)
        groupModel.groupIcon = .sfSymbol("house.fill")
        let models = [makeViewModel(), makeViewModel(isGroupSelected: true), groupModel]

        for model in models {
            let view = render(TabGroupsTrayTopBar(viewModel: model) { _ in } destinationControl: {
                Menu {
                    Button("") {}
                } label: {
                    TabGroupsDestinationControlLabel(viewModel: model)
                }
                .tabGroupsDestinationGlass(model)
            } moreControl: {
                Menu {
                    Button("") {}
                } label: {
                    TabGroupsMoreControlLabel(color: model.colors.primaryText)
                }
                .tabGroupsMoreGlass(fallbackTint: model.colors.glassTint)
            } selectionControls: {
                EmptyView()
            })

            XCTAssertFalse(view.subviews.isEmpty)
        }
    }

    @MainActor
    func testMenuGlass_keepsTheMenusAtButtonSize() {
        let model = makeViewModel(isGroupSelected: true, groupColor: .orange)
        let moreMenu = Menu {
            Button("") {}
        } label: {
            TabGroupsMoreControlLabel(color: model.colors.primaryText)
        }
        .tabGroupsMoreGlass(fallbackTint: model.colors.glassTint)
        let destinationMenu = Menu {
            Button("") {}
        } label: {
            TabGroupsDestinationControlLabel(viewModel: model)
        }
        .tabGroupsDestinationGlass(model)
        let buttonSize = TabGroupsTrayBarMetrics.buttonSize

        XCTAssertEqual(fittingSize(of: moreMenu), CGSize(width: buttonSize, height: buttonSize))
        XCTAssertEqual(fittingSize(of: destinationMenu).height, buttonSize)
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
            Text(verbatim: "Tabs")
        })

        XCTAssertFalse(view.subviews.isEmpty)
    }

    @MainActor
    private func send(_ item: UIBarButtonItem) {
        guard let action = item.action else { return XCTFail("Missing action") }
        UIApplication.shared.sendAction(action, to: item.target, from: item, for: nil)
    }

    @MainActor
    private func fittingSize(of view: some View) -> CGSize {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 1000, height: 1000))
    }

    @MainActor
    private func isPanel(_ view: UIView?, of toolbar: TabGroupsTrayNativeToolbar) -> Bool {
        if #available(iOS 26.0, *) { return view is TabGroupsTrayGlassPanel }
        return view === toolbar.panelSelector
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
