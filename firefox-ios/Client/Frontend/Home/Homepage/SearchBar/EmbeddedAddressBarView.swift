// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

final class EmbeddedAddressBarView: UIView, ThemeApplicable {
    private enum UX {
        static let horizontalPadding: CGFloat = 16
        static let verticalPadding: CGFloat = 17
        static let contentSpacing: CGFloat = 8
        static let searchIconSize = CGSize(width: 20, height: 20)
        static let shadowRadius: CGFloat = 14
        static let shadowOffset = CGSize(width: 0, height: 2)
        static let shadowOpacity: Float = 1
    }

    // If set, we prefer this text color over the default theme text color
    private var wallpaperTextColor: UIColor?
    private var lastTheme: Theme?

    private lazy var searchIconView: UIImageView = .build { view in
        view.image = UIImage.templateImageNamed(StandardImageIdentifiers.Large.search)
        view.contentMode = .scaleAspectFit
    }

    private lazy var placeholderLabel: UILabel = .build { label in
        label.text = .AddressToolbar.LocationPlaceholder
        label.font = FXFontStyles.Regular.body.scaledFont()
        label.adjustsFontForContentSizeCategory = true
        label.setContentCompressionResistancePriority(.required, for: .vertical)
    }

    private lazy var glassView: UIVisualEffectView = .build { view in
        view.layer.cornerCurve = .continuous
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
        setupAccessibility()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let radius = bounds.height / 2
        layer.cornerRadius = radius
        glassView.layer.cornerRadius = radius
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
    }

    private func setupView() {
        layer.shadowRadius = UX.shadowRadius
        layer.shadowOffset = UX.shadowOffset
        addSubview(glassView)
        addSubviews(searchIconView, placeholderLabel)

        NSLayoutConstraint.activate([
            glassView.topAnchor.constraint(equalTo: topAnchor),
            glassView.leadingAnchor.constraint(equalTo: leadingAnchor),
            glassView.trailingAnchor.constraint(equalTo: trailingAnchor),
            glassView.bottomAnchor.constraint(equalTo: bottomAnchor),

            searchIconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UX.horizontalPadding),
            searchIconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            searchIconView.widthAnchor.constraint(equalToConstant: UX.searchIconSize.width),
            searchIconView.heightAnchor.constraint(equalToConstant: UX.searchIconSize.height),

            placeholderLabel.leadingAnchor.constraint(
                equalTo: searchIconView.trailingAnchor,
                constant: UX.contentSpacing
            ),
            placeholderLabel.topAnchor.constraint(equalTo: topAnchor, constant: UX.verticalPadding),
            bottomAnchor.constraint(equalTo: placeholderLabel.bottomAnchor, constant: UX.verticalPadding),
            trailingAnchor.constraint(
                greaterThanOrEqualTo: placeholderLabel.trailingAnchor,
                constant: UX.horizontalPadding
            )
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
        guard let lastTheme else { return }
        applyTheme(theme: lastTheme)
    }

    // MARK: - ThemeApplicable
    func applyTheme(theme: Theme) {
        lastTheme = theme

        if #available(iOS 26.0, *) {
            backgroundColor = .clear
            layer.shadowOpacity = 0

            // Add a slight background tint to the search bar to keep text readable. Now all wallpaper configurations seem
            // to come with a reasonable surface color, so we invert the wallpaperTextColor to keep the search bar visible
            // and its internal UILabel readable over wallpapers.
            let glassEffect = UIGlassEffect(style: .clear)
            glassEffect.tintColor = wallpaperTextColor?.inverted.greyscale ?? theme.colors.layerSurfaceMedium
            glassView.effect = glassEffect
        } else {
            backgroundColor = wallpaperTextColor?.inverted.greyscale ?? theme.colors.layerSurfaceMedium
            layer.shadowOpacity = UX.shadowOpacity
            layer.shadowColor = theme.colors.shadowStrong.cgColor
        }

        placeholderLabel.textColor = wallpaperTextColor ?? theme.colors.textSecondary
        searchIconView.tintColor = wallpaperTextColor ?? theme.colors.iconPrimary
    }
}
