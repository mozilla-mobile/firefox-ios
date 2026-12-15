// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit
import Shared
import Storage
import SiteImageView
import Common

import enum MozillaAppServices.VisitType

private enum RecentlyClosedPanelUX {
    static let IconSize = CGSize(width: 23, height: 23)
    static let IconBorderWidth: CGFloat = 0.5
}

protocol RecentlyClosedPanelDelegate: AnyObject {
    @MainActor
    func openRecentlyClosedSiteInNewTab(_ url: URL, isPrivate: Bool)
}

class RecentlyClosedTabsPanel: UIViewController, LibraryPanel, Themeable {
    var themeManager: ThemeManager
    var themeListenerCancellable: Any?
    var notificationCenter: NotificationProtocol

    weak var libraryPanelDelegate: LibraryPanelDelegate?
    var state: LibraryPanelMainState = .history(state: .inFolder)
    var libraryTitle: String? {
        return .RecentlyClosedTabsPanelTitle
    }
    var isTransitioning = false
    weak var recentlyClosedTabsDelegate: RecentlyClosedPanelDelegate?
    let profile: Profile
    var bottomToolbarItems = [UIBarButtonItem]()
    private let windowUUID: WindowUUID
    var currentWindowUUID: UUID? { return windowUUID }

    var shouldUsePrivateOverride: Bool { return true }
    var shouldBeInPrivateTheme: Bool { return false }

    fileprivate lazy var tableViewController =
    RecentlyClosedTabsPanelSiteTableViewController(profile: profile, windowUUID: windowUUID)

    init(
        profile: Profile,
        windowUUID: WindowUUID,
        themeManager: ThemeManager = AppContainer.shared.resolve(),
        notificationCenter: NotificationProtocol = NotificationCenter.default
    ) {
        self.themeManager = themeManager
        self.notificationCenter = notificationCenter
        self.profile = profile
        self.windowUUID = windowUUID
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        tableViewController.libraryPanelDelegate = libraryPanelDelegate
        tableViewController.recentlyClosedTabsDelegate = recentlyClosedTabsDelegate
        tableViewController.recentlyClosedTabsPanel = self

        addChild(tableViewController)
        tableViewController.didMove(toParent: self)

        view.addSubview(tableViewController.view)

        NSLayoutConstraint.activate([
            tableViewController.view.topAnchor.constraint(equalTo: view.topAnchor),
            tableViewController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableViewController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tableViewController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        title = .RecentlyClosedTabsPanelTitle

        listenForThemeChanges(withNotificationCenter: notificationCenter)
        applyTheme()
    }

    func applyTheme() {
        view.backgroundColor = themeManager.resolveTheme(for: windowUUID,
                                                         shouldUsePrivateOverride: shouldUsePrivateOverride,
                                                         shouldBeInPrivateTheme: shouldBeInPrivateTheme).colors.layer1
    }
}

class RecentlyClosedTabsPanelSiteTableViewController: SiteTableViewController {
    weak var libraryPanelDelegate: LibraryPanelDelegate?
    weak var recentlyClosedTabsDelegate: RecentlyClosedPanelDelegate?
    var recentlyClosedTabs: [ClosedTab] = []
    weak var recentlyClosedTabsPanel: RecentlyClosedTabsPanel?
    override var shouldUsePrivateOverride: Bool { return true }
    override var tableViewStyle: UITableView.Style { return .libraryPanel }

    private lazy var nativeMenuHelper = RecentlyClosedTabsNativeMenuHelper(
        libraryPanelDelegate: libraryPanelDelegate,
        recentlyClosedTabsDelegate: recentlyClosedTabsDelegate
    )

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.accessibilityIdentifier = "Recently Closed Tabs List"
        tableView.dragDelegate = self
        self.recentlyClosedTabs = profile.recentlyClosedTabs.tabs
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = super.tableView(tableView, cellForRowAt: indexPath)
        guard let twoLineCell = cell as? TwoLineImageOverlayCell else {
            return cell
        }
        let tab = recentlyClosedTabs[indexPath.row]
        let displayURL = tab.url.displayURL ?? tab.url
        twoLineCell.descriptionLabel.isHidden = false
        twoLineCell.titleLabel.text = tab.title
        twoLineCell.titleLabel.isHidden = tab.title?.isEmpty ?? true ? true : false
        twoLineCell.descriptionLabel.text = displayURL.absoluteDisplayString
        twoLineCell.leftImageView.layer.borderWidth = RecentlyClosedPanelUX.IconBorderWidth
        twoLineCell.leftImageView.setFavicon(FaviconImageViewModel(siteURLString: displayURL.absoluteString))
        let theme = currentTheme()
        twoLineCell.applyTheme(theme: theme)
        twoLineCell.applyGroupedBackground(theme: theme, in: tableView)
        return twoLineCell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let url = recentlyClosedTabs[indexPath.row].url
        recentlyClosedTabsDelegate?.openRecentlyClosedSiteInNewTab(url, isPrivate: false)

        let visitType = VisitType.typed    // Means History, too.
        self.libraryPanelDelegate?.libraryPanel(didSelectURL: url, visitType: visitType)
    }

    override func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return 0
    }

    // Functions that deal with showing header rows.
    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.recentlyClosedTabs.count
    }

    func tableView(
        _ tableView: UITableView,
        previewForHighlightingContextMenuWithConfiguration configuration: UIContextMenuConfiguration
    ) -> UITargetedPreview? {
        guard let indexPath = configuration.identifier as? IndexPath else { return nil }
        return targetedPreview(for: indexPath)
    }

    func tableView(
        _ tableView: UITableView,
        previewForDismissingContextMenuWithConfiguration configuration: UIContextMenuConfiguration
    ) -> UITargetedPreview? {
        guard let indexPath = configuration.identifier as? IndexPath else { return nil }
        return targetedPreview(for: indexPath)
    }

    private func targetedPreview(for indexPath: IndexPath) -> UITargetedPreview? {
        guard let cell = tableView.cellForRow(at: indexPath) else { return nil }

        let parameters = UIPreviewParameters()
        parameters.shadowPath = UIBezierPath()
        return UITargetedPreview(view: cell, parameters: parameters)
    }

    func tableView(_ tableView: UITableView,
                   contextMenuConfigurationForRowAt indexPath: IndexPath,
                   point: CGPoint) -> UIContextMenuConfiguration? {
        guard let site = getSiteDetails(for: indexPath),
              let menu = nativeMenuHelper.menu(for: site)
        else { return nil }

        return UIContextMenuConfiguration(identifier: indexPath as NSCopying, previewProvider: nil) { _ in menu }
    }

    override func tableView(
        _ tableView: UITableView,
        itemsForBeginning session: UIDragSession,
        at indexPath: IndexPath
    ) -> [UIDragItem] {
        guard let site = getSiteDetails(for: indexPath),
              let url = URL(string: site.url),
              let itemProvider = NSItemProvider(contentsOf: url)
        else { return [] }

        TelemetryWrapper.recordEvent(category: .action, method: .drag, object: .url, value: .homePanel)

        let dragItem = UIDragItem(itemProvider: itemProvider)
        dragItem.localObject = site
        return [dragItem]
    }

    // MARK: - Library Toolbar actions
    func handleBackButton() {
        // no implementation needed
    }

    func handleDoneButton() {
        // no implementation needed
    }
}

extension RecentlyClosedTabsPanelSiteTableViewController {
    func getSiteDetails(for indexPath: IndexPath) -> Site? {
        let closedTab = recentlyClosedTabs[indexPath.row]
        let site: Site
        if let title = closedTab.title {
            site = Site.createBasicSite(url: String(describing: closedTab.url), title: title)
        } else {
            site = Site.createBasicSite(url: String(describing: closedTab.url), title: "")
        }
        return site
    }
}
