// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI
import UIKit

/// Hosts an `OnboardingSheetView`. It only reports the user's choice through its callbacks,
/// the presenter owns the presentation style and the dismissal.
public final class OnboardingSheetViewController: UIViewController {
    private let hostingController: UIHostingController<OnboardingSheetView>
    private let state = OnboardingSheetState()
    private let onCTA: () -> Void
    private let onLearnMore: () -> Void
    private let onDismiss: () -> Void
    /// Called once the sheet is dismissed, by any means.
    public var onDidDismiss: (() -> Void)?
    /// Lets the presenter show the sheet again later, when it's dismissed before the user could act on it.
    public var onAppearanceReset: (() -> Void)?

    public init(
        windowUUID: WindowUUID,
        themeManager: any ThemeManager,
        configuration: OnboardingSheetConfiguration,
        onCTA: @escaping () -> Void,
        onLearnMore: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.onCTA = onCTA
        self.onLearnMore = onLearnMore
        self.onDismiss = onDismiss
        hostingController = UIHostingController(rootView: OnboardingSheetView(
            windowUUID: windowUUID,
            themeManager: themeManager,
            configuration: configuration,
            state: state,
            onCTA: onCTA,
            onLearnMore: onLearnMore,
            onDismiss: onDismiss
        ))
        super.init(nibName: nil, bundle: nil)
    }

    /// Shows a spinner in the CTA and disables it.
    public var isLoading: Bool {
        get { state.isLoading }
        set { state.isLoading = newValue }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override public func viewDidLoad() {
        super.viewDidLoad()
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.view.pinToSuperview()
        hostingController.didMove(toParent: self)
    }

    override public func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard isBeingDismissed else { return }
        onDidDismiss?()
    }
}

final class OnboardingSheetState: ObservableObject {
    @Published var isLoading = false
}
