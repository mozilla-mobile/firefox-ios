// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

final class EmbeddedAddressBarView: UIView, ThemeApplicable {
    private enum UX {
        static let horizontalPadding: CGFloat = 16
        static let contentSpacing: CGFloat = 8
        static let searchIconSize = CGSize(width: 20, height: 20)
        static let shadowRadius: CGFloat = 14
        static let shadowOffset = CGSize(width: 0, height: 2)
        static let shadowOpacity: Float = 1
        static let frontZPosition: CGFloat = 9
        static let backZPosition: CGFloat = 1
    }

    // If set, we prefer this text color over the default theme text color
    private var wallpaperTextColor: UIColor?
    private var lastTheme: Theme = NovaLightTheme()

    private lazy var searchIconView: UIImageView = .build { view in
        view.image = UIImage.templateImageNamed(StandardImageIdentifiers.Large.search)
        view.contentMode = .scaleAspectFit
        view.layer.zPosition = UX.frontZPosition
    }

    private lazy var placeholderLabel: UILabel = .build { label in
        label.text = .AddressToolbar.LocationPlaceholder
        label.font = FXFontStyles.Regular.body.scaledFont()
        label.adjustsFontForContentSizeCategory = true
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        label.layer.zPosition = UX.frontZPosition
    }

    private lazy var visualEffectView: UIVisualEffectView = .build { view in
        view.layer.cornerCurve = .continuous
        view.layer.zPosition = UX.backZPosition
    }

    /// The height constraint defining the center search bar's height.
    public var heightConstraint: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
        setupLayout()
        setupAccessibility()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let radius = bounds.height / 2
        layer.cornerRadius = radius
        visualEffectView.layer.cornerRadius = radius
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
    }

    private func setupView() {
        layer.shadowRadius = UX.shadowRadius
        layer.shadowOffset = UX.shadowOffset
    }

    private func setupLayout() {
        layoutGlassEffect()

        addSubviews(searchIconView, placeholderLabel)

        // The real address bar grows the label for dynamic type but keeps a fixed height. We do the same.
        let heightConstraint = heightAnchor.constraint(equalToConstant: HomepageUX.centerSearchBarHeight)
        self.heightConstraint = heightConstraint

        NSLayoutConstraint.activate([
            heightConstraint,

            searchIconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UX.horizontalPadding),
            searchIconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            searchIconView.widthAnchor.constraint(equalToConstant: UX.searchIconSize.width),
            searchIconView.heightAnchor.constraint(equalToConstant: UX.searchIconSize.height),

            placeholderLabel.leadingAnchor.constraint(
                equalTo: searchIconView.trailingAnchor,
                constant: UX.contentSpacing
            ),
            placeholderLabel.trailingAnchor.constraint(
                equalTo: trailingAnchor,
                constant: -UX.horizontalPadding
            ),
            placeholderLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            placeholderLabel.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            placeholderLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor)
        ])
    }

    private func layoutGlassEffect() {
        guard visualEffectView.superview == nil else { return }

        addSubview(visualEffectView)

        NSLayoutConstraint.activate([
            visualEffectView.topAnchor.constraint(equalTo: topAnchor),
            visualEffectView.leadingAnchor.constraint(equalTo: leadingAnchor),
            visualEffectView.trailingAnchor.constraint(equalTo: trailingAnchor),
            visualEffectView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    private func setupAccessibility() {
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    func configure(
        withWallpaperTextColor wallpaperTextColor: UIColor?
    ) {
        self.wallpaperTextColor = wallpaperTextColor

        // Wallpaper configuration overrides theme (e.g. wallpaper set or removed).
        applyTheme(theme: lastTheme)
    }

    /// Remove the glass effect styling on the embedded address bar. To be used when animating the bar to match the style of
    /// the real address bar, which currently isn't using glass.
    public func addGlassEffect() {
        if #available(iOS 26.0, *) {
            clearRegularNonGlassStyle()

            // Add a slight background tint to the search bar to keep text readable. Not all wallpaper configurations seem
            // to come with a reasonable surface color, so we invert the wallpaperTextColor to keep the search bar visible
            // and its internal UILabel readable over wallpapers.
            let glassEffect = UIGlassEffect(style: .clear)
            glassEffect.tintColor = wallpaperTextColor?.inverted.greyscale ?? lastTheme.colors.layerSurfaceMedium
            visualEffectView.effect = glassEffect
        }
    }

    public func removeGlassEffect() {
        visualEffectView.effect = nil
        setRegularNonGlassStyle()
    }

    private func clearRegularNonGlassStyle() {
        backgroundColor = .clear
        layer.shadowOpacity = 0
    }

    private func setRegularNonGlassStyle() {
        backgroundColor = wallpaperTextColor?.inverted.greyscale ?? lastTheme.colors.layerSurfaceMedium
        layer.shadowOpacity = UX.shadowOpacity
        layer.shadowColor = lastTheme.colors.shadowStrong.cgColor
    }

    // MARK: - ThemeApplicable
    func applyTheme(theme: Theme) {
        lastTheme = theme

        if #available(iOS 26.0, *) {
            addGlassEffect()
        } else {
            setRegularNonGlassStyle()
        }

        placeholderLabel.textColor = wallpaperTextColor ?? theme.colors.textSecondary
        searchIconView.tintColor = wallpaperTextColor ?? theme.colors.iconPrimary
    }
}
