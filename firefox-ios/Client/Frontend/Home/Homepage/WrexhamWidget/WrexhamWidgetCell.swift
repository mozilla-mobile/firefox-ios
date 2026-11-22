// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

/// Homepage card for the Wrexham AFC widget. The card, header, and overflow menu are native so the widget behaves
/// like every other homepage section; the body is web content (`WrexhamWidgetWebView`).
final class WrexhamWidgetCell: UICollectionViewCell, ReusableCell, ThemeApplicable {
    enum UX {
        static let cornerRadius: CGFloat = 16
        static let cardPadding: CGFloat = 8
        static let headerHeight: CGFloat = 38.5
        static let headerHorizontalPadding: CGFloat = 14
        static let crestSize: CGFloat = 24
        static let crestSpacing: CGFloat = 4
        static let menuButtonSize: CGFloat = 24
        static let separatorHeight: CGFloat = 0.5
        static let defaultContentHeight: CGFloat = 140
        static let fallbackSpacing: CGFloat = 8

        static func cellHeight(contentHeight: CGFloat) -> CGFloat {
            return cardPadding + headerHeight + contentHeight
        }
    }

    // TODO: PoC only. Move to Strings.swift before this ships.
    private enum PoCStrings {
        static let title = "Wrexham AFC"
        static let matches = "Matches"
        static let results = "Results"
        static let table = "Table"
        static let hideWidget = "Hide Widget"
        static let moreOptions = "More options"
        static let errorTitle = "Can’t Show Match Info Right Now"
        static let errorBody = "Try refreshing or check back later."
        static let refresh = "Refresh"
        static let scenario = "Demo Scenario"
        static let realData = "Real Data"
    }

    private var onHeightChange: ((CGFloat) -> Void)?
    private var onOpenURL: ((URL) -> Void)?
    private var onHide: (() -> Void)?
    private var contentHeight = UX.defaultContentHeight
    private var selectedView: WrexhamWidgetView = .matches
    private var configuration: WrexhamWidgetConfiguration?
    private var selectedScenario: String?
    private var contentHeightConstraint: NSLayoutConstraint?

    private lazy var cardView: UIView = .build { view in
        view.layer.cornerRadius = UX.cornerRadius
    }

    private lazy var crestImageView: UIImageView = .build { imageView in
        imageView.image = UIImage(named: "wrexhamCrest")
        imageView.contentMode = .scaleAspectFit
    }

    private lazy var titleLabel: UILabel = .build { label in
        label.text = PoCStrings.title
        label.font = FXFontStyles.Bold.subheadline.scaledFont()
        label.adjustsFontForContentSizeCategory = true
        label.accessibilityTraits = .header
    }

    private lazy var menuButton: UIButton = .build { button in
        button.setImage(UIImage(named: StandardImageIdentifiers.Large.ellipsis)?.withRenderingMode(.alwaysTemplate),
                        for: .normal)
        button.showsMenuAsPrimaryAction = true
        button.accessibilityLabel = PoCStrings.moreOptions
    }

    private lazy var separatorView: UIView = .build()

    private lazy var widgetWebView: WrexhamWidgetWebView = .build()

    private lazy var fallbackView: UIStackView = .build { stack in
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = UX.fallbackSpacing
        stack.isHidden = true
    }

    private lazy var fallbackTitleLabel: UILabel = .build { label in
        label.text = PoCStrings.errorTitle
        label.font = FXFontStyles.Bold.subheadline.scaledFont()
        label.numberOfLines = 0
    }

    private lazy var fallbackBodyLabel: UILabel = .build { label in
        label.text = PoCStrings.errorBody
        label.font = FXFontStyles.Regular.footnote.scaledFont()
        label.numberOfLines = 0
    }

    private lazy var refreshButton: UIButton = .build { button in
        var configuration = UIButton.Configuration.gray()
        configuration.title = PoCStrings.refresh
        configuration.cornerStyle = .capsule
        button.configuration = configuration
        button.addTarget(self, action: #selector(self.didTapRefresh), for: .touchUpInside)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupLayout()
        setupWebViewCallbacks()
        menuButton.menu = makeMenu()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(configuration: WrexhamWidgetConfiguration,
                   theme: Theme,
                   onHeightChange: @escaping (CGFloat) -> Void,
                   onOpenURL: @escaping (URL) -> Void,
                   onHide: @escaping () -> Void) {
        self.onHeightChange = onHeightChange
        self.onOpenURL = onOpenURL
        self.onHide = onHide
        self.configuration = configuration
        loadWidget()
        applyTheme(theme: theme)
    }

    private var effectiveConfiguration: WrexhamWidgetConfiguration? {
        guard var configuration else { return nil }
        if let selectedScenario {
            configuration.scenario = selectedScenario
        }
        return configuration
    }

    private func loadWidget() {
        guard let effectiveConfiguration else { return }
        widgetWebView.load(configuration: effectiveConfiguration, view: selectedView)
    }

    private func setupLayout() {
        fallbackView.addArrangedSubview(fallbackTitleLabel)
        fallbackView.addArrangedSubview(fallbackBodyLabel)
        fallbackView.addArrangedSubview(refreshButton)

        cardView.addSubviews(crestImageView, titleLabel, menuButton, separatorView, widgetWebView, fallbackView)
        contentView.addSubview(cardView)

        let contentHeightConstraint = widgetWebView.heightAnchor.constraint(equalToConstant: contentHeight)
        contentHeightConstraint.priority = .defaultHigh
        self.contentHeightConstraint = contentHeightConstraint

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            crestImageView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor,
                                                    constant: UX.cardPadding + UX.headerHorizontalPadding),
            crestImageView.centerYAnchor.constraint(equalTo: cardView.topAnchor,
                                                    constant: UX.cardPadding + UX.headerHeight / 2),
            crestImageView.widthAnchor.constraint(equalToConstant: UX.crestSize),
            crestImageView.heightAnchor.constraint(equalToConstant: UX.crestSize),

            titleLabel.leadingAnchor.constraint(equalTo: crestImageView.trailingAnchor, constant: UX.crestSpacing),
            titleLabel.centerYAnchor.constraint(equalTo: crestImageView.centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: menuButton.leadingAnchor),

            menuButton.trailingAnchor.constraint(equalTo: cardView.trailingAnchor,
                                                 constant: -(UX.cardPadding + UX.headerHorizontalPadding)),
            menuButton.centerYAnchor.constraint(equalTo: crestImageView.centerYAnchor),
            menuButton.widthAnchor.constraint(equalToConstant: UX.menuButtonSize),
            menuButton.heightAnchor.constraint(equalToConstant: UX.menuButtonSize),

            separatorView.topAnchor.constraint(equalTo: cardView.topAnchor,
                                               constant: UX.cardPadding + UX.headerHeight - UX.separatorHeight),
            separatorView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: UX.cardPadding),
            separatorView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -UX.cardPadding),
            separatorView.heightAnchor.constraint(equalToConstant: UX.separatorHeight),

            widgetWebView.topAnchor.constraint(equalTo: separatorView.bottomAnchor),
            widgetWebView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: UX.cardPadding),
            widgetWebView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -UX.cardPadding),
            widgetWebView.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor),
            contentHeightConstraint,

            fallbackView.topAnchor.constraint(equalTo: separatorView.bottomAnchor,
                                              constant: UX.cardPadding + UX.headerHorizontalPadding / 2),
            fallbackView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor,
                                                  constant: UX.cardPadding + UX.headerHorizontalPadding),
            fallbackView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor,
                                                   constant: -(UX.cardPadding + UX.headerHorizontalPadding))
        ])
    }

    private func setupWebViewCallbacks() {
        widgetWebView.onMessage = { [weak self] message in
            switch message {
            case .ready:
                self?.setFallbackVisible(false)
            case .contentHeight(let height):
                self?.updateContentHeight(height)
            case .error, .userEvent:
                break
            }
        }
        widgetWebView.onOpenURL = { [weak self] url in
            self?.onOpenURL?(url)
        }
        widgetWebView.onLoadFailed = { [weak self] in
            self?.setFallbackVisible(true)
        }
    }

    private func updateContentHeight(_ height: CGFloat) {
        guard height != contentHeight else { return }
        contentHeight = height
        contentHeightConstraint?.constant = height
        onHeightChange?(UX.cellHeight(contentHeight: height))
    }

    private func setFallbackVisible(_ isVisible: Bool) {
        fallbackView.isHidden = !isVisible
        widgetWebView.isHidden = isVisible
        if isVisible {
            updateContentHeight(UX.defaultContentHeight)
        }
    }

    private func makeMenu() -> UIMenu {
        let views = UIMenu(options: .displayInline, children: [
            makeViewAction(title: PoCStrings.matches, view: .matches),
            makeViewAction(title: PoCStrings.results, view: .fixtures),
            makeViewAction(title: PoCStrings.table, view: .table)
        ])
        let hide = UIAction(title: PoCStrings.hideWidget,
                            image: UIImage(named: StandardImageIdentifiers.Large.delete),
                            attributes: .destructive) { [weak self] _ in
            self?.onHide?()
        }
        return UIMenu(children: [views, makeScenarioMenu(), hide])
    }

    /// PoC only: reloads the web content with one of the widget's design scenarios, for demos.
    private func makeScenarioMenu() -> UIMenu {
        let current = effectiveConfiguration?.activeScenario
        let actions = ([""] + WrexhamWidgetConfiguration.demoScenarios).map { scenario in
            UIAction(title: scenario.isEmpty ? PoCStrings.realData : scenario,
                     state: scenario == current ? .on : .off) { [weak self] _ in
                guard let self else { return }
                self.selectedScenario = scenario
                self.setFallbackVisible(false)
                self.loadWidget()
                self.menuButton.menu = self.makeMenu()
            }
        }
        return UIMenu(title: PoCStrings.scenario, children: actions)
    }

    /// Only Matches exists in the iOS web content so far; the other views are listed to show the menu's shape.
    private func makeViewAction(title: String, view: WrexhamWidgetView) -> UIAction {
        return UIAction(title: title,
                        attributes: view == .matches ? [] : .disabled,
                        state: view == selectedView ? .on : .off) { [weak self] _ in
            guard let self else { return }
            self.selectedView = view
            self.widgetWebView.show(view: view)
            self.menuButton.menu = self.makeMenu()
        }
    }

    @objc
    private func didTapRefresh() {
        setFallbackVisible(false)
        widgetWebView.reload()
    }

    // MARK: - ThemeApplicable

    func applyTheme(theme: Theme) {
        cardView.backgroundColor = theme.colors.layer5
        contentView.layer.shadowRadius = HomepageUX.shadowRadius
        contentView.layer.shadowOffset = HomepageUX.shadowOffset
        contentView.layer.shadowColor = theme.colors.shadowDefault.cgColor
        contentView.layer.shadowOpacity = HomepageUX.shadowOpacity
        titleLabel.textColor = theme.colors.textPrimary
        menuButton.tintColor = theme.colors.iconPrimary
        separatorView.backgroundColor = theme.colors.borderPrimary
        fallbackTitleLabel.textColor = theme.colors.textPrimary
        fallbackBodyLabel.textColor = theme.colors.textSecondary
        widgetWebView.applyInterfaceStyle(theme.type.getInterfaceStyle())
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        contentView.layer.shadowPath = UIBezierPath(roundedRect: contentView.bounds,
                                                    cornerRadius: UX.cornerRadius).cgPath
    }
}
