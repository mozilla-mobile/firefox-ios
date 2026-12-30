// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common
import Shared
import ComponentLibrary

struct BlockedTrackerItem: Hashable {
    let identifier = UUID()
    let title: String
    let image: UIImage
    let titleIdentifier: String
    let imageIdentifier: String
}

// MARK: BlockedTrackersTableViewController
final class BlockedTrackersTableViewController: UIViewController,
                                          Themeable,
                                          UITableViewDelegate,
                                          Notifiable,
                                          UITextViewDelegate {
    private enum UX {
        static let baseCellHeight: CGFloat = 44
        static let baseDistance: CGFloat = 20
        static let headerDistance: CGFloat = 8
    }

    private lazy var trackersTable: BlockedTrackersTableView = .build { tableView in
        typealias A11y = AccessibilityIdentifiers.EnhancedTrackingProtection.BlockedTrackers
        tableView.delegate = self
        tableView.isScrollEnabled = true
        tableView.accessibilityIdentifier = A11y.trackersTable
    }

    // MARK: Navigation View
    private let navigationView: NavigationHeaderView = .build { header in
        header.accessibilityIdentifier = AccessibilityIdentifiers.EnhancedTrackingProtection.BlockedTrackers.headerView
    }

    private var constraints = [NSLayoutConstraint]()
    var model: BlockedTrackersTableModel
    var notificationCenter: NotificationProtocol
    var themeManager: ThemeManager
    var themeListenerCancellable: Any?
    let windowUUID: WindowUUID

    var currentWindowUUID: UUID? { return windowUUID }

    init(with model: BlockedTrackersTableModel,
         windowUUID: WindowUUID,
         and notificationCenter: NotificationProtocol = NotificationCenter.default,
         themeManager: ThemeManager = AppContainer.shared.resolve()) {
        self.model = model
        self.windowUUID = windowUUID
        self.notificationCenter = notificationCenter
        self.themeManager = themeManager
        super.init(nibName: nil, bundle: nil)

        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: [UIContentSizeCategory.didChangeNotification]
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: View Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        let traits: [UITrait] = [UITraitPreferredContentSizeCategory.self]
        registerForTraitChanges(traits) { (self: Self, previousTraitCollection: UITraitCollection) in
            self.handleTraitChange(previousTraitCollection: previousTraitCollection)
        }
        setupView()
        setupDataSource()
        applySnapshot()

        listenForThemeChanges(withNotificationCenter: notificationCenter)
        applyTheme()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateViewDetails()
        adjustLayout()
        applyTheme()
    }

    // MARK: View Setup
    private func setupView() {
        constraints.removeAll()
        setupNavigationView()
        setupTableView()
        setupAccessibilityIdentifiers()
        setupHeaderViewActions()
        NSLayoutConstraint.activate(constraints)
    }

    // MARK: Header View Setup
    private func setupNavigationView() {
        view.addSubview(navigationView)
        let navigationViewContraints = [
            navigationView.topAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.topAnchor,
                constant: TPMenuUX.UX.popoverTopDistance
            ),
            navigationView.trailingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.trailingAnchor
            ),
            navigationView.leadingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.leadingAnchor
            )
        ]
        constraints.append(contentsOf: navigationViewContraints)
    }

    // MARK: TableView Setup
    private func setupTableView() {
        view.addSubview(trackersTable)
        let tableConstraints = [
            trackersTable.leadingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.leadingAnchor
            ),
            trackersTable.topAnchor.constraint(
                equalTo: navigationView.bottomAnchor,
                constant: UX.headerDistance
            ),
            trackersTable.bottomAnchor.constraint(
                greaterThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor,
                constant: 0
            ),
            trackersTable.trailingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.trailingAnchor
            )
        ]
        constraints.append(contentsOf: tableConstraints)
    }

    private func setupDataSource() {
        trackersTable.diffableDataSource =
        UITableViewDiffableDataSource<Int, BlockedTrackerItem>(
            tableView: trackersTable
        ) { [weak self] tableView, indexPath, item -> UITableViewCell? in
            guard let self, let cell = tableView.dequeueReusableCell(
                withIdentifier: BlockedTrackerCell.cellIdentifier,
                for: indexPath
            ) as? BlockedTrackerCell else { return UITableViewCell() }

            let isLastItem = indexPath.row == model.getItems().count - 1
            cell.configure(with: item, hideDivider: isLastItem)
            cell.applyTheme(theme: currentTheme())
            return cell
        }
    }

    func applySnapshot() {
        let items = model.getItems()
        trackersTable.applySnapshot(with: items)
        updateHeaderCount()
    }

    private func updateViewDetails() {
        navigationView.setViews(with: model.topLevelDomain, and: .KeyboardShortcuts.Back)
        updateHeaderCount()
    }

    private func updateHeaderCount() {
        if let headerView = trackersTable.headerView(forSection: 0) as? BlockedTrackersHeaderView {
            headerView.totalTrackersBlockedLabel.text = model.getTotalTrackersText()
        }
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        if section == 0 {
            guard let headerView = tableView.dequeueReusableHeaderFooterView(
                withIdentifier: BlockedTrackersHeaderView.cellIdentifier
            ) as? BlockedTrackersHeaderView else { return UIView() }

            headerView.totalTrackersBlockedLabel.text = model.getTotalTrackersText()
            headerView.applyTheme(theme: currentTheme())
            return headerView
        }
        return nil
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return UITableView.automaticDimension
    }

    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        guard section == 0, let footerView = tableView.dequeueReusableHeaderFooterView(
            withIdentifier: BlockedTrackersFooterView.cellIdentifier
        ) as? BlockedTrackersFooterView else { return nil }

        footerView.configure(
            with: model.getTrackersBlockedModeText(),
            linkedText: .Menu.EnhancedTrackingProtection.trackersBlockedFooterTextLink,
            url: SupportUtils.URLForTopic("tracking-protection-ios"),
            theme: currentTheme(),
            and: self
        )
        return footerView
    }

    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        return UITableView.automaticDimension
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return UITableView.automaticDimension
    }

    func textView(
        _ textView: UITextView,
        primaryActionFor textItem: UITextItem,
        defaultAction: UIAction
    ) -> UIAction? {
        guard case let .link(url) = textItem.content else { return defaultAction }
        return UIAction { [weak self] _ in
            self?.showLearnMore(url: url)
        }
    }

    func textView(
        _ textView: UITextView,
        menuConfigurationFor textItem: UITextItem,
        defaultMenu: UIMenu
    ) -> UITextItem.MenuConfiguration? {
        guard case .link = textItem.content else { return UITextItem.MenuConfiguration(menu: defaultMenu) }
        return nil
    }

    private func showLearnMore(url: URL) {
        let viewController = BlockedTrackersLearnMoreViewController(
            windowUUID: windowUUID,
            notificationCenter: notificationCenter,
            themeManager: themeManager,
            url: url
        )
        navigationController?.pushViewController(viewController, animated: true)
    }

    @objc
    func closeButtonTapped() {
        self.dismiss(animated: true)
    }

    // MARK: Header Actions
    private func setupHeaderViewActions() {
        navigationView.backToMainMenuCallback = { [weak self] in
            self?.navigationController?.popToRootViewController(animated: true)
        }
        navigationView.dismissMenuCallback = { [weak self] in
            self?.navigationController?.dismissVC()
        }
    }

    // MARK: Accessibility
    private func setupAccessibilityIdentifiers() {
        navigationView.setupAccessibility(
            closeButtonA11yLabel: .Menu.EnhancedTrackingProtection.AccessibilityLabels.CloseButton,
            closeButtonA11yId: AccessibilityIdentifiers.EnhancedTrackingProtection.DetailsScreen.closeButton,
            titleA11yId: AccessibilityIdentifiers.EnhancedTrackingProtection.DetailsScreen.titleLabel,
            backButtonA11yLabel: .Menu.EnhancedTrackingProtection.AccessibilityLabels.BackButton,
            backButtonA11yId: AccessibilityIdentifiers.EnhancedTrackingProtection.DetailsScreen.backButton
        )
    }

    // MARK: Notifications
    func handleNotifications(_ notification: Notification) {
        switch notification.name {
        case UIContentSizeCategory.didChangeNotification:
            ensureMainThread {
                self.adjustLayout()
            }
        default: break
        }
    }

    // MARK: View Transitions
    private func handleTraitChange(previousTraitCollection: UITraitCollection) {
        adjustLayout()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in
            self.adjustLayout()
        }, completion: nil)
    }

    func adjustLayout() {
        navigationView.adjustLayout()
        for cell in trackersTable.visibleCells {
            if let blockedTrackerCell = cell as? BlockedTrackerCell {
                blockedTrackerCell.invalidateIntrinsicContentSize()
                blockedTrackerCell.setNeedsLayout()
            }
        }
    }

    // MARK: - Themable
    private func currentTheme() -> Theme {
        return themeManager.getCurrentTheme(for: windowUUID)
    }

    func applyTheme() {
        let theme = currentTheme()
        navigationView.applyTheme(theme: theme)
        trackersTable.applyTheme(theme: theme)
        view.backgroundColor = theme.isNova ? theme.colors.layer1 : theme.colors.layer3
    }
}
