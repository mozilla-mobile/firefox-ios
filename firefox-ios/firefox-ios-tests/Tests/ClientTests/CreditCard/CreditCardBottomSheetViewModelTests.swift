// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import MozillaAppServices
import Shared
import Storage
import UIKit
import XCTest

@testable import Client

class CreditCardBottomSheetViewModelTests: XCTestCase {
    private var autofill: MockCreditCardProvider!
    private var dispatchQueue: MockDispatchQueue!
    private var samplePlainTextCard = UnencryptedCreditCardFields(ccName: "Allen Burges",
                                                                  ccNumber: "4111111111111111",
                                                                  ccNumberLast4: "1111",
                                                                  ccExpMonth: 3,
                                                                  ccExpYear: 2043,
                                                                  ccType: "VISA")

    private var samplePlainTextUpdateCard = UnencryptedCreditCardFields(ccName: "Allen Burgers",
                                                                        ccNumber: "4111111111111111",
                                                                        ccNumberLast4: "1111",
                                                                        ccExpMonth: 09,
                                                                        ccExpYear: 2056,
                                                                        ccType: "VISA")
    private var sampleCreditCard = CreditCard(guid: "1",
                                              ccName: "Allen Burges",
                                              ccNumber: "4111111111111111",
                                              ccNumberLast4: "1111",
                                              ccExpMonth: 3,
                                              ccExpYear: 2043,
                                              ccType: "VISA",
                                              timeCreated: 1234678,
                                              timeLastUsed: nil,
                                              timeLastModified: 123123,
                                              timesUsed: 123123)

    override func setUp() {
        super.setUp()
        autofill = MockCreditCardProvider()
        dispatchQueue = MockDispatchQueue()
    }

    override func tearDown() {
        autofill = nil
        dispatchQueue = nil
        super.tearDown()
    }

    // MARK: - Test Cases
    @MainActor
    func test_saveCreditCard_callsAddCreditCard() throws {
        let subject = createSubject()

        let expectation = expectation(description: "wait for credit card fields to be saved")
        let decryptedCreditCard = try XCTUnwrap(subject.getPlainCreditCardValues(bottomSheetState: .save))
        // Make sure the year saved is a 4 digit year and not 2 digit
        // 2000 because that is our current period
        XCTAssertTrue(decryptedCreditCard.ccExpYear > 2000)
        subject.saveCreditCard(with: decryptedCreditCard) { [autofill] creditCard, error in
            XCTAssertEqual(autofill?.addCreditCardCalledCount, 1)
            expectation.fulfill()
        }
        waitForExpectations(timeout: 1.0)
    }

    @MainActor
    func test_saveAndUpdateCreditCard_callsProperAutofillMethods() throws {
        let subject = createSubject()

        subject.state = .save
        let expectationSave = expectation(description: "wait for credit card fields to be saved")
        let expectationUpdate = expectation(description: "wait for credit card fields to be updated")

        subject.saveCreditCard(with: samplePlainTextCard) {  [autofill, samplePlainTextCard] creditCard, error in
            DispatchQueue.main.async {
                XCTAssertEqual(autofill.addCreditCardCalledCount, 1)
                expectationSave.fulfill()
                subject.state = .update

                subject.updateCreditCard(for: creditCard?.guid,
                                         with: samplePlainTextCard
                ) { didUpdate, error in
                    XCTAssertEqual(autofill.updateCreditCardCalledCount, 1)
                    expectationUpdate.fulfill()
                }
            }
        }
        waitForExpectations(timeout: 6.0)
    }

    @MainActor
    func testViewSetupForRememberCreditCard() throws {
        let subject = createSubject()

        subject.state = .save
        XCTAssertTrue(subject.state.yesButtonTitle == .CreditCard.RememberCreditCard.MainButtonTitle)
        XCTAssertTrue(subject.state.title == .CreditCard.RememberCreditCard.MainTitle)
    }

    @MainActor
    func testViewSetupForUpdateCreditCard() throws {
        let subject = createSubject()

        subject.state = .update
        XCTAssertTrue(subject.state.yesButtonTitle == .CreditCard.UpdateCreditCard.MainButtonTitle)
        XCTAssertTrue(subject.state.title == .CreditCard.UpdateCreditCard.MainTitle)
    }

    @MainActor
    func testViewSetupForSelectSavedCard() {
        let subject = createSubject()

        subject.state = .selectSavedCard
        XCTAssertEqual(subject.state.title, .CreditCard.SelectCreditCard.MainTitle)
    }

    // Update the test to also account for save and selected card flow
    // Ticket: FXIOS-6719
    @MainActor
    func test_save_getPlainCreditCardValues() throws {
        let subject = createSubject()

        subject.state = .save
        let value = try XCTUnwrap(subject.getPlainCreditCardValues(bottomSheetState: .save))
        XCTAssertEqual(value.ccName, samplePlainTextCard.ccName)
        XCTAssertEqual(value.ccExpMonth, samplePlainTextCard.ccExpMonth)
        XCTAssertEqual(value.ccNumberLast4, samplePlainTextCard.ccNumberLast4)
        XCTAssertEqual(value.ccType, samplePlainTextCard.ccType)
        // Make sure the year saved is a 4 digit year and not 2 digit
        // 2000 because that is our current period
        XCTAssertTrue(value.ccExpYear > 2000)
    }

    @MainActor
    func test_getPlainCreditCardValues_NilDecryptedCard() throws {
        let subject = createSubject()

        subject.state = .save
        subject.decryptedCreditCard = nil
        let value = subject.getPlainCreditCardValues(bottomSheetState: .save)
        XCTAssertNil(value)
    }

    @MainActor
    func test_getConvertedCreditCardValues_MasterCard() throws {
        let subject = createSubject()

        subject.state = .save
        let masterCard = UnencryptedCreditCardFields(ccName: "John Doe",
                                                     ccNumber: "5555555555554444",
                                                     ccNumberLast4: "4444",
                                                     ccExpMonth: 12,
                                                     ccExpYear: 2023,
                                                     ccType: "MasterCard")
        subject.decryptedCreditCard = masterCard
        let value = subject.getConvertedCreditCardValues(
            bottomSheetState: .save
        )
        let cardValue = try XCTUnwrap(value)
        XCTAssertEqual(cardValue.ccType, "MasterCard")
    }

    @MainActor
    func test_getPlainCreditCardValues_InvalidMonth() throws {
        let subject = createSubject()

        subject.state = .save
        let invalidCard = UnencryptedCreditCardFields(ccName: "Jane Smith",
                                                      ccNumber: "4111111111111111",
                                                      ccNumberLast4: "1111",
                                                      ccExpMonth: 13, // Invalid month
                                                      ccExpYear: 2023,
                                                      ccType: "VISA")
        subject.decryptedCreditCard = invalidCard
        let value = subject.getPlainCreditCardValues(bottomSheetState: .save)
        XCTAssertNotNil(value)
    }

    @MainActor
    func test_getConvertedCreditCardValues_UpcomingExpiry() throws {
        let subject = createSubject()

        subject.state = .save
        let currentDate = Date()
        let calendar = Calendar.current
        let upcomingMonth = calendar.component(.month, from: currentDate) + 1
        let upcomingYear = calendar.component(.year, from: currentDate)
        let upcomingExpiryCard = UnencryptedCreditCardFields(ccName: "Jane Smith",
                                                             ccNumber: "4111111111111111",
                                                             ccNumberLast4: "1111",
                                                             ccExpMonth: Int64(upcomingMonth),
                                                             ccExpYear: Int64(upcomingYear),
                                                             ccType: "VISA")
        subject.decryptedCreditCard = upcomingExpiryCard
        let value = try XCTUnwrap(subject.getConvertedCreditCardValues(
            bottomSheetState: .save
        ))
        XCTAssertEqual(value.ccExpMonth, Int64(upcomingMonth))
        XCTAssertEqual(value.ccExpYear, Int64(upcomingYear))
    }

    @MainActor
    func test_getConvertedCreditCardValues_WhenStateIsSelectAndRowIsOutOfBounds() throws {
        let subject = createSubject()

        subject.state = .selectSavedCard
        let result = subject.getConvertedCreditCardValues(bottomSheetState: .selectSavedCard,
                                                          row: 9999)
        XCTAssertNil(result)
    }

    @MainActor
    func test_select_PlainCreditCard_WithNegativeRow() throws {
        let subject = createSubject()

        subject.state = .selectSavedCard
        subject.creditCards = [sampleCreditCard]
        let value = subject.getPlainCreditCardValues(bottomSheetState: .selectSavedCard, row: -1)
        XCTAssertNil(value)
    }

    @MainActor
    func test_save_getConvertedCreditCardValues() throws {
        let subject = createSubject()

        subject.state = .save
        let value = try XCTUnwrap(
            subject.getConvertedCreditCardValues(
                bottomSheetState: .save
            )
        )

        XCTAssertEqual(value.ccName, samplePlainTextCard.ccName)
        XCTAssertEqual(value.ccExpMonth, samplePlainTextCard.ccExpMonth)
        XCTAssertEqual(value.ccNumberLast4, samplePlainTextCard.ccNumberLast4)
        XCTAssertEqual(value.ccType, samplePlainTextCard.ccType)
    }

    @MainActor
    func test_update_getConvertedCreditCardValues() throws {
        let subject = createSubject()

        subject.creditCard = sampleCreditCard
        subject.decryptedCreditCard = samplePlainTextCard

        // convert the saved credit card and check values
        let value = try XCTUnwrap(
            subject.getConvertedCreditCardValues(
                bottomSheetState: .update
            )
        )
        XCTAssertEqual(value.ccName, self.samplePlainTextCard.ccName)
        XCTAssertEqual(value.ccExpMonth, self.samplePlainTextCard.ccExpMonth)
        XCTAssertEqual(value.ccNumberLast4, self.samplePlainTextCard.ccNumberLast4)
        XCTAssertEqual(value.ccType, self.samplePlainTextCard.ccType)
    }

    @MainActor
    func test_update_selectConvertedCreditCardValues_ForSpecificRow() throws {
        let subject = createSubject()

        subject.creditCards = [sampleCreditCard]

        let value = try XCTUnwrap(
            subject.getConvertedCreditCardValues(
                bottomSheetState: .selectSavedCard,
                row: 0
            )
        )
        XCTAssertEqual(value.ccName, self.samplePlainTextCard.ccName)
        XCTAssertEqual(value.ccExpMonth, self.samplePlainTextCard.ccExpMonth)
        XCTAssertEqual(value.ccNumberLast4, self.samplePlainTextCard.ccNumberLast4)
        XCTAssertEqual(value.ccType, self.samplePlainTextCard.ccType)
    }

    @MainActor
    func test_update_selectConvertedCreditCardValues_ForInvalidRow() throws {
        let subject = createSubject()

        subject.creditCards = [sampleCreditCard]

        let value = subject.getConvertedCreditCardValues(
            bottomSheetState: .selectSavedCard
        )
        XCTAssertNil(value)
    }

    @MainActor
    func test_update_selectConvertedCreditCardValues_ForMinusRow() throws {
        let subject = createSubject()

        subject.creditCards = [sampleCreditCard]

        let value = subject.getConvertedCreditCardValues(
            bottomSheetState: .selectSavedCard,
            row: -1
        )
        XCTAssertNil(value)
    }

    @MainActor
    func test_update_selectConvertedCreditCardValues_ForEmptyCreditCards() throws {
        let subject = createSubject()

        subject.creditCards = []

        let value = subject.getConvertedCreditCardValues(
            bottomSheetState: .selectSavedCard,
            row: 1
        )
        XCTAssertNil(value)
    }

    @MainActor
    func test_updateDecryptedCreditCard() throws {
        let subject = createSubject()

        let sampleCreditCardVal = sampleCreditCard
        let updatedName = "Red Dragon"
        let updatedMonth: Int64 = 12
        let updatedYear: Int64 = 2048
        let newUnencryptedCreditCard = UnencryptedCreditCardFields(ccName: updatedName,
                                                                   ccNumber: sampleCreditCardVal.ccNumber,
                                                                   ccNumberLast4: sampleCreditCardVal.ccNumberLast4,
                                                                   ccExpMonth: updatedMonth,
                                                                   ccExpYear: updatedYear,
                                                                   ccType: sampleCreditCardVal.ccType)
        let value = try XCTUnwrap(
            subject.updateDecryptedCreditCard(
                from: sampleCreditCardVal,
                with: sampleCreditCardVal.ccNumber,
                fieldValues: newUnencryptedCreditCard
            )
        )
        XCTAssertEqual(value.ccName, updatedName)
        XCTAssertEqual(value.ccExpMonth, updatedMonth)
        XCTAssertEqual(value.ccExpYear, updatedYear)
        XCTAssertEqual(value.ccNumber, sampleCreditCardVal.ccNumber)
    }

    @MainActor
    func test_didTapMainButton_withSaveState_callsAddCreditCard() throws {
        let subject = createSubject()

        subject.state = .save
        subject.decryptedCreditCard = samplePlainTextCard
        let expectation = expectation(description: "wait for credit card fields to be saved")

        subject.didTapMainButton(queue: dispatchQueue) { [autofill] error in
            guard error == nil else {
                XCTFail("Should not have received error: \(String(describing: error?.localizedDescription))")
                return
            }

            XCTAssertEqual(autofill?.addCreditCardCalledCount, 1)
            expectation.fulfill()
        }

        waitForExpectations(timeout: 5.0)
    }

    @MainActor
    func test_didTapMainButton_withUpdateState_callsAddCreditCard() throws {
        let subject = createSubject()

        subject.state = .update
        subject.decryptedCreditCard = samplePlainTextCard
        let expectation = expectation(description: "wait for credit card fields to be updated")

        subject.didTapMainButton(queue: dispatchQueue) { [autofill] error in
            guard error == nil else {
                XCTFail("Should not have received error: \(String(describing: error?.localizedDescription))")
                return
            }
            XCTAssertEqual(autofill?.updateCreditCardCalledCount, 1)
            expectation.fulfill()
        }

        waitForExpectations(timeout: 5.0)
    }

    @MainActor
    func test_updateCreditCardList_callsListCreditCards() throws {
        let subject = createSubject()

        let expectation = expectation(description: "wait for credit card to be added")
        subject.creditCard = nil
        subject.decryptedCreditCard = nil
        subject.state = .selectSavedCard

        subject.updateCreditCardList { [autofill] cards in
            DispatchQueue.main.async {
                XCTAssertEqual(subject.creditCards, cards)
                XCTAssertEqual(cards?.count, 1)
                XCTAssertEqual(cards?.first?.guid, "1")
                XCTAssertEqual(cards?.first?.ccName, "Allen Burges")
                XCTAssertEqual(autofill.listCreditCardsCalledCount, 1)
                expectation.fulfill()
            }
        }
        waitForExpectations(timeout: 5.0)
    }

    @MainActor
    func test_preloadedCreditCards_doesNotCallListCreditCards() throws {
        let secondCreditCard = CreditCard(guid: "2",
                                          ccName: "Jane Smith",
                                          ccNumber: "5555555555554444",
                                          ccNumberLast4: "4444",
                                          ccExpMonth: 12,
                                          ccExpYear: 2040,
                                          ccType: "MasterCard",
                                          timeCreated: 1234678,
                                          timeLastUsed: nil,
                                          timeLastModified: 123123,
                                          timesUsed: 123123)
        let subject = CreditCardBottomSheetViewModel(
            creditCardProvider: autofill,
            creditCard: nil,
            decryptedCreditCard: nil,
            preloadedCreditCards: [sampleCreditCard, secondCreditCard],
            state: .selectSavedCard
        )

        XCTAssertEqual(subject.creditCards?.count, 2)
        XCTAssertEqual(subject.creditCards?.last?.guid, "2")
        XCTAssertEqual(autofill.listCreditCardsCalledCount, 0)

        let value = try XCTUnwrap(
            subject.getConvertedCreditCardValues(
                bottomSheetState: .selectSavedCard,
                row: 1
            )
        )
        XCTAssertEqual(value.ccName, secondCreditCard.ccName)
        XCTAssertEqual(value.ccNumberLast4, secondCreditCard.ccNumberLast4)
    }

    @MainActor
    func test_updateCreditCardList_withoutSelectedSavedCardState_doesNotCallListCreditCards() throws {
        let subject = createSubject()

        let expectation = expectation(description: "wait for credit card to be added")
        subject.creditCard = nil
        subject.decryptedCreditCard = nil

        subject.updateCreditCardList { cards in
            XCTAssertNil(cards)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1.0)
    }

    // MARK: - Sheet content

    @MainActor
    func testListItems_withSelectSavedCard_returnsOneTappableRowPerCard() {
        let secondCreditCard = CreditCard(guid: "2",
                                          ccName: "Jane Smith",
                                          ccNumber: "5555555555554444",
                                          ccNumberLast4: "4444",
                                          ccExpMonth: 12,
                                          ccExpYear: 2040,
                                          ccType: "MasterCard",
                                          timeCreated: 1234678,
                                          timeLastUsed: nil,
                                          timeLastModified: 123123,
                                          timesUsed: 123123)
        let subject = createSubject(state: .selectSavedCard, preloadedCreditCards: [sampleCreditCard, secondCreditCard])

        let items = subject.listItems

        XCTAssertEqual(items.map(\.title), ["Visa •••• 1111", "Mastercard •••• 4444"])
        XCTAssertTrue(items.allSatisfy { $0.action != nil })
    }

    @MainActor
    func testListItems_withNickname_showsItInsteadOfTheBrand() {
        var card = sampleCreditCard
        card.ccLabel = "Travel card"
        let subject = createSubject(state: .selectSavedCard, preloadedCreditCards: [card])

        XCTAssertEqual(subject.listItems.first?.title, "Travel card •••• 1111")
    }

    @MainActor
    func testListItems_showVendorLogo_orGenericIconForUnknownVendor() {
        let mastercard = CreditCard(guid: "2",
                                    ccName: "Jane Smith",
                                    ccNumber: "5555555555554444",
                                    ccNumberLast4: "4444",
                                    ccExpMonth: 12,
                                    ccExpYear: 2040,
                                    ccType: "MasterCard",
                                    timeCreated: 1234678,
                                    timeLastUsed: nil,
                                    timeLastModified: 123123,
                                    timesUsed: 123123)
        let unknownVendor = CreditCard(guid: "3",
                                       ccName: "Sam Lee",
                                       ccNumber: "1234567890123456",
                                       ccNumberLast4: "3456",
                                       ccExpMonth: 1,
                                       ccExpYear: 2041,
                                       ccType: "Unknown",
                                       timeCreated: 1234678,
                                       timeLastUsed: nil,
                                       timeLastModified: 123123,
                                       timesUsed: 123123)
        let subject = createSubject(state: .selectSavedCard,
                                    preloadedCreditCards: [sampleCreditCard, mastercard, unknownVendor])

        XCTAssertEqual(subject.listItems.map(\.icon), [
            .logo(ImageIdentifiers.logoVisa),
            .logo(ImageIdentifiers.logoMastercard),
            .symbol(StandardImageIdentifiers.Large.creditCard)
        ])
    }

    @MainActor
    func testListItems_withSaveState_returnsOneRowThatCannotBeTapped() {
        let subject = createSubject()

        let items = subject.listItems

        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.title, "Visa •••• 1111")
        XCTAssertNil(items.first?.action)
    }

    @MainActor
    func testListItems_tappingSavedCard_callsDidSelectCreditCardToFill() {
        let subject = createSubject(state: .selectSavedCard, preloadedCreditCards: [sampleCreditCard])
        var selectedCard: UnencryptedCreditCardFields?
        subject.didSelectCreditCardToFill = { selectedCard = $0 }

        subject.listItems.first?.action?()

        XCTAssertEqual(selectedCard?.ccNumber, sampleCreditCard.ccNumber)
    }

    @MainActor
    func testFooterItems_withSaveState_isOnlySaveButton() {
        let subject = createSubject()

        XCTAssertEqual(footerIdentifiers(of: subject), [AccessibilityIdentifiers.RememberCreditCard.yesButton])
    }

    @MainActor
    func testFooterItems_withUpdateState_isSaveButtonAboveManageCardsButton() {
        let subject = createSubject(state: .update)
        var didTapManageCards = false
        subject.didTapManageCardsClosure = { didTapManageCards = true }

        XCTAssertEqual(footerIdentifiers(of: subject), [
            AccessibilityIdentifiers.RememberCreditCard.yesButton,
            AccessibilityIdentifiers.RememberCreditCard.manageCardsButton
        ])
        guard case let .tertiaryButton(_, _, action) = subject.footerItems.last else {
            return XCTFail("Expected a tertiary button")
        }
        action()
        XCTAssertTrue(didTapManageCards)
    }

    @MainActor
    func testFooterItems_withSelectSavedCard_isOnlyManageCardsLink() {
        let subject = createSubject(state: .selectSavedCard, preloadedCreditCards: [sampleCreditCard])
        var didTapManageCards = false
        subject.didTapManageCardsClosure = { didTapManageCards = true }

        guard case let .link(_, a11yIdentifier, action) = subject.footerItems.first else {
            return XCTFail("Expected a link")
        }
        action()

        XCTAssertEqual(subject.footerItems.count, 1)
        XCTAssertEqual(a11yIdentifier, AccessibilityIdentifiers.RememberCreditCard.manageCardsButton)
        XCTAssertTrue(didTapManageCards)
    }

    @MainActor
    func testFooterItems_primaryButtonTitleMatchesState() {
        for state in [CreditCardBottomSheetState.save, .update] {
            let subject = createSubject(state: state)

            guard case let .primaryButton(title, _, _) = subject.footerItems.first else {
                return XCTFail("Expected a primary button")
            }
            XCTAssertEqual(title, state.yesButtonTitle)
        }
    }

    @MainActor
    func testListItems_a11yLabel_spellsOutLastFourDigits() throws {
        let subject = createSubject(state: .selectSavedCard, preloadedCreditCards: [sampleCreditCard])
        let label = try XCTUnwrap(subject.listItems.first?.a11yLabel)
        let range = try XCTUnwrap(label.range(of: sampleCreditCard.ccNumberLast4))

        XCTAssertEqual(label[range].accessibilitySpeechSpellsOutCharacters, true)
        XCTAssertTrue(String(label.characters).contains(sampleCreditCard.ccName))
    }

    // MARK: Helper methods

    @MainActor
    private func footerIdentifiers(of subject: CreditCardBottomSheetViewModel) -> [String] {
        subject.footerItems.map { item in
            switch item {
            case let .link(_, a11yIdentifier, _),
                 let .primaryButton(_, a11yIdentifier, _),
                 let .tertiaryButton(_, a11yIdentifier, _):
                return a11yIdentifier
            }
        }
    }

    @MainActor
    private func createSubject(state: CreditCardBottomSheetState = .save,
                               preloadedCreditCards: [CreditCard]? = nil) -> CreditCardBottomSheetViewModel {
        let subject = CreditCardBottomSheetViewModel(
            creditCardProvider: autofill,
            creditCard: state == .selectSavedCard ? nil : sampleCreditCard,
            decryptedCreditCard: state == .selectSavedCard ? nil : samplePlainTextCard,
            preloadedCreditCards: preloadedCreditCards,
            state: state
        )
        trackForMemoryLeaks(subject)
        return subject
    }
}
