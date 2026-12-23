// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit
import Common
import SiteImageView
import ComponentLibrary

public struct MenuSiteBadgeData {
    public let title: String
    public let image: String
    public let shouldUseRenderMode: Bool
    public let iconTintColor: UIColor?

    public init(title: String, image: String, shouldUseRenderMode: Bool, iconTintColor: UIColor? = nil) {
        self.title = title
        self.image = image
        self.shouldUseRenderMode = shouldUseRenderMode
        self.iconTintColor = iconTintColor
    }
}

public final class MenuSiteProtectionsHeader: UIView, ThemeApplicable {
    private enum UX {
        static let closeButtonSize: CGFloat = 30
        static let novaCloseButtonSize: CGFloat = 44
        static let contentLabelsSpacing: CGFloat = 1
        static let horizontalContentMargin: CGFloat = 16
        static let favIconSize: CGFloat = 40
        static let badgesTopMargin: CGFloat = 16
        static let badgesSpacing: CGFloat = 8
    }

    public var closeButtonCallback: (() -> Void)?
    public var siteProtectionsButtonCallback: (() -> Void)?
    public var adBlockerButtonCallback: (() -> Void)?
    public var vpnButtonCallback: (() -> Void)?
    public var mainMenuHelper: MainMenuInterface = MainMenuHelper()

    private var trailingContentConstraints: [NSLayoutConstraint] = []

    public func setCloseButtonHidden(_ hidden: Bool) {
        guard closeButton.isHidden != hidden else { return }
        closeButton.isHidden = hidden
        NSLayoutConstraint.deactivate(trailingContentConstraints)
        if hidden {
            trailingContentConstraints = [
                contentLabels.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor,
                                                        constant: -UX.horizontalContentMargin)
            ]
        } else {
            trailingContentConstraints = [
                contentLabels.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor,
                                                        constant: -UX.horizontalContentMargin)
            ]
        }
        NSLayoutConstraint.activate(trailingContentConstraints)
    }

    private var theme: Theme?

    private var contentLabels: UIStackView = .build { stack in
        stack.distribution = .fillProportionally
        stack.axis = .vertical
        stack.spacing = UX.contentLabelsSpacing
        stack.isAccessibilityElement = true
    }

    private var favicon: FaviconImageView = .build { favicon in
        favicon.manuallySetImage(
            UIImage(named: StandardImageIdentifiers.Large.globe)?.withRenderingMode(.alwaysTemplate) ?? UIImage())
    }

    private let titleLabel: UILabel = .build { label in
        label.font = FXFontStyles.Bold.callout.scaledFont()
        label.adjustsFontForContentSizeCategory = true
        label.isAccessibilityElement = false
    }

    private let subtitleLabel: UILabel = .build { label in
        label.font = FXFontStyles.Regular.footnote.scaledFont()
        label.adjustsFontForContentSizeCategory = true
        label.isAccessibilityElement = false
    }

    private lazy var closeButton: CloseButton = .build { button in
        button.addTarget(self, action: #selector(self.closeButtonTapped), for: .touchUpInside)
        let imageName = StandardImageIdentifiers.Medium.cross
        button.setImage(UIImage(named: imageName)?.withRenderingMode(.alwaysTemplate) ?? UIImage(), for: .normal)
    }

    private lazy var badgesScrollView: UIScrollView = .build { scrollView in
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
    }

    // Keeps badges within the visible width when stacked vertically for accessibility sizes
    private lazy var badgesMaxWidthConstraint = badgesStack.widthAnchor.constraint(
        lessThanOrEqualTo: badgesScrollView.frameLayoutGuide.widthAnchor,
        constant: -2 * UX.horizontalContentMargin
    )

    private var needsInitialBadgesOffset = true

    private lazy var badgesStack: UIStackView = .build { stack in
        stack.axis = .horizontal
        stack.alignment = .center
        stack.distribution = .fill
        stack.spacing = UX.badgesSpacing
    }

    private lazy var siteProtectionsBadge: MenuSiteBadge = {
        let badge = MenuSiteBadge(mainMenuHelper: mainMenuHelper)
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.tapHandler = { [weak self] in self?.siteProtectionsButtonCallback?() }
        return badge
    }()

    private lazy var adBlockerBadge: MenuSiteBadge = {
        let badge = MenuSiteBadge(mainMenuHelper: mainMenuHelper)
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.tapHandler = { [weak self] in self?.adBlockerButtonCallback?() }
        return badge
    }()

    private lazy var vpnBadge: MenuSiteBadge = {
        let badge = MenuSiteBadge(mainMenuHelper: mainMenuHelper)
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.tapHandler = { [weak self] in self?.vpnButtonCallback?() }
        return badge
    }()

    init() {
        super.init(frame: .zero)
        let traits: [UITrait] = [UITraitPreferredContentSizeCategory.self]
        registerForTraitChanges(traits) { (self: Self, previousTraitCollection: UITraitCollection) in
            self.handleTraitChange(previousTraitCollection: previousTraitCollection)
        }
        setupViews()
        updateBadgesAxis()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func handleTraitChange(previousTraitCollection: UITraitCollection) {
        if previousTraitCollection.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            updateBadgesAxis()
        }
    }

    private func updateBadgesAxis() {
        let isLarge = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        badgesStack.axis = isLarge ? .vertical : .horizontal
        badgesStack.alignment = isLarge ? .leading : .center
        badgesMaxWidthConstraint.isActive = isLarge
        needsInitialBadgesOffset = true
        setNeedsLayout()
    }

    override public func layoutSubviews() {
        super.layoutSubviews()
        guard needsInitialBadgesOffset else { return }
        badgesScrollView.layoutIfNeeded()
        guard badgesScrollView.contentSize.width > 0 else { return }
        needsInitialBadgesOffset = false
        scrollBadgesToLeadingEdge()
    }

    // UIScrollView doesn't mirror for RTL, so start from the trailing end of the content
    private func scrollBadgesToLeadingEdge() {
        let isRTL = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let maxOffsetX = max(0, badgesScrollView.contentSize.width - badgesScrollView.bounds.width)
        badgesScrollView.contentOffset = CGPoint(x: isRTL ? maxOffsetX : 0, y: 0)
    }

    private func setupViews() {
        contentLabels.addArrangedSubview(titleLabel)
        contentLabels.addArrangedSubview(subtitleLabel)
        addSubviews(contentLabels, favicon, closeButton, badgesScrollView)
        badgesScrollView.addSubview(badgesStack)
        badgesStack.addArrangedSubview(siteProtectionsBadge)

        let badgesTopFromFavicon = badgesScrollView.topAnchor.constraint(
            greaterThanOrEqualTo: favicon.bottomAnchor,
            constant: UX.badgesTopMargin
        )

        let badgesTopFromLabels = badgesScrollView.topAnchor.constraint(
            equalTo: contentLabels.bottomAnchor,
            constant: UX.badgesTopMargin
        )
        badgesTopFromLabels.priority = .defaultHigh
        trailingContentConstraints = [
            contentLabels.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor,
                                                    constant: -UX.horizontalContentMargin)
        ]
        NSLayoutConstraint.activate(trailingContentConstraints)
        NSLayoutConstraint.activate([
            contentLabels.topAnchor.constraint(equalTo: self.topAnchor),
            favicon.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor,
                                             constant: UX.horizontalContentMargin),
            favicon.topAnchor.constraint(equalTo: self.topAnchor),
            favicon.trailingAnchor.constraint(equalTo: contentLabels.leadingAnchor, constant: -UX.horizontalContentMargin),
            favicon.widthAnchor.constraint(equalToConstant: UX.favIconSize),
            favicon.heightAnchor.constraint(equalToConstant: UX.favIconSize),

            closeButton.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor,
                                                  constant: -UX.horizontalContentMargin),
            closeButton.topAnchor.constraint(equalTo: self.topAnchor),

            badgesTopFromLabels,
            badgesTopFromFavicon,
            badgesScrollView.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            badgesScrollView.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
            badgesScrollView.bottomAnchor.constraint(equalTo: self.bottomAnchor),
            badgesScrollView.frameLayoutGuide.heightAnchor.constraint(
                equalTo: badgesScrollView.contentLayoutGuide.heightAnchor
            ),

            badgesStack.topAnchor.constraint(equalTo: badgesScrollView.contentLayoutGuide.topAnchor),
            badgesStack.leadingAnchor.constraint(equalTo: badgesScrollView.contentLayoutGuide.leadingAnchor,
                                                 constant: UX.horizontalContentMargin),
            badgesStack.trailingAnchor.constraint(equalTo: badgesScrollView.contentLayoutGuide.trailingAnchor,
                                                  constant: -UX.horizontalContentMargin),
            badgesStack.bottomAnchor.constraint(equalTo: badgesScrollView.contentLayoutGuide.bottomAnchor)
        ])

        closeButton.layer.cornerRadius = 0.5 * UX.closeButtonSize
    }

    public func setupDetails(
        title: String?,
        subtitle: String?,
        image: String?,
        state: String,
        stateImage: String,
        shouldUseRenderMode: Bool,
        stateIconTintColor: UIColor? = nil,
        stateTextColor: UIColor? = nil,
        stateChevronTintColor: UIColor? = nil,
        adBlocker: MenuSiteBadgeData? = nil,
        vpn: MenuSiteBadgeData? = nil
    ) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
        siteProtectionsBadge.configure(text: state,
                                       iconName: stateImage,
                                       useTemplate: shouldUseRenderMode,
                                       iconTintColor: stateIconTintColor,
                                       textColor: stateTextColor,
                                       chevronTintColor: stateChevronTintColor)
        if let adBlocker {
            if adBlockerBadge.superview == nil {
                badgesStack.addArrangedSubview(adBlockerBadge)
                needsInitialBadgesOffset = true
            }
            adBlockerBadge.configure(text: adBlocker.title,
                                     iconName: adBlocker.image,
                                     useTemplate: adBlocker.shouldUseRenderMode,
                                     iconTintColor: adBlocker.iconTintColor)
        } else if adBlockerBadge.superview != nil {
            adBlockerBadge.removeFromSuperview()
            needsInitialBadgesOffset = true
        }
        if let vpn {
            if vpnBadge.superview == nil {
                badgesStack.addArrangedSubview(vpnBadge)
                needsInitialBadgesOffset = true
            }
            vpnBadge.configure(text: vpn.title,
                               iconName: vpn.image,
                               useTemplate: vpn.shouldUseRenderMode,
                               iconTintColor: vpn.iconTintColor)
        } else if vpnBadge.superview != nil {
            vpnBadge.removeFromSuperview()
            needsInitialBadgesOffset = true
        }
        if needsInitialBadgesOffset { setNeedsLayout() }
        let image = FaviconImageViewModel(siteURLString: image,
                                          faviconCornerRadius: UX.favIconSize / 2)
        favicon.setFavicon(image)
    }

    public func setupAccessibility(closeButtonA11yLabel: String,
                                   closeButtonA11yId: String) {
        let closeButtonViewModel = CloseButtonViewModel(a11yLabel: closeButtonA11yLabel,
                                                        a11yIdentifier: closeButtonA11yId)
        closeButton.configure(viewModel: closeButtonViewModel)
        contentLabels.accessibilityLabel = "\(titleLabel.text ?? "") \(subtitleLabel.text ?? "")"
    }

    @objc
    func closeButtonTapped() {
        closeButtonCallback?()
    }

    public func applyTheme(theme: Theme) {
        self.theme = theme
        titleLabel.textColor = theme.colors.textPrimary
        subtitleLabel.textColor = theme.colors.textSecondary
        closeButton.tintColor = theme.isNova ? theme.colors.iconPrimary : theme.colors.iconSecondary
        if theme.isNova {
            let size = UX.novaCloseButtonSize
            closeButton.updateButtonSize(CGSize(width: size, height: size))
            closeButton.layer.cornerRadius = 0.5 * size
        }
        if #available(iOS 26.0, *), theme.isNova {
            closeButton.applyProminentClearGlassConfiguration(backgroundColor: theme.colors.layer2,
                                                              foregroundColor: theme.colors.iconPrimary)
        } else {
            let closeBackground = theme.isNova ? theme.colors.layer2 : theme.colors.actionCloseButton
            closeButton.backgroundColor = closeBackground.withAlphaComponent(mainMenuHelper.backgroundAlpha())
        }
        siteProtectionsBadge.applyTheme(theme: theme)
        adBlockerBadge.applyTheme(theme: theme)
        vpnBadge.applyTheme(theme: theme)
    }
}
