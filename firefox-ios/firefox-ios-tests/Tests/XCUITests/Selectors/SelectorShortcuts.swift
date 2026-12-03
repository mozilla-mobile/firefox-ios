// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

extension Selector {
    // For elements with id
    static func anyId(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .anyById(id), value: id, description: description, groups: groups)
    }

    /// Matches an element of any type by its accessibility identifier. Use when the element's XCUIElement
    /// type is uncertain (e.g. a label that surfaces as a link/otherElement due to embedded interactions).
    static func anyElementById(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .anyElementById(id), value: id, description: description, groups: groups)
    }

    static func buttonId(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .buttonById(id), value: id, description: description, groups: groups)
    }

    static func staticTextId(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .staticTextById(id), value: id, description: description, groups: groups)
    }

    static func textFieldId(_ id: String, description: String, groups: [String] = []) -> Selector {
         Selector(strategy: .textFieldById(id), value: id, description: description, groups: groups)
    }

    // For searching for text (label) instead of the id
    static func staticTextByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
        let p = NSPredicate(format: "elementType == %d AND label == %@", XCUIElement.ElementType.staticText.rawValue, label)
        return Selector(strategy: .predicate(p), value: label, description: description, groups: groups)
    }

    // For containers
    static func collectionViewIdOrLabel(_ value: String, description: String, groups: [String] = []) -> Selector {
        let p = NSPredicate(
            format: "elementType == %d AND (identifier == %@ OR label == %@)",
            XCUIElement.ElementType.collectionView.rawValue,
            value,
            value
        )
        return Selector(strategy: .predicate(p), value: value, description: description, groups: groups)
    }

    static func tableIdOrLabel(_ value: String, description: String, groups: [String] = []) -> Selector {
        let p = NSPredicate(
            format: "elementType == %d AND (identifier == %@ OR label == %@)",
            XCUIElement.ElementType.table.rawValue,
            value,
            value
        )
        return Selector(strategy: .predicate(p), value: value, description: description, groups: groups)
    }

    static func buttonByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
        let p = NSPredicate(
            format: "elementType == %d AND (label == %@ OR identifier == %@)",
            XCUIElement.ElementType.button.rawValue,
            label,
            label
        )
        return Selector(strategy: .predicate(p), value: label, description: description, groups: groups)
    }

    static func navigationBarId(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .predicate(
            NSPredicate(
                format: "elementType == %d AND identifier == %@",
                XCUIElement.ElementType.navigationBar.rawValue,
                id
            )
        ),
        value: id,
        description: description,
        groups: groups
        )
    }

    static func firstTable(description: String, groups: [String] = []) -> Selector {
        let p = NSPredicate(format: "elementType == %d", XCUIElement.ElementType.table.rawValue)
        return Selector(strategy: .predicate(p), value: "firstTable", description: description, groups: groups)
    }

    static func imageId(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .imageById(id), value: id, description: description, groups: groups)
    }

    static func tableOtherById(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .otherInTablesById(id), value: id, description: description, groups: groups)
    }

    static func tableCellById(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .tableCellById(id), value: id, description: description, groups: groups)
    }

    static func cellById(_ id: String, description: String, groups: [String] = []) -> Selector {
        let p = NSPredicate(format: "elementType == %d AND identifier == %@",
                            XCUIElement.ElementType.cell.rawValue,
                            id)
        return Selector(strategy: .predicate(p), value: id, description: description, groups: groups)
    }

    static func cellIdBeginsWith(_ prefix: String, description: String, groups: [String] = []) -> Selector {
        let p = NSPredicate(format: "elementType == %d AND identifier BEGINSWITH %@",
                            XCUIElement.ElementType.cell.rawValue,
                            prefix)
        return Selector(strategy: .predicate(p), value: prefix, description: description, groups: groups)
    }

    static func cellLabelBeginsWith(_ prefix: String, description: String, groups: [String] = []) -> Selector {
        let p = NSPredicate(format: "elementType == %d AND label BEGINSWITH %@",
                            XCUIElement.ElementType.cell.rawValue,
                            prefix)
        return Selector(strategy: .predicate(p), value: prefix, description: description, groups: groups)
    }

    /// Matches a toggle row by the text it shows, for rows whose cell has neither an identifier nor a label.
    static func switchCellContainingStaticText(_ label: String,
                                               description: String,
                                               groups: [String] = []) -> Selector {
        Selector(strategy: .switchCellContainingStaticText(label), value: label, description: description, groups: groups)
    }

    static func cellByLabel(_ label: String, description: String, groups: [String]) -> Selector {
        let p = NSPredicate(format: "elementType == %d AND label == %@",
                            XCUIElement.ElementType.cell.rawValue,
                            label
        )
        return Selector(strategy: .predicate(p), value: label, description: description, groups: groups)
    }

    static func linkById(_ id: String, description: String, groups: [String] = []) -> Selector {
            Selector(strategy: .linkById(id), value: id, description: description, groups: groups)
    }

    static func imageById(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(
            strategy: .predicate(
                NSPredicate(
                    format: "elementType == %d AND identifier == %@",
                    XCUIElement.ElementType.image.rawValue,
                    id
                )
            ),
            value: id,
            description: description,
            groups: groups
        )
    }

    static func iconById(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(
            strategy: .predicate(
                NSPredicate(
                    format: "elementType == %d AND identifier == %@",
                    XCUIElement.ElementType.icon.rawValue,
                    id
                )
            ),
            value: id,
            description: description,
            groups: groups
        )
    }

    static func staticTextByExactLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
        Selector(
            strategy: .predicate(
                NSPredicate(
                    format: "elementType == %d AND label == %@",
                    XCUIElement.ElementType.staticText.rawValue,
                    label
                )
            ),
            value: label,
            description: description,
            groups: groups
        )
    }

    static func textFieldContainingButton(labeled label: String,
                                          description: String,
                                          groups: [String] = []) -> Selector {
        Selector(strategy: .textFieldContainingButtonByLabel(label), value: label, description: description, groups: groups)
    }

    static func staticTextLabelContains(_ text: String, description: String, groups: [String] = []) -> Selector {
        Selector(
            strategy: .predicate(
                NSPredicate(
                    format: "elementType == %d AND label CONTAINS %@",
                    XCUIElement.ElementType.staticText.rawValue,
                    text
                )
            ),
            value: text,
            description: description,
            groups: groups
        )
    }

    static func staticTextLabelBeginsWith(_ prefix: String, description: String, groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND label BEGINSWITH %@",
            XCUIElement.ElementType.staticText.rawValue,
            prefix
        )
        return Selector(strategy: .predicate(predicate),
                        value: prefix,
                        description: description,
                        groups: groups)
    }

    static func cellStaticTextLabelContains(_ text: String, description: String, groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND label CONTAINS[c] %@",
            XCUIElement.ElementType.staticText.rawValue,
            text
        )
        return Selector(strategy: .predicate(predicate),
                        value: text,
                        description: description,
                        groups: groups)
    }

    static func searchFieldById(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .predicate(
            NSPredicate(format: "elementType == %d AND identifier == %@", XCUIElement.ElementType.searchField.rawValue, id)
            ),
                 value: id,
                 description: description,
                 groups: groups
        )
    }

    static func searchFieldByIdOrLabel(_ value: String, description: String, groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND (identifier == %@ OR label == %@)",
            XCUIElement.ElementType.searchField.rawValue,
            value,
            value
        )
        return Selector(strategy: .predicate(predicate),
                        value: value,
                        description: description,
                        groups: groups
        )
    }

    static func linkStaticTextByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND label == %@",
            XCUIElement.ElementType.staticText.rawValue,
            label
        )
        return Selector(strategy: .predicate(predicate),
                        value: label,
                        description: description,
                        groups: groups
        )
    }

    static func switchById(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .predicate(
            NSPredicate(format: "elementType == %d AND identifier == %@",
                        XCUIElement.ElementType.switch.rawValue,
                        id)
            ),
                 value: id,
                 description: description,
                 groups: groups
        )
    }

    static func webViewOtherByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND (identifier == %@ OR label == %@)",
            XCUIElement.ElementType.other.rawValue,
            label,
            label
        )
        return Selector(strategy: .predicate(predicate),
                        value: label,
                        description: description,
                        groups: groups)
    }

    static func navigationBarByTitle(_ title: String, description: String, groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND (identifier == %@ OR label == %@)",
            XCUIElement.ElementType.navigationBar.rawValue,
            title,
            title
        )
        return Selector(strategy: .predicate(predicate),
                        value: title,
                        description: description,
                        groups: groups)
    }

    static func tableCellByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND (label == %@ OR identifier == %@)",
            XCUIElement.ElementType.cell.rawValue,
            label,
            label
        )
        return Selector(strategy: .predicate(predicate),
                        value: label,
                        description: description,
                        groups: groups)
    }

    static func buttonIdOrLabel(_ value: String,
                                description: String,
                                groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND (identifier == %@ OR label == %@)",
            XCUIElement.ElementType.button.rawValue,
            value,
            value
        )
        return Selector(strategy: .predicate(predicate),
                        value: value,
                        description: description,
                        groups: groups
        )
    }

    static func springboardPasscodeField(description: String, groups: [String] = []) -> Selector {
        let p = NSPredicate(
            format: "elementType == %d",
            XCUIElement.ElementType.secureTextField.rawValue
        )
        return Selector(strategy: .predicate(p),
                        value: "springboardPasscode",
                        description: description,
                        groups: groups
        )
    }

    static func switchByIdOrLabel(_ value: String,
                                  description: String,
                                  groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND (identifier == %@ OR label == %@)",
            XCUIElement.ElementType.switch.rawValue,
            value,
            value
        )
        return Selector(strategy: .predicate(predicate),
                        value: value,
                        description: description,
                        groups: groups)
    }

    /// Matches buttons whose identifier starts with `prefix`, leaving out the one with identifier `excludedId`.
    static func buttonIdBeginsWith(_ prefix: String,
                                   excluding excludedId: String,
                                   description: String,
                                   groups: [String] = []) -> Selector {
        let p = NSPredicate(format: "elementType == %d AND identifier BEGINSWITH %@ AND identifier != %@",
                            XCUIElement.ElementType.button.rawValue,
                            prefix,
                            excludedId)
        return Selector(strategy: .predicate(p), value: prefix, description: description, groups: groups)
    }

    static func buttonLabelContains(_ text: String,
                                    description: String,
                                    groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND label CONTAINS[c] %@",
            XCUIElement.ElementType.button.rawValue,
            text
        )

        return Selector(
            strategy: .predicate(predicate),
            value: text,
            description: description,
            groups: groups
        )
    }

    /// Matches a button whose label contains either text, for elements labelled differently per scheme.
    static func buttonLabelContainsEither(_ text: String,
                                          or otherText: String,
                                          description: String,
                                          groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND (label CONTAINS[c] %@ OR label CONTAINS[c] %@)",
            XCUIElement.ElementType.button.rawValue,
            text,
            otherText
        )

        return Selector(
            strategy: .predicate(predicate),
            value: text,
            description: description,
            groups: groups
        )
    }

    static func anyIdOrLabel(_ value: String,
                             description: String,
                             groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "(identifier == %@ OR label == %@)",
            value,
            value
        )

        return Selector(
            strategy: .predicate(predicate),
            value: value,
            description: description,
            groups: groups
        )
    }

    static func alertByTitle(_ title: String,
                             description: String,
                             groups: [String] = []) -> Selector {
        let predicate = NSPredicate(
            format: "elementType == %d AND (identifier CONTAINS[c] %@ OR label CONTAINS[c] %@)",
            XCUIElement.ElementType.alert.rawValue,
            title,
            title
        )

        return Selector(
            strategy: .predicate(predicate),
            value: title,
            description: description,
            groups: groups
        )
    }

    static func tableFirstMatch(description: String,
                                groups: [String] = []) -> Selector {
            Selector(strategy: .anyById(""),
                     value: "FirstTable",
                     description: description,
                     groups: groups)
    }

    static func tableById(_ value: String,
                          description: String,
                          groups: [String] = []) -> Selector {
        Selector(strategy: .tableById(value),
                 value: value,
                 description: description,
                 groups: groups)
    }

    static func staticTextInTablesByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
          Selector(
              strategy: .staticTextInTablesByLabel(label),
              value: label,
              description: description,
              groups: groups
          )
      }

    static func tableCellButtonById(_ id: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .tableCellButtonById(id), value: id, description: description, groups: groups)
    }

    static func buttonInNavigationBarByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
        return Selector(strategy: .navigationBarButtonById(label), value: label, description: description, groups: groups)
    }

    static func navigationBarByIdOrLabel(_ value: String, description: String, groups: [String] = []) -> Selector {
        Selector(
            strategy: .navigationBarByIdOrLabel(value),
            value: value,
            description: description,
            groups: groups
        )
     }

    static func linkStaticTextById(_ id: String, description: String, groups: [String] = []) -> Selector {
          Selector(
              strategy: .linkStaticTextById(id),
              value: id,
              description: description,
              groups: groups
          )
    }

    static func pageIndicatorById(_ id: String, description: String, groups: [String] = []) -> Selector {
         return Selector(strategy: .pageIndicatorById(id), value: id, description: description, groups: groups)
    }

    static func buttonStaticTextByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
          Selector(
              strategy: .buttonStaticTextByLabel(label),
              value: label,
              description: description,
              groups: groups
          )
    }

    static func otherElementsButtonStaticTextByLabel(
        _ label: String,
        description: String,
        groups: [String] = []) -> Selector {
          Selector(
              strategy: .otherElementsButtonStaticTextByLabel(label),
              value: label,
              description: description,
              groups: groups
          )
    }

    static func collectionViewLinkById(_ id: String, description: String, groups: [String] = []) -> Selector {
          Selector(
              strategy: .collectionViewLinkById(id),
              value: id,
              description: description,
              groups: groups
          )
    }

    static func cellButtonById(_ id: String, description: String, groups: [String] = []) -> Selector {
          Selector(
              strategy: .cellButtonById(id),
              value: id,
              description: description,
              groups: groups
          )
    }

    static func otherElementId(_ id: String, description: String, groups: [String] = []) -> Selector {
          Selector(strategy: .predicate(
              NSPredicate(
                  format: "elementType == %d AND identifier == %@",
                  XCUIElement.ElementType.other.rawValue,
                  id
              )
          ),
          value: id,
          description: description,
          groups: groups
          )
    }

    static func collectionViewButtonByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .collectionViewButtonByLabel(label), value: label, description: description, groups: groups)
    }

    static func otherElementsButtonByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .otherElementsButtonByLabel(label), value: label, description: description, groups: groups)
    }

    /// Matches a button only inside `container`, for labels that other buttons in the app share.
    static func buttonByLabel(_ label: String,
                              in container: Selector,
                              description: String,
                              groups: [String] = []) -> Selector {
        Selector(
            strategy: .buttonInContainerByLabel(container: container, label: label),
            value: label,
            description: description,
            groups: groups
        )
    }

    /// Matches the first text field inside `container`, e.g. a form field in a web view.
    static func textField(in container: Selector, description: String, groups: [String] = []) -> Selector {
        Selector(
            strategy: .textFieldInContainer(container: container),
            value: "textField",
            description: description,
            groups: groups
        )
    }

    /// Matches elements of `type` inside `container`, optionally filtered by `matching` and by what they contain.
    static func element(_ type: XCUIElement.ElementType,
                        in container: Selector,
                        matching: NSPredicate? = nil,
                        containing: NSPredicate? = nil,
                        value: String,
                        description: String,
                        groups: [String] = []) -> Selector {
        Selector(
            strategy: .elementInContainer(container: container, type: type, matching: matching, containing: containing),
            value: value,
            description: description,
            groups: groups
        )
    }

    static func staticTextByExactLabel(_ label: String,
                                       in container: Selector,
                                       description: String,
                                       groups: [String] = []) -> Selector {
        element(.staticText,
                in: container,
                matching: NSPredicate(format: "label == %@", label),
                value: label,
                description: description,
                groups: groups)
    }

    /// Matches cells inside `container` holding a text with this exact label.
    static func cellContainingStaticText(_ label: String,
                                         in container: Selector,
                                         description: String,
                                         groups: [String] = []) -> Selector {
        element(.cell,
                in: container,
                containing: NSPredicate(format: "elementType == %d AND label == %@",
                                        XCUIElement.ElementType.staticText.rawValue,
                                        label),
                value: label,
                description: description,
                groups: groups)
    }

    /// Matches cells inside `container` holding a text whose label starts with `prefix`.
    static func cellContainingStaticText(beginningWith prefix: String,
                                         in container: Selector,
                                         description: String,
                                         groups: [String] = []) -> Selector {
        element(.cell,
                in: container,
                containing: NSPredicate(format: "elementType == %d AND label BEGINSWITH %@",
                                        XCUIElement.ElementType.staticText.rawValue,
                                        prefix),
                value: prefix,
                description: description,
                groups: groups)
    }

    static func imageId(_ id: String, in container: Selector, description: String, groups: [String] = []) -> Selector {
        element(.image,
                in: container,
                matching: NSPredicate(format: "identifier == %@", id),
                value: id,
                description: description,
                groups: groups)
    }

    static func buttonLabelBeginsWith(_ prefix: String,
                                      in container: Selector,
                                      description: String,
                                      groups: [String] = []) -> Selector {
        element(.button,
                in: container,
                matching: NSPredicate(format: "label BEGINSWITH %@", prefix),
                value: prefix,
                description: description,
                groups: groups)
    }

    static func elementType(_ type: XCUIElement.ElementType, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .predicate(NSPredicate(format: "elementType == %d", type.rawValue)),
                 value: "\(type)",
                 description: description,
                 groups: groups)
    }

    /// Matches an alert-style action sheet: a Sheet element, or on iOS 17 the "Other" labelled with its title.
    static func actionSheet(titled title: String, description: String, groups: [String] = []) -> Selector {
        Selector(strategy: .actionSheetByTitle(title), value: title, description: description, groups: groups)
    }

    /// Matches the collection view holding an element whose identifier starts with `prefix`.
    static func collectionViewContainingIdPrefix(_ prefix: String,
                                                 description: String,
                                                 groups: [String] = []) -> Selector {
        Selector(
            strategy: .collectionViewContainingIdPrefix(prefix),
            value: prefix,
            description: description,
            groups: groups
        )
    }

    /// Edit menu items surface as menu items on older iOS and as buttons on newer versions.
    static func menuItemOrButtonByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
        let p = NSPredicate(
            format: "(elementType == %d OR elementType == %d) AND label == %@",
            XCUIElement.ElementType.menuItem.rawValue,
            XCUIElement.ElementType.button.rawValue,
            label
        )
        return Selector(strategy: .predicate(p), value: label, description: description, groups: groups)
    }

    /// Matches a button by label, skipping the button with `excludedButtonId`,
    /// or the menu item with `menuItemId` (older iOS surfaces the same control as a menu item).
    static func buttonByLabelOrMenuItemId(_ labels: [String],
                                          excludingButtonId excludedButtonId: String,
                                          menuItemId: String,
                                          description: String,
                                          groups: [String] = []) -> Selector {
        let p = NSPredicate(
            format: "(elementType == %d AND label IN %@ AND identifier != %@) " +
                    "OR (elementType == %d AND identifier == %@)",
            XCUIElement.ElementType.button.rawValue,
            labels,
            excludedButtonId,
            XCUIElement.ElementType.menuItem.rawValue,
            menuItemId
        )
        return Selector(
            strategy: .predicate(p),
            value: labels.joined(separator: "|"),
            description: description,
            groups: groups
        )
    }

    static func otherElementByLabel(_ label: String, description: String, groups: [String] = []) -> Selector {
          Selector(strategy: .predicate(
              NSPredicate(
                  format: "elementType == %d AND label == %@",
                  XCUIElement.ElementType.other.rawValue,
                  label
              )
          ),
          value: label,
          description: description,
          groups: groups
          )
    }
}

extension XCUIElement {
    func buttonContainingText(_ text: String) -> XCUIElement {
        return self.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }
}
