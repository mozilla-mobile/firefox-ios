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
        static let selectionRingWidth: CGFloat = 3
        static let tabGroupsPreviewSize = CGSize(width: 214, height: 257)
        static let selectionRingCornerRadius: CGFloat = 16
        static let selectionIndicatorSize: CGFloat = 24
        static let selectionIndicatorInset: CGFloat = 8
        static let selectionIndicatorBorderWidth: CGFloat = 1.5
        static let selectionIndicatorShadowRadius: CGFloat = 2
    }

    struct TabGroupDragContext: Equatable {
        let windowUUID: WindowUUID
        let groupID: TabGroupID?
        let tabIDs: [TabUUID]
    }

    private final class SelectionRingView: UIView {
        init(color: UIColor) {
            super.init(frame: .zero)
            translatesAutoresizingMaskIntoConstraints = false
            isUserInteractionEnabled = false
            backgroundColor = .clear
            layer.borderColor = color.cgColor
            layer.borderWidth = UX.selectionRingWidth
            layer.cornerRadius = UX.selectionRingCornerRadius
            accessibilityIdentifier = "tabGroupsSelection.ring"
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }

    private final class SelectionIndicatorView: UIView {
        private let checkmark = UIImageView(image: UIImage(systemName: "checkmark",
                                                           withConfiguration: UIImage.SymbolConfiguration(
                                                            pointSize: 12, weight: .semibold)))

        init() {
            super.init(frame: .zero)
            translatesAutoresizingMaskIntoConstraints = false
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            accessibilityIdentifier = "tabGroupsSelection.indicator"
            layer.cornerRadius = UX.selectionIndicatorSize / 2
            layer.borderWidth = UX.selectionIndicatorBorderWidth
            layer.borderColor = UIColor.white.cgColor
            layer.shadowRadius = UX.selectionIndicatorShadowRadius
            layer.shadowOffset = .zero
            layer.shadowOpacity = 1
            checkmark.translatesAutoresizingMaskIntoConstraints = false
            checkmark.tintColor = .white
            checkmark.accessibilityIdentifier = "tabGroupsSelection.checkmark"
            addSubview(checkmark)
            NSLayoutConstraint.activate([
                checkmark.centerXAnchor.constraint(equalTo: centerXAnchor),
                checkmark.centerYAnchor.constraint(equalTo: centerYAnchor)
            ])
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func configure(isSelected: Bool, color: UIColor, foreground: UIColor, shadow: UIColor) {
            backgroundColor = isSelected ? color : .clear
            layer.shadowColor = shadow.cgColor
            checkmark.tintColor = foreground
            checkmark.isHidden = !isSelected
        }
    }

    let panelType: TabTrayPanelType
    private(set) var tabsState: TabsPanelState
    private var sourceState: TabsPanelState
    var tabGroupsController: TabGroupsController? {
        didSet { refreshGroupFilter() }
    }
    var isSelectingTabs = false {
        didSet {
            if !isSelectingTabs {
                selectedTabIDs.removeAll()
                for indexPath in collectionView.indexPathsForSelectedItems ?? [] {
                    collectionView.deselectItem(at: indexPath, animated: false)
                }
            }
            collectionView.dragInteractionEnabled = canDragTabs
            updateSelectionAppearance()
        }
    }
    private(set) var selectedTabIDs = Set<TabUUID>()
    var selectionProvider: (() -> Set<TabUUID>)?
    var onToggleSelection: ((TabUUID) -> Void)?
    var showsOnlySelectedTabs = false {
        didSet {
            reviewedTabIDs = nil
            collectionView.dragInteractionEnabled = canDragTabs
        }
    }
    /// The tabs a selection review shows, captured when it first loads so that tabs deselected
    /// during the review stay visible until it closes.
    private var reviewedTabIDs: Set<TabUUID>?
    var onSelectionChange: (() -> Void)?
    var onCreateGroupForTab: ((TabUUID) -> Void)?
    var onMoveTabToGroup: ((TabUUID, UUID?) -> Void)?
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
            cellProvider: { [weak self] collectionView, indexPath, sectionItem in
                guard let self else { return UICollectionViewCell() }
                switch sectionItem {
                case .tab(let tab):
                    return self.makeTabCell(for: tab, in: collectionView, at: indexPath)
                }
            })

    private func makeTabCell(for tab: TabModel,
                             in collectionView: UICollectionView,
                             at indexPath: IndexPath) -> UICollectionViewCell {
        let newTabTitle = tab.url == nil ? String.TabsTray.TabsSelectorBlankTabsTitle : nil
        let a11yId = "\(AccessibilityIdentifiers.TabTray.tabCell)_\(indexPath.section)_\(indexPath.row)"
        if isTabTrayUIExperimentsEnabled {
            guard let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: ExperimentTabCell.cellIdentifier,
                for: indexPath
            ) as? ExperimentTabCell else { return UICollectionViewCell() }

            cell.configure(with: tab,
                           theme: theme,
                           delegate: self,
                           a11yId: a11yId,
                           newTabTitle: newTabTitle,
                           selectedGroupColor: selectedGroupColor,
                           selectedGroupGradient: selectedGroupGradient)
            configureSelectionAppearance(cell, for: tab.tabUUID)
            if tab.tabUUID == minimizingTabUUID {
                cell.isHidden = true
            }
            return cell
        }

        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: TabCell.cellIdentifier,
            for: indexPath
        ) as? TabCell else { return UICollectionViewCell() }

        cell.configure(with: tab,
                       theme: theme,
                       delegate: self,
                       a11yId: a11yId,
                       newTabTitle: newTabTitle,
                       selectedGroupColor: selectedGroupColor,
                       selectedGroupGradient: selectedGroupGradient)
        configureSelectionAppearance(cell, for: tab.tabUUID)
        return cell
    }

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
        self.sourceState = state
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

        sourceState = state
        refreshGroupFilter()

        if let scrollState = translatedScrollState(state.scrollState) {
            scrollToTab(scrollState)
        }

        // Users can only create tabs for normal and private tab panel types, but not synced tab panel type
        if state.didTapAddTab, let type = TabsDisplayViewPanelType(fromTabTrayPanelType: panelType) {
            store.dispatch(
                TabPanelViewModernAction.addNewTab(ofType: type),
                forWindowUUID: self.windowUUID
            )
        }
    }

    func refreshGroupFilter() {
        var displayedState = sourceState
        if panelType == .tabs, let tabGroupsController {
            let visibleIDs = Set(tabGroupsController.visibleTabIDs(normalTabIDs: sourceState.tabs.map(\.tabUUID)))
            displayedState.tabs = sourceState.tabs.filter { visibleIDs.contains($0.tabUUID) }
        }
        if showsOnlySelectedTabs {
            let reviewedIDs = reviewedTabIDs ?? selectionProvider?() ?? selectedTabIDs
            reviewedTabIDs = reviewedIDs
            displayedState.tabs = displayedState.tabs.filter { reviewedIDs.contains($0.tabUUID) }
        }
        tabsState = displayedState
        collectionView.dragInteractionEnabled = canDragTabs
        selectedTabIDs = selectedTabIDs.intersection(Set(displayedState.tabs.map(\.tabUUID)))
        // Off screen (e.g. preloaded before the tab tray is presented) there is nothing to animate,
        // so let UIKit reload instead of diffing.
        dataSource.updateSnapshot(state: displayedState, animatingDifferences: window != nil)
        updateSelectionAppearance()
        onSelectionChange?()
    }

    private var usesTabGroupDragHandling: Bool {
        TabGroupsFeatureFlag.isEnabled && panelType == .tabs && tabGroupsController != nil
    }

    private var canDragTabs: Bool {
        guard !isSelectingTabs, !showsOnlySelectedTabs else { return false }
        if usesTabGroupDragHandling { return tabGroupDragContext != nil }
        return tabsState.tabs.count == sourceState.tabs.count
    }

    var tabGroupDragContext: TabGroupDragContext? {
        guard usesTabGroupDragHandling, !isSelectingTabs, !showsOnlySelectedTabs,
              let controller = tabGroupsController, controller.groupManager.isLoaded,
              controller.tabManager?.isRestoringTabs != true else { return nil }
        return TabGroupDragContext(windowUUID: windowUUID,
                                   groupID: controller.state.selectedGroupID,
                                   tabIDs: tabsState.tabs.map(\.tabUUID))
    }

    func tabGroupMoveData(for tabID: TabUUID,
                          to destination: IndexPath,
                          context: TabGroupDragContext) -> MoveTabData? {
        let sections = dataSource.snapshot().sectionIdentifiers
        guard context == tabGroupDragContext, sections.indices.contains(destination.section),
              sections[destination.section] == .tabs,
              (0...context.tabIDs.count).contains(destination.item),
              let sourceIndex = context.tabIDs.firstIndex(of: tabID) else { return nil }
        var orderedIDs = context.tabIDs
        orderedIDs.remove(at: sourceIndex)
        let destinationIndex = min(destination.item, orderedIDs.count)
        orderedIDs.insert(tabID, at: destinationIndex)
        return MoveTabData(originIndex: sourceIndex,
                           destinationIndex: destinationIndex,
                           isPrivate: false,
                           orderedTabIDs: orderedIDs)
    }

    func updateSelectedTabsPreview(from state: TabsPanelState) {
        sourceState = state
        refreshGroupFilter()
    }

    func translatedScrollState(_ scrollState: TabsPanelState.ScrollState?) -> TabsPanelState.ScrollState? {
        guard let scrollState,
              let tabID = sourceState.tabs[safe: scrollState.toIndex]?.tabUUID,
              let visibleIndex = tabsState.tabs.firstIndex(where: { $0.tabUUID == tabID }) else { return nil }
        return TabsPanelState.ScrollState(toIndex: visibleIndex, withAnimation: scrollState.withAnimation)
    }

    private var selectedGroup: TabGroup? {
        guard panelType == .tabs,
              let controller = tabGroupsController else {
            return nil
        }
        return controller.state.groups.first { $0.id == controller.state.selectedGroupID }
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

    private func configureSelectionAppearance(_ cell: UICollectionViewCell, for tabID: TabUUID) {
        let color = selectedGroupColor
        let gradient = selectedGroupGradient
        if let cell = cell as? TabCell {
            cell.setSelectedGroupColor(color, gradient: gradient, theme: theme)
            cell.setTabSelectionMode(isSelectingTabs, theme: theme)
        } else if let cell = cell as? ExperimentTabCell {
            cell.setSelectedGroupColor(color, gradient: gradient, theme: theme)
            cell.setTabSelectionMode(isSelectingTabs, theme: theme)
        }
        let isSelected = (selectionProvider?() ?? selectedTabIDs).contains(tabID)
        let selectionColor = selectedGroupColor ?? theme?.colors.actionPrimary ?? .systemBlue
        let isDefaultGroup = selectedGroup.map { TabGroupColorPalette.isDefault($0.color) } == true
        let ringColor = isDefaultGroup ? theme?.colors.iconSecondary ?? .secondaryLabel : selectionColor
        let showsRing = isSelectingTabs && isSelected
        if let ring = cell.subviews.first(where: { $0 is SelectionRingView }) {
            ring.isHidden = !showsRing
            ring.layer.borderColor = ringColor.cgColor
        } else if showsRing {
            let ring = SelectionRingView(color: ringColor)
            cell.clipsToBounds = false
            cell.addSubview(ring)
            NSLayoutConstraint.activate([
                ring.leadingAnchor.constraint(equalTo: cell.leadingAnchor),
                ring.trailingAnchor.constraint(equalTo: cell.trailingAnchor),
                ring.topAnchor.constraint(equalTo: cell.topAnchor),
                ring.bottomAnchor.constraint(equalTo: cell.bottomAnchor)
            ])
        }
        configureSelectionIndicator(on: cell, isSelected: isSelected, color: selectionColor)
    }

    private func configureSelectionIndicator(on cell: UICollectionViewCell, isSelected: Bool, color: UIColor) {
        let existing = cell.subviews.first { $0 is SelectionIndicatorView } as? SelectionIndicatorView
        guard isSelectingTabs else {
            if let existing {
                cell.isSelected = false
                cell.accessibilityTraits.remove(.selected)
                existing.isHidden = true
            }
            return
        }
        cell.isSelected = isSelected
        if isSelected {
            cell.accessibilityTraits.insert(.selected)
        } else {
            cell.accessibilityTraits.remove(.selected)
        }
        let indicator: SelectionIndicatorView
        if let existing {
            indicator = existing
        } else {
            indicator = SelectionIndicatorView()
            cell.addSubview(indicator)
            NSLayoutConstraint.activate([
                indicator.topAnchor.constraint(equalTo: cell.topAnchor, constant: UX.selectionIndicatorInset),
                indicator.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -UX.selectionIndicatorInset),
                indicator.widthAnchor.constraint(equalToConstant: UX.selectionIndicatorSize),
                indicator.heightAnchor.constraint(equalToConstant: UX.selectionIndicatorSize)
            ])
        }
        indicator.isHidden = false
        let isDefaultGroup = selectedGroup.map { TabGroupColorPalette.isDefault($0.color) } == true
        let foreground = isDefaultGroup ? theme?.colors.iconPrimary : theme?.colors.iconOnColor
        indicator.configure(isSelected: isSelected,
                            color: color,
                            foreground: foreground ?? .white,
                            shadow: theme?.colors.shadowStrong ?? .clear)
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
        let layout = UICollectionViewCompositionalLayout { [weak self] (sectionIndex: Int, layoutEnvironment: NSCollectionLayoutEnvironment) -> NSCollectionLayoutSection? in
            // swiftlint:enable line_length
            guard let self else { return nil }
            if isTabTrayUIExperimentsEnabled {
                return self.tabsSectionManager.experimentLayoutSection(layoutEnvironment)
            } else {
                return self.tabsSectionManager.layoutSection(layoutEnvironment)
            }
        }
        return layout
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
        guard isSelectingTabs, showsOnlySelectedTabs, TabGroupsFeatureFlag.isEnabled else { return true }
        guard let item = dataSource.itemIdentifier(for: indexPath), case .tab(let tab) = item else { return false }
        toggleTabSelection(tab.tabUUID)
        return false
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if let selectedItem = dataSource.itemIdentifier(for: indexPath) {
            switch selectedItem {
            case .tab(let tabModel):
                let tabUUID = tabModel.tabUUID
                if isSelectingTabs {
                    toggleTabSelection(tabUUID)
                    return
                }
                tabGroupsController?.recordSelectedTab(tabUUID, normalTabIDs: sourceState.tabs.map(\.tabUUID))
                let action = TabPanelViewAction(panelType: panelType,
                                                tabUUID: tabUUID,
                                                selectedTabIndex: indexPath.item,
                                                windowUUID: windowUUID,
                                                actionType: TabPanelViewActionType.selectTab)
                store.dispatch(action)
            }
        }
    }

    func toggleTabSelection(_ tabID: TabUUID) {
        guard isSelectingTabs, tabsState.tabs.contains(where: { $0.tabUUID == tabID }) else { return }
        if let onToggleSelection {
            onToggleSelection(tabID)
            return
        }
        if !selectedTabIDs.insert(tabID).inserted { selectedTabIDs.remove(tabID) }
        updateSelectionAppearance()
        onSelectionChange?()
    }

    func toggleSelectionOfAllTabs() {
        guard isSelectingTabs else { return }
        selectedTabIDs = selectedTabIDs.isEmpty ? Set(tabsState.tabs.map(\.tabUUID)) : []
        updateSelectionAppearance()
        onSelectionChange?()
    }

    func collectionView(_ collectionView: UICollectionView,
                        willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        guard let tab = tabsState.tabs[safe: indexPath.row] else { return }
        if isSelectingTabs {
            configureSelectionAppearance(cell, for: tab.tabUUID)
        }
        dispatchPrefetchScreenshot(for: tab.tabUUID)
    }

    func collectionView(_ collectionView: UICollectionView,
                        contextMenuConfigurationForItemAt indexPath: IndexPath,
                        point: CGPoint) -> UIContextMenuConfiguration? {
        guard !isSelectingTabs, getSection(for: indexPath.section) == .tabs
        else { return nil }

        guard let item = dataSource.itemIdentifier(for: indexPath),
              case .tab(let tab) = item else { return nil }
        let tabVC = TabPeekViewController(tab: tab, windowUUID: windowUUID)
        if TabGroupsFeatureFlag.isEnabled {
            tabVC.preferredContentSize = UX.tabGroupsPreviewSize
        }
        return UIContextMenuConfiguration(identifier: nil,
                                          previewProvider: { return tabVC },
                                          actionProvider: { [weak self] defaultActions in
                                            let menu = tabVC.contextActions(defaultActions: defaultActions)
                                            return self?.tabContextMenu(menu, for: tab.tabUUID) ?? menu
                                          })
    }

    func tabContextMenu(_ menu: UIMenu, for tabID: TabUUID) -> UIMenu {
        guard TabGroupsFeatureFlag.isEnabled else { return menu }
        var children = menu.children.map(Self.destructiveCloseAction)
        if let groupAction = tabGroupMoveAction(for: tabID) {
            let bookmarkIndex = children.firstIndex {
                guard let title = ($0 as? UIAction)?.title else { return false }
                return title == String.TabPeekAddToBookmarks || title == String.TabPeekRemoveBookmark
            }
            let insertionIndex = bookmarkIndex.map { children.index(after: $0) } ?? children.startIndex
            children.insert(groupAction, at: insertionIndex)
        }
        return menu.replacingChildren(children)
    }

    /// Returns a destructive copy of the shared Close Tab action, leaving the shared action unchanged.
    private static func destructiveCloseAction(_ element: UIMenuElement) -> UIMenuElement {
        guard let action = element as? UIAction, action.title == String.TabPeekCloseTab,
              let copy = action.copy() as? UIAction else { return element }
        copy.attributes.insert(.destructive)
        return copy
    }

    func tabGroupMoveAction(for tabID: TabUUID) -> UIMenuElement? {
        guard canPresentTabGroupActions(for: tabID), let controller = tabGroupsController else { return nil }
        guard !controller.state.groups.isEmpty else {
            return newTabGroupAction(for: tabID, title: String.TabGroups.MoveTabToNewGroup)
        }
        let currentGroupID = controller.groupID(for: tabID)
        let ungroupedCount = sourceState.tabs.filter {
            !$0.isPrivate && controller.groupID(for: $0.tabUUID) == nil
        }.count
        let ungroupedTitle = String(format: String.TabGroups.UngroupedTabsTitle, ungroupedCount.formatted())
        let ungrouped = UIAction(title: ungroupedTitle,
                                 image: UIImage(named: StandardImageIdentifiers.Large.deviceMobileGradient)?
                                    .withRenderingMode(.alwaysOriginal),
                                 state: currentGroupID == nil ? .on : .off) { [weak self] _ in
            self?.moveTabFromCard(tabID, to: nil)
        }
        let groups = controller.state.groups.map { group in
            UIAction(title: group.title,
                     image: group.icon.badgeImage(color: group.color.uiColor),
                     attributes: controller.canMoveTabs(to: group.id) ? [] : .disabled,
                     state: currentGroupID == group.id ? .on : .off) { [weak self] _ in
                self?.moveTabFromCard(tabID, to: group.id)
            }
        }
        return UIMenu(title: String.TabGroups.MoveTab,
                      image: UIImage(systemName: "arrow.right"),
                      children: [
                        UIMenu(options: .displayInline, children: [ungrouped]),
                        UIMenu(options: .displayInline, children: groups),
                        UIMenu(options: .displayInline,
                               children: [newTabGroupAction(for: tabID, title: String.TabGroups.NewTabGroupMenu)])
                      ])
    }

    private func canPresentTabGroupActions(for tabID: TabUUID) -> Bool {
        TabGroupsFeatureFlag.isEnabled && panelType == .tabs && !isSelectingTabs
            && tabGroupsController != nil
            && sourceState.tabs.contains { $0.tabUUID == tabID && !$0.isPrivate }
    }

    private func newTabGroupAction(for tabID: TabUUID, title: String) -> UIAction {
        let hasGroups = tabGroupsController?.state.groups.isEmpty == false
        let image = hasGroups
            ? UIImage.templateImageNamed(StandardImageIdentifiers.Large.newTabGroup)
            : UIImage(systemName: "arrow.right")
        return UIAction(title: title, image: image) { [weak self] _ in
            guard let self, self.canPresentTabGroupActions(for: tabID) else { return }
            self.onCreateGroupForTab?(tabID)
        }
    }

    private func moveTabFromCard(_ tabID: TabUUID, to groupID: TabGroupID?) {
        guard canPresentTabGroupActions(for: tabID), let controller = tabGroupsController,
              controller.canMoveTabs(to: groupID), controller.groupID(for: tabID) != groupID else { return }
        onMoveTabToGroup?(tabID, groupID)
    }

    // MARK: - TabCellDelegate
    func tabCellDidClose(for tabUUID: TabUUID) {
        if !isSelectingTabs && !isDragging {
            let action = TabPanelViewAction(panelType: panelType,
                                            tabUUID: tabUUID,
                                            windowUUID: windowUUID,
                                            actionType: TabPanelViewActionType.closeTab)
            store.dispatch(action)
        }
    }

    // MARK: - SwipeAnimatorDelegate
    func swipeAnimator(_ animator: SwipeAnimator) {
        guard !isSelectingTabs,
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
        return !isSelectingTabs && !isDragging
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
        guard canDragTabs, dataSource.snapshot().sectionIdentifiers[safe: indexPath.section] == .tabs,
              let tab = tabsState.tabs[safe: indexPath.row] else { return [] }
        if usesTabGroupDragHandling { session.localContext = tabGroupDragContext }

        let itemProvider = NSItemProvider()
        let dragItem = UIDragItem(itemProvider: itemProvider)
        dragItem.localObject = tab
        return [dragItem]
    }

    func collectionView(_ collectionView: UICollectionView,
                        dropSessionDidUpdate session: UIDropSession,
                        withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
        guard !isSelectingTabs, !showsOnlySelectedTabs else {
            return UICollectionViewDropProposal(operation: .cancel)
        }
        if let context = session.localDragSession?.localContext as? TabGroupDragContext {
            guard collectionView.hasActiveDrag, let destinationIndexPath,
                  let tab = session.items.first?.localObject as? TabModel,
                  tabGroupMoveData(for: tab.tabUUID, to: destinationIndexPath, context: context) != nil else {
                return UICollectionViewDropProposal(operation: .cancel)
            }
        } else if usesTabGroupDragHandling {
            return UICollectionViewDropProposal(operation: .forbidden)
        }
        return UICollectionViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
    }

    func collectionView(_ collectionView: UICollectionView,
                        performDropWith coordinator: UICollectionViewDropCoordinator) {
        guard !isSelectingTabs, !showsOnlySelectedTabs, collectionView.hasActiveDrag,
              let destinationIndexPath = coordinator.destinationIndexPath,
              let dragItem = coordinator.items.first?.dragItem,
              let tab = dragItem.localObject as? TabModel else { return }
        let moveTabData: MoveTabData
        if let context = coordinator.session.localDragSession?.localContext as? TabGroupDragContext {
            guard let data = tabGroupMoveData(for: tab.tabUUID, to: destinationIndexPath, context: context) else { return }
            moveTabData = data
        } else {
            guard !usesTabGroupDragHandling,
                  let sourceIndex = tabsState.tabs.firstIndex(where: { $0.tabUUID == tab.tabUUID }) else { return }
            moveTabData = MoveTabData(originIndex: sourceIndex,
                                      destinationIndex: destinationIndexPath.item,
                                      isPrivate: tabsState.isPrivateMode)
        }
        coordinator.drop(dragItem, toItemAt: destinationIndexPath)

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
        if session.localContext is TabGroupDragContext { session.localContext = nil }
        dragAndDropDelegate?.dragAndDropEnded()
    }
}
