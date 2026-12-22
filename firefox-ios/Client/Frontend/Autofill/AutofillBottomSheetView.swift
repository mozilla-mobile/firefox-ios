// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ComponentLibrary
import SwiftUI

/// An action shown below the list of an autofill bottom sheet.
enum AutofillBottomSheetFooterItem {
    case link(title: String,
              a11yIdentifier: String = AccessibilityIdentifiers.Autofill.footerPrimaryAction,
              action: () -> Void)
    case primaryButton(title: String, a11yIdentifier: String, action: () -> Void)
    case tertiaryButton(title: String, a11yIdentifier: String, action: () -> Void)
}

/// Provides the content of an `AutofillBottomSheetView`: the rows of the list and the actions below it.
@MainActor
protocol AutofillBottomSheetModel: ObservableObject {
    var listItems: [AutofillListItem] { get }
    var footerItems: [AutofillBottomSheetFooterItem] { get }
    /// Called when the sheet appears, to fetch the entries.
    func load() async
}

extension AutofillBottomSheetModel {
    func load() async {}
}

/// The content of an autofill bottom sheet: the entries, followed by the footer items.
/// It always starts at the top, even when the sheet is taller than the content.
struct AutofillBottomSheetView<Model: AutofillBottomSheetModel>: View {
    private enum UX {
        static var spacing: CGFloat { 12 }
        static var topPadding: CGFloat { 8 }
    }

    let windowUUID: WindowUUID
    @ObservedObject var model: Model
    @Environment(\.themeManager)
    var themeManager
    @State private var theme: Theme?

    private var currentTheme: Theme {
        theme ?? themeManager.getCurrentTheme(for: windowUUID)
    }

    var body: some View {
        VStack(spacing: UX.spacing) {
            AutofillList(items: model.listItems, theme: currentTheme)
            ForEach(Array(model.footerItems.enumerated()), id: \.offset) { _, item in
                footer(for: item)
            }
        }
        .padding([.horizontal, .bottom], AutofillUX.horizontalPadding)
        .padding(.top, UX.topPadding)
        .frame(maxHeight: .infinity, alignment: .top)
        .task {
            await model.load()
        }
        .onAppear {
            theme = themeManager.getCurrentTheme(for: windowUUID)
        }
        .onReceive(NotificationCenter.default.publisher(for: .ThemeDidChange)) { notification in
            guard let uuid = notification.windowUUID, uuid == windowUUID else { return }
            theme = themeManager.getCurrentTheme(for: windowUUID)
        }
    }

    @ViewBuilder
    private func footer(for item: AutofillBottomSheetFooterItem) -> some View {
        switch item {
        case let .link(title, a11yIdentifier, action):
            AutofillNavigationRow(title: title,
                                  a11yIdentifier: a11yIdentifier,
                                  theme: currentTheme,
                                  action: action)
        case let .primaryButton(title, a11yIdentifier, action):
            Button(action: action) {
                Text(title)
            }
            .primaryButtonStyle(theme: currentTheme)
            .accessibilityIdentifier(a11yIdentifier)
        case let .tertiaryButton(title, a11yIdentifier, action):
            Button(action: action) {
                Text(title)
            }
            .tertiaryButtonStyle(theme: currentTheme)
            .accessibilityIdentifier(a11yIdentifier)
        }
    }
}
