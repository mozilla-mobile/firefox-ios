// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import UIKit
import Shared
import SiteImageView

protocol TabCellDelegate: AnyObject {
    @MainActor
    func tabCellDidClose(for tabUUID: TabUUID)
}

final class TabCell: UICollectionViewCell,
                     ThemeApplicable,
                     ReusableCell {
    enum UX {
        static let borderWidth: CGFloat = 3.0
        static let cornerRadius: CGFloat = 16
        static let subviewDefaultPadding: CGFloat = 6.0
        static let faviconYOffset: CGFloat = 10.0
        static let faviconSize: CGFloat = 20
        static let closeButtonSize: CGFloat = 32
        static let textBoxHeight: CGFloat = 44
        static let closeButtonTrailing: CGFloat = 4
        static let closeButtonEdgeInset = NSDirectionalEdgeInsets(top: 12,
                                                                  leading: 12,
                                                                  bottom: 12,
                                                                  trailing: 12)
    }
    // MARK: - Properties

    private(set) var tabModel: TabModel?

    var isSelectedTab: Bool { return tabModel?.isSelected ?? false }
    var animator: SwipeAnimator?
    weak var delegate: TabCellDelegate?
    private lazy var closeAccessibilityAction = UIAccessibilityCustomAction(
        name: .TabsTray.TabTrayCloseAccessibilityCustomAction,
        target: animator,
        selector: #selector(SwipeAnimator.closeWithoutGesture)
    )

    private lazy var smallFaviconView: FaviconImageView = .build()
    private lazy var favicon: FaviconImageView = .build()
    private lazy var headerView = UIVisualEffectView(effect: UIBlurEffect(style: .dark))

    // MARK: - UI

    private lazy var backgroundHolder: UIView = .build { view in
        view.layer.cornerRadius = UX.cornerRadius
        view.clipsToBounds = true
    }

    private lazy var faviconBG: UIView = .build { view in
        view.layer.cornerRadius = HomepageUX.generalCornerRadius
        view.layer.borderWidth = HomepageUX.generalBorderWidth
        view.layer.shadowOffset = HomepageUX.shadowOffset
        view.layer.shadowRadius = HomepageUX.shadowRadius
        view.isHidden = true
    }

    private lazy var screenshotView: TabCellCustomImage = .build()

    private lazy var titleText: UILabel = .build { label in
        label.numberOfLines = 1
        label.font = FXFontStyles.Bold.caption1.scaledFont()
        label.adjustsFontForContentSizeCategory = true
        label.isAccessibilityElement = false
    }

    private lazy var closeButton: UIButton = .build { button in
        button.setImage(UIImage.templateImageNamed(StandardImageIdentifiers.Large.cross), for: [])
        button.imageView?.contentMode = .scaleAspectFit
        button.contentMode = .center
        var configuration = UIButton.Configuration.plain()
        configuration.contentInsets = UX.closeButtonEdgeInset
        button.configuration = configuration
    }

    private var borderGradientColors: [CGColor]?
    private var selectedGroupColor: UIColor?
    private var selectedGroupGradient: Gradient?
    private var hidesSelectedBorder = false
    /// Created the first time the tray selects tabs, which only happens with Tab Groups.
    private var selectionIndicator: TabSelectionIndicatorView?
    private var selectionRingColor: UIColor?

    // MARK: - Initializer

    override init(frame: CGRect) {
        super.init(frame: frame)
        animator = SwipeAnimator(animatingView: self)
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)

        contentView.addSubview(backgroundHolder)

        faviconBG.addSubview(smallFaviconView)
        backgroundHolder.addSubviews(screenshotView, faviconBG, headerView)

        accessibilityCustomActions = [closeAccessibilityAction]

        headerView.translatesAutoresizingMaskIntoConstraints = false
        headerView.contentView.addSubview(closeButton)
        headerView.contentView.addSubview(titleText)
        headerView.contentView.addSubview(favicon)

        setupConstraints()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not yet supported") }

    // MARK: - Configuration
    func configure(
        with tabModel: TabModel,
        theme: Theme?,
        delegate: TabCellDelegate,
        a11yId: String,
        newTabTitle: String?,
        selectedGroupColor: UIColor? = nil,
        selectedGroupGradient: Gradient? = nil
    ) {
        self.tabModel = tabModel
        self.delegate = delegate
        self.selectedGroupColor = selectedGroupColor
        self.selectedGroupGradient = selectedGroupGradient

        if let swipeAnimatorDelegate = delegate as? SwipeAnimatorDelegate {
            animator?.delegate = swipeAnimatorDelegate
        }

        animator?.animateBackToCenter()

        titleText.text = newTabTitle ?? tabModel.tabTitle
        accessibilityLabel = getA11yTitleLabel(tabModel: tabModel, newTabTitle: newTabTitle)

        if let firefoxFavicon = UIImage(named: ImageIdentifiers.firefoxFavicon) {
            favicon.manuallySetImage(firefoxFavicon)
        }

        isAccessibilityElement = true
        accessibilityHint = hidesSelectedBorder ? nil : .TabsTray.TabTraySwipeToCloseAccessibilityHint
        accessibilityCustomActions = hidesSelectedBorder ? nil : [closeAccessibilityAction]
        accessibilityIdentifier = a11yId

        if !tabModel.isFxHomeTab, let tabURL = tabModel.url?.absoluteString {
            favicon.setFavicon(FaviconImageViewModel(siteURLString: tabURL))
        }

        updateUIForSelectedState(tabModel.isSelected,
                                 isPrivate: tabModel.isPrivate,
                                 theme: theme)

        configureScreenshot(tabModel: tabModel)

        if let theme {
            applyTheme(theme: theme)
        }
    }

    // MARK: - Actions

    @objc
    func close() {
        guard let tabModel = tabModel else { return }
        delegate?.tabCellDidClose(for: tabModel.tabUUID)
    }

    // MARK: - ThemeApplicable

    func applyTheme(theme: Theme) {
        headerView.effect = UIBlurEffect(style: theme.type.tabTitleBlurStyle())
        backgroundHolder.backgroundColor = theme.colors.layer1
        closeButton.tintColor = theme.colors.indicatorActive
        titleText.textColor = theme.colors.textPrimary
        screenshotView.backgroundColor = theme.colors.layer1
        favicon.tintColor = theme.colors.textPrimary
        smallFaviconView.tintColor = theme.colors.textPrimary

        let isPrivate = tabModel?.isPrivate ?? false
        updateBorder(theme: theme, isSelected: isSelectedTab, isPrivate: isPrivate)
    }

    private func updateBorder(theme: Theme, isSelected: Bool, isPrivate: Bool) {
        borderGradientColors = nil
        if let selectionRingColor {
            layer.borderWidth = UX.borderWidth
            layer.borderColor = selectionRingColor.cgColor
            return
        }
        let showsSelectedBorder = isSelected && !hidesSelectedBorder
        layer.borderWidth = showsSelectedBorder ? UX.borderWidth : 0

        guard showsSelectedBorder else {
            layer.borderColor = UIColor.clear.cgColor
            return
        }

        if let selectedGroupGradient {
            borderGradientColors = selectedGroupGradient.cgColors
            setNeedsLayout()
        } else if let selectedGroupColor {
            layer.borderColor = selectedGroupColor.cgColor
        } else if theme.isNova {
            borderGradientColors = theme.colors.gradientAccent.cgColors
            setNeedsLayout()
        } else {
            layer.borderColor = (isPrivate ? theme.colors.borderAccentPrivate : theme.colors.borderAccent).cgColor
        }
    }

    // MARK: - Configuration

    private func configureScreenshot(tabModel: TabModel) {
        if let url = tabModel.url,
           isInternal(url: url),
           tabModel.hasHomeScreenshot {
            // Regular screenshot for home or internal url when tab has home screenshot
            let defaultImage = UIImage(named: StandardImageIdentifiers.Large.globe)?
                .withRenderingMode(.alwaysTemplate)
            smallFaviconView.manuallySetImage(defaultImage ?? UIImage())
            screenshotView.image = tabModel.screenshot
        } else if let url = tabModel.url,
                  !isInternal(url: url),
                  tabModel.hasHomeScreenshot {
            // Favicon or letter image when home screenshot is present for a regular (non-internal) url
            let defaultImage = UIImage(
                named: StandardImageIdentifiers.Large.globe
            )?.withRenderingMode(.alwaysTemplate)
            smallFaviconView.manuallySetImage(defaultImage ?? UIImage())
            faviconBG.isHidden = false
            screenshotView.image = nil
        } else if let tabScreenshot = tabModel.screenshot {
            // Use Tab screenshot when available
            screenshotView.image = tabScreenshot
        } else if tabModel.hasScreenshotOnDisk {
            // A screenshot exists on disk and is being loaded asynchronously. Keep the cell blank
            // until it arrives to avoid a brief favicon-to-screenshot flash after tab restoration.
            screenshotView.image = nil
        } else {
            // Favicon or letter image when tab screenshot isn't available
            faviconBG.isHidden = false
            screenshotView.image = nil

            if let tabURL = tabModel.url?.absoluteString {
                smallFaviconView.setFavicon(FaviconImageViewModel(siteURLString: tabURL))
            }
        }
    }

    private func isInternal(url: URL) -> Bool {
        return url.absoluteString.starts(with: "internal")
    }

    private func updateUIForSelectedState(_ selected: Bool,
                                          isPrivate: Bool,
                                          theme: Theme?) {
        guard let theme = theme else { return }
        if selected {
            layoutMargins = UIEdgeInsets(top: UX.borderWidth,
                                         left: UX.borderWidth,
                                         bottom: UX.borderWidth,
                                         right: UX.borderWidth)
            layer.cornerRadius = UX.cornerRadius
        } else {
            layoutMargins = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
            layer.cornerRadius = UX.cornerRadius
        }
        updateBorder(theme: theme, isSelected: selected, isPrivate: isPrivate)
    }

    func setSelectedGroupColor(_ color: UIColor?, gradient: Gradient? = nil, theme: Theme?) {
        selectedGroupColor = color
        selectedGroupGradient = gradient
        guard let theme else { return }
        updateBorder(theme: theme, isSelected: isSelectedTab, isPrivate: tabModel?.isPrivate ?? false)
    }

    func setTabSelectionMode(_ isSelectingTabs: Bool,
                             isSelected: Bool = false,
                             style: TabSelectionStyle? = nil,
                             theme: Theme?) {
        let wasSelectingTabs = selectionIndicator?.isHidden == false
        if isSelectingTabs, selectionIndicator == nil {
            let indicator = TabSelectionIndicatorView()
            indicator.pin(to: self)
            selectionIndicator = indicator
        }
        selectionRingColor = isSelectingTabs && isSelected ? style?.ringColor : nil
        selectionIndicator?.isHidden = !isSelectingTabs
        if let style { selectionIndicator?.configure(isSelected: isSelected, style: style) }
        if isSelectingTabs || wasSelectingTabs {
            self.isSelected = isSelectingTabs && isSelected
            if self.isSelected {
                accessibilityTraits.insert(.selected)
            } else {
                accessibilityTraits.remove(.selected)
            }
        }
        hidesSelectedBorder = isSelectingTabs
        accessibilityHint = isSelectingTabs ? nil : .TabsTray.TabTraySwipeToCloseAccessibilityHint
        accessibilityCustomActions = isSelectingTabs ? nil : [closeAccessibilityAction]
        closeButton.isHidden = isSelectingTabs
        guard let theme else { return }
        updateBorder(theme: theme, isSelected: isSelectedTab, isPrivate: tabModel?.isPrivate ?? false)
    }

    // MARK: - UICollectionViewCell

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let borderGradientColors, bounds.width > 0, bounds.height > 0 else { return }
        let image = TabGroupColorPalette.borderGradientImage(size: bounds.size, colors: borderGradientColors)
        layer.borderColor = UIColor(patternImage: image).cgColor
    }

    override func prepareForReuse() {
        // Reset any close animations.
        super.prepareForReuse()
        tabModel = nil
        accessibilityLabel = nil
        screenshotView.image = nil
        backgroundHolder.transform = .identity
        backgroundHolder.alpha = 1
        faviconBG.isHidden = true
        borderGradientColors = nil
        selectedGroupColor = nil
        selectedGroupGradient = nil
        hidesSelectedBorder = false
        selectionRingColor = nil
        selectionIndicator?.isHidden = true
        layer.borderColor = UIColor.clear.cgColor
        layer.borderWidth = 0
        layer.shadowOffset = .zero
        layer.shadowPath = nil
        layer.shadowOpacity = 0
        isHidden = false
    }

    // MARK: - Auto Layout

    private func setupConstraints() {
        NSLayoutConstraint.activate([
            backgroundHolder.topAnchor.constraint(equalTo: contentView.topAnchor),
            backgroundHolder.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            backgroundHolder.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            backgroundHolder.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            headerView.topAnchor.constraint(equalTo: backgroundHolder.topAnchor),
            headerView.leadingAnchor.constraint(equalTo: backgroundHolder.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: backgroundHolder.trailingAnchor),
            headerView.heightAnchor.constraint(equalToConstant: UX.textBoxHeight),

            // Parts of the header view
            favicon.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: UX.subviewDefaultPadding),
            favicon.topAnchor.constraint(
                equalTo: headerView.topAnchor,
                constant: (UX.textBoxHeight - UX.faviconSize) / 2.0
            ),
            favicon.heightAnchor.constraint(equalToConstant: UX.faviconSize),
            favicon.widthAnchor.constraint(equalToConstant: UX.faviconSize),

            closeButton.heightAnchor.constraint(equalToConstant: UX.closeButtonSize),
            closeButton.widthAnchor.constraint(equalToConstant: UX.closeButtonSize),
            closeButton.centerYAnchor.constraint(equalTo: headerView.contentView.centerYAnchor),
            closeButton.trailingAnchor.constraint(equalTo: headerView.trailingAnchor,
                                                  constant: -UX.closeButtonTrailing),

            titleText.leadingAnchor.constraint(equalTo: favicon.trailingAnchor,
                                               constant: UX.subviewDefaultPadding),
            titleText.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor,
                                                constant: UX.subviewDefaultPadding),
            titleText.topAnchor.constraint(equalTo: headerView.contentView.topAnchor),
            titleText.bottomAnchor.constraint(equalTo: headerView.contentView.bottomAnchor),

            // Screenshot either shown or favicon takes its place as fallback
            screenshotView.topAnchor.constraint(equalTo: headerView.contentView.bottomAnchor),
            screenshotView.leadingAnchor.constraint(equalTo: backgroundHolder.leadingAnchor),
            screenshotView.trailingAnchor.constraint(equalTo: backgroundHolder.trailingAnchor),
            screenshotView.bottomAnchor.constraint(equalTo: backgroundHolder.bottomAnchor),

            faviconBG.centerYAnchor.constraint(equalTo: backgroundHolder.centerYAnchor, constant: UX.faviconYOffset),
            faviconBG.centerXAnchor.constraint(equalTo: backgroundHolder.centerXAnchor),
            faviconBG.heightAnchor.constraint(equalToConstant: HomepageUX.imageBackgroundSize.height),
            faviconBG.widthAnchor.constraint(equalToConstant: HomepageUX.imageBackgroundSize.width),

            smallFaviconView.heightAnchor.constraint(equalToConstant: HomepageUX.topSiteIconSize.height),
            smallFaviconView.widthAnchor.constraint(equalToConstant: HomepageUX.topSiteIconSize.width),
            smallFaviconView.centerYAnchor.constraint(equalTo: faviconBG.centerYAnchor),
            smallFaviconView.centerXAnchor.constraint(equalTo: faviconBG.centerXAnchor),
        ])
    }

    // MARK: - Accessibility

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        var right: Bool
        switch direction {
        case .left:
            right = false
        case .right:
            right = true
        default:
            return false
        }
        animator?.close(right: right)
        return true
    }

    private func getA11yTitleLabel(tabModel: TabModel, newTabTitle: String?) -> String? {
        let baseName = newTabTitle ?? tabModel.tabTitle

        if isSelectedTab, !baseName.isEmpty {
            return baseName + ". " + String.TabsTray.TabTrayCurrentlySelectedTabAccessibilityLabel
        } else if isSelectedTab {
            return String.TabsTray.TabTrayCurrentlySelectedTabAccessibilityLabel
        } else {
            return baseName
        }
    }
}

/// Colors of a tab card's selection ring and checkmark while the tray is selecting tabs.
struct TabSelectionStyle {
    let ringColor: UIColor
    let fillColor: UIColor
    let checkmarkColor: UIColor
    let shadowColor: UIColor
}

/// The checkmark circle in the corner of a tab card while the tray is selecting tabs.
final class TabSelectionIndicatorView: UIView {
    private enum UX {
        static let size: CGFloat = 24
        static let inset: CGFloat = 8
        static let borderWidth: CGFloat = 1.5
        static let shadowRadius: CGFloat = 2
        static let checkmarkSize: CGFloat = 16
    }

    private let checkmark = UIImageView(image: UIImage.templateImageNamed(StandardImageIdentifiers.Large.checkmark))

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityIdentifier = AccessibilityIdentifiers.TabGroups.Selection.indicator
        layer.cornerRadius = UX.size / 2
        layer.borderWidth = UX.borderWidth
        layer.borderColor = UIColor.white.cgColor
        layer.shadowRadius = UX.shadowRadius
        layer.shadowOffset = .zero
        layer.shadowOpacity = 1
        checkmark.translatesAutoresizingMaskIntoConstraints = false
        checkmark.contentMode = .scaleAspectFit
        checkmark.tintColor = .white
        checkmark.accessibilityIdentifier = AccessibilityIdentifiers.TabGroups.Selection.checkmark
        addSubview(checkmark)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: UX.size),
            heightAnchor.constraint(equalToConstant: UX.size),
            checkmark.widthAnchor.constraint(equalToConstant: UX.checkmarkSize),
            checkmark.heightAnchor.constraint(equalToConstant: UX.checkmarkSize),
            checkmark.centerXAnchor.constraint(equalTo: centerXAnchor),
            checkmark.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Adds the indicator to the top trailing corner of `cell`.
    func pin(to cell: UIView) {
        cell.addSubview(self)
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: cell.topAnchor, constant: UX.inset),
            trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -UX.inset)
        ])
    }

    func configure(isSelected: Bool, style: TabSelectionStyle) {
        backgroundColor = isSelected ? style.fillColor : .clear
        layer.shadowColor = style.shadowColor.cgColor
        checkmark.tintColor = style.checkmarkColor
        checkmark.isHidden = !isSelected
    }
}
