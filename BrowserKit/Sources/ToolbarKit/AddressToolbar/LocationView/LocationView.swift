// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit
import Common

final class LocationView: UIView,
                          LocationTextFieldDelegate,
                          ThemeApplicable,
                          AccessibilityActionsSource,
                          MenuHelperURLBarInterface {
    // MARK: - Properties
    private enum UX {
        static let horizontalSpace: CGFloat = 8
        static let gradientViewWidth: CGFloat = 40
        static let safeOffset: CGFloat = 40
        static let lockIconImageViewSize = CGSize(width: 40, height: 24)
        static let searchIconImageViewSize = CGSize(width: 20, height: 16)
        static let shieldImageViewSize = CGSize(width: 24, height: 24)
        static let iconContainerNoLockLeadingSpace: CGFloat = 16
        static let iconAnimationTime: CGFloat = 0.1
        static let iconAnimationDelay: CGFloat = 0.03
        static let bottomAddressBarYoffset: CGFloat = -16
        static let bottomAddressBarYoffsetForHomeButton: CGFloat = -28
        static let topAddressBarYoffset: CGFloat = 26
        static let smallScale: CGFloat = 0.7
        static let identityResetAnimationDuration: TimeInterval = 0.2
        static let effectViewCornerRadius: CGFloat = 24
        static let effectViewLeadingPadding: CGFloat = -12
        static let effectViewTrailingPadding: CGFloat = 18
    }

    private var urlAbsolutePath: String?
    private var searchTerm: String?
    private var shouldDisplaySearchTerm = false
    private var onTapLockIcon: (@MainActor (UIButton) -> Void)?
    private weak var delegate: LocationViewDelegate?
    private var theme: any Theme = LightTheme()
    private var isUnifiedSearchEnabled = false
    private var lockIconImageName: String?
    private var lockIconNeedsTheming = false
    private var safeListedURLImageName: String?
    private var hasAlternativeLocationColor = false
    private var config: LocationViewConfiguration?
    private(set) var isAddressBarMinimized = false

    private var isEditing = false
    private var isURLTextFieldEmpty: Bool {
        urlTextField.text?.isEmpty == true
    }
    private var isDisplayingSearchTerm: Bool {
        !isEditing && shouldDisplaySearchTerm && searchTerm != nil
    }
    private var hasHomeIndicator: Bool {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = windowScene.windows.first else { return false }
        return window.safeAreaInsets.bottom > 0
    }

    private var tapGestureRecognizer: UITapGestureRecognizer?

    /// Determines if the URL text field's content is wider than the visible area, accounting for a safe offset.
    /// An additional offset (default is 0) used when reader mode is available,
    /// to ensure the text does not overlap the icon when the view is constrained to its superview.
    private func isNormalizedHostWiderThanVisibleArea(safeOffset offset: CGFloat = 0) -> Bool {
        guard let text = urlTextField.text, let font = urlTextField.font, !isAddressBarMinimized else {
            return false
        }
        let displayedText = isDisplayingSearchTerm ? text : URL.getSubdomainAndHost(from: text).normalizedHost
        let locationViewVisibleWidth = frame.width - iconContainerStackView.frame.width - UX.horizontalSpace - offset
        let urlTextFieldWidth = displayedText.size(withAttributes: [.font: font]).width

        return urlTextFieldWidth >= locationViewVisibleWidth
    }

    private var dotWidth: CGFloat {
        guard let font = urlTextField.font else { return 0 }
        let fontAttributes = [NSAttributedString.Key.font: font]
        let width = "...".size(withAttributes: fontAttributes).width
        return CGFloat(width)
    }

    /// The gradientView > gradientLayer is only shown when a website has a hostname that would exceed the size of the
    /// address bar. The gradient "fades in" the leading side of the host name text and the UILabel displays the trailing
    /// side. To test, visit https://www.ireallythinkthatthiswebsitenamehastobethelongestwebsitenameever.com/ (DNS limit).
    private lazy var gradientLayer = CAGradientLayer()
    private lazy var gradientView: UIView = .build()
    private lazy var containerView: UIView = .build()

    private var containerViewHorizontalConstraints: [NSLayoutConstraint] = []
    private var urlTextFieldLeadingConstraint: NSLayoutConstraint?
    private var urlTextFieldTrailingConstraint: NSLayoutConstraint?
    private var iconContainerStackViewLeadingConstraint: NSLayoutConstraint?
    private var lockIconWidthAnchor: NSLayoutConstraint?
    private var searchIconWidthAnchor: NSLayoutConstraint?

    // MARK: - Search Engine / Lock Image
    private(set) lazy var iconContainerStackView: UIStackView = .build { view in
        view.alignment = .center
    }

    // TODO FXIOS-10210 Once the Unified Search experiment is complete, we will only need to use `DropDownSearchEngineView`
    // and we can remove `PlainSearchEngineView` from the project.
    private lazy var plainSearchEngineView: PlainSearchEngineView = .build()
    private lazy var dropDownSearchEngineView: DropDownSearchEngineView = .build()
    private(set) lazy var searchEngineContentView: SearchEngineView = plainSearchEngineView
    private(set) lazy var lockIconButton: UIButton = .build { button in
        button.contentMode = .scaleAspectFit
        button.addTarget(self, action: #selector(self.didTapLockIcon), for: .touchUpInside)
    }

    /// Shown in place of the shield icon when the location view displays a search term instead of a URL.
    private(set) lazy var searchIconImageView: UIImageView = .build { imageView in
        imageView.image = UIImage(named: StandardImageIdentifiers.Large.search)?.withRenderingMode(.alwaysTemplate)
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = false
        imageView.heightAnchor.constraint(equalToConstant: UX.searchIconImageViewSize.height).isActive = true
        imageView.widthAnchor.constraint(equalToConstant: UX.searchIconImageViewSize.width).isActive = true
    }

    // The effectView becomes a pill when the address bar is minimized during scrolling
    private lazy var glassEffect: UIVisualEffect? = if #available(iOS 26.0, *) { UIGlassEffect() } else { nil }
    private lazy var effectView: UIVisualEffectView = .build { effectView in
        effectView.layer.cornerRadius = UX.effectViewCornerRadius
    }

    var capsuleView: UIView {
        if #available(iOS 26.0, *) {
            return effectView
        }
        return containerView
    }

    // MARK: - URL Text Field
    private(set) lazy var urlTextField: LocationTextField = .build { [self] urlTextField in
        urlTextField.backgroundColor = .clear
        urlTextField.font = FXFontStyles.Regular.body.scaledFont()
        urlTextField.adjustsFontForContentSizeCategory = true
        urlTextField.autocompleteDelegate = self
        urlTextField.accessibilityActionsSource = self
        // Update the `textAlignment` property only when the entire layout direction is RTL or LTR,
        // similar to Apple's handling in Safari, ensuring that `textAlignment` remains in sync with the layout constraints.
        let layoutDirection = UIView.userInterfaceLayoutDirection(for: semanticContentAttribute)
        urlTextField.textAlignment = layoutDirection == .rightToLeft ? .right : .left
    }

    private var isURLTextFieldCentered = false {
        didSet {
            // We need to call applyTheme to ensure the colors are updated in sync whenever the layout changes.
            guard isURLTextFieldCentered != oldValue else { return }
            applyTheme(theme: theme)
        }
    }

    // MARK: - Init
    override init(frame: CGRect) {
        super.init(frame: .zero)
        setupLayout()
        setupGradientLayer()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func becomeFirstResponder() -> Bool {
        // Skip if urlTextField is already first responder to avoid triggering duplicate delegate callbacks
        guard !urlTextField.isFirstResponder else { return true }
        urlTextField.isUserInteractionEnabled = true
        super.becomeFirstResponder()
        return urlTextField.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        // Skip if urlTextField has already resigned to avoid redundant state changes
        guard urlTextField.isFirstResponder else { return true }
        super.resignFirstResponder()
        return urlTextField.resignFirstResponder()
    }

    func configureNonInteractive(_ config: LocationViewConfiguration, uxConfig: AddressToolbarUXConfiguration) {
        isURLTextFieldCentered = uxConfig.isLocationTextCentered
        hasAlternativeLocationColor = uxConfig.hasAlternativeLocationColor
        configureLockIconButton(config)
        configureURLPlaceholder(basedOn: config)
        setTextFieldPlaceholder(color: theme.colors.textPrimary)
        urlTextField.text = config.url?.absoluteString
        urlTextField.isUserInteractionEnabled = false
        formatAndTruncateURLTextField()
        updateIconContainer(isURLTextFieldCentered: isURLTextFieldCentered,
                            locationTextFieldTrailingPadding: uxConfig.locationTextFieldTrailingPadding)
        layoutContainerView(isEditing: config.isEditing, isURLTextFieldCentered: isURLTextFieldCentered)
    }

    func configure(_ config: LocationViewConfiguration,
                   delegate: LocationViewDelegate,
                   isUnifiedSearchEnabled: Bool,
                   uxConfig: AddressToolbarUXConfiguration,
                   addressBarPosition: AddressToolbarPosition) {
        self.config = config
        isURLTextFieldCentered = uxConfig.isLocationTextCentered
        hasAlternativeLocationColor = uxConfig.hasAlternativeLocationColor

        // TODO FXIOS-10210 Once the Unified Search experiment is complete, we won't need this extra layout logic and can
        // simply use the `.build` method on `DropDownSearchEngineView` on `LocationView`'s init.
        searchEngineContentView = isUnifiedSearchEnabled
                                  ? dropDownSearchEngineView
                                  : plainSearchEngineView

        searchEngineContentView.configure(
            config,
            isLocationTextCentered: uxConfig.isLocationTextCentered,
            delegate: delegate
        )

        applyToolbarAlphaIfNeeded(
            isAddressBarMinimized: uxConfig.isAddressBarMinimized,
            barPosition: addressBarPosition
        )
        configureLockIconButton(config)
        configureURLTextField(config)
        configureA11y(config)

        // Must be called before updateIconContainer. The overflow check inside updateIconContainer measures
        // urlTextField.text to determine layout; without this call the text still holds the raw URL instead
        // of the normalized host, causing overflow to trigger incorrectly in reader mode
        // and producing a visible shift when the lock icon is hidden.

        formatAndTruncateURLTextField()
        updateIconContainer(isURLTextFieldCentered: isURLTextFieldCentered,
                            locationTextFieldTrailingPadding: uxConfig.locationTextFieldTrailingPadding)
        handleGesture(&tapGestureRecognizer, type: UITapGestureRecognizer.self, action: #selector(becomeFirstResponder))
        self.delegate = delegate
        self.isUnifiedSearchEnabled = isUnifiedSearchEnabled

        layoutContainerView(isEditing: config.isEditing, isURLTextFieldCentered: isURLTextFieldCentered)
        applyTheme(theme: theme)
    }

    private func layoutContainerView(isEditing: Bool, isURLTextFieldCentered: Bool) {
        var newConstraints: [NSLayoutConstraint] = []
        if isEditing || !isURLTextFieldCentered || isNormalizedHostWiderThanVisibleArea() {
            // leading alignment configuration
            newConstraints = [
                containerView.leadingAnchor.constraint(equalTo: leadingAnchor),
                containerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            ]
        } else if isNormalizedHostWiderThanVisibleArea(safeOffset: UX.safeOffset) {
            newConstraints = [
                containerView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
                containerView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
                containerView.centerXAnchor.constraint(equalTo: centerXAnchor)
            ]
        } else if let superview, !isNormalizedHostWiderThanVisibleArea(safeOffset: UX.safeOffset) {
            newConstraints = [
                containerView.leadingAnchor.constraint(greaterThanOrEqualTo: superview.leadingAnchor),
                containerView.trailingAnchor.constraint(lessThanOrEqualTo: superview.trailingAnchor),
                containerView.centerXAnchor.constraint(equalTo: superview.centerXAnchor)
            ]
        }

        // Only update the constraints if necessary
        guard !newConstraints.isEmpty else { return }

        NSLayoutConstraint.deactivate(containerViewHorizontalConstraints)
        containerViewHorizontalConstraints = newConstraints
        NSLayoutConstraint.activate(containerViewHorizontalConstraints)
    }

    func setAutocompleteSuggestion(_ suggestion: String?) {
        urlTextField.setAutocompleteSuggestion(suggestion)
    }

    // MARK: - Layout
    override func layoutSubviews() {
        super.layoutSubviews()

        layoutContainerView(isEditing: isEditing, isURLTextFieldCentered: isURLTextFieldCentered)
        updateGradient()
        // Updates the URL text field's leading constraint to ensure it reflects the current layout state
        // during layout passes, such as on screen size or orientation changes.
        updateURLTextFieldLeadingConstraintBasedOnState()
    }

    private func setupLayout() {
        // We add a `UIVisualEffectView` into the hierarchy just for iOS 26+
        if #available(iOS 26.0, *) {
            addSubview(effectView)
            effectView.contentView.addSubview(containerView)
            effectView.pinToSuperview()
        } else {
            addSubview(containerView)
        }

        // The `contentContainer`'s horizontal constraints are changed depending on various conditions. The vertical
        // constraints remain static.
        let containerViewHorizontalConstraints = [
            containerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            containerView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ]
        self.containerViewHorizontalConstraints = containerViewHorizontalConstraints

        NSLayoutConstraint.activate(containerViewHorizontalConstraints)
        NSLayoutConstraint.activate([
            containerView.topAnchor.constraint(equalTo: topAnchor),
            containerView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        // Set up the main container's children
        containerView.addSubviews(urlTextField, iconContainerStackView, gradientView)
        iconContainerStackView.addArrangedSubview(searchEngineContentView)

        let iconContainerStackViewLeadingConstraint = iconContainerStackView.leadingAnchor.constraint(
            equalTo: containerView.leadingAnchor
        )
        let urlTextFieldLeadingConstraint = urlTextField.leadingAnchor.constraint(
            equalTo: iconContainerStackView.trailingAnchor
        )
        let urlTextFieldTrailingConstraint = urlTextField.trailingAnchor.constraint(
            equalTo: containerView.trailingAnchor
        )

        self.iconContainerStackViewLeadingConstraint = iconContainerStackViewLeadingConstraint
        self.urlTextFieldLeadingConstraint = urlTextFieldLeadingConstraint
        self.urlTextFieldTrailingConstraint = urlTextFieldTrailingConstraint

        // Avoid ambiguous horizontal/width constraints on `LocationView` when stack contents are empty (e.g. on homepage)
        let emptyStackWidthConstraint = iconContainerStackView.widthAnchor.constraint(equalToConstant: 0)
        emptyStackWidthConstraint.priority = .defaultLow
        emptyStackWidthConstraint.isActive = true

        NSLayoutConstraint.activate([
            // Gradient overlaps the leading portion of the URL field text to create a fade effect for long host names
            gradientView.topAnchor.constraint(equalTo: urlTextField.topAnchor),
            gradientView.bottomAnchor.constraint(equalTo: urlTextField.bottomAnchor),
            gradientView.leadingAnchor.constraint(equalTo: iconContainerStackView.trailingAnchor),
            gradientView.widthAnchor.constraint(equalToConstant: UX.gradientViewWidth),

            // Set up children vertical constraints
            urlTextField.topAnchor.constraint(equalTo: containerView.topAnchor),
            urlTextField.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),

            iconContainerStackView.topAnchor.constraint(equalTo: containerView.topAnchor),
            iconContainerStackView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),

            // Set up children horizontal constraints
            iconContainerStackViewLeadingConstraint,
            urlTextFieldLeadingConstraint,
            urlTextFieldTrailingConstraint,
        ])
    }

    private func setupGradientLayer() {
        gradientLayer.locations = [0, 1]
        gradientLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        gradientView.layer.addSublayer(gradientLayer)
    }

    private func updateGradient() {
        // A displayed search term truncates at the tail, so the leading gradient used for long hosts is not needed.
        let showGradientForLongURL = isNormalizedHostWiderThanVisibleArea() && !isEditing && !isDisplayingSearchTerm
        gradientView.isHidden = !showGradientForLongURL
        // Use the containerView height since gradient's view height could be still not updated here
        // This can avoid to call containerView.layoutIfNeeded() which is an expensive call.
        let gradientLayerSize = CGSize(width: gradientView.bounds.width, height: containerView.frame.height)
        gradientLayer.frame = CGRect(origin: gradientView.bounds.origin, size: gradientLayerSize)
    }

    private func updateURLTextFieldLeadingConstraintBasedOnState() {
        let shouldAdjustForOverflow = isNormalizedHostWiderThanVisibleArea() && !isEditing  && !isDisplayingSearchTerm
        let shouldAdjustForNonEmpty = !isURLTextFieldEmpty && !isEditing

        func handleOverflowAdjustment() {
            // Hide the leading "..." by moving them behind the lock icon.
            updateURLTextFieldLeadingConstraint(constant: -dotWidth)
            if lockIconImageName == nil {
                // This is the case when we are in reader mode and the lock icon is not visible.
                updateWidthForLockIcon(UX.lockIconImageViewSize.width)
                iconContainerStackViewLeadingConstraint?.constant = 0
            }
        }

        if shouldAdjustForOverflow {
            handleOverflowAdjustment()
        } else if shouldAdjustForNonEmpty {
            updateURLTextFieldLeadingConstraint()
        } else {
            updateURLTextFieldLeadingConstraint(constant: UX.horizontalSpace)
        }
    }

    private func updateURLTextFieldLeadingConstraint(constant: CGFloat = 0) {
        urlTextFieldLeadingConstraint?.constant = constant
    }

    /// Rebuilds the icon container only when its arrangement actually changes. `configure` runs on every
    /// toolbar state update, and tearing the stack down to re-add the same icon just invalidates layout.
    private func setContainerIcons(_ icons: [UIView]) {
        guard !iconContainerStackView.arrangedSubviews.elementsEqual(icons, by: { $0 === $1 }) else { return }
        iconContainerStackView.removeAllArrangedViews()
        icons.forEach { iconContainerStackView.addArrangedSubview($0) }
    }

    private func updateIconContainer(isURLTextFieldCentered: Bool,
                                     locationTextFieldTrailingPadding: CGFloat) {
        guard !isEditing else {
            updateUIForSearchEngineDisplay(isURLTextFieldCentered: isURLTextFieldCentered)
            urlTextFieldTrailingConstraint?.constant = 0
            animateIconAppearance()
            return
        }

        if isURLTextFieldEmpty {
            updateUIForSearchEngineDisplay(isURLTextFieldCentered: isURLTextFieldCentered)
        } else {
            updateUIForPageIconDisplay()
        }
        animateIconAppearance()
        urlTextFieldTrailingConstraint?.constant = -locationTextFieldTrailingPadding
    }

    private func animateIconAppearance() {
        if isEditing {
            lockIconButton.alpha = 0
            searchIconImageView.alpha = 0
        }
        let hasPageContent = !isEditing && !isURLTextFieldEmpty
        let shouldShowSearchIcon = hasPageContent && isDisplayingSearchTerm
        let shouldShowLockIcon = hasPageContent && !isDisplayingSearchTerm && lockIconImageName != nil

        // The alpha follows container membership so the search engine view fades in when it is added back on focus.
        let isSearchEngineInContainer = iconContainerStackView.arrangedSubviews.contains { $0 === searchEngineContentView }
        let searchEngineAlpha: CGFloat = isSearchEngineInContainer ? 1 : 0
        let lockIconAlpha: CGFloat = shouldShowLockIcon ? 1 : 0
        let searchIconAlpha: CGFloat = shouldShowSearchIcon ? 1 : 0

        // Skip the animation when all icons already sit at their target alpha, otherwise every toolbar
        // state update kicks off an animation block that has nothing to animate.
        guard searchEngineContentView.alpha != searchEngineAlpha
                || lockIconButton.alpha != lockIconAlpha
                || searchIconImageView.alpha != searchIconAlpha
        else { return }

        let isAnimationEnabled = !UIAccessibility.isReduceMotionEnabled
        if isAnimationEnabled {
            UIView.animate(withDuration: UX.iconAnimationTime, delay: UX.iconAnimationDelay) {
                self.searchEngineContentView.alpha = searchEngineAlpha
                self.lockIconButton.alpha = lockIconAlpha
                self.searchIconImageView.alpha = searchIconAlpha
            }
        } else {
            searchEngineContentView.alpha = searchEngineAlpha
            lockIconButton.alpha = lockIconAlpha
            searchIconImageView.alpha = searchIconAlpha
        }
    }

    private func updateUIForSearchEngineDisplay(isURLTextFieldCentered: Bool) {
        let shouldShowSearchEngine = !isURLTextFieldCentered || isEditing
        setContainerIcons(shouldShowSearchEngine ? [searchEngineContentView] : [])
        updateURLTextFieldLeadingConstraint(constant: UX.horizontalSpace)
        iconContainerStackViewLeadingConstraint?.constant = UX.horizontalSpace
        updateGradient()
    }

    /// Shows the search icon when a search term is displayed, otherwise the TP icon.
    private func updateUIForPageIconDisplay() {
        if isDisplayingSearchTerm {
            updateUIForSearchIconDisplay()
        } else {
            updateUIForLockIconDisplay()
        }
    }

    private func updateUIForSearchIconDisplay() {
        guard !isEditing else { return }
        setContainerIcons([searchIconImageView])

        updateURLTextFieldLeadingConstraintBasedOnState()
        iconContainerStackViewLeadingConstraint?.constant = 0
        updateGradient()
    }

    private func updateUIForLockIconDisplay() {
        guard !isEditing else { return }
        setContainerIcons([lockIconButton])

        updateURLTextFieldLeadingConstraintBasedOnState()

        let noLockLeadingSpace = isURLTextFieldCentered ? UX.shieldImageViewSize.width : UX.iconContainerNoLockLeadingSpace
        let leadingConstraint = lockIconImageName == nil ? noLockLeadingSpace : 0.0
        iconContainerStackViewLeadingConstraint?.constant = leadingConstraint
        updateGradient()
    }

    private func updateWidthForLockIcon(_ width: CGFloat) {
        lockIconWidthAnchor?.isActive = false
        lockIconWidthAnchor = lockIconButton.widthAnchor.constraint(equalToConstant: width)
        lockIconWidthAnchor?.isActive = true
    }

    // MARK: - LocationView Scaling
    private func shrinkLocationView(barPosition: AddressToolbarPosition) {
        urlTextField.isUserInteractionEnabled = false
        isUserInteractionEnabled = false

        let isiPad = UIDevice.current.userInterfaceIdiom == .pad
        let bottomAddressBarYoffset = if #available(iOS 26.0, *) {
            UX.bottomAddressBarYoffset
        } else {
            hasHomeIndicator ? UX.bottomAddressBarYoffset : UX.bottomAddressBarYoffsetForHomeButton
        }
        let yOffset: CGFloat = (barPosition == .bottom && !isiPad) ? bottomAddressBarYoffset : UX.topAddressBarYoffset
        UIView.animate(
            withDuration: UX.identityResetAnimationDuration,
            delay: 0,
            options: [.curveEaseInOut],
            animations: {
                let scaledTransformation = CGAffineTransform(scaleX: UX.smallScale, y: UX.smallScale)
                    .translatedBy(x: 0, y: yOffset)
                self.transform = scaledTransformation
            })
    }

    private func restoreLocationViewSize() {
        isUserInteractionEnabled = true
        UIView.animate(
            withDuration: UX.identityResetAnimationDuration,
            delay: 0,
            options: [.curveEaseInOut],
            animations: { [unowned self] in
                transform = .identity
            })
    }

    private func removeGlassEffectImmediately() {
        guard #available(iOS 26.0, *) else { return }
        /// Workaround for iOS 26.0 bug: Setting `effectView.effect` to `nil` doesn't remove the glass effect.
        /// We work around this by first setting it to `UIBlurEffect()` and then to `nil`, which forces an immediate removal.
        effectView.effect = UIBlurEffect()
        effectView.effect = nil
    }

    private func applyToolbarAlphaIfNeeded(isAddressBarMinimized: Bool, barPosition: AddressToolbarPosition) {
        self.isAddressBarMinimized = isAddressBarMinimized
        if isAddressBarMinimized {
            shrinkLocationView(barPosition: barPosition)
            if #available(iOS 26.0, *), barPosition == .bottom {
                effectView.effect = glassEffect
            } else {
                removeGlassEffectImmediately()
            }
        } else {
            restoreLocationViewSize()
            removeGlassEffectImmediately()
        }
        applyTheme(theme: theme)
    }

    // MARK: - `urlTextField` Configuration
    private func configureURLTextField(_ config: LocationViewConfiguration) {
        let configurationIsEditing = config.isEditing
        urlTextField.isUserInteractionEnabled = configurationIsEditing && !isAddressBarMinimized
        configureURLPlaceholder(basedOn: config)
        // This code is fragile and needs to be called in this exact location or it will break.
        // This is because when we rotate the device, a `keyboardWillHide` notification is fired
        // even though we have set the text field to the first responder. When that notification fires
        // this notification is re-called for both skeleton toolbars where `shouldShowKeyboard` is false
        // causing the keyboard to hide.
        // TODO: FXIOS-14618 don't fire the `keyboardWillHide` notification on device rotation
        let shouldShowKeyboard = configurationIsEditing && config.shouldShowKeyboard
        urlTextField.editingAccessoryAction = configurationIsEditing ?
            config.editingAccessoryAction :
            nil
        // Only touch the responder chain when the state actually changes.
        if shouldShowKeyboard {
            if !urlTextField.isFirstResponder {
                _ = becomeFirstResponder()
            }
        } else if urlTextField.isFirstResponder {
            _ = resignFirstResponder()
        }

        // Remove the default drop interaction from the URL text field so that our
        // custom drop interaction on the BVC can accept dropped URLs.
        if let dropInteraction = urlTextField.textDropInteraction {
            urlTextField.removeInteraction(dropInteraction)
        }

        let targetAlpha: CGFloat = configurationIsEditing ? 1 : 0
        let isAnimationEnabled = !UIAccessibility.isReduceMotionEnabled
        if isAnimationEnabled {
            UIView.animate(withDuration: UX.iconAnimationTime, delay: UX.iconAnimationDelay) {
                self.urlTextField.clearButton?.alpha = targetAlpha
            }
        } else {
            urlTextField.clearButton?.alpha = targetAlpha
        }

        // Once the user started typing we should not update the text anymore as that interferes with
        // setting the autocomplete suggestions which is done using a delegate method.
        guard !config.didStartTyping else { return }

        let shouldShowSearchTerm = (config.searchTerm != nil) && configurationIsEditing
        let text = shouldShowSearchTerm ? config.searchTerm : config.url?.absoluteString
        urlTextField.text = text

        DispatchQueue.main.async { [unowned self] in
            if shouldShowKeyboard && config.shouldSelectSearchTerm {
                let start = urlTextField.beginningOfDocument
                let end = urlTextField.endOfDocument
                urlTextField.selectedTextRange = urlTextField.textRange(from: start, to: end)
            }
        }
    }

    private func configureURLPlaceholder(basedOn config: LocationViewConfiguration) {
        isEditing = config.isEditing
        if !isEditing && config.url != nil {
            // allow proper centering of the urlTextField removing placeholder size.
            urlTextField.placeholder = nil
        } else {
            urlTextField.placeholder = config.urlTextFieldPlaceholder
        }
        urlAbsolutePath = config.url?.absoluteString
        searchTerm = config.searchTerm
        shouldDisplaySearchTerm = config.shouldDisplaySearchTerm
    }

    /// Updates the URL text field (when not editing) by:
    /// - Showing the search term, truncated from the tail, when one is displayed in place of the URL.
    /// - Otherwise extracting the subdomain and normalized host.
    /// - Applying primary color to the host and secondary color to the subdomain.
    /// - Truncating from the head if the text is too long.
    /// - Setting the styled result as the text field's attributed text.
    private func formatAndTruncateURLTextField() {
        guard !isEditing else { return }

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byTruncatingTail

        let (primaryColor, secondaryColor) = getPrimaryAndSecondaryColors()

        if shouldDisplaySearchTerm, let searchTerm {
            urlTextField.attributedText = NSAttributedString(
                string: searchTerm,
                attributes: [.foregroundColor: primaryColor, .paragraphStyle: paragraphStyle])
            return
        }

        let urlString = urlAbsolutePath ?? ""
        let (subdomain, normalizedHost) = URL.getSubdomainAndHost(from: urlString)

        let attributedString = NSMutableAttributedString(
            string: normalizedHost,
            attributes: [.foregroundColor: primaryColor])
        paragraphStyle.lineBreakMode = .byTruncatingHead

        if let subdomain {
            let range = NSRange(location: 0, length: subdomain.count)
            attributedString.addAttribute(.foregroundColor, value: secondaryColor, range: range)
        }
        attributedString.addAttribute(
            .paragraphStyle,
            value: paragraphStyle,
            range: NSRange(
                location: 0,
                length: attributedString.length
            )
        )
        urlTextField.attributedText = attributedString
    }

    // MARK: - `lockIconButton` Configuration
    private func configureLockIconButton(_ config: LocationViewConfiguration) {
        lockIconButton.isUserInteractionEnabled = isURLTextFieldCentered ? false : true
        lockIconImageName = config.lockIconImageName
        lockIconNeedsTheming = config.lockIconNeedsTheming
        safeListedURLImageName = config.safeListedURLImageName
        guard lockIconImageName != nil else {
            updateWidthForLockIcon(0)
            return
        }
        if isURLTextFieldCentered {
            updateWidthForLockIcon(UX.shieldImageViewSize.width)
        } else {
            updateWidthForLockIcon(UX.lockIconImageViewSize.width)
        }
        onTapLockIcon = config.onTapLockIcon

        setLockIconImage()
    }

    private func setLockIconImage() {
        guard let lockIconImageName, !lockIconImageName.isEmpty else { return }
        var lockImage: UIImage?

        if let safeListedURLImageName {
            if theme.isNova {
                let shieldDotImageName = StandardImageIdentifiers.Medium.shieldCheckmarkDotFillMulticolor
                lockIconButton.setImage(UIImage(named: shieldDotImageName), for: .normal)
                return
            }

            lockImage = UIImage(named: lockIconImageName)

            if lockIconNeedsTheming {
                lockImage = lockImage?.withTintColor(theme.colors.textSecondary)
            }
            let safeListedURLImageColor = theme.colors.iconAccentBlue
            if let dotImage = UIImage(named: safeListedURLImageName)?.withTintColor(safeListedURLImageColor) {
                let origin = isURLTextFieldCentered ? CGPoint(x: 10, y: 10) : CGPoint(x: 13.5, y: 13)
                let image = lockImage?.overlayWith(image: dotImage, modifier: 0.4, origin: origin)
                lockIconButton.setImage(image, for: .normal)
            }
        } else {
            lockImage = UIImage(named: lockIconImageName)

            if lockIconNeedsTheming {
                lockImage = lockImage?.withRenderingMode(.alwaysTemplate)
            }

            lockIconButton.setImage(lockImage, for: .normal)
        }
    }

    // MARK: - Gesture Recognizers
    private func handleGesture<T: UIGestureRecognizer>(
        _ gesture: inout T?,
        type: T.Type,
        action: Selector
    ) {
        if !isEditing || isURLTextFieldCentered {
            if gesture == nil {
                let newGesture = type.init(target: self, action: action)
                addGestureRecognizer(newGesture)
                gesture = newGesture
            }
        } else if let existingGesture = gesture {
            removeGestureRecognizer(existingGesture)
            gesture = nil
        }
    }

    // MARK: - Selectors
    @objc
    private func didTapLockIcon() {
        onTapLockIcon?(lockIconButton)
    }

    // MARK: - MenuHelperURLBarInterface
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == MenuHelperURLBarModel.selectorPasteAndGo {
            return UIPasteboard.general.hasStrings
        }

        return super.canPerformAction(action, withSender: sender)
    }

    func menuHelperPasteAndGo() {
        UIPasteboard.general.asyncString { [weak self] contents in
            guard let contents else { return }
            ensureMainThread {
                self?.urlTextField.text = contents
                self?.delegate?.locationViewDidSubmitText(contents)
            }
        }
    }

    // MARK: - LocationTextFieldDelegate
    func locationTextFieldDidEnterText(_ text: String) {
        delegate?.locationViewDidEnterText(text)
    }

    func locationTextFieldShouldReturn(_ textField: LocationTextField) -> Bool {
        guard let text = textField.text else { return true }
        if !text.trimmingCharacters(in: .whitespaces).isEmpty {
            delegate?.locationViewDidSubmitText(text)
            _ = textField.resignFirstResponder()
            return true
        } else {
            return false
        }
    }

    func locationTextFieldShouldClear() -> Bool {
        delegate?.locationViewDidClearText()
        return true
    }

    func locationTextFieldDidBeginEditing(_ textField: UITextField) {
        guard !isEditing else { return }

        updateUIForSearchEngineDisplay(isURLTextFieldCentered: isURLTextFieldCentered)
        let searchText = searchTerm != nil ? searchTerm : urlAbsolutePath

        // `attributedText` property is set to nil to remove all formatting and truncation set before.
        textField.attributedText = nil
        textField.text = searchText

        delegate?.locationViewDidBeginEditing(searchText ?? "", shouldShowSuggestions: searchTerm != nil)
    }

    func locationTextFieldDidEndEditing() {
        if isURLTextFieldEmpty {
            updateGradient()
        } else {
            updateUIForPageIconDisplay()
        }
    }

    func locationTextFieldNeedsSearchReset() {
        delegate?.locationTextFieldNeedsSearchReset()
    }

    func locationTextFieldDidDisplayEditingAccessoryButton(_ button: UIButton, contextualHintType: String) {
        delegate?.locationViewDidDisplayEditingAccessoryButton(button, contextualHintType: contextualHintType)
    }

    func locationTextFieldDidHideEditingAccessoryButton() {
        delegate?.locationViewDidHideEditingAccessoryButton()
    }

    // MARK: - Accessibility
    private func configureA11y(_ config: LocationViewConfiguration) {
        lockIconButton.accessibilityIdentifier = config.lockIconButtonA11yId
        lockIconButton.accessibilityLabel = config.lockIconButtonA11yLabel

        urlTextField.accessibilityIdentifier = config.urlTextFieldA11yId
        accessibilityElements = [iconContainerStackView, urlTextField]
    }

    func accessibilityCustomActionsForView(_ view: UIView) -> [UIAccessibilityCustomAction]? {
        guard view === urlTextField else { return nil }
        return delegate?.locationViewAccessibilityActions()
    }

    // MARK: - ThemeApplicable
    func applyTheme(theme: Theme) {
        self.theme = theme
        let colors = theme.colors

        var mainBackgroundColor = hasAlternativeLocationColor ? colors.layerSurfaceMediumAlt : colors.layerSurfaceMedium

        if theme.isNova {
            // for Nova themes we want to use the alternative color for both top and bottom toolbar
            mainBackgroundColor = if #unavailable(iOS 26) {
                colors.layerSurfaceMediumAlt
            } else {
                colors.layerSurfaceMediumAltGlass
            }
        }
        let (primaryColor, secondaryColor) = getPrimaryAndSecondaryColors()

        gradientLayer.colors = Gradient(
            colors: [
                mainBackgroundColor.withAlphaComponent(1),
                mainBackgroundColor.withAlphaComponent(0)
            ]
        ).cgColors
        searchEngineContentView.applyTheme(theme: theme)
        lockIconButton.tintColor = secondaryColor
        lockIconButton.backgroundColor = isAddressBarMinimized ? nil : mainBackgroundColor
        searchIconImageView.tintColor = secondaryColor
        urlTextField.applyTheme(theme: theme)
        urlTextField.textColor = primaryColor
        setTextFieldPlaceholder(color: colors.textPrimary)

        setLockIconImage()
        // Applying the theme to urlTextField can cause the url formatting to get removed
        // so we apply it again
        formatAndTruncateURLTextField()
    }

    private func getPrimaryAndSecondaryColors() -> (primary: UIColor, secondary: UIColor) {
        if #available(iOS 26.0, *), isAddressBarMinimized {
            // We want to use system colors when the location view is fully transparent
            // To make sure it blends well with the background when using glass effect.
            return (.label, .label)
        } else {
            return (theme.colors.textPrimary, theme.colors.textSecondary)
        }
    }

    private func setTextFieldPlaceholder(color: UIColor) {
        guard let placeholder = urlTextField.placeholder, !placeholder.isEmpty else { return }
        urlTextField.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: color]
        )
    }
}

fileprivate extension UIImage {
    func overlayWith(image: UIImage,
                     modifier: CGFloat = 0.35,
                     origin: CGPoint = CGPoint(x: 15, y: 16)) -> UIImage {
        let newSize = CGSize(width: size.width, height: size.height)
        UIGraphicsBeginImageContextWithOptions(newSize, false, 0.0)
        draw(in: CGRect(origin: CGPoint.zero, size: newSize))
        image.draw(in: CGRect(origin: origin,
                              size: CGSize(width: size.width * modifier,
                                           height: size.height * modifier)))
        let newImage = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()

        return newImage
    }
}
