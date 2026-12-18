// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import UIKit
import Common

struct InfoViewModel {
    let content: NSAttributedString?
    let contentA11yId: String
    let actionButtonLabel: String
    let actionButtonA11yId: String
    let actionButtonA11yLabel: String
    let actionButtonCallback: () -> Void
    let linkCallback: (URL) -> Void
}

class InfoView: UIView,
                UITextViewDelegate,
                 ThemeApplicable {
    private enum UX {
        static let labelHorizontalPadding: CGFloat = 44.0
        static let actionButtonTopPadding: CGFloat = 32.0
        static let actionButtonInsets = NSDirectionalEdgeInsets(
            top: 12.0,
            leading: 32.0,
            bottom: 12.0,
            trailing: 32.0
        )
    }
    private let contentView: UITextView = .build {
        $0.adjustsFontForContentSizeCategory = true
        $0.isEditable = false
        $0.isScrollEnabled = false
        $0.textAlignment = .center
        $0.showsLargeContentViewer = true
        $0.addInteraction(UILargeContentViewerInteraction())
    }
    private let actionButton: UIButton = .build {
        if #available(iOS 26, *) {
            $0.configuration = .prominentClearGlass()
        } else {
            $0.configuration = .filled()
            $0.configuration?.cornerStyle = .capsule
        }
        $0.configuration?.contentInsets = UX.actionButtonInsets
    }
    private var viewModel: InfoViewModel?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        contentView.delegate = self
        addSubviews(contentView, actionButton)

        NSLayoutConstraint.activate([
            contentView.topAnchor.constraint(equalTo: topAnchor),
            contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UX.labelHorizontalPadding),
            contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UX.labelHorizontalPadding),

            actionButton.topAnchor.constraint(equalTo: contentView.bottomAnchor, constant: UX.actionButtonTopPadding),
            actionButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            actionButton.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            actionButton.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            actionButton.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        contentView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        actionButton.setContentCompressionResistancePriority(.required, for: .vertical)
    }

    func configure(viewModel: InfoViewModel) {
        self.viewModel = viewModel
        contentView.attributedText = viewModel.content
        contentView.largeContentTitle = viewModel.content?.string
        contentView.accessibilityIdentifier = viewModel.contentA11yId
        actionButton.configuration?.title = viewModel.actionButtonLabel
        actionButton.accessibilityIdentifier = viewModel.actionButtonA11yId
        actionButton.accessibilityLabel = viewModel.actionButtonA11yLabel
        actionButton.addAction(UIAction(handler: { _ in
            viewModel.actionButtonCallback()
        }), for: .touchUpInside)
    }

    // MARK: - UITextViewDelegate
    func textView(
        _ textView: UITextView,
        primaryActionFor textItem: UITextItem,
        defaultAction: UIAction
    ) -> UIAction? {
        guard case let .link(url) = textItem.content else { return defaultAction }
        return UIAction { [weak self] _ in
            self?.viewModel?.linkCallback(url)
        }
    }

    func textView(
        _ textView: UITextView,
        menuConfigurationFor textItem: UITextItem,
        defaultMenu: UIMenu
    ) -> UITextItem.MenuConfiguration? {
        guard case .link = textItem.content else { return UITextItem.MenuConfiguration(menu: defaultMenu) }
        return nil
    }

    // MARK: - ThemeApplicable

    func applyTheme(theme: any Theme) {
        contentView.textColor = theme.colors.textOnDark
        contentView.backgroundColor = .clear
        if #unavailable(iOS 26) {
            actionButton.configuration?.baseBackgroundColor = theme.colors.textOnDark
            actionButton.configuration?.baseForegroundColor = theme.colors.textOnLight
        } else {
            actionButton.configuration?.baseForegroundColor = theme.colors.textOnDark
        }
        contentView.linkTextAttributes = [
            .font: FXFontStyles.Regular.subheadline.scaledFont(),
            .foregroundColor: theme.colors.textOnDark.withAlphaComponent(0.8),
            .underlineColor: theme.colors.textOnDark.withAlphaComponent(0.8),
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ]
    }
}
