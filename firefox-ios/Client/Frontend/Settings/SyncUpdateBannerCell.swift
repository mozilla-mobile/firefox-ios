// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ComponentLibrary
import Shared
import UIKit

final class SyncUpdateBannerSetting: Setting {
    private let onLearnMore: (URL) -> Void
    private let onClose: () -> Void

    init(onLearnMore: @escaping (URL) -> Void, onClose: @escaping () -> Void) {
        self.onLearnMore = onLearnMore
        self.onClose = onClose
        super.init(title: NSAttributedString(string: .Settings.Sync.UpdateBanner.Title))
    }

    override func onConfigureCell(_ cell: UITableViewCell, theme: Theme) {
        guard let bannerCell = cell as? SyncUpdateBannerCell else { return }
        bannerCell.onLearnMore = onLearnMore
        bannerCell.onClose = onClose
        bannerCell.applyTheme(theme: theme)
    }
}

final class SyncUpdateBannerCell: ThemedTableViewCell, UITextViewDelegate {
    private enum UX {
        static let cornerRadius: CGFloat = 26
        static let infoIconSystemName = "info.circle"
        static let textStackSpacing: CGFloat = 2
        static let bannerContentSpacing: CGFloat = 4
        static let iconSize: CGFloat = 40
        static let iconSpacing: CGFloat = 13
        static let closeButtonSize = CGSize(width: 44, height: 44)
        static let closeDiameter: CGFloat = 27
        static var closeButtonInsets: NSDirectionalEdgeInsets {
            let inset = (closeButtonSize.width - closeDiameter) / 2
            return NSDirectionalEdgeInsets(top: 0, leading: inset, bottom: 2 * inset, trailing: inset)
        }
        static let contentInsets = NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 8)
    }

    var onLearnMore: ((URL) -> Void)?
    var onClose: (() -> Void)?

    private let icon: UIImageView = .build { imageView in
        let configuration = UIImage.SymbolConfiguration(pointSize: UX.iconSize, weight: .semibold)
        imageView.image = UIImage(systemName: UX.infoIconSystemName, withConfiguration: configuration)
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = false
    }

    private let bannerTitle: UILabel = .build { label in
        label.text = .Settings.Sync.UpdateBanner.Title
        label.font = FXFontStyles.Bold.callout.scaledFont()
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.accessibilityTraits.insert(.header)
    }

    private lazy var bodyTextView: UITextView = .build { textView in
        textView.isScrollEnabled = false
        textView.isEditable = false
        textView.isSelectable = true
        textView.backgroundColor = .clear
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.adjustsFontForContentSizeCategory = true
        textView.delegate = self
        textView.accessibilityIdentifier = AccessibilityIdentifiers.Settings.FirefoxAccount.syncUpdateBannerLearnMore
    }

    private lazy var closeButton: CloseButton = .build { button in
        button.configure(viewModel: CloseButtonViewModel(
            a11yLabel: .MainMenu.AccessibilityLabels.DismissBanner,
            a11yIdentifier: AccessibilityIdentifiers.Settings.FirefoxAccount.syncUpdateBannerClose
        ))
        button.updateButtonSize(UX.closeButtonSize)
        button.setImage(UIImage.templateImageNamed(StandardImageIdentifiers.Medium.cross), for: .normal)
        var configuration = UIButton.Configuration.plain()
        configuration.cornerStyle = .capsule
        configuration.contentInsets = UX.closeButtonInsets
        configuration.background.backgroundInsets = configuration.contentInsets
        button.configuration = configuration
        button.addTarget(self, action: #selector(self.closeTapped), for: .touchUpInside)
    }

    private let textStack: UIStackView = .build { stack in
        stack.axis = .vertical
        stack.spacing = UX.textStackSpacing
    }

    private let bannerContent: UIStackView = .build { stack in
        stack.alignment = .top
        stack.spacing = UX.bannerContentSpacing
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = UX.contentInsets
        stack.layer.cornerRadius = UX.cornerRadius
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        isAccessibilityElement = false
        setupBodyTextViewAttributedString()
        setupLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onLearnMore = nil
        onClose = nil
        attachBannerContent()
    }

    private func setupLayout() {
        textStack.addArrangedSubview(bannerTitle)
        textStack.addArrangedSubview(bodyTextView)
        bannerContent.addArrangedSubview(icon)
        bannerContent.addArrangedSubview(textStack)
        bannerContent.addArrangedSubview(closeButton)
        bannerContent.setCustomSpacing(UX.iconSpacing, after: icon)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: UX.iconSize),
            icon.heightAnchor.constraint(equalToConstant: UX.iconSize)
        ])
        attachBannerContent()
    }

    private func attachBannerContent() {
        contentView.addSubview(bannerContent)
        NSLayoutConstraint.activate([
            bannerContent.topAnchor.constraint(equalTo: contentView.topAnchor),
            bannerContent.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            bannerContent.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            bannerContent.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        accessibilityElements = [bannerTitle, bodyTextView, closeButton]
    }

    private func setupBodyTextViewAttributedString() {
        let body = String.Settings.Sync.UpdateBanner.Body + " "
        let learnMore = String.Settings.Sync.UpdateBanner.LearnMore
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 2
        let message = NSMutableAttributedString(
            string: body + learnMore,
            attributes: [
                .font: FXFontStyles.Regular.footnote.scaledFont(),
                .paragraphStyle: paragraphStyle
            ]
        )
        if let url = SupportUtils.URLForSyncUpdateLearnMore() {
            let linkRange = NSRange(location: body.utf16.count, length: learnMore.utf16.count)
            message.addAttribute(.link, value: url, range: linkRange)
        }
        bodyTextView.attributedText = message
    }

    override func applyTheme(theme: Theme) {
        super.applyTheme(theme: theme)
        backgroundColor = .clear
        bannerContent.backgroundColor = theme.type == .light ? theme.colors.layerSurfaceLow : theme.colors.layer5
        bannerTitle.textColor = theme.colors.textPrimary
        icon.tintColor = theme.colors.iconDisabled
        closeButton.tintColor = theme.colors.iconPrimary.withAlphaComponent(theme.type == .light ? 0.5 : 0.7)
        closeButton.configuration?.background.backgroundColor = theme.colors.iconPrimary.withAlphaComponent(0.08)
        bodyTextView.textColor = theme.colors.textSecondary
        bodyTextView.linkTextAttributes = [
            .foregroundColor: theme.colors.textAccent,
            .underlineStyle: NSUnderlineStyle().rawValue
        ]
    }

    @available(iOS 17.0, *)
    func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
        guard case let .link(url) = textItem.content else { return defaultAction }
        return UIAction { [weak self] _ in self?.onLearnMore?(url) }
    }

    func textView(
        _ textView: UITextView,
        shouldInteractWith url: URL,
        in characterRange: NSRange,
        interaction: UITextItemInteraction
    ) -> Bool {
        guard interaction == .invokeDefaultAction else { return true }
        onLearnMore?(url)
        return false
    }

    @objc
    private func closeTapped() {
        onClose?()
    }
}
