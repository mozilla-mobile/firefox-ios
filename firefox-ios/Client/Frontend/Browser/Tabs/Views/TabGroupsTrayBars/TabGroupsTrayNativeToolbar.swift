// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI
import UIKit

@MainActor
final class TabGroupsTrayNativeToolbar: NSObject {
    /// Bar items size custom views from `sizeThatFits`, so the selector reports the width it should fill.
    final class PanelSelector: UISegmentedControl {
        var preferredWidth: CGFloat? {
            didSet {
                guard preferredWidth != oldValue else { return }
                invalidateIntrinsicContentSize()
                sizeToFit()
            }
        }

        override var intrinsicContentSize: CGSize {
            var size = super.intrinsicContentSize
            size.width = preferredWidth ?? size.width
            return size
        }

        override func sizeThatFits(_ size: CGSize) -> CGSize {
            var size = super.sizeThatFits(size)
            size.width = preferredWidth ?? size.width
            return size
        }
    }

    fileprivate static let panels: [TabTrayPanelType] = [.privateTabs, .tabs, .syncedTabs]

    let panelSelector = PanelSelector(items: ["", "", ""])
    private(set) var items: [UIBarButtonItem] = []
    private let onAction: (TabGroupsTrayBarAction) -> Void
    private var leadingAction: TabGroupsTrayBarAction = .addTab

    private lazy var leadingButton = UIBarButtonItem(image: nil,
                                                     style: .plain,
                                                     target: self,
                                                     action: #selector(leadingButtonTapped))
    private lazy var doneButton = UIBarButtonItem(image: nil,
                                                  style: .plain,
                                                  target: self,
                                                  action: #selector(done))
    private lazy var reviewButton = UIBarButtonItem(title: nil,
                                                    style: .plain,
                                                    target: self,
                                                    action: #selector(showSelections))
    private lazy var panelItem: UIBarButtonItem = {
        guard #available(iOS 26.0, *) else { return UIBarButtonItem(customView: panelSelector) }
        return UIBarButtonItem(customView: TabGroupsTrayGlassPanel { [weak self] in self?.onAction(.selectPanel($0)) })
    }()
    private let leadingSpace = UIBarButtonItem(systemItem: .flexibleSpace)
    private let trailingSpace = UIBarButtonItem(systemItem: .flexibleSpace)

    init(onAction: @escaping (TabGroupsTrayBarAction) -> Void) {
        self.onAction = onAction
        super.init()
        panelSelector.apportionsSegmentWidthsByContent = true
        panelSelector.accessibilityIdentifier = AccessibilityIdentifiers.TabGroups.Tray.panelSelector
        panelSelector.addTarget(self, action: #selector(selectPanel), for: .valueChanged)
        doneButton.accessibilityIdentifier = AccessibilityIdentifiers.TabGroups.Tray.done
        reviewButton.accessibilityIdentifier = AccessibilityIdentifiers.TabGroups.Tray.showSelections
    }

    func update(viewModel: TabGroupsTrayBarViewModel, syncTabsTitle: String? = nil) {
        configurePanels(viewModel: viewModel)
        configureButtons(viewModel: viewModel, syncTabsTitle: syncTabsTitle)

        guard viewModel.selectedTabCount != nil else {
            items = [leadingButton, leadingSpace, panelItem, trailingSpace, doneButton]
            return
        }
        reviewButton.title = viewModel.selectionReviewTitle
        reviewButton.accessibilityLabel = viewModel.selectionReviewTitle
        reviewButton.isEnabled = viewModel.hasSelectedTabs
        reviewButton.tintColor = UIColor(viewModel.colors.primaryText)
        items = [leadingSpace, reviewButton, trailingSpace]
    }

    /// Stretches the selector across `availableWidth`, leaving room for a button and its spacing on each side.
    /// Returns whether the width changed, since the bar only measures its items when they are set.
    @discardableResult
    func updateLayout(availableWidth: CGFloat?) -> Bool {
        let reservedWidth = 2 * (TabGroupsTrayBarMetrics.glassButtonSize + 2 * TabGroupsTrayBarMetrics.bottomBarInset)
        let oldWidth = panelSelector.preferredWidth
        panelSelector.preferredWidth = availableWidth.flatMap { $0 > reservedWidth ? $0 - reservedWidth : nil }
        if #available(iOS 26.0, *) {
            (panelItem.customView as? TabGroupsTrayGlassPanel)?.preferredWidth = panelSelector.preferredWidth
        }
        return panelSelector.preferredWidth != oldWidth
    }

    private func configurePanels(viewModel: TabGroupsTrayBarViewModel) {
        let titles = TabGroupsTrayNativeToolbar.panels.map(\.label)
        for (index, title) in titles.enumerated() {
            panelSelector.setTitle(title, forSegmentAt: index)
        }
        panelSelector.selectedSegmentIndex = Self.panels.firstIndex(of: viewModel.selectedPanel) ?? 1
        panelSelector.selectedSegmentTintColor = UIColor(viewModel.colors.selectedPanelBackground)
        panelSelector.setTitleTextAttributes([.foregroundColor: UIColor(viewModel.colors.secondaryText)], for: .normal)
        panelSelector.setTitleTextAttributes([.foregroundColor: UIColor(viewModel.colors.primaryText)], for: .selected)
        panelSelector.sizeToFit()
        if #available(iOS 26.0, *) {
            (panelItem.customView as? TabGroupsTrayGlassPanel)?.update(viewModel: viewModel)
        }
    }

    private func configureButtons(viewModel: TabGroupsTrayBarViewModel, syncTabsTitle: String?) {
        let showsSync = syncTabsTitle != nil
        leadingAction = showsSync ? .syncTabs : .addTab
        leadingButton.accessibilityLabel = syncTabsTitle ?? viewModel.addTabAccessibilityLabel
        leadingButton.accessibilityIdentifier = showsSync
            ? AccessibilityIdentifiers.TabTray.syncTabsButton
            : AccessibilityIdentifiers.TabGroups.Tray.addTab
        let leadingImageName = showsSync
            ? StandardImageIdentifiers.Large.arrowClockwise
            : StandardImageIdentifiers.Large.plus
        leadingButton.image = UIImage(named: leadingImageName)?.withRenderingMode(.alwaysTemplate)
        leadingButton.tintColor = UIColor(viewModel.colors.primaryText)
        doneButton.accessibilityLabel = viewModel.doneAccessibilityLabel
        if #available(iOS 26.0, *) {
            doneButton.style = .prominent
            doneButton.tintColor = UIColor(viewModel.activeTint)
            doneButton.image = UIImage(named: StandardImageIdentifiers.Large.checkmark)?
                .withTintColor(UIColor(viewModel.colors.onEmphasis), renderingMode: .alwaysOriginal)
        } else {
            doneButton.tintColor = UIColor(viewModel.colors.plainDoneTint ?? viewModel.activeTint)
            doneButton.image = UIImage(systemName: "checkmark.circle.fill")
        }
    }

    @objc private func leadingButtonTapped() { onAction(leadingAction) }
    @objc private func done() { onAction(.done) }
    @objc private func showSelections() { onAction(.showSelections) }

    @objc private func selectPanel() {
        let index = panelSelector.selectedSegmentIndex
        guard Self.panels.indices.contains(index) else { return }
        onAction(.selectPanel(Self.panels[index]))
    }
}

@available(iOS 26.0, *)
final class TabGroupsTrayGlassPanel: UIVisualEffectView {
    let buttons: [UIButton]
    let selectionIndicator = UIView()
    private let stack = UIStackView()
    private var selectedIndex = 1
    private var panOffset: CGFloat?
    private lazy var widthConstraint = widthAnchor.constraint(equalToConstant: 0)
    var preferredWidth: CGFloat? {
        didSet {
            guard preferredWidth != oldValue else { return }
            if let preferredWidth {
                widthConstraint.constant = preferredWidth
                widthConstraint.isActive = true
            } else {
                widthConstraint.isActive = false
            }
            invalidateIntrinsicContentSize()
            sizeToFit()
        }
    }

    override var intrinsicContentSize: CGSize {
        let naturalWidth = buttons.reduce(CGFloat.zero) { $0 + $1.intrinsicContentSize.width }
        return CGSize(width: preferredWidth ?? naturalWidth, height: TabGroupsTrayBarMetrics.panelHeight)
    }

    init(onSelect: @escaping (TabTrayPanelType) -> Void) {
        buttons = TabGroupsTrayNativeToolbar.panels.enumerated().map { index, panel in
            let button = UIButton(configuration: .plain())
            button.isAccessibilityElement = true
            button.tag = index
            button.accessibilityIdentifier = AccessibilityIdentifiers.TabGroups.Tray.panel("\(panel)")
            button.addAction(UIAction { action in
                guard let sender = action.sender as? UIButton else { return }
                onSelect(TabGroupsTrayNativeToolbar.panels[sender.tag])
            }, for: .touchUpInside)
            button.titleLabel?.adjustsFontForContentSizeCategory = true
            return button
        }
        super.init(effect: nil)
        accessibilityElements = buttons
        translatesAutoresizingMaskIntoConstraints = false
        cornerConfiguration = .capsule()
        selectionIndicator.isUserInteractionEnabled = false
        selectionIndicator.cornerConfiguration = .capsule()
        contentView.addSubview(selectionIndicator)
        buttons.forEach { stack.addArrangedSubview($0) }
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: TabGroupsTrayBarMetrics.panelHeight),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePanGesture(_:)))
        pan.maximumNumberOfTouches = 1
        contentView.addGestureRecognizer(pan)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let direction: UISemanticContentAttribute = effectiveUserInterfaceLayoutDirection == .rightToLeft
            ? .forceRightToLeft : .forceLeftToRight
        if stack.semanticContentAttribute != direction { stack.semanticContentAttribute = direction }
        contentView.layoutIfNeeded()
        guard panOffset == nil else { return }
        let frame = selectionFrame(for: buttons[selectedIndex])
        guard !frame.isEmpty, !frame.isNull else { return }
        selectionIndicator.frame = frame
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        intrinsicContentSize
    }

    func update(viewModel: TabGroupsTrayBarViewModel) {
        let titles = TabGroupsTrayNativeToolbar.panels.map(\.label)
        selectedIndex = TabGroupsTrayNativeToolbar.panels.firstIndex(of: viewModel.selectedPanel) ?? 1
        selectionIndicator.backgroundColor = UIColor(viewModel.colors.selectedPanelBackground)
        for (index, button) in buttons.enumerated() {
            button.isSelected = index == selectedIndex
            button.accessibilityLabel = titles[index]
            var configuration = UIButton.Configuration.plain()
            configuration.title = titles[index]
            let weight: UIFont.Weight = button.isSelected ? .semibold : .medium
            configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                var attributes = attributes
                attributes.font = DefaultDynamicFontHelper.preferredFont(
                    withTextStyle: .subheadline,
                    size: 15,
                    weight: weight)
                return attributes
            }
            configuration.baseForegroundColor = UIColor(button.isSelected
                                                        ? viewModel.colors.primaryText
                                                        : viewModel.colors.secondaryText)
            configuration.background.backgroundColor = .clear
            configuration.cornerStyle = .capsule
            button.configuration = configuration
        }
        invalidateIntrinsicContentSize()
        sizeToFit()
        setNeedsLayout()
    }

    func handlePan(state: UIGestureRecognizer.State, location: CGPoint) {
        switch state {
        case .began:
            layoutIfNeeded()
            guard !selectionIndicator.bounds.isEmpty else { return }
            let offset = selectionIndicator.frame.contains(location) ? selectionIndicator.center.x - location.x : 0
            panOffset = offset
            moveSelection(to: location.x + offset)
        case .changed:
            guard let panOffset else { return }
            moveSelection(to: location.x + panOffset)
        case .ended:
            guard let panOffset else { return }
            moveSelection(to: location.x + panOffset)
            let index = buttons.indices.min {
                abs(selectionFrame(for: buttons[$0]).midX - selectionIndicator.center.x)
                    < abs(selectionFrame(for: buttons[$1]).midX - selectionIndicator.center.x)
            } ?? selectedIndex
            self.panOffset = nil
            selectedIndex = index
            setNeedsLayout()
            layoutIfNeeded()
            buttons[index].sendActions(for: .touchUpInside)
        case .cancelled, .failed:
            guard panOffset != nil else { return }
            panOffset = nil
            setNeedsLayout()
            layoutIfNeeded()
        default: break
        }
    }

    @objc private func handlePanGesture(_ gesture: UIPanGestureRecognizer) {
        handlePan(state: gesture.state, location: gesture.location(in: contentView))
    }

    private func moveSelection(to centerX: CGFloat) {
        let centers = buttons.map { selectionFrame(for: $0).midX }
        guard let minX = centers.min(), let maxX = centers.max() else { return }
        selectionIndicator.center.x = min(max(centerX, minX), maxX)
    }

    private func selectionFrame(for button: UIButton) -> CGRect {
        button.convert(button.bounds, to: contentView)
    }
}
