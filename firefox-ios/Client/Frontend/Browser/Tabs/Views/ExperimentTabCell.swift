// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import UIKit
import Shared
import SiteImageView

/// Tab cell used in the tab tray under the .tabTrayUIExperiments Nimbus experiment
final class ExperimentTabCell: UICollectionViewCell, ThemeApplicable, ReusableCell {
    enum UX {
        static let selectedBorderWidth: CGFloat = 3.0
        static let unselectedBorderWidth: CGFloat = 1
        static let zeroBorderWidth: CGFloat = 0
        static let cornerRadius: CGFloat = 16
        static let subviewDefaultPadding: CGFloat = 6.0
        static let fallbackFaviconSize = CGSize(width: 24, height: 24)
        static let closeButtonSize: CGFloat = 24
        static let closeButtonHitTarget: CGFloat = 44
        static let textBoxHeight: CGFloat = 32
        static let closeButtonTop: CGFloat = 6
        static let closeButtonTrailing: CGFloat = 8
        static let closeButtonOverlaySpacing: CGFloat = 6
        static let tabViewFooterSpacing: CGFloat = 4
        static let shadowRadius: CGFloat = 4
        static let shadowOffset = CGSize(width: 0, height: 2)
        static let shadowOpacity: Float = 1
        static let borderLayerName = "externalBorder"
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

    private lazy var smallFaviconView: FaviconImageView = .build { view in
        view.isHidden = true
    }

    // MARK: - UI
    lazy var backgroundHolder: UIView = .build { view in
        view.layer.cornerRadius = UX.cornerRadius
        view.layer.borderWidth = UX.unselectedBorderWidth
        view.clipsToBounds = false
    }

    private lazy var screenshotView: TabCellCustomImage = .build { view in
        view.layer.cornerRadius = UX.cornerRadius
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
    }

    /// Syncs the screenshot between the tab preview and the tab cell when opening the tab tray
    func syncScreenshotForAnimation(_ image: UIImage?) {
        guard let image, screenshotView.image != nil else { return }
        screenshotView.image = image
    }

    /// Invisible button without corner radius to ensure the button has the required hitbox size
    private lazy var closeButton: UIButton = .build { button in
        button.accessibilityIdentifier = AccessibilityIdentifiers.TabTray.closeButton
    }

    /// Contains the blur background for the X icon
    private lazy var closeButtonBlurView: UIView = .build { view in
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
    }

    /// Contains the cross image for the close button
    private lazy var closeButtonImageOverlay: UIImageView = .build { imageView in
        imageView.image = UIImage(named: StandardImageIdentifiers.Medium.cross)?.withRenderingMode(.alwaysTemplate)
    }

    private var borderLayer = CAShapeLayer()
    private var selectedGroupColor: UIColor?
    private var selectedGroupGradient: Gradient?
    private var borderGradientColors: [CGColor]?
    private var hidesSelectedBorder = false
    /// Created the first time the tray selects tabs, which only happens with Tab Groups.
    private var selectionIndicator: TabSelectionIndicatorView?
    private var selectionRingColor: UIColor?
    private var externalBorderFrame: CGRect { externalBorderFrame(in: backgroundHolder.bounds) }

    override func layoutSubviews() {
        super.layoutSubviews()
        smallFaviconView.layer.cornerRadius = UX.fallbackFaviconSize.height / 2

        backgroundHolder.layoutIfNeeded()
        contentView.layer.shadowPath = UIBezierPath(
            roundedRect: self.backgroundHolder.bounds,
            cornerRadius: self.backgroundHolder.layer.cornerRadius
        ).cgPath

        closeButtonBlurView.addBlurEffectWithClearBackgroundAndClipping(using: .systemUltraThinMaterialDark)
        closeButtonBlurView.layer.cornerRadius = closeButtonBlurView.frame.height / 2

        // Handles initial draw and non-rotation layout changes (e.g. multitasking resize).
        guard isSelectedTab, !hidesSelectedBorder, externalBorderFrame != borderLayer.frame else { return }
        redrawExternalBorder()
    }

    private func handleTraitChange(previousTraitCollection: UITraitCollection) {
        // Defers redraw via Task so the border updates after the rotation animation completes.
        guard isSelectedTab, !hidesSelectedBorder,
              previousTraitCollection.horizontalSizeClass != traitCollection.horizontalSizeClass
              || previousTraitCollection.verticalSizeClass != traitCollection.verticalSizeClass
        else { return }

        Task {
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.redrawExternalBorder()
            }
        }
    }

    // MARK: - Initializer

    override init(frame: CGRect) {
        super.init(frame: frame)
        let traits: [UITrait] = [UITraitHorizontalSizeClass.self, UITraitVerticalSizeClass.self]
        registerForTraitChanges(traits) { (self: Self, previousTraitCollection: UITraitCollection) in
            self.handleTraitChange(previousTraitCollection: previousTraitCollection)
        }
        animator = SwipeAnimator(animatingView: self)
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)

        layer.cornerRadius = UX.cornerRadius
        contentView.addSubview(backgroundHolder)

        backgroundHolder.addSubviews(screenshotView,
                                     smallFaviconView,
                                     closeButton,
                                     closeButtonBlurView,
                                     closeButtonImageOverlay)

        accessibilityCustomActions = [closeAccessibilityAction]

        setupConstraints()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not yet supported") }

    // MARK: - Configuration

    func configure(
        with tabModel: TabModel,
        theme: Theme?,
        delegate: TabCellDelegate,
        a11yId: String,
        newTabTitle: String?
    ) {
        self.tabModel = tabModel
        self.delegate = delegate

        if let swipeAnimatorDelegate = delegate as? SwipeAnimatorDelegate {
            animator?.delegate = swipeAnimatorDelegate
        }

        animator?.animateBackToCenter()

        accessibilityLabel = getA11yTitleLabel(tabModel: tabModel, newTabTitle: newTabTitle)
        isAccessibilityElement = true
        accessibilityHint = .TabsTray.TabTraySwipeToCloseAccessibilityHint
        accessibilityIdentifier = a11yId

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
        backgroundHolder.backgroundColor = theme.colors.layer1
        closeButtonImageOverlay.tintColor = theme.isNova ? theme.colors.iconOnColor : theme.colors.textOnDark
        screenshotView.backgroundColor = theme.colors.layer1
        smallFaviconView.tintColor = theme.colors.textPrimary
        setupShadow(theme: theme)

        if UIAccessibility.isReduceTransparencyEnabled {
            closeButtonBlurView.backgroundColor = theme.colors.iconSecondary
        } else {
            closeButtonBlurView.backgroundColor = .clear
            closeButtonBlurView.addBlurEffectWithClearBackgroundAndClipping(using: .systemUltraThinMaterialDark)
        }

        guard let tabModel else { return }
        updateUIForSelectedState(tabModel.isSelected,
                                 isPrivate: tabModel.isPrivate,
                                 theme: theme)
    }

    func setupShadow(theme: Theme) {
        contentView.layer.shadowRadius = UX.shadowRadius
        contentView.layer.shadowOffset = UX.shadowOffset
        contentView.layer.shadowColor = theme.colors.shadowDefault.cgColor
        contentView.layer.shadowOpacity = UX.shadowOpacity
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
            smallFaviconView.isHidden = false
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
            smallFaviconView.isHidden = false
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
            setSelectedState(isPrivate: isPrivate, theme: theme)
        } else {
            setUnselectedState(theme: theme)
        }
    }

    private func addExternalBorder(to view: UIView, color: UIColor, width: CGFloat) {
        borderLayer = CAShapeLayer()
        borderLayer.lineWidth = width
        let frame = externalBorderFrame(in: view.bounds)

        borderLayer.path = UIBezierPath(
            roundedRect: externalBorderRect(in: view.bounds, layerFrame: frame),
            cornerRadius: UX.cornerRadius
        ).cgPath

        borderLayer.fillColor = UIColor.clear.cgColor
        borderLayer.strokeColor = color.cgColor
        borderLayer.frame = frame
        borderLayer.name = UX.borderLayerName
        borderLayer.needsDisplayOnBoundsChange = true

        view.clipsToBounds = false

        removeExternalBorder(from: view)

        view.layer.addSublayer(borderLayer)
    }

    private func redrawExternalBorder() {
        let frame = externalBorderFrame

        borderLayer.path = UIBezierPath(
            roundedRect: externalBorderRect(in: backgroundHolder.bounds, layerFrame: frame),
            cornerRadius: UX.cornerRadius
        ).cgPath

        borderLayer.frame = frame
        if let borderGradientColors, backgroundHolder.bounds.width > 0, backgroundHolder.bounds.height > 0 {
            let image = TabGroupColorPalette.borderGradientImage(size: frame.size, colors: borderGradientColors)
            borderLayer.strokeColor = UIColor(patternImage: image).cgColor
        }
    }

    /// The border layer covers the whole stroke, which sits partly outside the tab, so a gradient
    /// pattern drawn at the layer's size never tiles into the border.
    private func externalBorderFrame(in bounds: CGRect) -> CGRect {
        let width = borderLayer.lineWidth
        let outset = width / 3 + width / 2
        return bounds.insetBy(dx: -outset, dy: -outset)
    }

    private func externalBorderRect(in bounds: CGRect, layerFrame: CGRect) -> CGRect {
        let width = borderLayer.lineWidth
        return bounds.insetBy(dx: -width / 3, dy: -width / 3).offsetBy(dx: -layerFrame.minX, dy: -layerFrame.minY)
    }

    private func removeExternalBorder(from view: UIView) {
        view.layer.sublayers?.removeAll(where: { $0.name == UX.borderLayerName })
    }

    func setSelectedState(isPrivate: Bool, theme: Theme) {
        defer { applySelectionRing() }
        borderGradientColors = nil
        guard !hidesSelectedBorder else {
            setUnselectedState(theme: theme)
            return
        }
        // We are using a non-CALayer borderWidth for unselected cells for reduced graphics processing
        // we zero that value here when we are in the selected state to assign the CAShapeLayer
        backgroundHolder.layer.borderWidth = UX.zeroBorderWidth

        if let selectedGroupGradient {
            borderGradientColors = selectedGroupGradient.cgColors
        } else if let selectedGroupColor {
            addExternalBorder(to: backgroundHolder, color: selectedGroupColor, width: UX.selectedBorderWidth)
            return
        } else if theme.isNova {
            borderGradientColors = theme.colors.gradientAccent.cgColors
        }

        if borderGradientColors != nil {
            addExternalBorder(to: backgroundHolder, color: .clear, width: UX.selectedBorderWidth)
            redrawExternalBorder()
            return
        }
        let borderColor = isPrivate ? theme.colors.borderAccentPrivate : theme.colors.borderAccent
        addExternalBorder(to: backgroundHolder, color: borderColor, width: UX.selectedBorderWidth)
    }

    func setUnselectedState(theme: Theme) {
        borderGradientColors = nil
        removeExternalBorder(from: backgroundHolder)
        backgroundHolder.layer.borderColor = theme.colors.borderPrimary.cgColor
        backgroundHolder.layer.borderWidth = UX.unselectedBorderWidth
        applySelectionRing()
    }

    private func applySelectionRing() {
        guard let selectionRingColor else { return }
        backgroundHolder.layer.borderColor = selectionRingColor.cgColor
        backgroundHolder.layer.borderWidth = UX.selectedBorderWidth
    }

    func setSelectedGroupColor(_ color: UIColor?, gradient: Gradient? = nil, theme: Theme?) {
        selectedGroupColor = color
        selectedGroupGradient = gradient
        guard isSelectedTab, let theme else { return }
        setSelectedState(isPrivate: tabModel?.isPrivate ?? false, theme: theme)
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
        closeButtonBlurView.isHidden = isSelectingTabs
        closeButtonImageOverlay.isHidden = isSelectingTabs
        guard let theme else { return }
        updateUIForSelectedState(isSelectedTab, isPrivate: tabModel?.isPrivate ?? false, theme: theme)
    }

    // MARK: - UICollectionViewCell

    override func prepareForReuse() {
        // Reset any close animations.
        super.prepareForReuse()
        tabModel = nil
        selectedGroupColor = nil
        selectedGroupGradient = nil
        borderGradientColors = nil
        hidesSelectedBorder = false
        accessibilityLabel = nil
        screenshotView.image = nil
        smallFaviconView.isHidden = true
        removeExternalBorder(from: backgroundHolder)
        selectionRingColor = nil
        selectionIndicator?.isHidden = true
        accessibilityTraits.remove(.selected)
        layer.shadowOffset = .zero
        layer.shadowPath = nil
        layer.shadowOpacity = 0
        isHidden = false
        closeButton.removeVisualEffectView()
    }

    // MARK: - Auto Layout

    private func setupConstraints() {
        NSLayoutConstraint.activate([
            backgroundHolder.topAnchor.constraint(equalTo: contentView.topAnchor),
            backgroundHolder.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            backgroundHolder.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            backgroundHolder.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            closeButton.heightAnchor.constraint(equalToConstant: UX.closeButtonHitTarget),
            closeButton.widthAnchor.constraint(equalToConstant: UX.closeButtonHitTarget),
            closeButton.centerXAnchor.constraint(equalTo: closeButtonBlurView.centerXAnchor),
            closeButton.centerYAnchor.constraint(equalTo: closeButtonBlurView.centerYAnchor),

            closeButtonBlurView.heightAnchor.constraint(equalToConstant: UX.closeButtonSize),
            closeButtonBlurView.widthAnchor.constraint(equalToConstant: UX.closeButtonSize),
            closeButtonBlurView.topAnchor.constraint(equalTo: backgroundHolder.topAnchor,
                                                     constant: UX.closeButtonTop),
            closeButtonBlurView.trailingAnchor.constraint(equalTo: backgroundHolder.trailingAnchor,
                                                          constant: -UX.closeButtonTrailing),

            // Screenshot either shown or favicon takes its place as fallback
            screenshotView.topAnchor.constraint(equalTo: backgroundHolder.topAnchor),
            screenshotView.leadingAnchor.constraint(equalTo: backgroundHolder.leadingAnchor),
            screenshotView.trailingAnchor.constraint(equalTo: backgroundHolder.trailingAnchor),
            screenshotView.bottomAnchor.constraint(equalTo: backgroundHolder.bottomAnchor),

            smallFaviconView.heightAnchor.constraint(equalToConstant: UX.fallbackFaviconSize.height),
            smallFaviconView.widthAnchor.constraint(equalToConstant: UX.fallbackFaviconSize.width),
            smallFaviconView.centerYAnchor.constraint(equalTo: backgroundHolder.centerYAnchor),
            smallFaviconView.centerXAnchor.constraint(equalTo: backgroundHolder.centerXAnchor),

            closeButtonImageOverlay.centerXAnchor.constraint(equalTo: closeButtonBlurView.centerXAnchor),
            closeButtonImageOverlay.centerYAnchor.constraint(equalTo: closeButtonBlurView.centerYAnchor),
            closeButtonImageOverlay.widthAnchor.constraint(equalTo: closeButtonBlurView.widthAnchor,
                                                           constant: -UX.closeButtonOverlaySpacing),
            closeButtonImageOverlay.heightAnchor.constraint(equalTo: closeButtonBlurView.heightAnchor,
                                                            constant: -UX.closeButtonOverlaySpacing)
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
