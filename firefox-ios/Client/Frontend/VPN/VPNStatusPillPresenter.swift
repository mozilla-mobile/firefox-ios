// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import UIKit

/// Briefly shows the VPN status pill below the top bar, until it's swiped away or `UX.displayDuration` passes.
@MainActor
final class VPNStatusPillPresenter {
    private enum UX {
        static let displayDuration: TimeInterval = 7
        static let fadeDuration: TimeInterval = 0.2
        static let topSpacing: CGFloat = 8
        static let sideInset: CGFloat = 16
        static let inactivityThreshold: TimeInterval = 4 * 60 * 60 // seconds in 4 hours
    }

    private weak var topAnchorView: UIView?
    private let vpnManager: VPNRunnable?
    private let onSettingsTap: () -> Void
    private var pill: VPNStatusPillView?
    private var dismissTask: Task<Void, Error>?

    // DEBUG: shows the pill on the next foreground regardless of the inactivity threshold when true
    static var skipNextInactivityThreshold = false

    var isVPNRunning: Bool {
        return vpnManager?.isRunning == true
    }

    init(topAnchorView: UIView,
         vpnManager: VPNRunnable? = VPNStatusPillPresenter.resolveVPNManager(),
         onSettingsTap: @escaping () -> Void) {
        self.topAnchorView = topAnchorView
        self.vpnManager = vpnManager
        self.onSettingsTap = onSettingsTap
    }

    static func hasReachedInactivityThreshold(since backgroundDate: Date, now: Date = Date()) -> Bool {
        return now.timeIntervalSince(backgroundDate) >= UX.inactivityThreshold
    }

    // VPNManager is only registered on iOS 17 and later
    static func resolveVPNManager() -> VPNRunnable? {
        guard #available(iOS 17.0, *) else { return nil }
        return AppContainer.shared.resolve() as VPNRunnable
    }

    /// Shows the current VPN status, replacing any pill already shown.
    func show(theme: Theme) {
        hide()
        guard let vpnManager, let topAnchorView, let hostView = topAnchorView.superview else { return }
        let pill = VPNStatusPillView(
            vpnManager: vpnManager,
            onSwipeAway: { [weak self] in
                self?.hide()
            },
            onSettingsTap: { [weak self] in
                self?.hide(animated: true)
                self?.onSettingsTap()
            }
        )
        pill.applyTheme(theme: theme)
        self.pill = pill
        hostView.addSubview(pill)
        let safeArea = hostView.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            pill.topAnchor.constraint(equalTo: topAnchorView.bottomAnchor, constant: UX.topSpacing),
            pill.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            pill.leadingAnchor.constraint(greaterThanOrEqualTo: safeArea.leadingAnchor, constant: UX.sideInset),
            pill.trailingAnchor.constraint(lessThanOrEqualTo: safeArea.trailingAnchor, constant: -UX.sideInset)
        ])
        pill.alpha = 0
        UIView.animate(withDuration: UX.fadeDuration) {
            pill.alpha = 1
        }
        dismissTask = Task { [weak self] in
            try await Task.sleep(nanoseconds: UInt64(UX.displayDuration * Double(NSEC_PER_SEC)))
            self?.hide(animated: true)
        }
    }

    func hide(animated: Bool = false) {
        dismissTask?.cancel()
        dismissTask = nil
        guard let pill else { return }
        self.pill = nil
        guard animated else {
            pill.removeFromSuperview()
            return
        }
        UIView.animate(withDuration: UX.fadeDuration) {
            pill.alpha = 0
        } completion: { _ in
            pill.removeFromSuperview()
        }
    }

    func bringPillToFront() {
        guard let pill else { return }
        pill.superview?.bringSubviewToFront(pill)
    }

    func applyTheme(_ theme: Theme) {
        pill?.applyTheme(theme: theme)
    }
}
