// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

public enum ToolbarButtonGesture: Sendable {
    case tap
    case longPress
}

class ToolbarButton: UIButton,
                     ThemeApplicable,
                     UIGestureRecognizerDelegate,
                     Notifiable {
    private enum UX {
        static let verticalInset: CGFloat = 10
        static let horizontalInset: CGFloat = 10
        static let horizontalTextInset: CGFloat = 5
        static let badgeIconSize = CGSize(width: 20, height: 20)
        static let bottomLeadingBadgeSize: CGFloat = 18
        static let bottomLeadingBadgeInset: CGFloat = 5
        static let bottomLeadingBadgeAngle: CGFloat = 2 * .pi / 180
        static let bottomLeadingBadgeShadowOffset = CGSize(width: 2, height: 2)
        static let bottomLeadingBadgeShadowRadius: CGFloat = 2.25
        static let bottomBadgeIconSize = CGSize(width: 10, height: 10)
        static let defaultMinimumPressDuration: TimeInterval = 0.5
        static let minimumPressDurationWithLargeContentViewer: TimeInterval = 1.5
    }

    private var foregroundColorNormal: UIColor = .clear
    private var foregroundColorHighlighted: UIColor = .clear
    private var foregroundColorDisabled: UIColor = .clear
    private var foregroundTitleColorNormal: UIColor = .clear
    private var foregroundTitleColorHighlighted: UIColor = .clear
    private var backgroundColorNormal: UIColor = .clear

    private var badgeImageView: UIImageView?
    private var maskImageView: UIImageView?
    private var bottomBadgeImageView: UIImageView?
    private var bottomLeadingBadgeImageView: UIImageView?

    private var longPressRecognizer: UILongPressGestureRecognizer?
    private var onLongPress: ((UIButton) -> Void)?
    private var notificationCenter: NotificationProtocol?
    private var largeContentViewerInteraction: UILargeContentViewerInteraction?

    private var isTextButton = false
    private var hasCustomColor = false
    private var hasHighlightedColor = true
    // Used to determine whether we want to generate a new image
    // based on change in icon name
    private var lastIconName: String?
    // Cache the current element to avoid unnecessary reconfiguration.
    private var currentElement: ToolbarElement?

    override required init(frame: CGRect) {
        super.init(frame: frame)

        configuration = UIButton.Configuration.plain()
        configuration?.contentInsets = NSDirectionalEdgeInsets(top: UX.verticalInset,
                                                               leading: UX.horizontalInset,
                                                               bottom: UX.verticalInset,
                                                               trailing: UX.horizontalInset)
        titleLabel?.adjustsFontForContentSizeCategory = true
    }

    open func configure(
        element: ToolbarElement,
        notificationCenter: NotificationProtocol = NotificationCenter.default) {
        guard var config = configuration else { return }

        // Skip reconfiguration if the element hasn't changed.
        if let currentElement, currentElement == element { return }
        currentElement = element

        removeLongPressGestureRecognizer()
        configureLongPressGestureRecognizerIfNeeded(for: element, notificationCenter: notificationCenter)
        configureCustomA11yActionIfNeeded(for: element)
        isSelected = element.isSelected
        isTextButton = element.title != nil
        hasCustomColor = element.hasCustomColor
        hasHighlightedColor = element.hasHighlightedColor

        self.notificationCenter = notificationCenter

        // TODO: FXIOS-13949 - To investigate if there's a better way to show loading spinner
        if let isLoading = element.loadingConfig?.isLoading, isLoading {
            makeLoadingButton()
        } else {
            hideLoadingIcon()
        }
        let image = imageConfiguredForRTL(for: element)
        let action = UIAction(title: element.title ?? element.a11yLabel,
                              image: image,
                              handler: { [weak self] _ in
            guard let self else { return }
            element.onSelected?(self)
            UIAccessibility.post(notification: .announcement, argument: element.a11yLabel)
        })

        config.image = image
        config.title = element.title
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = FXFontStyles.Regular.callout.scaledFont()
            return outgoing
        }

        if config.title != nil {
            config.contentInsets = NSDirectionalEdgeInsets(top: UX.verticalInset,
                                                           leading: UX.horizontalTextInset,
                                                           bottom: UX.verticalInset,
                                                           trailing: UX.horizontalTextInset)
        }

        isEnabled = element.isEnabled
        isAccessibilityElement = true
        accessibilityIdentifier = element.a11yId
        accessibilityLabel = element.a11yLabel
        accessibilityHint = element.a11yHint

        // Remove all existing actions before adding the new one. This ensures that we do
        // not accumulate multiple actions for the same event, which can cause the action to
        // be called multiple times when the button is tapped. A button uses either
        // .touchUpInside (regular buttons) or .menuActionTriggered (menu buttons), so we
        // clear both to guarantee that only the new action remains.
        removeTarget(nil, action: nil, for: .touchUpInside)
        removeTarget(nil, action: nil, for: .menuActionTriggered)
        configureMenuIfNeeded(for: element)
        if element.menuElements.isEmpty {
            addAction(action, for: .touchUpInside)
        } else {
            addAction(action, for: .menuActionTriggered)
        }

        showsLargeContentViewer = true
        largeContentTitle = element.a11yLabel
        largeContentImage = image

        configuration = config
        removeBadgeAndMaskFromSuperview()

        if let buttonBadgeImage = element.bottomBadgeImage {
            addBottomBadgeImage(buttonBadgeImage)
        } else if let badgeName = element.badgeImageName {
            addBadgeIcon(imageName: badgeName)
            if let maskImageName = element.maskImageName {
                addMaskIcon(maskImageName: maskImageName)
            } else {
                maskImageView?.removeFromSuperview()
                maskImageView = nil
            }
        }

        if let image = element.bottomLeadingBadgeImage {
            addBottomLeadingBadge(image, hasShadow: element.bottomLeadingBadgeShadowColor != nil)
        }
        layoutIfNeeded()
    }

    public required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let badge = bottomLeadingBadgeImageView {
            badge.layer.shadowPath = UIBezierPath(ovalIn: badge.bounds).cgPath
        }
    }

    override public func updateConfiguration() {
        guard var updatedConfiguration = configuration else { return }

        switch state {
        case .highlighted:
            updatedConfiguration.baseForegroundColor = isTextButton ?
                                                        foregroundTitleColorHighlighted :
                                                        foregroundColorHighlighted
            bottomBadgeImageView?.tintColor = isTextButton ? foregroundTitleColorHighlighted : foregroundColorHighlighted
        case .disabled:
            updatedConfiguration.baseForegroundColor = foregroundColorDisabled
            bottomBadgeImageView?.tintColor = foregroundColorDisabled
        default:
            let iconButtonColor = isSelected ? foregroundColorHighlighted : foregroundColorNormal
            let textButtonColor = isSelected ? foregroundTitleColorHighlighted : foregroundTitleColorNormal
            bottomBadgeImageView?.tintColor = isTextButton ? textButtonColor : iconButtonColor
            updatedConfiguration.baseForegroundColor = isTextButton ? textButtonColor : iconButtonColor
        }

        updatedConfiguration.background.backgroundColor = backgroundColorNormal
        configuration = updatedConfiguration
    }

    private func addBottomBadgeImage(_ image: UIImage) {
        // check for the image in the configuration otherwise imageView is not part of the button's view hierarchy.
        guard configuration?.image != nil else { return }
        let badgeImageView = UIImageView(image: image)
        bottomBadgeImageView = badgeImageView
        badgeImageView.translatesAutoresizingMaskIntoConstraints = false

        imageView?.addSubview(badgeImageView)
        NSLayoutConstraint.activate([
            badgeImageView.leadingAnchor.constraint(equalTo: centerXAnchor),
            badgeImageView.topAnchor.constraint(equalTo: centerYAnchor),
            badgeImageView.widthAnchor.constraint(equalToConstant: UX.bottomBadgeIconSize.width),
            badgeImageView.heightAnchor.constraint(equalToConstant: UX.bottomBadgeIconSize.height)
        ])
    }

    private func addBottomLeadingBadge(_ image: UIImage, hasShadow: Bool) {
        let badge = UIImageView(image: image)
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.contentMode = .scaleAspectFit
        badge.isAccessibilityElement = false
        badge.clipsToBounds = false
        badge.transform = CGAffineTransform(rotationAngle: UX.bottomLeadingBadgeAngle)
        badge.layer.shadowOffset = UX.bottomLeadingBadgeShadowOffset
        badge.layer.shadowRadius = UX.bottomLeadingBadgeShadowRadius
        badge.layer.shadowOpacity = hasShadow ? 0.5 : 0
        addSubview(badge)
        bottomLeadingBadgeImageView = badge
        NSLayoutConstraint.activate([
            badge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UX.bottomLeadingBadgeInset),
            badge.bottomAnchor.constraint(equalTo: bottomAnchor),
            badge.widthAnchor.constraint(equalToConstant: UX.bottomLeadingBadgeSize),
            badge.heightAnchor.constraint(equalToConstant: UX.bottomLeadingBadgeSize)
        ])
    }

    private func addBadgeIcon(imageName: String) {
        badgeImageView = .build(nil) { UIImageView(image: UIImage(named: imageName)) }
        guard let badgeImageView else { return }

        badgeContainerView().addSubview(badgeImageView)
        applyBadgeConstraints(to: badgeImageView)
    }

    private func addMaskIcon(maskImageName: String) {
        maskImageView = .build(nil) { UIImageView(image: UIImage(named: maskImageName)) }
        guard let maskImageView, let badgeImageView else { return }

        badgeContainerView().addSubview(maskImageView)
        maskImageView.addSubview(badgeImageView)
        applyBadgeConstraints(to: maskImageView)
    }

    private func applyBadgeConstraints(to imageView: UIImageView) {
        let positionConstraints: [NSLayoutConstraint] = configuration?.image != nil ? [
            imageView.leadingAnchor.constraint(equalTo: centerXAnchor),
            imageView.bottomAnchor.constraint(equalTo: centerYAnchor)
        ] : [
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ]
        NSLayoutConstraint.activate(positionConstraints + [
            imageView.widthAnchor.constraint(equalToConstant: UX.badgeIconSize.width),
            imageView.heightAnchor.constraint(equalToConstant: UX.badgeIconSize.height)
        ])
    }

    private func configureLongPressGestureRecognizerIfNeeded(for element: ToolbarElement,
                                                             notificationCenter: NotificationProtocol) {
        guard case let .action(action) = element.longPressBehavior else { return }
        onLongPress = action
        let longPressRecognizer = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleLongPress)
        )
        longPressRecognizer.delegate = self
        addGestureRecognizer(longPressRecognizer)
        self.longPressRecognizer = longPressRecognizer
        setMinimumPressDuration()

        let largeContentViewerInteraction = UILargeContentViewerInteraction()
        self.largeContentViewerInteraction = largeContentViewerInteraction
        addInteraction(largeContentViewerInteraction)

        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: [UILargeContentViewerInteraction.enabledStatusDidChangeNotification]
        )
    }

    private func configureCustomA11yActionIfNeeded(for element: ToolbarElement) {
        guard let a11yCustomActionName = element.a11yCustomActionName,
              let a11yCustomAction = element.a11yCustomAction else { return }
        let a11yAction = UIAccessibilityCustomAction(name: a11yCustomActionName) { _ in
            a11yCustomAction()
            return true
        }
        accessibilityCustomActions = [a11yAction]
    }

    private func configureMenuIfNeeded(for element: ToolbarElement) {
        // 1. Long press menu action handling
        if case .menu = element.longPressBehavior {
            menu = nil
            showsMenuAsPrimaryAction = false
            isContextMenuInteractionEnabled = true
            return
        }

        guard !element.menuElements.isEmpty else {
            showsMenuAsPrimaryAction = false
            menu = nil
            isContextMenuInteractionEnabled = false
            return
        }

        // 2. Primary action menu handling
        let actions: [UIMenuElement] = element.menuElements.map { menuElement in
            let action = UIAction(
                title: menuElement.title,
                image: menuElement.imageName.flatMap {
                    UIImage(named: $0)?.withRenderingMode(.alwaysTemplate)
                },
                handler: { [weak self] _ in
                    guard let self else { return }
                    menuElement.onSelected?(self)
                }
            )
            action.accessibilityIdentifier = menuElement.a11yIdentifier
            return action
        }

        menu = UIMenu(children: actions)
        showsMenuAsPrimaryAction = true
    }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard case let .menu(provider) = currentElement?.longPressBehavior else {
            return super.contextMenuInteraction(interaction, configurationForMenuAtLocation: location)
        }
        guard let menu = provider(), !menu.children.isEmpty else { return nil }
        let configuration = UIContextMenuConfiguration(actionProvider: { _ in
            return menu
        })
        if #available(iOS 16.0, *) {
            configuration.preferredMenuElementOrder = .fixed
        }
        return configuration
    }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        willDisplayMenuFor configuration: UIContextMenuConfiguration,
        animator: (any UIContextMenuInteractionAnimating)?
    ) {
        super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
        guard case .menu = currentElement?.longPressBehavior else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }

    private func imageConfiguredForRTL(for element: ToolbarElement) -> UIImage? {
        // Avoid creating a new image if existing image exists and the icon name is the same
        if element.iconName == lastIconName, let existingImage = configuration?.image {
            return existingImage
        }

        guard let iconName = element.iconName,
              let baseImage = UIImage(named: iconName) else {
            return nil
        }
        let image = element.templateModeForImage
            ? baseImage.withRenderingMode(.alwaysTemplate)
            : baseImage

        lastIconName = element.iconName

        return element.isFlippedForRTL ? image.imageFlippedForRightToLeftLayoutDirection() : image
    }

    // MARK: - Helpers
    private func badgeContainerView() -> UIView {
        return configuration?.image != nil ? (imageView ?? self) : self
    }

    private func removeBadgeAndMaskFromSuperview() {
        bottomBadgeImageView?.removeFromSuperview()
        bottomLeadingBadgeImageView?.removeFromSuperview()
        badgeImageView?.removeFromSuperview()
        maskImageView?.removeFromSuperview()
        badgeImageView = nil
        bottomBadgeImageView = nil
        bottomLeadingBadgeImageView = nil
        maskImageView = nil
    }

    // MARK: - Loading Icon for Translation Button
    // TODO: FXIOS-13949 - To investigate if there's a better way to show loading spinner
    private var spinner: UIActivityIndicatorView?

    private func makeLoadingButton(style: UIActivityIndicatorView.Style = .medium) {
        let isNewSpinner = spinner == nil
        if spinner == nil {
            let loadingView = UIActivityIndicatorView(style: style)
            loadingView.translatesAutoresizingMaskIntoConstraints = false
            loadingView.isAccessibilityElement = false
            addSubview(loadingView)
            NSLayoutConstraint.activate([
                loadingView.centerXAnchor.constraint(equalTo: centerXAnchor),
                loadingView.centerYAnchor.constraint(equalTo: centerYAnchor)
            ])
            spinner = loadingView
        }
        spinner?.startAnimating()
        if isNewSpinner && UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .layoutChanged, argument: self)
        }
    }

    private func hideLoadingIcon() {
        let hadSpinner = spinner != nil
        spinner?.stopAnimating()
        spinner?.removeFromSuperview()
        spinner = nil
        if hadSpinner && UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .layoutChanged, argument: self)
        }
    }

    private func removeLongPressGestureRecognizer() {
        guard let recognizer = longPressRecognizer, let interaction = largeContentViewerInteraction else { return }
        removeGestureRecognizer(recognizer)
        longPressRecognizer = nil

        removeInteraction(interaction)
        largeContentViewerInteraction = nil
    }

    private func setMinimumPressDuration() {
        // The default long press duration is 0.5. Here we extend it if
        // UILargeContentViewInteraction is enabled to allow the large content
        // viewer time to display the content
        var minimumPressDuration: TimeInterval = UX.defaultMinimumPressDuration
        if UILargeContentViewerInteraction.isEnabled {
            minimumPressDuration = UX.minimumPressDurationWithLargeContentViewer
        }
        longPressRecognizer?.minimumPressDuration = minimumPressDuration
    }

    // MARK: - Selectors
    @objc
    private func handleLongPress(_ gestureRecognizer: UILongPressGestureRecognizer) {
        if gestureRecognizer.state == .began {
            let generator = UIImpactFeedbackGenerator(style: .heavy)
            generator.impactOccurred()

            // Cancel showing the large content viewer
            largeContentViewerInteraction?.gestureRecognizerForExclusionRelationship.state = .cancelled

            onLongPress?(self)
        }
    }

    // MARK: Notifiable
    func handleNotifications(_ notification: Notification) {
        guard notification.name == UILargeContentViewerInteraction.enabledStatusDidChangeNotification else { return }

        ensureMainThread {
            self.setMinimumPressDuration()
        }
    }

    // MARK: - ThemeApplicable
    public func applyTheme(theme: Theme) {
        let colors = theme.colors
        foregroundColorNormal = hasCustomColor ? colors.iconSecondary : colors.iconPrimary
        foregroundColorHighlighted = hasHighlightedColor ? colors.actionPrimary : foregroundColorNormal
        foregroundColorDisabled = colors.iconDisabled
        backgroundColorNormal = .clear

        foregroundTitleColorNormal = colors.textAccent
        foregroundTitleColorHighlighted = colors.actionPrimaryHover

        badgeImageView?.layer.borderColor = colors.layer1.cgColor
        badgeImageView?.backgroundColor = maskImageView == nil ? colors.layer1 : .clear
        badgeImageView?.tintColor = maskImageView == nil ?
                                    .clear : (theme.isNova ? colors.iconPrivate : colors.actionInformation)
        maskImageView?.tintColor = colors.layer1
        applyBottomLeadingBadgeTheme(theme)
        setNeedsUpdateConfiguration()
    }

    /// Resolves the bottom leading badge's shadow color for the theme's light or dark style.
    func applyBottomLeadingBadgeTheme(_ theme: Theme) {
        let traits = UITraitCollection(userInterfaceStyle: theme.type.getInterfaceStyle())
        bottomLeadingBadgeImageView?.layer.shadowColor = currentElement?.bottomLeadingBadgeShadowColor?
            .resolvedColor(with: traits).cgColor
    }

    // MARK: - UIGestureRecognizerDelegate
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            let recognizerRelationship = largeContentViewerInteraction?.gestureRecognizerForExclusionRelationship
            return gestureRecognizer == longPressRecognizer && otherGestureRecognizer == recognizerRelationship
    }
}
