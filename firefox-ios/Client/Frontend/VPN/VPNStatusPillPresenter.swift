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
    }

    private weak var topAnchorView: UIView?
    private let vpnManager: VPNRunnable
    private let onSettingsTap: () -> Void
    private var pill: VPNStatusPillView?
    private var dismissTask: Task<Void, Never>?

    var isShowingPill: Bool {
        return pill != nil
    }

    init(topAnchorView: UIView, vpnManager: VPNRunnable, onSettingsTap: @escaping () -> Void) {
        self.topAnchorView = topAnchorView
        self.vpnManager = vpnManager
        self.onSettingsTap = onSettingsTap
    }

    /// Shows the current VPN status. An already shown pill is updated and its dismiss timer restarted.
    func show(theme: Theme) {
        if let pill {
            configure(pill, theme: theme)
            scheduleDismiss()
            return
        }
        guard let topAnchorView, let hostView = topAnchorView.superview else { return }
        let pill = VPNStatusPillView(
            onSwipeAway: { [weak self] in
                self?.hide()
            },
            onSettingsTap: { [weak self] in
                self?.handleSettingsTap()
            }
        )
        configure(pill, theme: theme)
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
        scheduleDismiss()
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

    private func handleSettingsTap() {
        hide(animated: true)
        onSettingsTap()
    }

    private func configure(_ pill: VPNStatusPillView, theme: Theme) {
        pill.configure(vpnManager: vpnManager)
        pill.applyTheme(theme: theme)
    }

    private func scheduleDismiss() {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(UX.displayDuration * Double(NSEC_PER_SEC)))
            guard !Task.isCancelled else { return }
            self?.hide(animated: true)
        }
    }
}
