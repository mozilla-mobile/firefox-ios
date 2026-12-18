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
        static let iconSize: CGFloat = 40
        static let iconSpacing: CGFloat = 13
        static let closeButtonSize = CGSize(width: 44, height: 44)
        static let closeDiameter: CGFloat = 27
        static let contentInsets = NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 8)
    }

    var onLearnMore: ((URL) -> Void)?
    var onClose: (() -> Void)?

    private let icon: UIImageView = .build {
        let configuration = UIImage.SymbolConfiguration(pointSize: UX.iconSize, weight: .semibold)
        $0.image = UIImage(systemName: "info.circle", withConfiguration: configuration)
        $0.contentMode = .scaleAspectFit
        $0.isAccessibilityElement = false
    }

    private let bannerTitle: UILabel = .build {
        $0.text = .Settings.Sync.UpdateBanner.Title
        $0.font = FXFontStyles.Bold.callout.scaledFont()
        $0.adjustsFontForContentSizeCategory = true
        $0.numberOfLines = 0
        $0.accessibilityTraits.insert(.header)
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
        let inset = (UX.closeButtonSize.width - UX.closeDiameter) / 2
        var configuration = UIButton.Configuration.plain()
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: inset, bottom: 2 * inset, trailing: inset)
        configuration.background.backgroundInsets = configuration.contentInsets
        button.configuration = configuration
        button.addTarget(self, action: #selector(self.closeTapped), for: .touchUpInside)
    }

    private lazy var bannerContent: UIStackView = .build { [self] stack in
        let textStack = UIStackView(arrangedSubviews: [bannerTitle, bodyTextView])
        textStack.axis = .vertical
        textStack.spacing = 2

        stack.addArrangedSubview(icon)
        stack.addArrangedSubview(textStack)
        stack.addArrangedSubview(closeButton)
        stack.alignment = .top
        stack.spacing = 4
        stack.setCustomSpacing(UX.iconSpacing, after: icon)
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = UX.contentInsets
        stack.layer.cornerRadius = UX.cornerRadius

        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: UX.iconSize),
            icon.heightAnchor.constraint(equalToConstant: UX.iconSize)
        ])
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        isAccessibilityElement = false
        setupLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onLearnMore = nil
        onClose = nil
        setupLayout()
    }

    private func setupLayout() {
        contentView.addSubview(bannerContent)
        NSLayoutConstraint.activate([
            bannerContent.topAnchor.constraint(equalTo: contentView.topAnchor),
            bannerContent.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            bannerContent.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            bannerContent.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        accessibilityElements = [bannerTitle, bodyTextView, closeButton]
    }

    override func applyTheme(theme: Theme) {
        super.applyTheme(theme: theme)
        backgroundColor = .clear
        bannerContent.backgroundColor = theme.type == .light ? theme.colors.layerSurfaceLow : theme.colors.layer5
        bannerTitle.textColor = theme.colors.textPrimary
        icon.tintColor = theme.colors.iconDisabled
        closeButton.tintColor = theme.colors.iconPrimary.withAlphaComponent(theme.type == .light ? 0.5 : 0.7)
        closeButton.configuration?.background.backgroundColor = theme.colors.iconPrimary.withAlphaComponent(0.08)

        let body = String.Settings.Sync.UpdateBanner.Body + " "
        let learnMore = String.Settings.Sync.UpdateBanner.LearnMore
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 2
        let message = NSMutableAttributedString(
            string: body + learnMore,
            attributes: [
                .font: FXFontStyles.Regular.footnote.scaledFont(),
                .paragraphStyle: paragraphStyle,
                .foregroundColor: theme.colors.textSecondary
            ]
        )
        if let url = SupportUtils.URLForSyncUpdateLearnMore() {
            let linkRange = NSRange(location: body.utf16.count, length: learnMore.utf16.count)
            message.addAttribute(.link, value: url, range: linkRange)
        }
        bodyTextView.attributedText = message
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
