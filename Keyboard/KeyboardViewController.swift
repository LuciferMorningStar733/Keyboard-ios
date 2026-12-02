import UIKit

final class KeyboardViewController: UIInputViewController {
    private var keyboard: KeyboardController!
    private var heightConstraint: NSLayoutConstraint?
    override func viewDidLoad() {
        super.viewDidLoad()
        let bridge = TextBridge()
        bridge.documentID = { [weak self] in self?.textDocumentProxy.documentIdentifier.uuidString ?? "" }
        bridge.before = { [weak self] in self?.textDocumentProxy.documentContextBeforeInput }
        bridge.after = { [weak self] in self?.textDocumentProxy.documentContextAfterInput }
        bridge.selected = { [weak self] in self?.textDocumentProxy.selectedText.flatMap { $0.isEmpty ? nil : $0 } }
        bridge.insert = { [weak self] in self?.textDocumentProxy.insertText($0) }
        bridge.delete = { [weak self] in self?.textDocumentProxy.deleteBackward() }
        bridge.move = { [weak self] in self?.textDocumentProxy.adjustTextPosition(byCharacterOffset: $0) }
        bridge.fullAccess = { [weak self] in self?.hasFullAccess ?? false }
        bridge.allowsCorrection = { [weak self] in
            guard let proxy = self?.textDocumentProxy else { return false }
            let type = proxy.keyboardType ?? .default
            return proxy.autocorrectionType != .no && ![.emailAddress, .URL, .asciiCapableNumberPad, .numberPad, .decimalPad].contains(type)
        }
        bridge.allowsCapitalization = { [weak self] in
            guard let proxy = self?.textDocumentProxy else { return false }
            return proxy.autocapitalizationType != UITextAutocapitalizationType.none && ![.emailAddress, .URL].contains(proxy.keyboardType ?? .default)
        }
        bridge.nextKeyboard = { [weak self] in self?.advanceToNextInputMode() }
        bridge.returnLabel = { [weak self] in
            switch self?.textDocumentProxy.returnKeyType {
            case .search: return "⌕"
            case .go: return "Go"
            case .send: return "Send"
            case .done: return "Done"
            case .next: return "Next"
            default: return "↵"
            }
        }
        bridge.heightChanged = { [weak self] value in self?.heightConstraint?.constant = value }
        keyboard = KeyboardController(bridge: bridge)
        addChild(keyboard); keyboard.view.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(keyboard.view); keyboard.didMove(toParent: self)
        NSLayoutConstraint.activate([keyboard.view.leadingAnchor.constraint(equalTo: view.leadingAnchor), keyboard.view.trailingAnchor.constraint(equalTo: view.trailingAnchor), keyboard.view.topAnchor.constraint(equalTo: view.topAnchor), keyboard.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)])
        heightConstraint = view.heightAnchor.constraint(equalToConstant: CGFloat(KeyboardSettings.height)); heightConstraint?.priority = .init(999); heightConstraint?.isActive = true
        requestSupplementaryLexicon { [weak self] lexicon in self?.keyboard.addLexicon(lexicon.entries.flatMap { [$0.userInput, $0.documentText] }) }
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); keyboard.reloadSettings()
        switch textDocumentProxy.keyboardType {
        case .numberPad, .decimalPad, .asciiCapableNumberPad: keyboard.canvas.page = .numeric
        default: keyboard.canvas.page = .alphabet
        }
    }
    override func textDidChange(_ textInput: UITextInput?) { keyboard?.contextChanged() }
    override func selectionDidChange(_ textInput: UITextInput?) { keyboard?.contextChanged() }
}
