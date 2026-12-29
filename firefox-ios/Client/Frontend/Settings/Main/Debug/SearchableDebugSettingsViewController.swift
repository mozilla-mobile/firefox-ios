// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

class SearchableDebugSettingsViewController: SettingsTableViewController, UISearchBarDelegate {
    let searchBar = UISearchBar()
    private let emptyStateLabel = UILabel()

    var searchQuery: String {
        return (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        searchBar.delegate = self
        searchBar.placeholder = "Search debug settings"
        searchBar.searchBarStyle = .minimal
        searchBar.searchTextField.accessibilityIdentifier = AccessibilityIdentifiers.Settings.Debug.search
        searchBar.sizeToFit()
        tableView.tableHeaderView = searchBar
        tableView.keyboardDismissMode = .onDrag
        emptyStateLabel.text = "No results"
        emptyStateLabel.textAlignment = .center
        emptyStateLabel.font = .preferredFont(forTextStyle: .body)
        emptyStateLabel.adjustsFontForContentSizeCategory = true
        emptyStateLabel.numberOfLines = 0
    }

    override func applyTheme() {
        super.applyTheme()
        let theme = currentTheme()
        searchBar.tintColor = theme.colors.actionPrimary
        tableView.sectionIndexColor = theme.colors.actionPrimary
        tableView.sectionIndexBackgroundColor = .clear
        emptyStateLabel.textColor = theme.colors.textSecondary
        updateEmptyState()
    }

    func filterAndSort(_ sections: [SettingSection]) -> [SettingSection] {
        let theme = currentTheme()
        let query = searchQuery
        return sections.compactMap { section in
            let children = section.children.filter { setting in
                setting.theme = theme
                guard !setting.hidden else { return false }
                guard !query.isEmpty else { return true }
                let text = [setting.title?.string, setting.status?.string].compactMap { $0 }.joined(separator: " ")
                return text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }.sorted {
                ($0.title?.string ?? "").localizedStandardCompare($1.title?.string ?? "") == .orderedAscending
            }
            guard !children.isEmpty else { return nil }
            return SettingSection(title: section.title, footerTitle: section.footerTitle, children: children)
        }
    }

    func reloadView() {
        settings = generateSettings()
        tableView.reloadData()
        updateEmptyState()
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        searchBar.resignFirstResponder()
        super.tableView(tableView, didSelectRowAt: indexPath)
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        reloadView()
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }

    private func updateEmptyState() {
        tableView.backgroundView = !searchQuery.isEmpty && settings.isEmpty ? emptyStateLabel : nil
    }
}
