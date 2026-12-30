// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit
import Common

final class OptInView: UIView, UITextViewDelegate, ThemeApplicable {
    private enum UX {
        static let titleLabelTopPadding: CGFloat = 32.0
        static let contentSpacing: CGFloat = 16.0
        static let buttonContentInset = NSDirectionalEdgeInsets(
            top: 13.5,
            leading: 16.0,
            bottom: 13.5,
            trailing: 16.0
        )
    }

    private var onContinue: (() -> Void)?
    private var onLearnMore: ((URL) -> Void)?

    // MARK: - Subviews
    private let titleLabel: UILabel = .build {
        $0.font = FXFontStyles.Bold.headline.scaledFont()
        $0.numberOfLines = 0
        $0.textAlignment = .center
        $0.adjustsFontForContentSizeCategory = true
    }
    private lazy var descriptionTextView: UITextView = .build {
        $0.isScrollEnabled = false
        $0.isEditable = false
        $0.textContainerInset = .zero
        $0.adjustsFontForContentSizeCategory = true
        $0.delegate = self
    }
    private lazy var continueButton: UIButton = .build { [weak self] in
        if #available(iOS 26, *) {
            $0.configuration = .prominentClearGlass()
        } else {
            $0.configuration = .filled()
        }
        $0.configuration?.cornerStyle = .capsule
        $0.configuration?.contentInsets = UX.buttonContentInset
        $0.addAction(UIAction { _ in self?.onContinue?() }, for: .touchUpInside)
    }

    // MARK: - Init
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupSubviews()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup
    private func setupSubviews() {
        addSubviews(titleLabel, descriptionTextView, continueButton)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: UX.titleLabelTopPadding),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),

            descriptionTextView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: UX.contentSpacing),
            descriptionTextView.leadingAnchor.constraint(equalTo: leadingAnchor),
            descriptionTextView.trailingAnchor.constraint(equalTo: trailingAnchor),

            continueButton.topAnchor.constraint(equalTo: descriptionTextView.bottomAnchor, constant: UX.contentSpacing),
            continueButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            continueButton.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            continueButton.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            continueButton.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
        ])
    }

    func configure(
        strings: QuickAnswersViewConfiguration.OptInStrings,
        learnMoreURL: URL?,
        theme: Theme,
        onContinue: @escaping () -> Void,
        onLearnMore: @escaping (URL) -> Void
    ) {
        self.onLearnMore = onLearnMore
        self.onContinue = onContinue
        titleLabel.text = strings.title
        continueButton.configuration?.title = strings.continueButton
        descriptionTextView.attributedText = makeDescriptionText(
            description: strings.description,
            learnMore: strings.learnMore,
            url: learnMoreURL
        )
        applyTheme(theme: theme)
    }

    private func makeDescriptionText(description: String, learnMore: String, url: URL?) -> NSAttributedString {
        let font = FXFontStyles.Regular.subheadline.scaledFont()
        let text = NSMutableAttributedString(
            string: description + " ",
            attributes: [.font: font]
        )
        if let url {
            var linkAttributes: [NSAttributedString.Key: Any] = [.font: font]
            linkAttributes[.link] = url
            text.append(NSAttributedString(string: learnMore, attributes: linkAttributes))
        }
        return text
    }

    // MARK: - UITextViewDelegate
    func textView(
        _ textView: UITextView,
        primaryActionFor textItem: UITextItem,
        defaultAction: UIAction
    ) -> UIAction? {
        guard case let .link(url) = textItem.content else { return defaultAction }
        return UIAction { [weak self] _ in
            self?.onLearnMore?(url)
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
        titleLabel.textColor = theme.colors.textPrimary
        descriptionTextView.backgroundColor = .clear
        descriptionTextView.textColor = theme.colors.textSecondary
        descriptionTextView.linkTextAttributes = [
            .foregroundColor: theme.colors.textAccent,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ]
        continueButton.configuration?.baseBackgroundColor = theme.colors.actionPrimary
        continueButton.configuration?.baseForegroundColor = theme.colors.textInverted
    }
}
