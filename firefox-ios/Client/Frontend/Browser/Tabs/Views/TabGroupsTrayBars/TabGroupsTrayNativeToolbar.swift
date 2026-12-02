// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI
import UIKit

@MainActor
final class TabGroupsTrayNativeToolbar: NSObject {
    fileprivate static let panels: [TabTrayPanelType] = [.privateTabs, .tabs, .syncedTabs]

    final class GlassButtonContainer: UIView {
        let button = UIButton()

        init() {
            let size = TabGroupsTrayBarMetrics.glassButtonSize
            super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
            button.frame = bounds
            button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(button)
            accessibilityElements = [button]
            translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                widthAnchor.constraint(equalToConstant: size),
                heightAnchor.constraint(equalToConstant: size)
            ])
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }

    @available(iOS 26.0, *)
    final class GlassRow: UIStackView {
        let panel: TabGroupsTrayGlassPanel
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

        init(panel: TabGroupsTrayGlassPanel) {
            self.panel = panel
            super.init(frame: .zero)
            spacing = TabGroupsTrayBarMetrics.bottomBarSpacing
            alignment = .center
            translatesAutoresizingMaskIntoConstraints = false
            heightAnchor.constraint(equalToConstant: TabGroupsTrayBarMetrics.glassButtonSize).isActive = true
        }

        required init(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override var intrinsicContentSize: CGSize {
            let width = panel.intrinsicContentSize.width
                + 2 * (TabGroupsTrayBarMetrics.glassButtonSize + spacing)
            return CGSize(width: preferredWidth ?? width, height: TabGroupsTrayBarMetrics.glassButtonSize)
        }

        override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

        func update(leading: UIView, done: UIView) {
            let views = [leading, panel, done]
            accessibilityElements = views
            guard arrangedSubviews != views else { return }
            arrangedSubviews.forEach { $0.removeFromSuperview() }
            views.forEach { addArrangedSubview($0) }
        }
    }

    final class PanelSelector: UISegmentedControl {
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

    let panelSelector = PanelSelector(items: ["", "", ""])
    private(set) var items: [UIBarButtonItem] = []
    private let onAction: (TabGroupsTrayBarAction) -> Void
    private var buttonSize = TabGroupsTrayBarMetrics.buttonSize
    private var leadingAction: TabGroupsTrayBarAction = .addTab

    private lazy var leadingButton = UIBarButtonItem(image: nil,
                                                     style: .plain,
                                                     target: self,
                                                     action: #selector(leadingButtonTapped))
    private lazy var doneButton = UIBarButtonItem(image: UIImage(named: StandardImageIdentifiers.Large.checkmark),
                                                  style: .plain,
                                                  target: self,
                                                  action: #selector(done))
    private lazy var reviewButton = UIBarButtonItem(title: nil,
                                                    style: .plain,
                                                    target: self,
                                                    action: #selector(showSelections))
    private lazy var panelItem = UIBarButtonItem(customView: panelSelector)
    private var glassPanelItem: UIBarButtonItem?
    private var glassRowItem: UIBarButtonItem?
    private let leadingSpace = UIBarButtonItem(systemItem: .flexibleSpace)
    private let trailingSpace = UIBarButtonItem(systemItem: .flexibleSpace)

    func makeHostedItems() -> [UIBarButtonItem] {
        guard #available(iOS 26.0, *),
              let glassPanelItem, items.contains(glassPanelItem),
              let panel = glassPanelItem.customView as? TabGroupsTrayGlassPanel,
              let leading = leadingButton.customView, let done = doneButton.customView else { return items }
        let row: GlassRow
        let item: UIBarButtonItem
        if let existingItem = glassRowItem, let existingRow = existingItem.customView as? GlassRow {
            row = existingRow
            item = existingItem
        } else {
            row = GlassRow(panel: panel)
            item = UIBarButtonItem(customView: row)
            item.hidesSharedBackground = true
            glassRowItem = item
        }
        row.update(leading: leading, done: done)
        row.preferredWidth = panel.preferredWidth.map {
            $0 + 2 * (TabGroupsTrayBarMetrics.glassButtonSize + TabGroupsTrayBarMetrics.bottomBarSpacing)
        }
        return [leadingSpace, item, trailingSpace]
    }

    init(onAction: @escaping (TabGroupsTrayBarAction) -> Void) {
        self.onAction = onAction
        super.init()
        panelSelector.translatesAutoresizingMaskIntoConstraints = false
        panelSelector.apportionsSegmentWidthsByContent = true
        panelSelector.accessibilityIdentifier = "tabGroupsTray.panelSelector"
        panelSelector.addTarget(self, action: #selector(selectPanel), for: .valueChanged)
        if #available(iOS 26.0, *) {
            panelItem.hidesSharedBackground = true
        }
        doneButton.accessibilityIdentifier = "tabGroupsTray.done"
        reviewButton.accessibilityIdentifier = "tabGroupsTray.showSelections"
    }

    func update(viewModel: TabGroupsTrayBarViewModel,
                usesGlassButtons: Bool,
                syncTabsTitle: String? = nil) {
        configurePanels(viewModel: viewModel)
        configureButtons(viewModel: viewModel,
                         usesGlassButtons: usesGlassButtons,
                         syncTabsTitle: syncTabsTitle)

        if viewModel.selectedTabCount != nil {
            reviewButton.title = viewModel.selectionReviewTitle
            reviewButton.accessibilityLabel = viewModel.selectionReviewTitle
            reviewButton.isEnabled = viewModel.hasSelectedTabs
            reviewButton.tintColor = UIColor(viewModel.colors.primaryText)
            if #available(iOS 26.0, *), usesGlassButtons {
                let button: UIButton
                if let existingButton = reviewButton.customView as? UIButton {
                    button = existingButton
                } else {
                    button = UIButton()
                    button.addTarget(self, action: #selector(showSelections), for: .touchUpInside)
                    reviewButton.customView = button
                }
                var configuration = UIButton.Configuration.clearGlass()
                configuration.title = viewModel.selectionReviewTitle
                configuration.baseForegroundColor = reviewButton.tintColor
                configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                    var attributes = attributes
                    attributes.font = DefaultDynamicFontHelper.preferredFont(
                        withTextStyle: .subheadline,
                        size: 15,
                        weight: .medium)
                    return attributes
                }
                button.configuration = configuration
                button.isAccessibilityElement = true
                button.isEnabled = viewModel.hasSelectedTabs
                button.accessibilityLabel = viewModel.selectionReviewTitle
                button.accessibilityIdentifier = reviewButton.accessibilityIdentifier
                button.sizeToFit()
                reviewButton.hidesSharedBackground = true
            } else {
                reviewButton.customView = nil
                if #available(iOS 26.0, *) { reviewButton.hidesSharedBackground = false }
            }
            items = [leadingSpace, reviewButton, trailingSpace]
        } else {
            items = standardItems(viewModel: viewModel, usesGlassButtons: usesGlassButtons)
        }
    }

    private func standardItems(viewModel: TabGroupsTrayBarViewModel, usesGlassButtons: Bool) -> [UIBarButtonItem] {
        let panel: UIBarButtonItem
        if #available(iOS 26.0, *), usesGlassButtons {
            panel = glassItem(viewModel: viewModel)
        } else {
            panel = panelItem
        }
        return [leadingButton, leadingSpace, panel, trailingSpace, doneButton]
    }

    @available(iOS 26.0, *)
    private func glassItem(viewModel: TabGroupsTrayBarViewModel) -> UIBarButtonItem {
        let panel: TabGroupsTrayGlassPanel
        let item: UIBarButtonItem
        if let existingItem = glassPanelItem, let existingPanel = existingItem.customView as? TabGroupsTrayGlassPanel {
            panel = existingPanel
            item = existingItem
        } else {
            panel = TabGroupsTrayGlassPanel { [weak self] in self?.onAction(.selectPanel($0)) }
            item = UIBarButtonItem(customView: panel)
            item.hidesSharedBackground = true
            glassPanelItem = item
        }
        panel.update(viewModel: viewModel)
        panel.preferredWidth = panelSelector.preferredWidth
        return item
    }

    func updateLayout(availableWidth: CGFloat?) {
        let reservedWidth = 2 * (buttonSize + TabGroupsTrayBarMetrics.bottomBarSpacing)
        let width: CGFloat?
        if let availableWidth, availableWidth > reservedWidth {
            width = availableWidth - reservedWidth
        } else {
            width = nil
        }
        panelSelector.preferredWidth = width
        if #available(iOS 26.0, *), let panel = glassPanelItem?.customView as? TabGroupsTrayGlassPanel {
            panel.preferredWidth = width
            (glassRowItem?.customView as? GlassRow)?.preferredWidth = width == nil ? nil : availableWidth
        }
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
    }

    private func configureButtons(viewModel: TabGroupsTrayBarViewModel,
                                  usesGlassButtons: Bool,
                                  syncTabsTitle: String?) {
        buttonSize = TabGroupsTrayBarMetrics.buttonSize
        let showsSync = syncTabsTitle != nil
        leadingAction = showsSync ? .syncTabs : .addTab
        leadingButton.accessibilityLabel = syncTabsTitle ?? viewModel.addTabAccessibilityLabel
        leadingButton.accessibilityIdentifier = showsSync
            ? AccessibilityIdentifiers.TabTray.syncTabsButton
            : "tabGroupsTray.addTab"
        let leadingImageName = showsSync
            ? StandardImageIdentifiers.Large.arrowClockwise
            : StandardImageIdentifiers.Large.plus
        leadingButton.image = UIImage(named: leadingImageName)?.withRenderingMode(.alwaysTemplate)
        doneButton.accessibilityLabel = viewModel.doneAccessibilityLabel
        leadingButton.style = .plain
        doneButton.style = .plain
        leadingButton.tintColor = UIColor(viewModel.colors.primaryText)
        doneButton.tintColor = UIColor(viewModel.colors.plainDoneTint ?? viewModel.activeTint)
        doneButton.image = UIImage(systemName: "checkmark.circle.fill")
        if #available(iOS 26.0, *), usesGlassButtons {
            buttonSize = TabGroupsTrayBarMetrics.glassButtonSize
            doneButton.style = .prominent
            doneButton.tintColor = UIColor(viewModel.activeTint)
            doneButton.image = UIImage(named: StandardImageIdentifiers.Large.checkmark)?
                .withTintColor(UIColor(viewModel.colors.onEmphasis), renderingMode: .alwaysOriginal)
            var leadingConfiguration = UIButton.Configuration.clearGlass()
            leadingConfiguration.image = leadingButton.image
            leadingConfiguration.baseForegroundColor = leadingButton.tintColor
            configureGlassButton(leadingButton, configuration: leadingConfiguration, action: #selector(leadingButtonTapped))
            var doneConfiguration = UIButton.Configuration.prominentClearGlass()
            doneConfiguration.image = doneButton.image
            doneConfiguration.baseBackgroundColor = doneButton.tintColor
            doneConfiguration.baseForegroundColor = UIColor(viewModel.colors.onEmphasis)
            configureGlassButton(doneButton, configuration: doneConfiguration, action: #selector(done))
        } else {
            leadingButton.customView = nil
            doneButton.customView = nil
            if #available(iOS 26.0, *) {
                leadingButton.hidesSharedBackground = false
                doneButton.hidesSharedBackground = false
            }
        }
    }

    @available(iOS 26.0, *)
    private func configureGlassButton(_ item: UIBarButtonItem, configuration: UIButton.Configuration, action: Selector) {
        let button: UIButton
        if let container = item.customView as? GlassButtonContainer {
            button = container.button
        } else {
            let container = GlassButtonContainer()
            button = container.button
            button.addTarget(self, action: action, for: .touchUpInside)
            item.customView = container
        }
        button.configuration = configuration
        button.isAccessibilityElement = true
        button.tintColor = item.tintColor
        button.accessibilityIdentifier = item.accessibilityIdentifier
        button.accessibilityLabel = item.accessibilityLabel
        item.hidesSharedBackground = true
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

    init(onSelect: @escaping (TabTrayPanelType) -> Void) {
        buttons = TabGroupsTrayNativeToolbar.panels.enumerated().map { index, panel in
            let button = UIButton(configuration: .plain())
            button.isAccessibilityElement = true
            button.tag = index
            button.accessibilityIdentifier = "tabGroupsTray.panel.\(panel)"
            button.addAction(UIAction { action in
                guard let sender = action.sender as? UIButton else { return }
                onSelect(TabGroupsTrayNativeToolbar.panels[sender.tag])
            }, for: .touchUpInside)
            button.titleLabel?.adjustsFontForContentSizeCategory = true
            return button
        }
        let glass = UIGlassEffect(style: .clear)
        glass.isInteractive = true
        super.init(effect: glass)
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
            heightAnchor.constraint(equalToConstant: TabGroupsTrayBarMetrics.glassButtonSize),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),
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

    override var intrinsicContentSize: CGSize {
        let naturalWidth = buttons.reduce(CGFloat.zero) { $0 + $1.intrinsicContentSize.width } + 8
        return CGSize(width: preferredWidth ?? naturalWidth, height: TabGroupsTrayBarMetrics.glassButtonSize)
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
        button.convert(button.bounds, to: contentView).insetBy(dx: 0, dy: 4)
    }
}
