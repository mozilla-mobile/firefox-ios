// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import Shared
import ComponentLibrary

final class ContentBlockerSettingViewController: SettingsTableViewController {
    private enum UX {
        static let buttonContentInsets = NSDirectionalEdgeInsets(top: 12, leading: 0, bottom: 12, trailing: 0)
    }

    private lazy var linkButton: LinkButton = .build()
    let prefs: Prefs
    var currentBlockingStrength: BlockingStrength

    init(windowUUID: WindowUUID,
         prefs: Prefs,
         isShownFromSettings: Bool = true) {
        self.prefs = prefs

        currentBlockingStrength = prefs.stringForKey(ContentBlockingConfig.Prefs.StrengthKey).flatMap({
            BlockingStrength(rawValue: $0)
        }) ?? .basic

        super.init(style: .grouped, windowUUID: windowUUID)

        self.title = .SettingsTrackingProtectionSectionName

        if !isShownFromSettings {
            navigationItem.rightBarButtonItem = UIBarButtonItem(
                title: .AppSettingsDone,
                style: .plain,
                target: self,
                action: #selector(done))
            if #available(iOS 26.0, *) {
                navigationItem.rightBarButtonItem?.tintColor = currentTheme().colors.textPrimary
            }
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        applyTheme()
        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: [UIContentSizeCategory.didChangeNotification]
        )
    }

    override func didRotate(from fromInterfaceOrientation: UIInterfaceOrientation) {
        tableView.reloadData()
    }

    override func generateSettings() -> [SettingSection] {
        let strengthSetting: [CheckmarkSetting] = BlockingStrength.allOptions.map { option in
            let id = BlockingStrength.accessibilityId(for: option)
            let setting = CheckmarkSetting(
                title: NSAttributedString(string: option.settingTitle),
                style: .leftSide,
                subtitle: NSAttributedString(string: option.settingSubtitle),
                accessibilityIdentifier: id,
                isChecked: { [weak self] in
                    return option == self?.currentBlockingStrength
                },
                onChecked: { [weak self] in
                    guard let self else { return }
                    let previousOption = currentBlockingStrength

                    currentBlockingStrength = option
                    prefs.setString(currentBlockingStrength.rawValue,
                                    forKey: ContentBlockingConfig.Prefs.StrengthKey)
                    TabContentBlocker.prefsChanged()
                    tableView.reloadData()

                    recordEventOnChecked(option: option, fromOption: previousOption)
                })

            let uuid = windowUUID
            setting.onAccessoryButtonTapped = { [weak self] in
                let vc = TPAccessoryInfo(windowUUID: uuid)
                vc.isStrictMode = option == .strict
                self?.navigationController?.pushViewController(vc, animated: true)
            }

            if self.prefs.boolForKey(ContentBlockingConfig.Prefs.EnabledKey) == false {
                setting.enabled = false
            }
            return setting
        }

        var sections: [SettingSection] = []

        if let profile {
            let enabledSetting = BoolSetting(
                prefs: profile.prefs,
                prefKey: ContentBlockingConfig.Prefs.EnabledKey,
                defaultValue: ContentBlockingConfig.Defaults.NormalBrowsing,
                attributedTitleText: NSAttributedString(string: .TrackingProtectionEnableTitle)) { [weak self] enabled in
                    TabContentBlocker.prefsChanged()
                    strengthSetting.forEach { item in
                        item.enabled = enabled
                    }
                    self?.tableView.reloadData()
                    TelemetryWrapper.recordEvent(category: .action,
                                                 method: .tap,
                                                 object: .trackingProtectionMenu,
                                                 extras: [TelemetryWrapper.EventExtraKey.etpEnabled.rawValue: enabled] )
            }

            let firstSection = SettingSection(
                title: nil,
                footerTitle: NSAttributedString(string: .TrackingProtectionCellFooter),
                children: [enabledSetting]
            )
            sections.append(firstSection)
        }

        let optionalFooterTitle = NSAttributedString(string: .TrackingProtectionLevelFooterStrict)

        // The bottom of the block lists section has a More Info button, implemented as a custom footer view,
        // SettingSection needs footerTitle set to create a footer, which we then override the view for.
        let blockListsTitle: String = .TrackingProtectionOptionProtectionLevelTitle
        let secondSection = SettingSection(
            title: NSAttributedString(string: blockListsTitle),
            footerTitle: optionalFooterTitle,
            children: strengthSetting
        )
        sections.append(secondSection)

        return sections
    }

    private func recordEventOnChecked(option: BlockingStrength, fromOption: BlockingStrength) {
        SettingsTelemetry().changedSetting("ETP-strength", to: option.rawValue, from: fromOption.rawValue)

        if option == .strict {
            TelemetryWrapper.recordEvent(
                category: .action,
                method: .tap,
                object: .trackingProtectionMenu,
                extras: [TelemetryWrapper.EventExtraKey.etpSetting.rawValue: option.rawValue]
            )
        } else {
            TelemetryWrapper.recordEvent(
                category: .action,
                method: .tap,
                object: .trackingProtectionMenu,
                extras: [TelemetryWrapper.EventExtraKey.etpSetting.rawValue: "standard"]
            )
        }
    }

    // The first section header gets a More Info link
    override func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        let _defaultFooter = super.tableView(
            tableView,
            viewForFooterInSection: section
        ) as? ThemedTableSectionHeaderFooterView
        guard let defaultFooter = _defaultFooter else { return nil }

        if section == 0 {
            let linkButtonViewModel = LinkButtonViewModel(
                title: .TrackerProtectionLearnMore,
                a11yIdentifier: AccessibilityIdentifiers.Settings.ContentBlocker.title,
                font: FXFontStyles.Regular.caption1.scaledFont(),
                contentInsets: UX.buttonContentInsets
            )
            linkButton.configure(viewModel: linkButtonViewModel)

            linkButton.addTarget(self, action: #selector(moreInfoTapped), for: .touchUpInside)

            defaultFooter.stackView.addArrangedSubview(linkButton)

            return defaultFooter
        }

        if currentBlockingStrength == .basic {
            return nil
        }

        return defaultFooter
    }

    override func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        return UITableView.automaticDimension
    }

    @objc
    func moreInfoTapped() {
        let viewController = SettingsContentViewController(
            windowUUID: windowUUID,
            shouldUsePrivateOverride: true,
            shouldBeInPrivateTheme: false
        )
        viewController.url = SupportUtils.URLForTopic("tracking-protection-ios")
        navigationController?.pushViewController(viewController, animated: true)
    }

    @objc
    func done() {
        settingsDelegate?.didFinish()
    }

    // MARK: - ThemeApplicable
    override func applyTheme() {
        super.applyTheme()
        let currentTheme = currentTheme()
        linkButton.applyTheme(theme: currentTheme)
    }

    // MARK: - Notifiable
    override func handleNotifications(_ notification: Notification) {
        super.handleNotifications(notification)

        switch notification.name {
        case UIContentSizeCategory.didChangeNotification:
            ensureMainThread {
                self.tableView.reloadData()
            }
        default:
            break
        }
    }
}
