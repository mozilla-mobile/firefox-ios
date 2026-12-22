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

    private lazy var searchIconView: UIImageView = .build { view in
        view.image = UIImage.templateImageNamed(StandardImageIdentifiers.Large.search)
        view.contentMode = .scaleAspectFit
        view.layer.zPosition = 9
    }

    private lazy var placeholderLabel: UILabel = .build { label in
        label.text = .AddressToolbar.LocationPlaceholder
        label.font = FXFontStyles.Regular.body.scaledFont()
        label.adjustsFontForContentSizeCategory = true
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        label.layer.zPosition = 10
    }

    private lazy var visualEffectView: UIVisualEffectView = .build { view in
        view.layer.cornerCurve = .continuous
        view.layer.zPosition = 1

        view.backgroundColor = .yellow
//        if #available(iOS 26.0, *) {
//            let glassEffect = UIGlassEffect()
//            glassEffect.tintColor = .white
//            view.effect = glassEffect
//        }
    }

    public var heightConstraint: NSLayoutConstraint?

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
        visualEffectView.layer.cornerRadius = radius
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
    }

    private func setupView() {
        layer.shadowRadius = UX.shadowRadius
        layer.shadowOffset = UX.shadowOffset

        addSubviews(searchIconView, placeholderLabel)

        setupGlassEffect()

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

    private func setupGlassEffect() {
        guard visualEffectView.superview == nil else { return }

        addSubview(visualEffectView)

        NSLayoutConstraint.activate([
            visualEffectView.topAnchor.constraint(equalTo: topAnchor),
            visualEffectView.leadingAnchor.constraint(equalTo: leadingAnchor),
            visualEffectView.trailingAnchor.constraint(equalTo: trailingAnchor),
            visualEffectView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    public func addGlassEffect() {
        visualEffectView.backgroundColor = .yellow
        if #available(iOS 26.0, *) {
            visualEffectView.effect = UIGlassEffect()
        }
    }

    public func removeGlassEffect() {
        visualEffectView.backgroundColor = .cyan
//        visualEffectView.effect = nil
//        // FIXME access theme
//        backgroundColor = .white
    }

    private func setupAccessibility() {
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    // MARK: - ThemeApplicable
    func applyTheme(theme: Theme) {
        if #available(iOS 26.0, *) {
            applyGlassTheme()
        } else {
            applyNonGlassTheme(theme: theme)
        }
        placeholderLabel.textColor = theme.colors.textSecondary
        searchIconView.tintColor = theme.colors.iconPrimary
    }

    func applyNonGlassTheme(theme: Theme) {
        backgroundColor = theme.colors.layerSurfaceMedium
        layer.shadowOpacity = UX.shadowOpacity
        layer.shadowColor = theme.colors.shadowStrong.cgColor
    }

    @available(iOS 26.0, *)
    func applyGlassTheme() {
        backgroundColor = .clear
        layer.shadowOpacity = 0
    }
}
