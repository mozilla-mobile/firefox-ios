// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
@testable import ToolbarKit

@MainActor
final class LocationTextFieldTests: XCTestCase {
    private var textField: LocationTextField!
    private var themeManager: MockThemeManager!
    private var window: UIWindow!

    override func setUp() async throws {
        try await super.setUp()
        textField = LocationTextField(frame: .zero)
        themeManager = MockThemeManager()
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 44))
        window.addSubview(textField)
        window.makeKeyAndVisible()
    }

    override func tearDown() async throws {
        textField.resignFirstResponder()
        textField = nil
        themeManager = nil
        window = nil
        try await super.tearDown()
    }

    private func makeTextFieldEditing() {
        textField.becomeFirstResponder()
    }

    func testHandleInputModeDidChange_withNoLastMarkedText_doesNothing() {
        textField.text = "www.wikipedia.com"
        textField.setMarkedText("", selectedRange: NSRange())

        textField.handleInputModeDidChange()

        XCTAssertEqual(textField.text, "www.wikipedia.com")
    }

    func testHandleInputModeDidChange_withLastMarkedText_restoresSuggestionAsSelection() {
        makeTextFieldEditing()
        textField.text = "www.wiki"
        if let endPosition = textField.position(from: textField.beginningOfDocument, offset: textField.text!.count) {
            textField.selectedTextRange = textField.textRange(from: endPosition, to: endPosition)
        }
        textField.setMarkedText("pedia.com", selectedRange: NSRange())

        textField.handleInputModeDidChange()

        XCTAssertEqual(textField.text, "www.wikipedia.com")
        XCTAssertNil(textField.markedTextRange)
        if let selection = textField.selectedTextRange {
            XCTAssertEqual(textField.text(in: selection), "pedia.com")
        } else {
            XCTFail("The suggestion should be restored as a text selection")
        }
    }

    func testHandleInputModeDidChange_whenSuggestionNoLongerMatchesTypedText_doesNotRestoreIt() {
        makeTextFieldEditing()
        textField.text = "y"
        textField.setAutocompleteSuggestion("youtube.com")
        XCTAssertEqual(textField.text, "youtube.com")

        // The user types a second "y", replacing the completion with text that matches no suggestion.
        _ = textField.textField(
            textField,
            shouldChangeCharactersIn: NSRange(location: 1, length: 10),
            replacementString: "y"
        )
        textField.text = "yy"
        textField.setAutocompleteSuggestion(nil)

        textField.handleInputModeDidChange()

        XCTAssertEqual(textField.text, "yy", "The dismissed suggestion should not come back on input mode change.")
        XCTAssertNil(textField.markedTextRange)
    }

    func testHandleInputModeDidChange_whenTextDoesNotEndWithLastMarkedText_doesNothing() {
        textField.text = "wiki"
        textField.setMarkedText("pedia.com", selectedRange: NSRange())
        textField.text = "yy"

        textField.handleInputModeDidChange()

        XCTAssertEqual(textField.text, "yy")
        XCTAssertNil(textField.markedTextRange)
    }

    func testAutocompleteSuggestion_whenInsertingAtStartOfText_appendsSuggestionAtEnd() {
        // Start with "o" already in the text field.
        makeTextFieldEditing()
        textField.text = "o"

        // Move the cursor before the "o": |o
        if let startPosition = textField.position(from: textField.beginningOfDocument, offset: 0) {
            textField.selectedTextRange = textField.textRange(from: startPosition, to: startPosition)
        }

        // Simulate the user typing "y" at the start.
        _ = textField.textField(
            textField,
            shouldChangeCharactersIn: NSRange(location: 0, length: 0),
            replacementString: "y"
        )

        textField.text = "yo"
        if let cursorPosition = textField.position(from: textField.beginningOfDocument, offset: 1) {
            textField.selectedTextRange = textField.textRange(from: cursorPosition, to: cursorPosition)
        }

        // Apply the autocomplete suggestion.
        textField.setAutocompleteSuggestion("youtube.com")

        // It should complete the full text, not insert the suggestion after the cursor.
        XCTAssertEqual(textField.text,
                       "youtube.com",
                       "Suggestion should be appended at end of text, not inserted at cursor position")
    }

    func testAutocompleteSuggestion_whenAppendingAtEnd_stillWorks() {
        makeTextFieldEditing()
        textField.text = "yo"

        if let endPosition = textField.position(from: textField.beginningOfDocument, offset: 2) {
            textField.selectedTextRange = textField.textRange(from: endPosition, to: endPosition)
        }

        _ = textField.textField(
            textField,
            shouldChangeCharactersIn: NSRange(location: 2, length: 0),
            replacementString: "u"
        )

        textField.text = "you"
        if let endPosition = textField.position(from: textField.beginningOfDocument, offset: 3) {
            textField.selectedTextRange = textField.textRange(from: endPosition, to: endPosition)
        }

        textField.setAutocompleteSuggestion("youtube.com")

        XCTAssertEqual(textField.text, "youtube.com")
    }

    func testAutocompleteSuggestion_whenNextKeyUsesEarlierInsertionPoint_completesUpdatedPrefix() throws {
        makeTextFieldEditing()
        textField.text = "n"
        let insertion = try XCTUnwrap(textField.textRange(from: textField.endOfDocument, to: textField.endOfDocument))
        let queried = expectation(description: "Autocomplete receives the updated prefix")
        let delegate = QueryDelegate { query in
            XCTAssertEqual(query, "ny")
            queried.fulfill()
        }
        textField.autocompleteDelegate = delegate

        textField.setAutocompleteSuggestion("nytimes.com")
        XCTAssertEqual(textField.text, "nytimes.com")
        textField.replace(insertion, withText: "y")
        XCTAssertEqual(textField.text, "ny")

        withExtendedLifetime(delegate) { wait(for: [queried], timeout: 2) }
        textField.setAutocompleteSuggestion("nytimes.com")
        let suffix = try XCTUnwrap(textField.markedTextRange)
        XCTAssertEqual(textField.text(in: suffix), "times.com")
        _ = textField.textFieldShouldReturn(textField)
        XCTAssertEqual(textField.text, "nytimes.com")
    }

    func testAutocompleteSuggestion_whenQueuedEditChangesTypedPrefix_dropsSuggestion() throws {
        makeTextFieldEditing()
        textField.text = "no"
        let start = textField.beginningOfDocument
        let afterN = try XCTUnwrap(textField.position(from: start, offset: 1))
        let firstLetter = try XCTUnwrap(textField.textRange(from: start, to: afterN))

        textField.setAutocompleteSuggestion("notion.so")
        textField.replace(firstLetter, withText: "g")
        _ = textField.textFieldShouldReturn(textField)

        XCTAssertEqual(textField.text, "go")
    }

    func testAutocompleteSuggestion_whenKeyboardProposesInsertionBeforeSuffix_dropsSuggestion() {
        makeTextFieldEditing()
        textField.text = "n"
        textField.setAutocompleteSuggestion("notion.so")

        let insertion = NSRange(location: 1, length: 0)
        XCTAssertTrue(textField.textField(textField, shouldChangeCharactersIn: insertion, replacementString: "b"))
        XCTAssertEqual(textField.text, "n")
        XCTAssertNil(textField.markedTextRange)
    }

    func testKeyboardComposition_whenKeyboardProposesInsertionBeforeMarkedText_preservesComposition() throws {
        makeTextFieldEditing()
        textField.text = "n"
        textField.setAutocompleteSuggestion("nytimes.com")
        textField.setMarkedText("かな", selectedRange: NSRange())

        let insertion = NSRange(location: 1, length: 0)
        XCTAssertTrue(textField.textField(textField, shouldChangeCharactersIn: insertion, replacementString: "か"))
        let composition = try XCTUnwrap(textField.markedTextRange)
        XCTAssertEqual(textField.text(in: composition), "かな")
    }

    func testAutocompleteSuggestion_whenArrivingBeforeApprovedKeystrokeIsApplied_isDropped() {
        makeTextFieldEditing()
        textField.text = "r"

        // UIKit approved "e" but has not inserted it yet when the suggestion for "r" arrives.
        let insertion = NSRange(location: 1, length: 0)
        XCTAssertTrue(textField.textField(textField, shouldChangeCharactersIn: insertion, replacementString: "e"))
        textField.setAutocompleteSuggestion("reddit.com")
        XCTAssertNil(textField.markedTextRange)
        XCTAssertEqual(textField.text, "r")

        // Once the keystroke lands, the suggestion for the new prefix applies normally.
        textField.text = "re"
        textField.sendActions(for: .editingChanged)
        textField.setAutocompleteSuggestion("reddit.com")
        _ = textField.textFieldShouldReturn(textField)
        XCTAssertEqual(textField.text, "reddit.com")
    }

    func testApplyTheme_refreshesMarkedText() {
        textField.text = "github"
        // Move cursor to end of text before setting marked text
        if let endPosition = textField.position(from: textField.beginningOfDocument, offset: textField.text!.count-1) {
            textField.selectedTextRange = textField.textRange(from: endPosition, to: endPosition)
        }
        textField.setMarkedText(".com", selectedRange: .init())

        XCTAssertNotNil(textField.markedTextRange, "Marked text should exist before theme change.")

        themeManager.setManualTheme(to: .dark)
        textField.applyTheme(theme: themeManager.getCurrentTheme(for: .XCTestDefaultUUID))

        XCTAssertNotNil(textField.markedTextRange, "Marked text should still exist after theme change.")

        XCTAssertEqual(textField.text, "github.com")
    }
}

private final class QueryDelegate: LocationTextFieldDelegate {
    private let didEnterText: (String) -> Void

    init(didEnterText: @escaping (String) -> Void) {
        self.didEnterText = didEnterText
    }

    func locationTextFieldDidEnterText(_ text: String) { didEnterText(text) }
    func locationTextFieldShouldReturn(_ textField: LocationTextField) -> Bool { true }
    func locationTextFieldShouldClear() -> Bool { true }
    func locationTextFieldDidBeginEditing(_ textField: UITextField) {}
    func locationTextFieldDidEndEditing() {}
    func locationTextFieldNeedsSearchReset() {}
    func locationTextFieldDidDisplayEditingAccessoryButton(_ button: UIButton, contextualHintType: String) {}
    func locationTextFieldDidHideEditingAccessoryButton() {}
}
