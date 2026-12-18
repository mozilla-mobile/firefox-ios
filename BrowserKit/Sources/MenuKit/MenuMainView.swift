// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

public final class MenuMainView: UIView, ThemeApplicable {
    private enum UX {
        static let headerTopMargin: CGFloat = 24
        static let headerTopMarginWithButton: CGFloat = 8
    }

    public var closeButtonCallback: (() -> Void)?
    public var onCalculatedHeight: ((CGFloat) -> Void)?
    public var bannerButtonCallback: (() -> Void)?
    public var closeBannerButtonCallback: (() -> Void)?

    // MARK: - UI Elements
    private var tableView: MenuTableView = .build()

    public var headerBanner: HeaderBanner = .build()

    public var siteProtectionHeader: MenuSiteProtectionsHeader = .build()

    private var viewConstraints: [NSLayoutConstraint] = []

    // MARK: - Properties
    // If FF is the default browser
    private var isBrowserDefault = false
    // If banner was already shown
    private var bannerShown = false
    // If banner is currently visible
    private var isBannerVisible = false

    private var isPhoneLandscape = false
    private var menuData: [MenuSection] = []

    // MARK: - UI Setup
    override public init(frame: CGRect) {
        super.init(frame: frame)
        let traits: [UITrait] = [UITraitPreferredContentSizeCategory.self]
        registerForTraitChanges(traits) { (self: Self, previousTraitCollection: UITraitCollection) in
            self.handleTraitChange(previousTraitCollection: previousTraitCollection)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override public func layoutSubviews() {
        super.layoutSubviews()
        updateMenuHeight(for: menuData)
    }

    func handleTraitChange(previousTraitCollection: UITraitCollection) {
        // The horizontal tabs are laid out differently at accessibility text sizes,
        // so the menu is reloaded and resized when the text size changes.
        guard previousTraitCollection.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory
        else { return }
        tableView.reloadTableView(with: menuData, isBannerVisible: isBannerVisible)
        setNeedsLayout()
        layoutIfNeeded()
    }

    private func setupView(with data: [MenuSection], isHeaderBanner: Bool = true) {
        self.removeConstraints(viewConstraints)
        viewConstraints.removeAll()
        self.addSubview(tableView)
        if let section = data.first(where: { $0.isHomepage }), section.isHomepage {
            self.siteProtectionHeader.removeFromSuperview()
            if isHeaderBanner, !isBrowserDefault, !bannerShown {
                isBannerVisible = true
                self.addSubview(headerBanner)
                viewConstraints.append(contentsOf: [
                    headerBanner.topAnchor.constraint(equalTo: self.topAnchor, constant: UX.headerTopMargin),
                    headerBanner.leadingAnchor.constraint(equalTo: self.leadingAnchor),
                    headerBanner.trailingAnchor.constraint(equalTo: self.trailingAnchor),

                    tableView.topAnchor.constraint(equalTo: headerBanner.bottomAnchor,
                                                   constant: UX.headerTopMarginWithButton),
                    tableView.bottomAnchor.constraint(equalTo: self.bottomAnchor),
                    tableView.leadingAnchor.constraint(equalTo: self.leadingAnchor),
                    tableView.trailingAnchor.constraint(equalTo: self.trailingAnchor)
                ])
            } else {
                isBannerVisible = false
                headerBanner.removeFromSuperview()
                viewConstraints.append(contentsOf: [
                    tableView.topAnchor.constraint(equalTo: self.topAnchor,
                                                   constant: UX.headerTopMarginWithButton),
                    tableView.bottomAnchor.constraint(equalTo: self.bottomAnchor),
                    tableView.leadingAnchor.constraint(equalTo: self.leadingAnchor),
                    tableView.trailingAnchor.constraint(equalTo: self.trailingAnchor)
                ])
            }
        } else if !data.isEmpty {
            isBannerVisible = false
            headerBanner.removeFromSuperview()
            self.addSubview(siteProtectionHeader)
            viewConstraints.append(contentsOf: [
                siteProtectionHeader.topAnchor.constraint(equalTo: self.topAnchor, constant: UX.headerTopMargin),
                siteProtectionHeader.leadingAnchor.constraint(equalTo: self.leadingAnchor),
                siteProtectionHeader.trailingAnchor.constraint(equalTo: self.trailingAnchor),

                tableView.topAnchor.constraint(equalTo: siteProtectionHeader.bottomAnchor,
                                               constant: UX.headerTopMarginWithButton),
                tableView.bottomAnchor.constraint(equalTo: self.bottomAnchor),
                tableView.leadingAnchor.constraint(equalTo: self.leadingAnchor),
                tableView.trailingAnchor.constraint(equalTo: self.trailingAnchor)
            ])
        }
        NSLayoutConstraint.activate(viewConstraints)
    }

    public func setupAccessibilityIdentifiers(menuA11yId: String,
                                              menuA11yLabel: String,
                                              closeButtonA11yLabel: String,
                                              closeButtonA11yIdentifier: String,
                                              siteProtectionHeaderIdentifier: String,
                                              headerBannerCloseButtonA11yIdentifier: String,
                                              headerBannerCloseButtonA11yLabel: String) {
        tableView.setupAccessibilityIdentifiers(menuA11yId: menuA11yId, menuA11yLabel: menuA11yLabel)
        headerBanner.setupAccessibility(closeButtonA11yLabel: headerBannerCloseButtonA11yLabel,
                                        closeButtonA11yId: headerBannerCloseButtonA11yIdentifier)
        siteProtectionHeader.setupAccessibility(closeButtonA11yLabel: closeButtonA11yLabel,
                                                closeButtonA11yId: closeButtonA11yIdentifier)
        siteProtectionHeader.accessibilityIdentifier = siteProtectionHeaderIdentifier
    }

    public func setupDetails(
        title: String,
        subtitle: String,
        image: UIImage?,
        isBrowserDefault: Bool,
        bannerShown: Bool
    ) {
        headerBanner.setupDetails(title: title, subtitle: subtitle, image: image)
        self.isBrowserDefault = isBrowserDefault
        self.bannerShown = bannerShown
    }

    public func updateDefaultBrowserStatus(to newStatus: Bool) {
        isBrowserDefault = newStatus
    }

    public func setupMenuMenuOrientation(isPhoneLandscape: Bool) {
        self.isPhoneLandscape = isPhoneLandscape
    }

    public func announceAccessibility(expandedHint: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            UIAccessibility.post(notification: .announcement, argument: expandedHint)

            // The index is an index into the section options, so it has to be resolved against the
            // table rows. Indexing `visibleCells` with it traps whenever fewer cells fit on screen.
            guard let self,
               let section = menuData.first,
               let optionalElementIndex = section.options.firstIndex(where: { $0.isOptional }),
               let firstCell = tableView.tableView.cellForRow(at: IndexPath(row: optionalElementIndex, section: 0))
            else { return }

            UIAccessibility.post(notification: .layoutChanged, argument: firstCell)
        }
    }

    // MARK: - Interface
    public func reloadDataView(with data: [MenuSection]) {
        setupView(with: data)
        tableView.reloadTableView(with: data, isBannerVisible: isBannerVisible)
        handleBannerCallback(with: data)
        menuData = data
    }

    private func updateMenuHeight(for data: [MenuSection]) {
        guard !data.isEmpty else { return }
        let expandedSection = data.first(where: { $0.isExpanded ?? false })
        let isExpanded = expandedSection?.isExpanded ?? false

        // To avoid a glitch when expand the menu, we should not handle this action under DispatchQueue.main.async
        if isExpanded {
            let height = tableView.tableViewContentSize + UX.headerTopMargin
            onCalculatedHeight?(height + siteProtectionHeader.frame.height)
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if let section = data.first(where: { $0.isHomepage }), section.isHomepage {
                    let tableViewHeight = tableView.tableViewContentSize
                    let height = isBannerVisible ? tableViewHeight + UX.headerTopMargin : tableViewHeight
                    self.setHeightForHomepageMenu(height: height)
                } else {
                    onCalculatedHeight?(tableView.tableViewContentSize +
                                        UX.headerTopMargin +
                                        siteProtectionHeader.frame.height)
                }
            }
        }
    }

    private func setHeightForHomepageMenu(height: CGFloat) {
        let headerBannerHeight = headerBanner.frame.height
        let calculatedHeight = isBannerVisible ? height + headerBannerHeight : height
        self.onCalculatedHeight?(calculatedHeight)
    }

    private func handleBannerCallback(with data: [MenuSection]) {
        headerBanner.closeButtonCallback = { [weak self] in
            self?.setupView(with: data, isHeaderBanner: false)
            self?.bannerShown = true
            self?.isBannerVisible = false
            self?.tableView.reloadTableView(with: self?.menuData ?? [], isBannerVisible: self?.isBannerVisible ?? false)
            self?.updateMenuHeight(for: self?.menuData ?? [])
            self?.closeBannerButtonCallback?()
        }
        headerBanner.bannerButtonCallback = { [weak self] in
            self?.bannerButtonTapped()
        }
    }

    // MARK: - Callbacks
    @objc
    private func bannerButtonTapped() {
        bannerButtonCallback?()
    }

    // MARK: - ThemeApplicable
    public func applyTheme(theme: Theme) {
        backgroundColor = .clear
        tableView.applyTheme(theme: theme)
        tableView.reloadTableView(with: menuData, isBannerVisible: isBannerVisible)
        siteProtectionHeader.applyTheme(theme: theme)
        headerBanner.applyTheme(theme: theme)
    }
}
