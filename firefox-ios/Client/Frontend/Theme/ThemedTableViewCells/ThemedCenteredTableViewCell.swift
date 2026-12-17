// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common

class ThemedCenteredTableViewCell: ThemedTableViewCell {
    private enum UX {
        static let labelMargin: CGFloat = 15
    }

    private lazy var centeredLabel: UILabel = .build { label in
        label.numberOfLines = 0
        label.textAlignment = .center
        label.font = FXFontStyles.Regular.body.scaledFont()
    }

    private var isTitleEnabled = true

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupLayout()
    }

    func setTitle(to title: String) {
        centeredLabel.text = title
    }

    /// Dims the title when the row is a button that cannot be used right now.
    func setTitleEnabled(_ isEnabled: Bool, theme: Theme) {
        isTitleEnabled = isEnabled
        centeredLabel.textColor = titleColor(theme: theme)
    }

    func setAccessibilities(traits: UIAccessibilityTraits, identifier: String) {
        accessibilityTraits = traits
        accessibilityIdentifier = identifier
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLayout() {
        contentView.addSubview(centeredLabel)
        NSLayoutConstraint.activate([
            centeredLabel.topAnchor.constraint(
                greaterThanOrEqualTo: contentView.topAnchor,
                constant: UX.labelMargin),
            centeredLabel.bottomAnchor.constraint(
                greaterThanOrEqualTo: contentView.bottomAnchor,
                constant: -UX.labelMargin),
            centeredLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            centeredLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            centeredLabel.leadingAnchor.constraint(
                equalTo: contentView.leadingAnchor,
                constant: UX.labelMargin),
            centeredLabel.trailingAnchor.constraint(
                equalTo: contentView.trailingAnchor,
                constant: -UX.labelMargin)
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        centeredLabel.text = nil
        isTitleEnabled = true
        setupLayout()
    }

    override func applyTheme(theme: Theme) {
        super.applyTheme(theme: theme)
        centeredLabel.textColor = titleColor(theme: theme)
    }

    private func titleColor(theme: Theme) -> UIColor {
        return isTitleEnabled ? theme.colors.textCritical : theme.colors.textDisabled
    }
}
