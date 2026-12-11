// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ComponentLibrary
import SwiftUI

/// An action shown below the list of an autofill bottom sheet.
enum AutofillSheetFooterItem {
    case link(title: String,
              a11yIdentifier: String = AccessibilityIdentifiers.Autofill.footerPrimaryAction,
              action: () -> Void)
    case primaryButton(title: String, a11yIdentifier: String, action: () -> Void)
}

/// Provides the content of an `AutofillSheetView`: the rows of the list and the actions below it.
@MainActor
protocol AutofillSheetModel: ObservableObject {
    var listItems: [AutofillListItem] { get }
    var footerItems: [AutofillSheetFooterItem] { get }
    /// Called when the sheet appears, to fetch the entries.
    func load() async
}

extension AutofillSheetModel {
    func load() async {}
}

/// The content of an autofill bottom sheet: the entries, followed by the footer items.
/// It always starts at the top, even when the sheet is taller than the content.
struct AutofillSheetView<Model: AutofillSheetModel>: View {
    let windowUUID: WindowUUID
    @ObservedObject var model: Model
    @Environment(\.themeManager)
    var themeManager
    @State private var theme: Theme?

    private var currentTheme: Theme {
        theme ?? themeManager.getCurrentTheme(for: windowUUID)
    }

    var body: some View {
        VStack {
            AutofillList(windowUUID: windowUUID, items: model.listItems)
            ForEach(Array(model.footerItems.enumerated()), id: \.offset) { _, item in
                footer(for: item)
            }
        }
        .padding()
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
    private func footer(for item: AutofillSheetFooterItem) -> some View {
        switch item {
        case let .link(title, a11yIdentifier, action):
            AutofillFooterView(windowUUID: windowUUID,
                               title: title,
                               a11yIdentifier: a11yIdentifier,
                               primaryAction: action)
        case let .primaryButton(title, a11yIdentifier, action):
            Button(action: action) {
                Text(title)
            }
            .primaryButtonStyle(theme: currentTheme)
            .accessibilityIdentifier(a11yIdentifier)
        }
    }
}
