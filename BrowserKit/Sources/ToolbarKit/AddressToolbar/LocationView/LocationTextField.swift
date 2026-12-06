// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

/// Delegate for the text field events. Since LocationTextField owns the UITextFieldDelegate,
/// callers must use this instead.
@MainActor
protocol LocationTextFieldDelegate: AnyObject {
    func locationTextFieldDidEnterText(_ text: String)
    func locationTextFieldShouldReturn(_ textField: LocationTextField) -> Bool
    func locationTextFieldShouldClear() -> Bool
    func locationTextFieldDidBeginEditing(_ textField: UITextField)
    func locationTextFieldDidEndEditing()
    func locationTextFieldNeedsSearchReset()
    func locationTextFieldDidDisplayEditingAccessoryButton(_ button: UIButton, contextualHintType: String)
    func locationTextFieldDidHideEditingAccessoryButton()
}

final class LocationTextField: UITextField, UITextFieldDelegate, ThemeApplicable, Notifiable {
    private enum UX {
        static let editingAccessoryRightViewSize = CGSize(width: 44, height: 44)
        static let editingAccessoryContentInsets = NSDirectionalEdgeInsets(
            top: 12,
            leading: 12,
            bottom: 12,
            trailing: 12
        )
    }

    public var notificationCenter: NotificationProtocol = NotificationCenter.default

    private var tintedClearImage: UIImage?
    private var clearButtonTintColor: UIColor?

    weak var autocompleteDelegate: LocationTextFieldDelegate?

    // This variable is a solution to get the right behaviour for refocusing
    // the LocationTextField. The initial transition into Overlay Mode
    // doesn't involve the user interacting with LocationTextField.
    // Thus, we update shouldApplyCompletion in touchesBegin() to reflect whether
    // the highlight is active and then the text field is updated accordingly
    // in touchesEnd() (eg. applyCompletion() is called or not)
    private var notifyTextChanged: (() -> Void)?

    // The last string used as a replacement in shouldChangeCharactersInRange.
    private var lastReplacement: String?
    private var hideCursor = false
    private var isSettingMarkedText = false
    private var lastMarkedText = ""
    private var autocompletePrefix: String?
    var clearButton: UIButton? {
        return value(forKey: "_clearButton") as? UIButton
    }

    var editingAccessoryAction: ToolbarElement? {
        didSet {
            configureEditingAccessoryButton()
            updateRightView()
        }
    }

    private lazy var editingAccessoryRightView: ToolbarButton = {
        let button = ToolbarButton()
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: UX.editingAccessoryRightViewSize.width),
            button.heightAnchor.constraint(equalToConstant: UX.editingAccessoryRightViewSize.height)
        ])
        return button
    }()

    // MARK: - Init
    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func commonInit() {
        addTarget(self, action: #selector(LocationTextField.textDidChange), for: .editingChanged)

        font = FXFontStyles.Regular.body.scaledFont()
        adjustsFontForContentSizeCategory = true
        clearButtonMode = .whileEditing
        keyboardType = .webSearch
        autocorrectionType = .no
        autocapitalizationType = .none
        smartQuotesType = .no
        smartDashesType = .no
        returnKeyType = .go
        tintAdjustmentMode = .normal
        delegate = self

        // Disable dragging urls on iPhones because it conflicts with editing the text
        if UIDevice.current.userInterfaceIdiom != .pad {
            textDragInteraction?.isEnabled = false
        }

        notifyTextChanged = debounce(0.1,
                                     action: {
            if self.isEditing {
                self.autocompleteDelegate?.locationTextFieldDidEnterText(
                    self.normalizeString(self.textWithoutSuggestion() ?? "")
                )
            }
        })

        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: [UITextInputMode.currentInputModeDidChangeNotification]
        )
    }

    weak var accessibilityActionsSource: AccessibilityActionsSource?

    override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get {
            return accessibilityActionsSource?.accessibilityCustomActionsForView(self)
        }
        set {
            super.accessibilityCustomActions = newValue
        }
    }

    // MARK: - View setup
    override func layoutSubviews() {
        discardStaleCompletion()
        super.layoutSubviews()

        if tintedClearImage == nil {
            tintClearButton()
        }
    }

    override func deleteBackward() {
        let didRemoveCompletion = removeCompletion()
        lastMarkedText = ""
        lastReplacement = ""
        hideCursor = false

        if didRemoveCompletion {
            // If we have an active completion, delete it without deleting any user-typed characters.
            forceResetCursor()
            return
        }

        super.deleteBackward()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isEditing else { return }
        applyCompletion()
        super.touchesBegan(touches, with: event)
    }

    override public func caretRect(for position: UITextPosition) -> CGRect {
        return hideCursor ? CGRect.zero : super.caretRect(for: position)
    }

    override public func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
        prepareForKeyboardComposition(markedText)
        super.setMarkedText(markedText, selectedRange: selectedRange)
    }

    override func setAttributedMarkedText(_ markedText: NSAttributedString?, selectedRange: NSRange) {
        prepareForKeyboardComposition(markedText?.string)
        super.setAttributedMarkedText(markedText, selectedRange: selectedRange)
    }

    override func insertText(_ text: String) {
        prepareForKeyboardInsertion(text)
        super.insertText(text)
    }

    override func insertText(_ text: String, alternatives: [String], style: UITextAlternativeStyle) {
        prepareForKeyboardInsertion(text)
        super.insertText(text, alternatives: alternatives, style: style)
    }

    override func replace(_ range: UITextRange, withText text: String) {
        prepareCompletionForEdit(endingAt: offset(from: beginningOfDocument, to: range.end))
        super.replace(range, withText: text)
    }

    override func replace(_ range: UITextRange, withAttributedText attributedText: NSAttributedString) {
        prepareCompletionForEdit(endingAt: offset(from: beginningOfDocument, to: range.end))
        super.replace(range, withAttributedText: attributedText)
    }

    func setAutocompleteSuggestion(_ suggestion: String?) {
        let searchText = text ?? ""

        guard let suggestion, isEditing && completionRange == nil else {
            cancelPendingCompletion()
            return
        }

        let normalized = normalizeString(searchText)
        guard suggestion.hasPrefix(normalized) && normalized.count < suggestion.count else {
            cancelPendingCompletion()
            return
        }

        let suggestionText = String(suggestion.dropFirst(normalized.count))
        selectedTextRange = textRange(from: endOfDocument, to: endOfDocument)
        setMarkedText(suggestionText, selectedRange: NSRange(), autocompletePrefix: searchText)
        hideCursor = true
    }

    func handleInputModeDidChange() {
        guard !lastMarkedText.isEmpty, let currentText = text, currentText.hasSuffix(lastMarkedText) else { return }
        // Re-applying the suggestion as marked text would hand it to the new keyboard's IME
        // composition session, which swallows the next key press (e.g. Space). Restoring it
        // as a text selection keeps the suggestion visible while remaining plain text.
        unmarkText()
        self.text = currentText
        hideCursor = false
        if let suggestionStart = position(from: endOfDocument, offset: -lastMarkedText.utf16.count),
           let suggestionRange = textRange(from: suggestionStart, to: endOfDocument) {
            selectedTextRange = suggestionRange
        }
    }

    // MARK: - Notifiable
    func handleNotifications(_ notification: Notification) {
        guard notification.name == UITextInputMode.currentInputModeDidChangeNotification else { return }
        DispatchQueue.main.async { [weak self] in
            self?.handleInputModeDidChange()
        }
    }

    // MARK: - ThemeApplicable
    func applyTheme(theme: Theme) {
        let colors = theme.colors
        tintColor = colors.layerSelectedText
        clearButtonTintColor = colors.iconPrimary
        editingAccessoryRightView.applyTheme(theme: theme)
        markedTextStyle = [NSAttributedString.Key.backgroundColor: colors.layerAutofillText]

        // Force marked text to refresh with new style
        if let markedRange = markedTextRange,
           let markedText = text(in: markedRange) {
            setMarkedText(markedText, selectedRange: .init(), autocompletePrefix: autocompletePrefix)
        }
        tintClearButton()
    }

    // MARK: - Private
    private func prepareForKeyboardComposition(_ markedText: String?) {
        guard !isSettingMarkedText else { return }
        if autocompletePrefix != nil {
            removeCompletion()
            hideCursor = false
        }
        lastMarkedText = markedText ?? ""
    }

    private func prepareForKeyboardInsertion(_ text: String) {
        guard !text.isEmpty, text != "\n", text != "\r", let selection = selectedTextRange else { return }
        prepareCompletionForEdit(endingAt: offset(from: beginningOfDocument, to: selection.end))
    }

    private func setMarkedText(_ markedText: String?, selectedRange: NSRange, autocompletePrefix: String?) {
        isSettingMarkedText = true
        removeCompletion()
        lastMarkedText = markedText ?? ""
        super.setMarkedText(markedText, selectedRange: selectedRange)
        self.autocompletePrefix = autocompletePrefix
        isSettingMarkedText = false
    }

    private func prepareCompletionForEdit(endingAt end: Int) {
        guard autocompletePrefix != nil else { return }
        // A keyboard edit can still refer to the typed text as it was before the suggestion arrived.
        if let completionRange, end <= offset(from: beginningOfDocument, to: completionRange.start) {
            discardCompletion()
        } else {
            autocompletePrefix = nil
            lastMarkedText = ""
            hideCursor = false
        }
    }

    private func discardCompletion() {
        removeCompletion()
        lastMarkedText = ""
        hideCursor = false
        notifyTextChanged?()
    }

    private func cancelPendingCompletion() {
        hideCursor = false
        if completionRange == nil { lastMarkedText = "" }
    }

    private func discardStaleCompletion() {
        guard !isSettingMarkedText, let autocompletePrefix, let range = completionRange,
              textExcluding(range) != autocompletePrefix else { return }
        discardCompletion()
    }

    @objc
    private func textDidChange() {
        // When marked text (autocomplete suggestion) is set this method is called
        // in this case we don't need to
        guard !isSettingMarkedText else { return }

        if completionRange == nil { autocompletePrefix = nil }
        discardStaleCompletion()
        hideCursor = markedTextRange != nil

        let isKeyboardReplacingText = lastReplacement != nil
        if isKeyboardReplacingText, markedTextRange == nil {
            notifyTextChanged?()
        } else {
            hideCursor = false
        }
        updateRightView()
    }

    private func configureEditingAccessoryButton() {
        guard let editingAccessoryAction, editingAccessoryAction.iconName != nil else { return }

        editingAccessoryRightView.configure(element: editingAccessoryAction)
        var configuration = editingAccessoryRightView.configuration
        configuration?.contentInsets = UX.editingAccessoryContentInsets
        editingAccessoryRightView.configuration = configuration
    }

    private func updateRightView() {
        let textIsEmpty = textWithoutSuggestion()?.isEmpty ?? true
        let shouldShowEditingAccessory = editingAccessoryAction?.iconName != nil && isEditing && textIsEmpty
        let wasShowingEditingAccessory = rightView != nil && rightView === editingAccessoryRightView

        if shouldShowEditingAccessory {
            rightView = editingAccessoryRightView
            rightViewMode = .whileEditing
            clearButtonMode = .never

            if !wasShowingEditingAccessory,
               let contextualHintType = editingAccessoryAction?.contextualHintType {
                autocompleteDelegate?.locationTextFieldDidDisplayEditingAccessoryButton(
                    editingAccessoryRightView,
                    contextualHintType: contextualHintType
                )
            }
        } else {
            rightView = nil
            rightViewMode = .never
            clearButtonMode = .whileEditing
            if wasShowingEditingAccessory {
                autocompleteDelegate?.locationTextFieldDidHideEditingAccessoryButton()
            }
        }
    }

    /// Commits the completion by setting the text and removing the highlight.
    private func applyCompletion() {
        // Clear the current completion, then set the text without the attributed style.
        discardStaleCompletion()
        let text = (self.text ?? "")
        let didRemoveCompletion = removeCompletion()
        lastMarkedText = ""
        self.text = text
        hideCursor = false

        // Move the cursor to the end of the completion.
        if didRemoveCompletion {
            selectedTextRange = textRange(from: endOfDocument, to: endOfDocument)
        }
    }

    /// Removes the autocomplete-highlighted. Returns true if a completion was actually removed
    @objc
    @discardableResult
    private func removeCompletion() -> Bool {
        let range = completionRange
        autocompletePrefix = nil
        guard let range else { return false }

        let prefixSelection = selectedTextRange.flatMap { selection in
            compare(selection.end, to: range.start) == .orderedDescending ? nil : selection
        }
        text = textExcluding(range)
        if let prefixSelection { selectedTextRange = prefixSelection }
        return true
    }

    private var completionRange: UITextRange? {
        if let markedTextRange { return markedTextRange }
        // UIKit can unmark the suggestion and move the caret anywhere in the edited prefix.
        guard autocompletePrefix != nil, !lastMarkedText.isEmpty,
              let start = position(from: endOfDocument, offset: -lastMarkedText.utf16.count),
              let suffix = textRange(from: start, to: endOfDocument),
              text(in: suffix) == lastMarkedText else { return nil }
        return suffix
    }

    private func textWithoutSuggestion() -> String? {
        guard let completionRange else { return text }
        return textExcluding(completionRange)
    }

    private func textExcluding(_ textRange: UITextRange) -> String? {
        let location = offset(from: beginningOfDocument, to: textRange.start)
        let length = offset(from: textRange.start, to: textRange.end)
        let range = NSRange(location: location, length: length)
        return (text as NSString?)?.replacingCharacters(in: range, with: "")
    }

    @objc
    private func clear() {
        text = ""
        removeCompletion()
        updateRightView()
        autocompleteDelegate?.locationTextFieldDidEnterText("")
    }

    private func normalizeString(_ string: String) -> String {
        return string.lowercased().stringByTrimmingLeadingCharactersInSet(CharacterSet.whitespaces)
    }

    // Reset the cursor to the end of the text field.
    // This forces `caretRect(for position: UITextPosition)` to be called which will decide if we should show the cursor
    // This exists because `caretRect(for position: UITextPosition)` is not called after we apply an autocompletion.
    private func forceResetCursor() {
        selectedTextRange = nil
        selectedTextRange = textRange(from: endOfDocument, to: endOfDocument)
    }

    private func tintClearButton() {
        // Since we're unable to change the tint color of the clear image, we need to use KVO to
        // find the clear button, and tint it ourselves.
        // https://stackoverflow.com/questions/27944781/how-to-change-the-tint-color-of-the-clear-button-on-a-uitextfield
        guard let image = UIImage(named: StandardImageIdentifiers.Large.crossCircleFill),
              let clearButtonTintColor,
              let clearButton = value(forKey: "_clearButton") as? UIButton
        else { return }

        tintedClearImage = image.withTintColor(clearButtonTintColor)
        clearButton.setImage(tintedClearImage, for: [])
    }

    // MARK: - UITextFieldDelegate
    public func textFieldDidBeginEditing(_ textField: UITextField) {
        updateRightView()
        autocompleteDelegate?.locationTextFieldDidBeginEditing(self)
    }

    func textFieldShouldEndEditing(_ textField: UITextField) -> Bool {
        applyCompletion()
        return true
    }

    public func textFieldDidEndEditing(_ textField: UITextField) {
        lastReplacement = nil
        textField.selectedTextRange = nil
        updateRightView()
        autocompleteDelegate?.locationTextFieldDidEndEditing()
    }

    // `shouldChangeCharactersInRange` is called before the text changes, and textDidChange is called after.
    // Since the text has changed, remove the completion here, and textDidChange will fire the callback to
    // get the new autocompletion.
    func textField(
        _ textField: UITextField,
        shouldChangeCharactersIn range: NSRange,
        replacementString string: String
    ) -> Bool {
        // This happens when you begin typing overtop the old highlighted
        // text immediately after focusing the text field. We need to trigger
        // a `didEnterText` that looks like a `clear()` so that the SearchLoader
        // can reset itself since it will only lookup results if the new text is
        // longer than the previous text.
        if lastReplacement == nil {
            autocompleteDelegate?.locationTextFieldNeedsSearchReset()
        }

        lastReplacement = string
        prepareCompletionForEdit(endingAt: NSMaxRange(range))
        return true
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        applyCompletion()
        return autocompleteDelegate?.locationTextFieldShouldReturn(self) ?? true
    }

    func textFieldShouldClear(_ textField: UITextField) -> Bool {
        text = ""
        removeCompletion()
        updateRightView()
        return autocompleteDelegate?.locationTextFieldShouldClear() ?? true
    }

    // MARK: - Debounce
    /**
      * Taken from http://stackoverflow.com/questions/27116684/how-can-i-debounce-a-method-call
      * Allows creating a block that will fire after a delay. Resets the timer if called again before the delay expires.
      **/
     private func debounce(_ delay: TimeInterval, action: @escaping () -> Void) -> () -> Void {
         let callback = Callback(handler: action)
         var timer: Timer?

         return {
             // If calling again, invalidate the last timer.
             if let timer { timer.invalidate() }
             timer = Timer(
                 timeInterval: delay,
                 target: callback,
                 selector: #selector(Callback.go),
                 userInfo: nil,
                 repeats: false
             )
             RunLoop.current.add(timer!, forMode: RunLoop.Mode.default)
         }
     }
}
