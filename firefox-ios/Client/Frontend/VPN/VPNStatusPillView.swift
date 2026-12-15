// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ComponentLibrary
import Shared
import UIKit

/// Floating capsule that briefly shows the VPN status, with a button to open the VPN settings.
/// The host owns its position and lifetime.
final class VPNStatusPillView: UIView, ThemeApplicable {
    private enum UX {
        static let verticalPadding: CGFloat = 8.0
        static let horizontalPadding: CGFloat = 10.0
        static let spacing: CGFloat = 8.0
        static let minimumHeight: CGFloat = 54.0
        static let minimumWidth: CGFloat = 192.0
        static let maximumWidth: CGFloat = 217.0
        static let circleSize: CGFloat = 30.0
        static let iconSize = CGSize(width: 20.0, height: 20.0)
        static let globeSize = CGSize(width: 24.0, height: 24.0)
        static let globeDiscInset: CGFloat = 3.0
        static let gradientStartPoint = CGPoint(x: 0, y: 0.5)
        static let gradientEndPoint = CGPoint(x: 1, y: 0.5)
        static let gradientLocations: [NSNumber] = [0.2068, 0.7934]
        static let blurBorderWidth: CGFloat = 0.5
        static let glassTintAlpha: CGFloat = 0.5
        static let removeDistance: CGFloat = 30.0
        static let maxShimmy: CGFloat = 12.0
        static let rubberBandCoefficient: CGFloat = 0.55
        static let fadeDistance: CGFloat = 150.0
        static let maxFade: CGFloat = 0.6
        static let removeDuration: TimeInterval = 0.2
        static let flyOutDistance: CGFloat = 40.0
        static let springBackDuration: TimeInterval = 0.5
        static let springBackDamping: CGFloat = 0.7
    }

    private let onSwipeAway: () -> Void
    private let onSettingsTap: () -> Void
    private let isVPNOn: Bool

    private let glassView: UIVisualEffectView = .build {
        if #available(iOS 26, *) {
            $0.effect = UIGlassEffect()
            $0.cornerConfiguration = .capsule()
        } else {
            $0.effect = UIBlurEffect(style: .systemUltraThinMaterial)
            $0.clipsToBounds = true
            $0.layer.borderWidth = UX.blurBorderWidth
        }
    }
    private let contentStackView: UIStackView = .build {
        $0.axis = .horizontal
        $0.alignment = .center
        $0.spacing = UX.spacing
    }
    /// Read by VoiceOver as one element, separate from the settings button.
    private let labelsStackView: UIStackView = .build {
        $0.axis = .vertical
        $0.isAccessibilityElement = true
    }
    private let iconBackgroundView: GradientView = .build {
        $0.layer.cornerRadius = UX.circleSize / 2
    }

    /// a disc with the outline globe cut out of it.
    /// The disc's edge sits inside the outline's outer ring, so no rim is left.
    private let iconView: GradientView = .build {
        let bounds = CGRect(origin: .zero, size: UX.globeSize)
        let filledGlobe = UIGraphicsImageRenderer(size: UX.globeSize).image { _ in
            UIBezierPath(ovalIn: bounds.insetBy(dx: UX.globeDiscInset, dy: UX.globeDiscInset)).fill()
            UIImage(named: StandardImageIdentifiers.Large.globe)?.draw(in: bounds, blendMode: .destinationOut, alpha: 1)
        }
        let globeMask = UIImageView(image: filledGlobe)
        globeMask.frame = bounds
        $0.mask = globeMask
    }

    private let titleLabel: UILabel = .build {
        $0.font = FXFontStyles.Bold.footnote.scaledFont()
        $0.adjustsFontForContentSizeCategory = true
        $0.textAlignment = .center
        $0.text = .VPN.Settings.ToggleTitle
    }
    private let statusLabel: UILabel = .build {
        $0.font = FXFontStyles.Regular.footnote.scaledFont()
        $0.adjustsFontForContentSizeCategory = true
        $0.textAlignment = .center
    }
    private let settingsButton: UIButton = .build {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(named: StandardImageIdentifiers.Large.settings)?
            .createScaled(UX.iconSize)
            .withRenderingMode(.alwaysTemplate)
        configuration.contentInsets = .zero
        configuration.cornerStyle = .capsule
        configuration.background.backgroundColor = .tertiarySystemFill
        $0.configuration = configuration
        $0.accessibilityLabel = .AppSettingsTitle
        $0.accessibilityIdentifier = AccessibilityIdentifiers.Browser.VPN.statusPillSettingsButton
    }

    init(vpnManager: VPNRunnable, onSwipeAway: @escaping () -> Void, onSettingsTap: @escaping () -> Void) {
        let statusText: String
        if vpnManager.isLimitReached {
            isVPNOn = false
            statusText = .VPN.Settings.StatusPaused
        } else {
            isVPNOn = vpnManager.isRunning
            statusText = vpnManager.isRunning ? .VPN.Settings.StatusOn : .VPN.Settings.StatusOff
        }
        self.onSwipeAway = onSwipeAway
        self.onSettingsTap = onSettingsTap
        super.init(frame: .zero)
        setupViews()
        statusLabel.text = statusText
        labelsStackView.accessibilityLabel = "\(String.VPN.Settings.ToggleTitle), \(statusText)"
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handlePan)))
        settingsButton.addAction(
            UIAction { [weak self] _ in self?.onSettingsTap() },
            for: .primaryActionTriggered
        )
        accessibilityElements = [labelsStackView, settingsButton]
        accessibilityIdentifier = AccessibilityIdentifiers.Browser.VPN.statusPill
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if #unavailable(iOS 26) {
            glassView.layer.cornerRadius = bounds.height / 2
        }
    }

    /// VoiceOver's built-in dismiss gesture (two-finger scrub) removes the pill, like swiping it away.
    override func accessibilityPerformEscape() -> Bool {
        onSwipeAway()
        return true
    }

    private func setupViews() {
        translatesAutoresizingMaskIntoConstraints = false
        iconBackgroundView.addSubview(iconView)
        labelsStackView.addArrangedSubview(titleLabel)
        labelsStackView.addArrangedSubview(statusLabel)
        contentStackView.addArrangedSubview(iconBackgroundView)
        contentStackView.addArrangedSubview(labelsStackView)
        contentStackView.addArrangedSubview(settingsButton)
        glassView.contentView.addSubview(contentStackView)
        addSubview(glassView)
        glassView.pinToSuperview()

        // The low priority height settles the pill at its minimum height unless larger text needs more room.
        let preferredHeight = heightAnchor.constraint(equalToConstant: UX.minimumHeight)
        preferredHeight.priority = .defaultLow

        NSLayoutConstraint.activate([
            preferredHeight,
            heightAnchor.constraint(greaterThanOrEqualToConstant: UX.minimumHeight),
            widthAnchor.constraint(greaterThanOrEqualToConstant: UX.minimumWidth),
            widthAnchor.constraint(lessThanOrEqualToConstant: UX.maximumWidth),

            contentStackView.centerYAnchor.constraint(equalTo: centerYAnchor),
            contentStackView.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: UX.verticalPadding),
            contentStackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UX.horizontalPadding),
            contentStackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UX.horizontalPadding),

            iconBackgroundView.widthAnchor.constraint(equalToConstant: UX.circleSize),
            iconBackgroundView.heightAnchor.constraint(equalToConstant: UX.circleSize),
            iconView.widthAnchor.constraint(equalToConstant: UX.globeSize.width),
            iconView.heightAnchor.constraint(equalToConstant: UX.globeSize.height),
            iconView.centerXAnchor.constraint(equalTo: iconBackgroundView.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBackgroundView.centerYAnchor),

            settingsButton.widthAnchor.constraint(equalToConstant: UX.circleSize),
            settingsButton.heightAnchor.constraint(equalToConstant: UX.circleSize)
        ])
    }

    // MARK: - Gestures

    /// The pill follows upward drags and only gives a little in other directions.
    /// Releasing it removes it if, carried on by the swipe's momentum, it would end up `UX.removeDistance` above
    /// where it started, so both a short flick and a slow drag up dismiss it.
    @objc
    private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: superview)
        let offset = dragOffset(for: translation)
        switch gesture.state {
        case .changed:
            transform = CGAffineTransform(translationX: offset.x, y: offset.y)
            alpha = 1.0 - min(max(-offset.y, 0) / UX.fadeDistance, 1.0) * UX.maxFade
        case .ended:
            let restingY = translation.y + momentumDistance(velocity: gesture.velocity(in: superview).y)
            if -restingY >= UX.removeDistance {
                flyAway(from: offset)
            } else {
                springBack()
            }
        case .cancelled, .failed:
            springBack()
        default:
            break
        }
    }

    /// Upward drags are followed 1:1. Downward and sideways drags are rubber banded.
    private func dragOffset(for translation: CGPoint) -> CGPoint {
        return CGPoint(
            x: rubberBanded(translation.x),
            y: translation.y < 0 ? translation.y : rubberBanded(translation.y)
        )
    }

    /// How much further a release would go, decelerating like a scroll view.
    private func momentumDistance(velocity: CGFloat) -> CGFloat {
        let decelerationRate = UIScrollView.DecelerationRate.normal.rawValue
        return velocity / 1000 * decelerationRate / (1 - decelerationRate)
    }

    /// Follows the drag less the further it goes, like scroll view overscroll, never exceeding `UX.maxShimmy`.
    private func rubberBanded(_ distance: CGFloat) -> CGFloat {
        let damped = (1 - 1 / (abs(distance) * UX.rubberBandCoefficient / UX.maxShimmy + 1)) * UX.maxShimmy
        return copysign(damped, distance)
    }

    /// Slides the pill `UX.flyOutDistance` up while fading it out, then removes it.
    private func flyAway(from offset: CGPoint) {
        let isReduceMotionEnabled = UIAccessibility.isReduceMotionEnabled
        UIView.animate(withDuration: UX.removeDuration, delay: 0, options: .curveEaseOut) {
            self.alpha = 0.0
            guard !isReduceMotionEnabled else { return }
            self.transform = CGAffineTransform(translationX: offset.x, y: offset.y - UX.flyOutDistance)
        } completion: { _ in
            self.onSwipeAway()
        }
    }

    private func springBack() {
        let damping = UIAccessibility.isReduceMotionEnabled ? 1.0 : UX.springBackDamping
        UIView.animate(
            withDuration: UX.springBackDuration,
            delay: 0,
            usingSpringWithDamping: damping,
            initialSpringVelocity: 0
        ) {
            self.transform = .identity
            self.alpha = 1.0
        }
    }

    // MARK: - ThemeApplicable

    func applyTheme(theme: Theme) {
        let colors = theme.colors
        let showsGradient = isVPNOn && theme.isNova
        iconBackgroundView.backgroundColor = showsGradient ? .clear : .tertiarySystemFill
        iconBackgroundView.configure(
            gradient: showsGradient ? colors.gradientAccentSubtle : nil,
            startPoint: UX.gradientStartPoint,
            endPoint: UX.gradientEndPoint,
            locations: UX.gradientLocations
        )
        let solidIconColor = isVPNOn ? colors.iconAccent : colors.iconSecondary
        iconView.backgroundColor = showsGradient ? .clear : solidIconColor
        iconView.configure(
            gradient: showsGradient ? colors.gradientAccent : nil,
            startPoint: UX.gradientStartPoint,
            endPoint: UX.gradientEndPoint,
            locations: UX.gradientLocations
        )
        titleLabel.textColor = colors.textPrimary
        statusLabel.textColor = colors.textSecondary
        settingsButton.tintColor = colors.iconSecondary
        glassView.layer.borderColor = colors.borderPrimary.cgColor
        if #available(iOS 26, *), let glassEffect = glassView.effect as? UIGlassEffect {
            glassEffect.tintColor = colors.layerToolbarGlass.withAlphaComponent(UX.glassTintAlpha)
            glassView.effect = glassEffect
        }
    }
}
