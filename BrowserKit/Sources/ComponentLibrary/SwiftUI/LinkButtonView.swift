// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import SwiftUI

/// The SwiftUI counterpart of `LinkButton`: an underlined, leading aligned link with the same insets and font.
public struct LinkButtonView: View {
    let title: String
    let accessibilityIdentifier: String
    let action: () -> Void

    // MARK: – UX Constants
    private enum UX {
        static let verticalPadding: CGFloat = 12
        static let horizontalPadding: CGFloat = 16
    }

    public init(viewModel: LinkInfoModel, action: @escaping () -> Void) {
        self.init(title: viewModel.title, accessibilityIdentifier: viewModel.accessibilityIdentifier, action: action)
    }

    public init(title: String, accessibilityIdentifier: String, action: @escaping () -> Void) {
        self.title = title
        self.accessibilityIdentifier = accessibilityIdentifier
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.callout)
                .underline()
                .multilineTextAlignment(.leading)
                .padding(.vertical, UX.verticalPadding)
                .padding(.horizontal, UX.horizontalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibility(identifier: accessibilityIdentifier)
    }
}
