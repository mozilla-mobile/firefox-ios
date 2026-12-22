// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common
import Storage
import Shared

import enum MozillaAppServices.AutofillApiError
import struct MozillaAppServices.CreditCard

enum CreditCardBottomSheetState: String, Equatable, CaseIterable {
    case save
    case update
    case selectSavedCard

    var title: String {
        switch self {
        case .save:
            return .CreditCard.RememberCreditCard.MainTitle
        case .update:
            return .CreditCard.UpdateCreditCard.MainTitle
        case .selectSavedCard:
            return .CreditCard.SelectCreditCard.MainTitle
        }
    }

    var yesButtonTitle: String {
        switch self {
        case .save:
            return .CreditCard.RememberCreditCard.MainButtonTitle
        case .update:
            return .CreditCard.UpdateCreditCard.MainButtonTitle
        case .selectSavedCard:
            return ""
        }
    }
}

@MainActor
final class CreditCardBottomSheetViewModel: ObservableObject {
    private var logger: Logger
    let autofill: CreditCardProvider
    @Published var creditCard: CreditCard?
    @Published var creditCards: [CreditCard]?

    /// Called after the card was saved or updated, with the error if that failed.
    var didTapYesClosure: ((Error?) -> Void)?
    var didTapManageCardsClosure: (() -> Void)?
    var didSelectCreditCardToFill: ((UnencryptedCreditCardFields) -> Void)?
    var decryptedCreditCard: UnencryptedCreditCardFields?
    var state: CreditCardBottomSheetState

    init(creditCardProvider: CreditCardProvider,
         creditCard: CreditCard?,
         decryptedCreditCard: UnencryptedCreditCardFields?,
         preloadedCreditCards: [CreditCard]? = nil,
         logger: Logger = DefaultLogger.shared,
         state: CreditCardBottomSheetState) {
        self.autofill = creditCardProvider
        self.state = state
        self.logger = logger
        let shouldUsePreloadedCreditCards = state == .selectSavedCard && preloadedCreditCards != nil
        creditCards = shouldUsePreloadedCreditCards ? preloadedCreditCards : [CreditCard]()
        if !shouldUsePreloadedCreditCards {
            updateCreditCardList { _ in }
        }
        if creditCard != nil {
            self.creditCard = creditCard
            self.decryptedCreditCard = decryptedCreditCard
        } else {
            self.decryptedCreditCard = decryptedCreditCard
            self.creditCard = decryptedCreditCard?.convertToTempCreditCard()
        }
    }

    // MARK: Main Button Action
    public func didTapMainButton(queue: DispatchQueueInterface = DispatchQueue.main,
                                 completion: @escaping @Sendable (Error?) -> Void) {
        let decryptedCard = getPlainCreditCardValues(bottomSheetState: state)
        switch state {
        case .save:
            saveCreditCard(with: decryptedCard) { [logger] _, error in
                queue.async {
                    guard let error = error else {
                        completion(nil)
                        return
                    }
                    logger.log("Unable to save credit card",
                               level: .fatal,
                               category: .autofill,
                               description: "\(error)")
                    completion(error)
                }
            }
        case .update:
            updateCreditCard(for: creditCard?.guid,
                             with: decryptedCard) { [logger] _, error in
                queue.async {
                    guard let error = error else {
                        completion(nil)
                        return
                    }
                    logger.log("Unable to save credit card",
                               level: .fatal,
                               category: .autofill,
                               description: "\(error)")
                    completion(error)
                }
            }
        case .selectSavedCard:
            break
        }
    }

    // MARK: Save Credit Card
    public func saveCreditCard(with decryptedCard: UnencryptedCreditCardFields?,
                               completion: @escaping @Sendable (CreditCard?, Error?) -> Void) {
        guard let decryptedCard = decryptedCard else {
            completion(
                nil,
                AutofillApiError.UnexpectedAutofillApiError(reason: "SaveCreditCard: nil decryptedCreditCard card")
            )
            return
        }
        autofill.addCreditCard(creditCard: decryptedCard,
                               completion: completion)
    }

    // MARK: Update Credit Card
    func updateCreditCard(for creditCardGUID: String?,
                          with decryptedCard: UnencryptedCreditCardFields?,
                          completion: @escaping @Sendable (Bool?, Error?) -> Void) {
        guard let creditCardGUID = creditCardGUID else {
            completion(false, AutofillApiError.UnexpectedAutofillApiError(reason: "nil credit card GUID"))
            return
        }
        guard let decryptedCard = decryptedCard else {
            completion(
                false,
                AutofillApiError.UnexpectedAutofillApiError(reason: "UpdateCreditCard: nil decryptedCreditCard card")
            )
            return
        }
        autofill.updateCreditCard(id: creditCardGUID,
                                  creditCard: decryptedCard,
                                  completion: completion)
    }

    // MARK: Helper Methods
    func getPlainCreditCardValues(bottomSheetState: CreditCardBottomSheetState,
                                  row: Int? = nil) -> UnencryptedCreditCardFields? {
        switch bottomSheetState {
        case .save:
            guard let plainCard = decryptedCreditCard else { return nil }
            return plainCard
        case .update:
            guard let creditCard = creditCard else {
                return nil
            }
            let updatedDecryptedCreditCard = updateDecryptedCreditCard(from: creditCard,
                                                                       with: creditCard.ccNumber,
                                                                       fieldValues: decryptedCreditCard)
            return updatedDecryptedCreditCard
        case .selectSavedCard:
            guard let row = row,
                  let selectedCreditCard = getSavedCreditCard(for: row)
            else {
                return nil
            }

            let decryptedCreditCardNum = selectedCreditCard.ccNumber

            guard !decryptedCreditCardNum.isEmpty else {
                return nil
            }
            // We need to show only 2 digits but save full year for sync
            let period = Int64(Date.getCurrentPeriod())
            let selectedExpYear = selectedCreditCard.ccExpYear
            let yearVal = selectedExpYear < 1000 ? selectedExpYear + period : selectedExpYear
            let plainTextCard = UnencryptedCreditCardFields(ccName: selectedCreditCard.ccName,
                                                            ccNumber: decryptedCreditCardNum,
                                                            ccNumberLast4: selectedCreditCard.ccNumberLast4,
                                                            ccExpMonth: selectedCreditCard.ccExpMonth,
                                                            ccExpYear: yearVal,
                                                            ccType: selectedCreditCard.ccType)
            return plainTextCard
        }
    }

    func getConvertedCreditCardValues(bottomSheetState: CreditCardBottomSheetState,
                                      row: Int? = nil) -> CreditCard? {
        switch bottomSheetState {
        case .save:
            guard let plainCard = decryptedCreditCard else { return nil }
            return plainCard.convertToTempCreditCard()
        case .update:
            guard let creditCard = creditCard, !creditCard.ccNumber.isEmpty,
                  let updatedDecryptedCreditCard = updateDecryptedCreditCard(
                    from: creditCard,
                    with: creditCard.ccNumber,
                    fieldValues: decryptedCreditCard)
            else {
                return nil
            }
            return updatedDecryptedCreditCard.convertToTempCreditCard()
        case .selectSavedCard:
            guard let row = row else { return nil }
            return getSavedCreditCard(for: row)
        }
    }

    private func getSavedCreditCard(for row: Int) -> CreditCard? {
        guard row > -1,
              let creditCards = creditCards,
              !creditCards.isEmpty,
              row < creditCards.count
        else {
            return nil
        }
        return creditCards[row]
    }

    func updateDecryptedCreditCard(
        from originalCreditCard: CreditCard,
        with ccNumberDecrypted: String,
        fieldValues decryptedCard: UnencryptedCreditCardFields?
    ) -> UnencryptedCreditCardFields? {
        guard var decryptedCreditCardVal = decryptedCard,
              !ccNumberDecrypted.isEmpty
        else {
            return nil
        }

        // Note: For updation we keep the same credit card number, type and last 4 digits
        decryptedCreditCardVal.ccNumber = ccNumberDecrypted
        decryptedCreditCardVal.ccType = originalCreditCard.ccType
        decryptedCreditCardVal.ccNumberLast4 = originalCreditCard.ccNumberLast4

        // Update name, expiry month and expiry year if they are valid
        // Name
        let name = decryptedCreditCardVal.ccName
        decryptedCreditCardVal.ccName = !name.isEmpty ? name : originalCreditCard.ccName

        // Month
        let month = decryptedCreditCardVal.ccExpMonth
        let isValidMonth = (1...12).contains(Int(month))
        decryptedCreditCardVal.ccExpMonth = isValidMonth ? month : originalCreditCard.ccExpMonth

        // Year
        var decryptedYearVal = decryptedCreditCardVal.ccExpYear
        var originalYearVal = originalCreditCard.ccExpYear
        let currentYear = Calendar.current.component(.year, from: Date()) % 100
        let isValidYear = (currentYear...99).contains(Int(decryptedYearVal) % 100)
        // We need to show only 2 digits but save full year for sync
        let period = Int64(Date.getCurrentPeriod())
        decryptedYearVal = decryptedYearVal < 1000 ? decryptedYearVal + period : decryptedYearVal
        originalYearVal = originalYearVal < 1000 ? originalYearVal + period : originalYearVal
        decryptedCreditCardVal.ccExpYear = isValidYear ? decryptedYearVal : originalYearVal

        return decryptedCreditCardVal
    }

    private func listStoredCreditCards(completionHandler: @Sendable @escaping ([CreditCard]?) -> Void) {
        autofill.listCreditCards(completion: { creditCards, error in
            guard let creditCards = creditCards,
                  error == nil else {
                completionHandler(nil)
                return
            }
            completionHandler(creditCards)
        })
    }

    func updateCreditCardList(completionHandler: @escaping @Sendable ([CreditCard]?) -> Void) {
        guard state == .selectSavedCard else {
            completionHandler(nil)
            return
        }
        listStoredCreditCards { [weak self] cards in
            Task { @MainActor in
                self?.creditCards = cards
                completionHandler(cards)
            }
        }
    }

    // MARK: Accessibility
    /// Describes the card, with the last 4 digits spelled out by VoiceOver.
    func a11yLabel(for creditCard: CreditCard) -> AttributedString {
        let localizedDate = localizedDate(year: Int(creditCard.ccExpYear), month: Int(creditCard.ccExpMonth)) ?? ""
        var label = AttributedString(String(format: .CreditCard.Settings.ListItemA11y,
                                            creditCard.ccType,
                                            creditCard.ccName,
                                            creditCard.ccNumberLast4,
                                            localizedDate))
        if let range = label.range(of: creditCard.ccNumberLast4) {
            label[range].accessibilitySpeechSpellsOutCharacters = true
        }
        return label
    }

    func localizedDate(year: Int, month: Int) -> String? {
        var dateComponents = DateComponents()
        dateComponents.year = year
        dateComponents.month = month
        dateComponents.day = 1

        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: dateComponents) else {
            return nil
        }

        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .long
        dateFormatter.timeStyle = .none
        dateFormatter.locale = Locale.current
        return dateFormatter.string(from: date)
    }
}

extension CreditCardBottomSheetViewModel: AutofillBottomSheetModel {
    private var numberOfCards: Int {
        switch state {
        case .save, .update:
            return 1
        case .selectSavedCard:
            return creditCards?.count ?? 1
        }
    }

    /// The cards shown as list rows. Only `selectSavedCard` rows can be tapped, to fill the selected card.
    var listItems: [AutofillListItem] {
        return (0..<numberOfCards).compactMap { row in
            guard let creditCard = getConvertedCreditCardValues(bottomSheetState: state, row: row) else { return nil }
            let action: (() -> Void)? = state == .selectSavedCard
                ? { [weak self] in self?.handleCreditCardSelection(row: row) }
                : nil
            return AutofillListItem(
                icon: icon(for: creditCard),
                title: "\(displayName(for: creditCard)) •••• \(creditCard.ccNumberLast4)",
                description: "\(String.CreditCard.DisplayCard.ExpiresLabel) "
                    + String(format: "%02lld/%02lld", creditCard.ccExpMonth, creditCard.ccExpYear % 100),
                a11yLabel: a11yLabel(for: creditCard),
                a11yIdentifier: "creditCardCell_\(row)",
                action: action
            )
        }
    }

    /// The card's nickname, or its brand if it has none.
    private func displayName(for creditCard: CreditCard) -> String {
        if let nickname = creditCard.ccLabel, !nickname.isEmpty { return nickname }
        return CreditCardType(rawValue: creditCard.ccType.uppercased())?.displayName ?? creditCard.ccType
    }

    /// The card vendor's logo, or a generic card icon for unknown vendors.
    private func icon(for creditCard: CreditCard) -> AutofillListIcon {
        guard let logo = CreditCardType(rawValue: creditCard.ccType.uppercased())?.imageName else {
            return .symbol(StandardImageIdentifiers.Large.creditCard)
        }
        return .logo(logo)
    }

    var footerItems: [AutofillBottomSheetFooterItem] {
        let manageCardsTitle: String = .CreditCard.UpdateCreditCard.ManageCardsButtonTitle
        let manageCardsA11yIdentifier = AccessibilityIdentifiers.RememberCreditCard.manageCardsButton
        let manageCards: () -> Void = { [weak self] in self?.didTapManageCardsClosure?() }
        let yesButton = AutofillBottomSheetFooterItem.primaryButton(
            title: state.yesButtonTitle,
            a11yIdentifier: AccessibilityIdentifiers.RememberCreditCard.yesButton,
            action: { [weak self] in self?.didTapYes() }
        )

        switch state {
        case .save:
            return [yesButton]
        case .update:
            return [
                yesButton,
                .tertiaryButton(title: manageCardsTitle, a11yIdentifier: manageCardsA11yIdentifier, action: manageCards)
            ]
        case .selectSavedCard:
            return [.link(title: manageCardsTitle, a11yIdentifier: manageCardsA11yIdentifier, action: manageCards)]
        }
    }

    private func didTapYes() {
        didTapMainButton { [weak self] error in
            DispatchQueue.main.async { [weak self] in
                self?.didTapYesClosure?(error)
            }
        }
    }

    func handleCreditCardSelection(row: Int) {
        guard let plainTextCreditCard = getPlainCreditCardValues(bottomSheetState: .selectSavedCard, row: row) else {
            // A nil means the card couldn't be decrypted. The Keychain key is unavailable.
            logger.log("Credit card autofill selection failed: unable to decrypt selected card.",
                       level: .warning,
                       category: .autofill)
            TelemetryWrapper.recordEvent(category: .action, method: .tap, object: .creditCardAutofillFailed)
            return
        }
        didSelectCreditCardToFill?(plainTextCreditCard)
    }
}
