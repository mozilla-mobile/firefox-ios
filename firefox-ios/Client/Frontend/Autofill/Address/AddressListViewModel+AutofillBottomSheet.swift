// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation

extension AddressListViewModel: AutofillBottomSheetModel {
    var listItems: [AutofillListItem] {
        addresses.map { address in
            let title = address.name.isEmpty ? address.streetAddress : address.name
            let descriptionLines = [address.name.isEmpty ? "" : address.streetAddress, address.addressCityStateZipcode]
                .filter { !$0.isEmpty }
            return AutofillListItem(
                icon: .symbol(StandardImageIdentifiers.Large.location),
                title: title,
                description: descriptionLines.isEmpty ? nil : descriptionLines.joined(separator: "\n"),
                a11yLabel: AttributedString(address.a11ySettingsRow),
                a11yIdentifier: AccessibilityIdentifiers.Settings.Address.Addresses.addressCell,
                action: { [weak self] in self?.handleAddressSelection(address) }
            )
        }
    }

    var footerItems: [AutofillBottomSheetFooterItem] {
        [.link(title: .Addresses.BottomSheet.ManageAddressesButton,
               action: { [weak self] in self?.manageAddressesInfoAction?() })]
    }

    func load() async {
        fetchAddresses()
    }
}
