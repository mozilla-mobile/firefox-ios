// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
@testable import Common

@MainActor
final class DefaultThemeManagerTests: XCTestCase {
    let windowUUID: WindowUUID = .XCTestDefaultUUID

    // MARK: - Variables

    private var userDefaults: MockUserDefaults!
    private var windowScene: UIWindowScene? {
        return UIApplication.shared.connectedScenes.first as? UIWindowScene
    }

    // MARK: - Test lifecycle
    override func setUp() async throws {
        try await super.setUp()
        userDefaults = MockUserDefaults()
        DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        userDefaults = nil
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    // MARK: - Initialization tests
    func test_mockDefaultsInitializesEmpty() {
        XCTAssert(
            userDefaults.savedData.isEmpty,
            "savedData should be empty when initializing object"
        )

        XCTAssert(
            userDefaults.registrationDictionary.isEmpty,
            "registrationDictionary should be empty when initializing object"
        )
    }

    func test_sutInitializesWithExpectedRegisteredValues() {
        _ = createSubject(with: userDefaults)
        let expectedSystemResult = true
        let expectedNightModeResult = false

        XCTAssertEqual(userDefaults.registrationDictionary.count, 2)

        guard let systemResult = userDefaults.registrationDictionary["prefKeySystemThemeSwitchOnOff"] as? Bool,
              let nightModeResult = userDefaults.registrationDictionary["profile.NightModeStatus"] as? Bool
        else {
            XCTFail("Failed to fetch one or more expected keys")
            return
        }

        XCTAssertEqual(systemResult, expectedSystemResult)
        XCTAssertEqual(nightModeResult, expectedNightModeResult)
    }

    func testDTM_onInitialization_hasLightTheme() {
        let sut = createSubject(with: userDefaults)

        let expectedResult = ThemeType.light

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedResult)
    }

    // MARK: - Changing current theme tests

    func testDTM_changeToDarkTheme_changesToDarkTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedResult = ThemeType.dark

        sut.setManualTheme(to: .dark)

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedResult)
        XCTAssertEqual(
            userDefaults.string(forKey: DefaultThemeManager.ThemeKeys.themeName),
            expectedResult.rawValue
        )
    }

    func testDTM_changeToLightTheme_changesToLightTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedResult = ThemeType.light

        sut.setManualTheme(to: .dark)
        sut.setManualTheme(to: .light)

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedResult)
        XCTAssertEqual(
            userDefaults.string(forKey: DefaultThemeManager.ThemeKeys.themeName),
            expectedResult.rawValue
        )
    }

    // MARK: - resolveTheme
    func testDTM_inNormalMode_withForcePrivate_retrievesPrivateTheme() {
        let sut = createSubject(with: userDefaults)
        let theme = sut.resolvedTheme(with: true)

        XCTAssertEqual(theme.type, ThemeType.privateMode)
        XCTAssertEqual(userDefaults.string(forKey: DefaultThemeManager.ThemeKeys.themeName), ThemeType.light.rawValue)
    }

    func testDTM_inNormalMode_withoutForcePrivate_retrievesLightTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedResult = ThemeType.light

        let theme = sut.resolvedTheme(with: false)

        XCTAssertEqual(theme.type, expectedResult)
        XCTAssertEqual(userDefaults.string(forKey: DefaultThemeManager.ThemeKeys.themeName), expectedResult.rawValue)
    }

    // MARK: - System theme tests

    func testDTM_systemThemeTurnedOff_returnsDefaultTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedResult = ThemeType.light

        sut.setSystemTheme(isOn: false)

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedResult)
    }

    func testDTM_systemThemeTurnedOffThenOn_returnsDefaultTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedResult = ThemeType.light

        sut.setSystemTheme(isOn: false)
        sut.setSystemTheme(isOn: true)

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedResult)
    }

    func testDTM_systemAppearanceDidChange_withSystemThemeOn_reappliesThemeToThatWindowOnly() throws {
        let notificationCenter = MockNotificationCenter()
        let sut = createSubject(with: userDefaults, notificationCenter: notificationCenter)
        sut.setWindow(UIWindow(windowScene: try XCTUnwrap(windowScene)), for: WindowUUID())
        sut.setSystemTheme(isOn: true)
        notificationCenter.postCallCount = 0

        sut.systemAppearanceDidChange(for: windowUUID)

        XCTAssertEqual(notificationCenter.postCallCount, 1)
        XCTAssertEqual(notificationCenter.savePostName, .ThemeDidChange)
        let userInfo = try XCTUnwrap(notificationCenter.saveUserInfo as? [AnyHashable: Any])
        XCTAssertEqual(userInfo[WindowUUID.userInfoKey] as? WindowUUID, windowUUID)
    }

    func testDTM_systemAppearanceDidChange_withSystemThemeOff_doesNotReapplyTheme() {
        let notificationCenter = MockNotificationCenter()
        let sut = createSubject(with: userDefaults, notificationCenter: notificationCenter)
        sut.setSystemTheme(isOn: false)
        notificationCenter.postCallCount = 0

        sut.systemAppearanceDidChange(for: windowUUID)

        XCTAssertEqual(notificationCenter.postCallCount, 0)
    }

    func testDTM_systemAppearanceDidChange_forUnknownWindow_doesNotReapplyTheme() {
        let notificationCenter = MockNotificationCenter()
        let sut = createSubject(with: userDefaults, notificationCenter: notificationCenter)
        sut.setSystemTheme(isOn: true)
        notificationCenter.postCallCount = 0

        sut.systemAppearanceDidChange(for: WindowUUID())

        XCTAssertEqual(notificationCenter.postCallCount, 0)
    }

    func testDTM_sceneInterfaceStyleChanges_withSystemThemeOn_appliesNewSystemTheme() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Scene trait observation requires iOS 17") }
        let windowScene = try XCTUnwrap(windowScene)
        let notificationCenter = MockNotificationCenter()
        let sut = createSubject(with: userDefaults, notificationCenter: notificationCenter)
        sut.setSystemTheme(isOn: true)
        let themeDidChange = expectation(description: "Theme is reapplied after the scene style changes")
        notificationCenter.postCalled = { name in
            if name == .ThemeDidChange { themeDidChange.fulfill() }
        }
        addTeardownBlock { @MainActor in
            windowScene.traitOverrides.remove(UITraitUserInterfaceStyle.self)
        }

        let isSystemDark = windowScene.traitCollection.userInterfaceStyle == .dark
        windowScene.traitOverrides.userInterfaceStyle = isSystemDark ? .light : .dark

        wait(for: [themeDidChange], timeout: 2)
        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, isSystemDark ? .light : .dark)
    }

    // MARK: - Private theme tests

    func testDTM_privateModeEnabled_returnsPrivateTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedResult = ThemeType.privateMode

        sut.setPrivateTheme(isOn: true, for: windowUUID)

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedResult)
    }

    func testDTM_privateModeEnabledAndThenDisabled_returnsOriginalTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedResult = ThemeType.light

        sut.setPrivateTheme(isOn: true, for: windowUUID)
        sut.setPrivateTheme(isOn: false, for: windowUUID)

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedResult)
    }

    func testDTM_privateModeEnabled_originalThemeRemainsSaved() {
        let sut = createSubject(with: userDefaults)
        let expectedResult = ThemeType.dark.rawValue

        sut.setManualTheme(to: .dark)
        sut.setPrivateTheme(isOn: true, for: windowUUID)

        XCTAssertEqual(
            userDefaults.string(forKey: DefaultThemeManager.ThemeKeys.themeName),
            expectedResult
        )
    }

    // MARK: - Getting non-special themes

    func testDTM_privateModeEnabled_originalThemeRemainsAccessibleAfterChange() {
        let sut = createSubject(with: userDefaults)
        let expectedResult = ThemeType.light
        let currentThemeExpectedResult = ThemeType.privateMode

        sut.setManualTheme(to: .dark)
        sut.setPrivateTheme(isOn: true, for: windowUUID)
        sut.setManualTheme(to: .light)

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, currentThemeExpectedResult)
        XCTAssertEqual(sut.getUserManualTheme(), expectedResult)
    }

    // MARK: - Brightness Tests

    func testDTM_autoBrightnessIsOn_returnsExpectedThemeAndBrightness() {
        let sut = createSubject(with: userDefaults)
        let expectedBrightnessState = true
        let expectedBrightnessValue = Float(0.0)
        let expectedTheme = ThemeType.light

        sut.setSystemTheme(isOn: false)
        sut.setAutomaticBrightness(isOn: true)

        XCTAssertEqual(
            userDefaults.bool(forKey: DefaultThemeManager.ThemeKeys.AutomaticBrightness.isOn),
            expectedBrightnessState
        )
        XCTAssertEqual(
            userDefaults.float(forKey: DefaultThemeManager.ThemeKeys.AutomaticBrightness.thresholdValue),
            expectedBrightnessValue
        )
        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedTheme)
    }

    func testDTM_settingAutoBrightnessThresholdValue_changesToNewValue() {
        let sut = createSubject(with: userDefaults)
        let firstExpectedResult = Float(42.0)
        let secondExpectedResult = Float(68.0)

        sut.setAutomaticBrightnessValue(firstExpectedResult)
        XCTAssertEqual(
            userDefaults.float(forKey: DefaultThemeManager.ThemeKeys.AutomaticBrightness.thresholdValue),
            firstExpectedResult
        )

        sut.setAutomaticBrightnessValue(secondExpectedResult)
        XCTAssertEqual(
            userDefaults.float(forKey: DefaultThemeManager.ThemeKeys.AutomaticBrightness.thresholdValue),
            secondExpectedResult
        )
    }

    func testDTM_autoBrightnessOnThresholdLowerThanScreenBrigthness_returnsLightTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedTheme = ThemeType.light

        testBrightnessWith(threshold: 0.25, in: sut)

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedTheme)
    }

    func testDTM_autoBrightnessOnThresholdEqualToScreenBrigthness_returnsLightTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedTheme = ThemeType.light

        testBrightnessWith(threshold: 0.50, in: sut)

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedTheme)
    }

    func testDTM_autoBrightnessOnThresholdGreaterThanScreenBrigthness_returnsDarkTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedTheme = ThemeType.dark

        testBrightnessWith(threshold: 0.75, in: sut)

        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedTheme)
    }

    func testDTM_autoBrightnessOn_changeValues_thenOff_returnsToExpectedSystemTheme() {
        let sut = createSubject(with: userDefaults)
        let expectedThemeInBrightnessMode = ThemeType.dark
        let expectedThemeInSystemMode = ThemeType.light

        testBrightnessWith(threshold: 0.75, in: sut)
        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedThemeInBrightnessMode)

        sut.setSystemTheme(isOn: true)
        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).type, expectedThemeInSystemMode)
    }

    func testDTM_autoBrightnessOn_withoutWindow_returnsManualTheme() {
        let sut = DefaultThemeManager(userDefaults: userDefaults, sharedContainerIdentifier: "")
        trackForMemoryLeaks(sut)

        sut.setSystemTheme(isOn: false)
        sut.setAutomaticBrightness(isOn: true)
        sut.setManualTheme(to: .dark)

        XCTAssertEqual(sut.resolvedTheme(with: false).type, .dark)
    }

    func testDTM_novaDesignOn_returnsNovaLightThemeForLightMode() {
        let sut = createSubject(with: userDefaults, isNovaDesignOn: true)

        XCTAssertTrue(sut.getCurrentTheme(for: windowUUID) is NovaLightTheme)
        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).colors.layer1, NovaColors.Gray5)
    }

    func testDTM_novaDesignOn_returnsNovaDarkThemeForDarkMode() {
        let sut = createSubject(with: userDefaults, isNovaDesignOn: true)
        sut.setSystemTheme(isOn: false)
        sut.setManualTheme(to: .dark)

        XCTAssertTrue(sut.getCurrentTheme(for: windowUUID) is NovaDarkTheme)
        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).colors.layer1, NovaColors.Gray75)
    }

    func testDTM_novaDesignOn_returnsNovaPrivateThemeForPrivateMode() {
        let sut = createSubject(with: userDefaults, isNovaDesignOn: true)
        sut.setPrivateTheme(isOn: true, for: windowUUID)

        XCTAssertTrue(sut.getCurrentTheme(for: windowUUID) is NovaPrivateTheme)
        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).colors.layer1, NovaColors.VioletDesaturated90)
    }

    func testDTM_novaDesignOff_returnsLegacyLightThemeForLightMode() {
        let sut = createSubject(with: userDefaults, isNovaDesignOn: false)

        XCTAssertTrue(sut.getCurrentTheme(for: windowUUID) is LightTheme)
        XCTAssertEqual(sut.getCurrentTheme(for: windowUUID).colors.layer1, LightTheme().colors.layer1)
    }

    // MARK: - Private theme override

    func testDTM_privateThemeOverrideOff_legacyInPrivateMode_keepsPrivateTheme() {
        let sut = createSubject(with: userDefaults)
        sut.setSystemTheme(isOn: false)
        sut.setManualTheme(to: .light)
        sut.setPrivateTheme(isOn: true, for: windowUUID)

        XCTAssertTrue(sut.resolveTheme(for: windowUUID, privateOverride: false) is PrivateModeTheme)
    }

    func testDTM_privateThemeOverrideOn_inPrivateMode_forcingRegularTheme_returnsRegularTheme() {
        let sut = createSubject(with: userDefaults, isNovaDesignOn: true, isPrivateThemeOverrideOn: true)
        sut.setSystemTheme(isOn: false)
        sut.setManualTheme(to: .light)
        sut.setPrivateTheme(isOn: true, for: windowUUID)

        XCTAssertTrue(sut.resolveTheme(for: windowUUID, privateOverride: false) is NovaLightTheme)
    }

    // MARK: - Helper methods

    private func createSubject(with userDefaults: UserDefaultsInterface,
                               notificationCenter: NotificationProtocol = NotificationCenter.default,
                               isNovaDesignOn: Bool = false,
                               isPrivateThemeOverrideOn: Bool = false,
                               file: StaticString = #filePath,
                               line: UInt = #line) -> DefaultThemeManager {
        let subject = DefaultThemeManager(
            userDefaults: userDefaults,
            notificationCenter: notificationCenter,
            sharedContainerIdentifier: "",
            isNovaDesignOnClosure: { isNovaDesignOn },
            isPrivateThemeOverrideEnabledClosure: { isPrivateThemeOverrideOn }
        )
        subject.setWindow(UIWindow(windowScene: windowScene!), for: windowUUID)
        trackForMemoryLeaks(subject, file: file, line: line)

        return subject
    }

    private func testBrightnessWith(
        threshold: Double,
        in sut: DefaultThemeManager
    ) {
        sut.setSystemTheme(isOn: false)
        sut.setAutomaticBrightness(isOn: true)
        windowScene?.screen.brightness = 0.5
        sut.setAutomaticBrightnessValue(Float(threshold))
    }
}
