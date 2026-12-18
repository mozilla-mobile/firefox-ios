// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit

/// The `ThemeManager` will be responsible for providing the theme throughout the app
@MainActor
public final class DefaultThemeManager: ThemeManager, Notifiable {
    // These have been carried over from the legacy system to maintain backwards compatibility
    enum ThemeKeys {
        static let themeName = "prefKeyThemeName"
        static let systemThemeIsOn = "prefKeySystemThemeSwitchOnOff"

        enum AutomaticBrightness {
            static let isOn = "prefKeyAutomaticSwitchOnOff"
            static let thresholdValue = "prefKeyAutomaticSliderValue"
        }

        enum NightMode {
            static let isOn = "profile.NightModeStatus"
        }
    }

    // MARK: - Variables

    /// A single instance is used for the appearance proxies so their value never changes on a theme switch.
    /// Below iOS 26, changing the proxy tint while the system find navigator exists makes the keyboard
    /// re-apply it on every render config update and recurse until the stack overflows.
    private static let novaSelectedTextTint: UIColor = {
        let light = NovaLightTheme().colors.actionPrimary
        let dark = NovaDarkTheme().colors.actionPrimary
        return UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light }
    }()

    private var windows: [WindowUUID: UIWindow] = [:]
    private var privateBrowsingState: [WindowUUID: Bool] = [:]
    private var allWindowUUIDs: [WindowUUID] { return Array(windows.keys) }
    public let notificationCenter: NotificationProtocol

    private var userDefaults: UserDefaultsInterface
    private var mainQueue: DispatchQueueInterface
    private var sharedContainerIdentifier: String

    private var isNovaDesignOnClosure: () -> Bool
    private var isPrivateThemeOverrideEnabledClosure: () -> Bool

    private var nightModeIsOn: Bool {
        return userDefaults.bool(forKey: ThemeKeys.NightMode.isOn)
    }

    public var systemThemeIsOn: Bool {
        return userDefaults.bool(forKey: ThemeKeys.systemThemeIsOn)
    }

    public var automaticBrightnessIsOn: Bool {
        return userDefaults.bool(forKey: ThemeKeys.AutomaticBrightness.isOn)
    }

    public var automaticBrightnessValue: Float {
        return userDefaults.float(forKey: ThemeKeys.AutomaticBrightness.thresholdValue)
    }

    public var isNovaDesignOn: Bool {
        return isNovaDesignOnClosure()
    }

    public var isPrivateThemeOverrideEnabled: Bool {
        return isPrivateThemeOverrideEnabledClosure()
    }

    // MARK: - Initializers

    public init(
        userDefaults: UserDefaultsInterface = UserDefaults.standard,
        notificationCenter: NotificationProtocol = NotificationCenter.default,
        mainQueue: DispatchQueueInterface = DispatchQueue.main,
        sharedContainerIdentifier: String,
        isNovaDesignOnClosure: @escaping () -> Bool = { false },
        isPrivateThemeOverrideEnabledClosure: @escaping () -> Bool = { false }
    ) {
        self.userDefaults = userDefaults
        self.notificationCenter = notificationCenter
        self.mainQueue = mainQueue
        self.sharedContainerIdentifier = sharedContainerIdentifier
        self.isNovaDesignOnClosure = isNovaDesignOnClosure
        self.isPrivateThemeOverrideEnabledClosure = isPrivateThemeOverrideEnabledClosure

        self.userDefaults.register(defaults: [
            ThemeKeys.systemThemeIsOn: true,
            ThemeKeys.NightMode.isOn: false
        ])

        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: [UIScreen.brightnessDidChangeNotification,
                        UIApplication.didBecomeActiveNotification]
        )
    }

    // MARK: - Theming general functions
    @MainActor
    public func getCurrentTheme(for window: WindowUUID?) -> Theme {
        guard let window else {
            assertionFailure("Attempt to get the theme for a nil window UUID.")
            return DarkTheme()
        }

        return getThemeFrom(type: determineThemeType(for: window))
    }

    public func resolvedTheme(with shouldShowPrivateTheme: Bool) -> Theme {
        return getThemeFrom(type: shouldShowPrivateTheme ? .privateMode : determineUserTheme(for: nil))
    }

    @MainActor
    public func applyThemeUpdatesToWindows() {
        allWindowUUIDs.forEach { windowUUID in
            applyThemeChanges(for: windowUUID, using: determineThemeType(for: windowUUID))
        }
    }

    /// Skipped while the scene is in the background, where iOS flips its appearance to take app switcher snapshots.
    /// `didBecomeActiveNotification` reapplies the theme on return.
    @MainActor
    public func systemAppearanceDidChange(for window: WindowUUID) {
        guard systemThemeIsOn,
              let windowScene = windows[window]?.windowScene,
              windowScene.activationState != .background
        else { return }
        applyThemeChanges(for: window, using: determineThemeType(for: window))
    }

    // MARK: - Manual theme functions
    public func setManualTheme(to newTheme: ThemeType) {
        updateSavedTheme(to: newTheme)
        applyThemeUpdatesToWindows()
    }

    public func getUserManualTheme() -> ThemeType {
        guard let savedThemeDescription = userDefaults.string(forKey: ThemeKeys.themeName),
              let savedTheme = ThemeType(rawValue: savedThemeDescription)
        else { return getThemeTypeBasedOnSystem() }

        return savedTheme
    }

    // MARK: - System theme functions
    public func setSystemTheme(isOn: Bool) {
        userDefaults.set(isOn, forKey: ThemeKeys.systemThemeIsOn)
        applyThemeUpdatesToWindows()
    }

    private func getThemeTypeBasedOnSystem(for window: WindowUUID? = nil) -> ThemeType {
        let traitCollection = windowScene(for: window)?.traitCollection ?? UITraitCollection.current
        return traitCollection.userInterfaceStyle == .dark ? ThemeType.dark : ThemeType.light
    }

    // MARK: - Private theme functions
    public func setPrivateTheme(isOn: Bool, for window: WindowUUID) {
        guard getPrivateThemeIsOn(for: window) != isOn else { return }
        privateBrowsingState[window] = isOn
        applyThemeChanges(for: window, using: determineThemeType(for: window))
    }

    public func getPrivateThemeIsOn(for window: WindowUUID) -> Bool {
        return privateBrowsingState[window] ?? false
    }

    // MARK: - Automatic brightness theme functions
    public func setAutomaticBrightness(isOn: Bool) {
        guard automaticBrightnessIsOn != isOn else { return }
        userDefaults.set(isOn, forKey: ThemeKeys.AutomaticBrightness.isOn)
        applyThemeUpdatesToWindows()
    }

    public func setAutomaticBrightnessValue(_ value: Float) {
        userDefaults.set(value, forKey: ThemeKeys.AutomaticBrightness.thresholdValue)
        applyThemeUpdatesToWindows()
    }

    private func getThemeTypeBasedOnBrightness(for window: WindowUUID?) -> ThemeType {
        guard let screen = windowScene(for: window)?.screen else { return getUserManualTheme() }
        return Float(screen.brightness) < automaticBrightnessValue ? .dark : .light
    }

    // MARK: - Window specific functions
    public func windowNonspecificTheme() -> Theme {
        switch getUserManualTheme() {
        case .dark, .nightMode, .privateMode: return getThemeFrom(type: .dark)
        case .light: return getThemeFrom(type: .light)
        }
    }

    public func windowDidClose(uuid: WindowUUID) {
        windows.removeValue(forKey: uuid)
    }

    public func setWindow(_ window: UIWindow, for uuid: WindowUUID) {
        windows[uuid] = window
        updateSavedTheme(to: getUserManualTheme())
        applyThemeChanges(for: uuid, using: determineThemeType(for: uuid))
        observeSystemAppearanceChanges(of: window.windowScene, for: uuid)
    }

    // MARK: - Private helper methods

    /// Windows pin `overrideUserInterfaceStyle`, so only their scene's traits follow the system appearance.
    /// Below iOS 17 the app's scene delegate forwards `windowScene(_:didUpdate:interfaceOrientation:traitCollection:)`.
    private func observeSystemAppearanceChanges(of windowScene: UIWindowScene?, for window: WindowUUID) {
        guard #available(iOS 17.0, *), let windowScene else { return }
        windowScene.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { [weak self] (_: UIWindowScene, _) in
            self?.systemAppearanceDidChange(for: window)
        }
    }

    private func updateSavedTheme(to newTheme: ThemeType) {
        userDefaults.set(newTheme.rawValue, forKey: ThemeKeys.themeName)
    }

    @MainActor
    private func applyThemeChanges(for window: WindowUUID, using newTheme: ThemeType) {
        // Overwrite the user interface style on the window attached to our scene
        // once we have multiple scenes we need to update all of them
        let theme = self.getCurrentTheme(for: window)
        let style = theme.type.getInterfaceStyle()
        self.windows[window]?.overrideUserInterfaceStyle = style
        // Nova only: highlighted text purple tint.
        let selectedTextTint = theme.isNova ? Self.novaSelectedTextTint : nil
        UITextField.appearance().tintColor = selectedTextTint
        UITextView.appearance().tintColor = selectedTextTint
        notifyCurrentThemeDidChange(for: window)
    }

    @MainActor
    private func notifyCurrentThemeDidChange(for window: WindowUUID) {
        notificationCenter.post(
            name: .ThemeDidChange,
            withUserInfo: window.userInfo
        )
    }

    private func determineThemeType(for window: WindowUUID) -> ThemeType {
        if getPrivateThemeIsOn(for: window) { return .privateMode }
        return determineUserTheme(for: window)
    }

    private func determineUserTheme(for window: WindowUUID?) -> ThemeType {
        if systemThemeIsOn { return getThemeTypeBasedOnSystem(for: window) }
        if automaticBrightnessIsOn { return getThemeTypeBasedOnBrightness(for: window) }

        return getUserManualTheme()
    }

    /// Returns the scene of the given window, or of any tracked window if that one is unknown or nil.
    private func windowScene(for window: WindowUUID?) -> UIWindowScene? {
        if let window, let scene = windows[window]?.windowScene { return scene }
        return windows.values.lazy.compactMap { $0.windowScene }.first
    }

    private func getThemeFrom(type: ThemeType) -> Theme {
        if isNovaDesignOn, let novaTheme = novaTheme(for: type) {
            return novaTheme
        }

        switch type {
        case .light:
            return LightTheme()
        case .dark:
            return DarkTheme()
        case .nightMode:
            return NightModeTheme()
        case .privateMode:
            return PrivateModeTheme()
        }
    }

    private func novaTheme(for type: ThemeType) -> Theme? {
        switch type {
        case .light:
            return NovaLightTheme()
        case .dark:
            return NovaDarkTheme()
        case .nightMode:
            return NovaNightModeTheme()
        case .privateMode:
            return NovaPrivateTheme()
        }
    }

    // MARK: - Notifiable

    public func handleNotifications(_ notification: Notification) {
        switch notification.name {
        case UIScreen.brightnessDidChangeNotification,
            UIApplication.didBecomeActiveNotification:
            ensureMainThread {
                self.applyThemeUpdatesToWindows()
            }
        default:
            return
        }
    }
}
