// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

@testable import Client

@MainActor
final class VPNStatusPillPresenterTests: XCTestCase {
    private var hostView: UIView!
    private var topAnchorView: UIView!
    private var vpnManager: MockVPNManager!
    private var settingsTapCount = 0

    override func setUp() async throws {
        try await super.setUp()
        hostView = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        topAnchorView = UIView()
        topAnchorView.translatesAutoresizingMaskIntoConstraints = false
        hostView.addSubview(topAnchorView)
        vpnManager = MockVPNManager()
    }

    override func tearDown() async throws {
        hostView = nil
        topAnchorView = nil
        vpnManager = nil
        settingsTapCount = 0
        try await super.tearDown()
    }

    // MARK: - show

    func test_show_addsPill() {
        let subject = createSubject()

        subject.show(theme: LightTheme())

        XCTAssertNotNil(pill)
        XCTAssertTrue(subject.isShowingPill)
    }

    func test_show_calledTwice_keepsOnePill() {
        let subject = createSubject()

        subject.show(theme: LightTheme())
        subject.show(theme: LightTheme())

        XCTAssertEqual(pills.count, 1)
    }

    // MARK: - hide

    func test_hide_removesPill() {
        let subject = createSubject()
        subject.show(theme: LightTheme())

        subject.hide()

        XCTAssertNil(pill)
        XCTAssertFalse(subject.isShowingPill)
    }

    func test_accessibilityEscape_removesPill() {
        let subject = createSubject()
        subject.show(theme: LightTheme())

        _ = pill?.accessibilityPerformEscape()

        XCTAssertNil(pill)
        XCTAssertFalse(subject.isShowingPill)
    }

    // MARK: - Settings button

    func test_settingsButtonTap_callsOnSettingsTapAndHidesPill() {
        let subject = createSubject()
        subject.show(theme: LightTheme())

        settingsButton?.sendActions(for: .primaryActionTriggered)

        XCTAssertEqual(settingsTapCount, 1)
        XCTAssertFalse(subject.isShowingPill)
    }

    func test_show_beforeDisplayDuration_keepsPill() async throws {
        let subject = createSubject()
        subject.show(theme: LightTheme())

        try await Task.sleep(nanoseconds: 50 * NSEC_PER_MSEC)

        XCTAssertTrue(subject.isShowingPill)
    }

    // MARK: - Helpers

    private var pills: [VPNStatusPillView] {
        hostView.subviews.compactMap { $0 as? VPNStatusPillView }
    }

    private var pill: VPNStatusPillView? {
        pills.first
    }

    private var settingsButton: UIButton? {
        pill.flatMap { findSettingsButton(in: $0) }
    }

    private func findSettingsButton(in view: UIView) -> UIButton? {
        if let button = view as? UIButton,
           button.accessibilityIdentifier == AccessibilityIdentifiers.Browser.VPN.statusPillSettingsButton {
            return button
        }
        return view.subviews.lazy.compactMap { self.findSettingsButton(in: $0) }.first
    }

    private func createSubject() -> VPNStatusPillPresenter {
        return VPNStatusPillPresenter(topAnchorView: topAnchorView, vpnManager: vpnManager) { [weak self] in
            self?.settingsTapCount += 1
        }
    }
}
