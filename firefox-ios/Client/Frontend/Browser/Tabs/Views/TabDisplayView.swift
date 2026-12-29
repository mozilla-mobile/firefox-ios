// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import UIKit

protocol TabDisplayViewDragAndDropInteraction: AnyObject {
    @MainActor
    func dragAndDropStarted()
    @MainActor
    func dragAndDropEnded()
}

/// NOTE: ⚠️ CRITICAL: `TabTitleSupplementaryView` Creation.
/// The app was crashing with `NSInternalInconsistencyException` when `TabTitleSupplementaryView`
/// was successfully created but then returned `nil` due to missing tab data: https://mozilla-hub.atlassian.net/browse/FXIOS-13374.
/// This violated `UICollectionViewDiffableDataSource`'s requirement that `supplementaryViewProvider` must always
/// return a valid view.
///
/// IMPORTANT: Returning `nil` is acceptable when cell creation fails, but we must avoid the pattern
/// of successfully creating our designated cell only to return `nil` based on subsequent conditions.
///
/// Always return a valid view once creation succeeds, or fail early during creation.
final class TabDisplayView: UIView,
                      ThemeApplicable,
                      UICollectionViewDelegate,
                      UICollectionViewDelegateFlowLayout,
                      UICollectionViewDataSourcePrefetching,
                      TabCellDelegate,
                      SwipeAnimatorDelegate,
                      InsetUpdatable {
    enum UX {
        static let cornerRadius: CGFloat = 6.0
        static let tabGroupsPreviewSize = CGSize(width: 214, height: 257)
    }

    let panelType: TabTrayPanelType
    private(set) var tabsState: TabsPanelState
    /// How many of the panel's tabs are in no tab group, including those the group filter hides.
    private(set) var ungroupedTabCount = 0
    var showsOnlySelectedTabs = false {
        didSet { reviewedTabIDs = nil }
    }
    /// The tabs a selection review shows, captured when it first loads so that tabs deselected
    /// during the review stay visible until it closes.
    private var reviewedTabIDs: Set<TabUUID>?
    /// Called each time the view shows a new panel state.
    var onStateChange: (() -> Void)?
    var onCreateGroupForTab: ((TabUUID) -> Void)?
    private var performingChainedOperations = false
    private var tabsSectionManager: TabsSectionManager
    private let windowUUID: WindowUUID
    var theme: Theme?

    /// UUID of the tab currently minimizing into the tray during the open animation
    var minimizingTabUUID: TabUUID?
    weak var dragAndDropDelegate: TabDisplayViewDragAndDropInteraction?
    private var tabTrayUtils: TabTrayUtils

    lazy var dataSource =
    TabDisplayDiffableDataSource(
        collectionView: collectionView,
        cellProvider: { [weak self] (collectionView, indexPath, sectionItem) ->
            UICollectionViewCell in
            guard let self else { return UICollectionViewCell() }

            switch sectionItem {
            case .tab(let tab):
                let newTabTitle = tab.url == nil ? String.TabsTray.TabsSelectorBlankTabsTitle : nil
                if isTabTrayUIExperimentsEnabled {
                    guard let cell = collectionView.dequeueReusableCell(
                        withReuseIdentifier: ExperimentTabCell.cellIdentifier,
                        for: indexPath
                    ) as? ExperimentTabCell else { return UICollectionViewCell() }

                    let a11yId = "\(AccessibilityIdentifiers.TabTray.tabCell)_\(indexPath.section)_\(indexPath.row)"
                    cell.configure(with: tab, theme: theme, delegate: self, a11yId: a11yId, newTabTitle: newTabTitle)
                    configureSelectionAppearance(cell, for: tab.tabUUID)
                    if tab.tabUUID == self.minimizingTabUUID {
                        cell.isHidden = true
                    }
                    return cell
                } else {
                    guard let cell = collectionView.dequeueReusableCell(
                        withReuseIdentifier: TabCell.cellIdentifier,
                        for: indexPath
                    ) as? TabCell else { return UICollectionViewCell() }

                    let a11yId = "\(AccessibilityIdentifiers.TabTray.tabCell)_\(indexPath.section)_\(indexPath.row)"
                    cell.configure(with: tab, theme: theme, delegate: self, a11yId: a11yId, newTabTitle: newTabTitle)
                    configureSelectionAppearance(cell, for: tab.tabUUID)
                    return cell
                }
            }
        })

    private var isTabTrayUIExperimentsEnabled: Bool {
        return tabTrayUtils.shouldDisplayExperimentUI()
    }

    // Dragging on the collection view is either an 'active drag' where the item is moved, or
    // that the item has been long pressed on (and not moved yet), and this gesture recognizer
    // has been triggered
    var isDragging: Bool {
        return collectionView.hasActiveDrag || isLongPressGestureStarted
    }

    private var isLongPressGestureStarted: Bool {
        var started = false
        collectionView.gestureRecognizers?.forEach { recognizer in
            if let recognizer = recognizer as? UILongPressGestureRecognizer,
               recognizer.state == .began || recognizer.state == .changed {
                started = true
            }
        }
        return started
    }

    private var selectedGroup: TabGroup? {
        guard panelType == .tabs else { return nil }
        return tabsState.selectedTabGroup
    }

    private var selectedGroupColor: UIColor? {
        guard let group = selectedGroup else { return nil }
        guard let theme else { return group.color.uiColor }
        return TabGroupColorPalette.color(for: group.color, theme: theme)
    }

    private var selectedGroupGradient: Gradient? {
        guard let group = selectedGroup, let theme else { return nil }
        return TabGroupColorPalette.borderGradient(for: group.color, theme: theme)
    }

    private var selectionStyle: TabSelectionStyle {
        let color = selectedGroupColor ?? theme?.colors.actionPrimary ?? .systemBlue
        let isDefaultGroup = selectedGroup.map { TabGroupColorPalette.isDefault($0.color) } == true
        let checkmarkColor = isDefaultGroup ? theme?.colors.iconPrimary : theme?.colors.iconOnColor
        return TabSelectionStyle(ringColor: isDefaultGroup ? theme?.colors.iconSecondary ?? .secondaryLabel : color,
                                 fillColor: color,
                                 checkmarkColor: checkmarkColor ?? .white,
                                 shadowColor: theme?.colors.shadowStrong ?? .clear)
    }

    lazy var collectionView: UICollectionView = {
        let collectionView = UICollectionView(frame: bounds,
                                              collectionViewLayout: createLayout())
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        if isTabTrayUIExperimentsEnabled {
            collectionView.register(cellType: ExperimentTabCell.self)
            collectionView.register(
                TabTitleSupplementaryView.self,
                forSupplementaryViewOfKind: TabTitleSupplementaryView.cellIdentifier,
                withReuseIdentifier: TabTitleSupplementaryView.cellIdentifier
            )
        } else {
            collectionView.register(cellType: TabCell.self)
        }

        collectionView.alwaysBounceVertical = true
        collectionView.keyboardDismissMode = .onDrag
        collectionView.dragInteractionEnabled = true
        collectionView.delegate = self
        collectionView.dragDelegate = self
        collectionView.dropDelegate = self
        collectionView.prefetchDataSource = self
        collectionView.collectionViewLayout = createLayout()
        collectionView.accessibilityIdentifier = AccessibilityIdentifiers.TabTray.collectionView
        return collectionView
    }()

    public init(panelType: TabTrayPanelType,
                state: TabsPanelState,
                windowUUID: WindowUUID,
                tabTrayUtils: TabTrayUtils = DefaultTabTrayUtils()) {
        self.panelType = panelType
        self.tabsState = state
        self.ungroupedTabCount = state.tabs.filter { $0.groupID == nil }.count
        self.tabsSectionManager = TabsSectionManager()
        self.windowUUID = windowUUID
        self.tabTrayUtils = tabTrayUtils
        super.init(frame: .zero)
        setupLayout()
        configureDataSource()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func newState(state: TabsPanelState) {
        // We only want to respond to `TabsPanelState` for the current `panelType` (e.g. don't scroll the regular tabs for
        // a private tabs scroll)
        switch panelType {
        case .tabs:
            guard !state.isPrivateMode else { return }
        case .privateTabs:
            guard state.isPrivateMode else { return }
        case .syncedTabs:
            // This view does not handle synced tabs
            return
        }

        updateDisplayedTabs(from: state)
        onStateChange?()

        // The scroll target indexes every tab of the panel, so find it again among the shown tabs.
        if let scrollState = state.scrollState,
           let tabID = state.tabs[safe: scrollState.toIndex]?.tabUUID,
           let shownIndex = tabsState.tabs.firstIndex(where: { $0.tabUUID == tabID }) {
            scrollToTab(TabsPanelState.ScrollState(toIndex: shownIndex, withAnimation: scrollState.withAnimation))
        }

        // Users can only create tabs for normal and private tab panel types, but not synced tab panel type
        if state.didTapAddTab, let type = TabsDisplayViewPanelType(fromTabTrayPanelType: panelType) {
            store.dispatch(
                TabPanelViewModernAction.addNewTab(ofType: type),
                forWindowUUID: self.windowUUID
            )
        }
    }

    /// Shows the panel's tabs, or only the selected tab group's tabs in the normal tabs panel.
    /// A selection review follows its panel's state through this, without scrolling or adding tabs.
    func updateDisplayedTabs(from state: TabsPanelState) {
        let didSelectionChange = tabsState.isSelectingTabs != state.isSelectingTabs
            || tabsState.selectedTabIDs != state.selectedTabIDs
        let didGroupColorChange = tabsState.selectedTabGroup?.color != state.selectedTabGroup?.color
        var displayedState = state
        if panelType == .tabs {
            displayedState.tabs = state.tabsInSelectedTabGroup
        }
        if showsOnlySelectedTabs {
            let reviewedIDs = reviewedTabIDs ?? state.selectedTabIDs
            reviewedTabIDs = reviewedIDs
            displayedState.tabs = displayedState.tabs.filter { reviewedIDs.contains($0.tabUUID) }
        }
        ungroupedTabCount = state.tabs.filter { $0.groupID == nil }.count
        tabsState = displayedState
        collectionView.dragInteractionEnabled = !state.isSelectingTabs && !showsOnlySelectedTabs
        // Off screen (e.g. preloaded before the tab tray is presented) there is nothing to animate,
        // so let UIKit reload instead of diffing.
        dataSource.updateSnapshot(state: tabsState, animatingDifferences: window != nil)
        if didSelectionChange || didGroupColorChange {
            updateSelectionAppearance()
        }
    }

    private func configureSelectionAppearance(_ cell: UICollectionViewCell, for tabID: TabUUID) {
        let color = selectedGroupColor
        let gradient = selectedGroupGradient
        let isSelectingTabs = tabsState.isSelectingTabs
        let isSelected = tabsState.selectedTabIDs.contains(tabID)
        let style = selectionStyle
        if let cell = cell as? TabCell {
            cell.setSelectedGroupColor(color, gradient: gradient, theme: theme)
            cell.setTabSelectionMode(isSelectingTabs, isSelected: isSelected, style: style, theme: theme)
        } else if let cell = cell as? ExperimentTabCell {
            cell.setSelectedGroupColor(color, gradient: gradient, theme: theme)
            cell.setTabSelectionMode(isSelectingTabs, isSelected: isSelected, style: style, theme: theme)
        }
    }

    private func updateSelectionAppearance() {
        for cell in collectionView.visibleCells {
            guard let indexPath = collectionView.indexPath(for: cell),
                  let item = dataSource.itemIdentifier(for: indexPath),
                  case .tab(let tab) = item else {
                continue
            }
            configureSelectionAppearance(cell, for: tab.tabUUID)
        }
    }

    private func scrollToTab(_ scrollState: TabsPanelState.ScrollState) {
        let indexPath = IndexPath(row: scrollState.toIndex, section: 0)
        // Piping this into main thread let the collection view finish its layout process
        DispatchQueue.main.async {
            guard !self.collectionView.indexPathsForFullyVisibleItems.contains(indexPath) else { return }
            guard self.collectionView.isValid(indexPath: indexPath) else { return }
            self.collectionView.scrollToItem(at: indexPath,
                                             at: .centeredVertically,
                                             animated: scrollState.withAnimation)
        }
    }

    private func configureDataSource() {
        // swiftlint:disable line_length
        dataSource.supplementaryViewProvider = { [weak self] (collectionView, kind, indexPath) -> UICollectionReusableView? in
            // swiftlint:enable line_length
            return self?.getSupplementary(collectionView: collectionView, kind: kind, indexPath: indexPath)
        }
    }

    private func getSupplementary(collectionView: UICollectionView,
                                  kind: String,
                                  indexPath: IndexPath) -> UICollectionReusableView? {
        switch kind {
        case TabTitleSupplementaryView.cellIdentifier:
            guard let titleView = collectionView.dequeueReusableSupplementaryView(
                ofKind: TabTitleSupplementaryView.cellIdentifier,
                withReuseIdentifier: TabTitleSupplementaryView.cellIdentifier,
                for: indexPath
            ) as? TabTitleSupplementaryView else { return nil }

            if let tab = tabsState.tabs[safe: indexPath.row] {
                let newTabTitle = tab.url == nil ? String.TabsTray.TabsSelectorBlankTabsTitle : nil
                titleView.configure(with: tab, theme: theme, newTabTitle: newTabTitle)
            }
            return titleView

        default:
            assertionFailure("This is a developer error")
            return nil
        }
    }

    private func setupLayout() {
        addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: leadingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: bottomAnchor),
            collectionView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    private func createLayout() -> UICollectionViewCompositionalLayout {
        // swiftlint:disable line_length
        return UICollectionViewCompositionalLayout { [weak self] (sectionIndex: Int, layoutEnvironment: NSCollectionLayoutEnvironment) -> NSCollectionLayoutSection? in
            // swiftlint:enable line_length
            guard let self else { return nil }
            if isTabTrayUIExperimentsEnabled {
                return self.tabsSectionManager.experimentLayoutSection(layoutEnvironment)
            } else {
                return self.tabsSectionManager.layoutSection(layoutEnvironment)
            }
        }
    }

    func applyTheme(theme: Theme) {
        self.theme = theme
        let background = theme.isNova ? theme.colors.layer1 : theme.colors.layer3
        collectionView.backgroundColor = showsOnlySelectedTabs ? .clear : background
        collectionView.visibleCells.forEach { ($0 as? ThemeApplicable)?.applyTheme(theme: theme) }
        updateSelectionAppearance()
        collectionView.visibleSupplementaryViews(ofKind: TabTitleSupplementaryView.cellIdentifier)
            .compactMap { $0 as? TabTitleSupplementaryView }
            .forEach { $0.applyTheme(theme: theme) }
    }

    private func getSection(for sectionIndex: Int) -> TabDisplayViewSection {
        let snapshot = dataSource.snapshot()
        guard
            sectionIndex >= 0,
            sectionIndex < snapshot.sectionIdentifiers.count
        else { return TabDisplayViewSection.tabs }

        return snapshot.sectionIdentifiers[sectionIndex]
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        guard tabsState.isSelectingTabs, showsOnlySelectedTabs, TabGroupsFeatureFlag.isEnabled else { return true }
        guard let item = dataSource.itemIdentifier(for: indexPath), case .tab(let tab) = item else { return false }
        store.dispatch(TabSelectionAction.toggleTab(tab.tabUUID), forWindowUUID: windowUUID)
        return false
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if let selectedItem = dataSource.itemIdentifier(for: indexPath) {
            switch selectedItem {
            case .tab(let tabModel):
                let tabUUID = tabModel.tabUUID
                if tabsState.isSelectingTabs {
                    collectionView.deselectItem(at: indexPath, animated: false)
                    store.dispatch(TabSelectionAction.toggleTab(tabUUID), forWindowUUID: windowUUID)
                    return
                }
                let action = TabPanelViewAction(panelType: panelType,
                                                tabUUID: tabUUID,
                                                selectedTabIndex: indexPath.item,
                                                windowUUID: windowUUID,
                                                actionType: TabPanelViewActionType.selectTab)
                store.dispatch(action)
            }
        }
    }

    func collectionView(_ collectionView: UICollectionView,
                        willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        guard let tab = tabsState.tabs[safe: indexPath.row] else { return }
        if tabsState.isSelectingTabs {
            configureSelectionAppearance(cell, for: tab.tabUUID)
        }
        dispatchPrefetchScreenshot(for: tab.tabUUID)
    }

    func collectionView(_ collectionView: UICollectionView,
                        contextMenuConfigurationForItemAt indexPath: IndexPath,
                        point: CGPoint) -> UIContextMenuConfiguration? {
        guard !tabsState.isSelectingTabs, getSection(for: indexPath.section) == .tabs
        else { return nil }

        let tab = tabsState.tabs[indexPath.row]
        let tabVC = TabPeekViewController(tab: tab, windowUUID: windowUUID)
        if TabGroupsFeatureFlag.isEnabled {
            tabVC.preferredContentSize = UX.tabGroupsPreviewSize
            tabVC.tabGroupAction = tabGroupMoveAction(for: tab.tabUUID)
        }
        return UIContextMenuConfiguration(identifier: nil,
                                          previewProvider: { return tabVC },
                                          actionProvider: tabVC.contextActions)
    }

    func tabGroupMoveAction(for tabID: TabUUID) -> UIMenuElement? {
        guard panelType == .tabs else { return nil }
        guard !tabsState.tabGroups.isEmpty else {
            return newTabGroupAction(for: tabID, title: String.TabGroups.MoveTabToNewGroup)
        }
        let currentGroupID = groupID(of: tabID)
        let destinations = TabGroupsMenuFactory.destinations(
            groups: tabsState.tabGroups,
            ungroupedCount: ungroupedTabCount,
            newGroup: newTabGroupAction(for: tabID, title: String.TabGroups.NewTabGroupMenu),
            isCurrent: { $0 == currentGroupID },
            onSelect: { [weak self] in self?.moveTabFromCard(tabID, to: $0) })
        return UIMenu(title: String.TabGroups.MoveTab, image: UIImage(systemName: "arrow.right"), children: destinations)
    }

    private func newTabGroupAction(for tabID: TabUUID, title: String) -> UIAction {
        let hasGroups = !tabsState.tabGroups.isEmpty
        let image = hasGroups
            ? UIImage.templateImageNamed(StandardImageIdentifiers.Large.newTabGroup)
            : UIImage(systemName: "arrow.right")
        return UIAction(title: title, image: image) { [weak self] _ in
            self?.onCreateGroupForTab?(tabID)
        }
    }

    private func moveTabFromCard(_ tabID: TabUUID, to groupID: TabGroupID?) {
        guard self.groupID(of: tabID) != groupID else { return }
        let action = TabGroupsAction.moveTab(tabID, toGroup: groupID, source: .tabGroupsMenu)
        store.dispatch(action, forWindowUUID: windowUUID)
    }

    private func groupID(of tabID: TabUUID) -> TabGroupID? {
        tabsState.tabs.first { $0.tabUUID == tabID }?.groupID
    }

    // MARK: - TabCellDelegate
    func tabCellDidClose(for tabUUID: TabUUID) {
        if !tabsState.isSelectingTabs && !isDragging {
            let action = TabPanelViewAction(panelType: panelType,
                                            tabUUID: tabUUID,
                                            windowUUID: windowUUID,
                                            actionType: TabPanelViewActionType.closeTab)
            store.dispatch(action)
        }
    }

    // MARK: - SwipeAnimatorDelegate
    func swipeAnimator(_ animator: SwipeAnimator) {
        guard !tabsState.isSelectingTabs,
              let tabCell = animator.animatingView as? UICollectionViewCell,
              let indexPath = collectionView.indexPath(for: tabCell) else { return }

        let tab = tabsState.tabs[indexPath.item]
        let action = TabPanelViewAction(panelType: panelType,
                                        tabUUID: tab.tabUUID,
                                        windowUUID: windowUUID,
                                        actionType: TabPanelViewActionType.closeTab)
        store.dispatch(action)
        UIAccessibility.post(notification: UIAccessibility.Notification.announcement,
                             argument: String.TabsTray.TabTrayClosingTabAccessibilityMessage)
    }

    func swipeAnimatorIsAnimateAwayEnabled(_ animator: SwipeAnimator) -> Bool {
        return !tabsState.isSelectingTabs && !isDragging
    }

    // MARK: - InsetUpdatable

    func updateInsets(top: CGFloat, bottom: CGFloat) {
        collectionView.contentInset.top = top
        collectionView.contentInset.bottom = bottom
    }

    // MARK: - UICollectionViewDataSourcePrefetching

    func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        for indexPath in indexPaths {
            guard let tab = tabsState.tabs[safe: indexPath.row] else { continue }
            dispatchPrefetchScreenshot(for: tab.tabUUID)
        }
    }

    private func dispatchPrefetchScreenshot(for tabUUID: TabUUID) {
        let action = TabPanelViewAction(panelType: panelType,
                                        tabUUID: tabUUID,
                                        windowUUID: windowUUID,
                                        actionType: TabPanelViewActionType.prefetchScreenshots)
        store.dispatch(action)
    }
}

// MARK: - Drag and Drop delegates
extension TabDisplayView: UICollectionViewDragDelegate, UICollectionViewDropDelegate {
    func collectionView(_ collectionView: UICollectionView,
                        itemsForBeginning session: UIDragSession,
                        at indexPath: IndexPath) -> [UIDragItem] {
        guard !tabsState.isSelectingTabs, getSection(for: indexPath.section) == .tabs else { return [] }

        let itemProvider = NSItemProvider()
        let dragItem = UIDragItem(itemProvider: itemProvider)
        dragItem.localObject = tabsState.tabs[indexPath.row]
        return [dragItem]
    }

    func collectionView(_ collectionView: UICollectionView,
                        dropSessionDidUpdate session: UIDropSession,
                        withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
        return UICollectionViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
    }

    func collectionView(_ collectionView: UICollectionView,
                        performDropWith coordinator: UICollectionViewDropCoordinator) {
        guard collectionView.hasActiveDrag,
              let destinationIndexPath = coordinator.destinationIndexPath,
              let dragItem = coordinator.items.first?.dragItem,
              let tab = dragItem.localObject as? TabModel,
              let sourceIndex = tabsState.tabs.firstIndex(where: { $0.tabUUID == tab.tabUUID })
        else { return }

        let section = destinationIndexPath.section
        let start = IndexPath(row: sourceIndex, section: section)
        let end = IndexPath(row: destinationIndexPath.item, section: section)

        coordinator.drop(dragItem, toItemAt: destinationIndexPath)

        let moveTabData = MoveTabData(originIndex: start.row,
                                      destinationIndex: end.row,
                                      isPrivate: tabsState.isPrivateMode)
        let action = TabPanelViewAction(
            panelType: panelType,
            moveTabData: moveTabData,
            windowUUID: windowUUID,
            actionType: TabPanelViewActionType.moveTab
        )

        store.dispatch(action)
    }

    func collectionView(_ collectionView: UICollectionView, dragSessionWillBegin session: UIDragSession) {
        dragAndDropDelegate?.dragAndDropStarted()
    }

    func collectionView(_ collectionView: UICollectionView, dragSessionDidEnd session: UIDragSession) {
        dragAndDropDelegate?.dragAndDropEnded()
    }
}
