// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

/// Native card that hosts web widgets on the homepage. `contentContainerView` is where the widget is placed.
final class WebWidgetCell: UICollectionViewCell, ReusableCell, ThemeApplicable {
    enum UX {
        static let cornerRadius: CGFloat = 16
        static let contentPadding: CGFloat = 8
        static let defaultHeight: CGFloat = 140
        static let maxWidth: CGFloat = 500
    }

    private lazy var cardView: UIView = .build { view in
        view.layer.cornerRadius = UX.cornerRadius
        view.clipsToBounds = true
    }

    private(set) lazy var contentContainerView: UIView = .build()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLayout() {
        cardView.addSubview(contentContainerView)
        contentView.addSubview(cardView)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            contentContainerView.topAnchor.constraint(equalTo: cardView.topAnchor, constant: UX.contentPadding),
            contentContainerView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: UX.contentPadding),
            contentContainerView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor,
                                                           constant: -UX.contentPadding),
            contentContainerView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -UX.contentPadding)
        ])
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        contentView.layer.shadowPath = UIBezierPath(roundedRect: contentView.bounds,
                                                    cornerRadius: UX.cornerRadius).cgPath
    }

    // MARK: - ThemeApplicable

    func applyTheme(theme: Theme) {
        cardView.backgroundColor = theme.colors.layer5
        contentView.layer.shadowRadius = HomepageUX.shadowRadius
        contentView.layer.shadowOffset = HomepageUX.shadowOffset
        contentView.layer.shadowColor = theme.colors.shadowDefault.cgColor
        contentView.layer.shadowOpacity = HomepageUX.shadowOpacity
    }
}
