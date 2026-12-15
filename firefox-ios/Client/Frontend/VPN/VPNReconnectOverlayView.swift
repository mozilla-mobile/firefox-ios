// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import UIKit

/// Covers the browser while the VPN reconnects at launch, so nothing can be browsed outside the VPN.
final class VPNReconnectOverlayView: UIView, ThemeApplicable {
    private enum UX {
        static let spacing: CGFloat = 12
        static let horizontalPadding: CGFloat = 24
    }

    private let stackView: UIStackView = .build { view in
        view.axis = .vertical
        view.alignment = .center
        view.spacing = UX.spacing
    }

    private let activityIndicator: UIActivityIndicatorView = .build { view in
        view.style = .large
    }

    private let label: UILabel = .build { label in
        label.text = .VPN.LaunchReconnect.ConnectingLabel
        label.font = FXFontStyles.Regular.body.scaledFont()
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textAlignment = .center
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityViewIsModal = true
        stackView.addArrangedSubview(activityIndicator)
        stackView.addArrangedSubview(label)
        addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.centerXAnchor.constraint(equalTo: centerXAnchor),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor),
            stackView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: UX.horizontalPadding),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -UX.horizontalPadding)
        ])
        activityIndicator.startAnimating()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - ThemeApplicable

    func applyTheme(theme: Theme) {
        backgroundColor = theme.colors.layer1
        activityIndicator.color = theme.colors.iconSecondary
        label.textColor = theme.colors.textPrimary
    }
}
