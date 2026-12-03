import UIKit
import Security

final class TextBridge {
    var before: () -> String? = { nil }
    var after: () -> String? = { nil }
    var selected: () -> String? = { nil }
    var insert: (String) -> Void = { _ in }
    var delete: () -> Void = {}
    var move: (Int) -> Void = { _ in }
    var fullAccess: () -> Bool = { false }
    var allowsCorrection: () -> Bool = { true }
    var allowsCapitalization: () -> Bool = { true }
    var nextKeyboard: () -> Void = {}
    var returnLabel: () -> String = { "↵" }
    var documentID: () -> String = { "preview" }
    var heightChanged: (CGFloat) -> Void = { _ in }
}

final class KeyboardController: UIViewController {
    let bridge: TextBridge
    let canvas = KeyboardCanvas()
    private let material = KeyboardMaterialView()
    private let toolbar = UIStackView()
    private let suggestionBar = UIStackView()
    private let defaultTools = UIStackView()
    private let stack = UIStackView()
    private let status = UILabel()
    private var panel: UIView?
    private let worker = DispatchQueue(label: "com.rahman.keyboard.language", qos: .userInitiated)
    private var engine: LanguageEngine?
    private let checker = UITextChecker()
    private var language = "en_GB"
    private var supplemental = Set<String>()
    private var suggestions: [String] = []
    private var revision = 0
    private var pendingInput = false
    private var swipeWord: String?
    private enum PendingEvent { case key(String), swipe([StrokePoint]), suggestion(String) }
    private var bufferedKeys: [(PendingEvent, String)] = []
    private var undo: (original: String, corrected: String, suffix: String)?
    private var lastShift = Date.distantPast
    private var aiTask: Task<Void, Never>?
    private var aiResult: (original: String, result: String, selected: Bool, before: String?, after: String?)?
    private let clips = ClipboardStore()
    private var suggestionWork: DispatchWorkItem?
    init(bridge: TextBridge) { self.bridge = bridge; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { aiTask?.cancel(); suggestionWork?.cancel() }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.accessibilityIdentifier = "keyboardSurface"
        material.frame = view.bounds; material.autoresizingMask = [.flexibleWidth,.flexibleHeight]
        view.addSubview(material)
        stack.axis = .vertical; stack.spacing = 0; stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: view.topAnchor), stack.leadingAnchor.constraint(equalTo: view.leadingAnchor), stack.trailingAnchor.constraint(equalTo: view.trailingAnchor), stack.bottomAnchor.constraint(equalTo: view.bottomAnchor)])
        toolbar.axis = .horizontal; toolbar.distribution = .fill
        let tools = button("▦", id: "tools") { [weak self] in self?.tool("tools") }
        let next = button("Microphone", id: "mic") { [weak self] in self?.tool("mic") }
        let middle = UIView()
        toolbar.addArrangedSubview(tools); toolbar.addArrangedSubview(middle); toolbar.addArrangedSubview(next)
        tools.widthAnchor.constraint(equalToConstant: 40).isActive = true
        next.widthAnchor.constraint(equalToConstant: 40).isActive = true
        defaultTools.axis = .horizontal; defaultTools.distribution = .fillEqually
        for (label, action) in [("▣", "clipboard"), ("Translate", "translate"), ("⚙", "settings")] {
            defaultTools.addArrangedSubview(button(label, id: action) { [weak self] in self?.tool(action) })
        }
        suggestionBar.axis = .horizontal; suggestionBar.distribution = .fillEqually
        for bar in [defaultTools, suggestionBar] {
            bar.translatesAutoresizingMaskIntoConstraints = false; middle.addSubview(bar)
            NSLayoutConstraint.activate([bar.topAnchor.constraint(equalTo: middle.topAnchor), bar.bottomAnchor.constraint(equalTo: middle.bottomAnchor), bar.centerXAnchor.constraint(equalTo: middle.centerXAnchor), bar.widthAnchor.constraint(equalTo: middle.widthAnchor, multiplier: bar === defaultTools ? 0.84 : 1)])
        }
        suggestionBar.isHidden = true
        stack.addArrangedSubview(toolbar); toolbar.heightAnchor.constraint(equalToConstant: 56).isActive = true
        stack.addArrangedSubview(canvas)
        status.textColor = .white; status.font = .systemFont(ofSize: 11); status.textAlignment = .center; status.numberOfLines = 2
        stack.addArrangedSubview(status); status.heightAnchor.constraint(equalToConstant: 0).isActive = true
        canvas.onKey = { [weak self] in self?.key($0) }
        canvas.onSwipe = { [weak self] in self?.swipe($0) }
        canvas.onCursor = { [weak self] offset in self?.bridge.move(offset); self?.contextChanged() }
        language = UITextChecker.availableLanguages.contains("en_IN") ? "en_IN" : UITextChecker.availableLanguages.contains("en_GB") ? "en_GB" : "en_US"
        reloadSettings()
        worker.async { [weak self] in
            guard let url = Bundle.main.url(forResource: "en", withExtension: "txt"), let text = try? String(contentsOf: url, encoding: .utf8) else { return }
            let index = Bundle.main.url(forResource: "deletes", withExtension: "bin").flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) }
            let pairs = Bundle.main.url(forResource: "bigrams", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
            let engine = LanguageEngine(text: text, deleteData: index, bigrams: pairs)
            DispatchQueue.main.async { self?.engine = engine; self?.canvas.accessibilityValue = "ready"; self?.refreshSuggestions() }
        }
    }
    func addLexicon(_ words: [String]) { supplemental.formUnion(words.map { $0.lowercased() }) }
    func reloadSettings() {
        applyAppearance()
        canvas.popups = KeyboardSettings.popups; canvas.swipeEnabled = KeyboardSettings.swipe
        applyHeight()
        canvas.returnLabel = bridge.returnLabel()
        updateShift(); refreshSuggestions()
    }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if isViewLoaded { applyAppearance() }
    }
    private func applyAppearance() {
        let glass = KeyboardSettings.theme == .glass
        material.theme = KeyboardSettings.theme; canvas.theme = KeyboardSettings.theme
        view.backgroundColor = glass ? .systemBackground : UIColor(red:0.10,green:0.11,blue:0.14,alpha:1)
        view.layer.cornerRadius = glass ? 22 : 0
        view.layer.maskedCorners = [.layerMinXMinYCorner,.layerMaxXMinYCorner]; view.clipsToBounds = true
        panel?.backgroundColor = glass ? .secondarySystemBackground : UIColor(red:0.12,green:0.13,blue:0.17,alpha:1)
        func recolor(_ root: UIView) {
            if let b = root as? UIButton {
                b.setTitleColor(glass ? .label : .white,for:.normal)
                b.tintColor = glass ? .label : AndroidStyle.ink
                if let image = b.image(for:.normal) { b.setImage(image.withRenderingMode(.alwaysTemplate),for:.normal) }
                return
            } else if let label = root as? UILabel { label.textColor = glass ? .secondaryLabel : .lightGray }
            root.subviews.forEach(recolor)
        }
        recolor(view)
    }
    private func applyHeight() {
        bridge.heightChanged(CGFloat(KeyboardSettings.height))
    }
    func setPage(_ page: KeyboardPage) {
        canvas.page = page; applyHeight(); refreshSuggestions()
    }
    func contextChanged() {
        revision += 1
        if let u = undo, bridge.before()?.hasSuffix(u.corrected + u.suffix) != true { undo = nil }
        updateShift(); refreshSuggestions()
    }
    private func button(_ title: String, id: String, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system); b.setTitle(title, for: .normal); b.setTitleColor(KeyboardSettings.theme == .glass ? .label : .white, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 17); b.accessibilityIdentifier = id
        let icons = ["tools": "square.grid.2x2.fill", "clipboard": "list.clipboard", "ai": "character.bubble", "settings": "gearshape.fill", "next": "globe"]
        if ["tools", "clipboard", "translate", "mic"].contains(id) {
            b.setTitle(nil, for: .normal); b.setImage(AndroidStyle.icon(id, size: 24).withRenderingMode(.alwaysTemplate), for: .normal)
            b.accessibilityLabel = ["tools":"Tools", "clipboard":"Clipboard", "translate":"Translate", "mic":"Dictation help"][id]
            if id == "mic" { b.backgroundColor = UIColor.white.withAlphaComponent(0.08); b.layer.cornerRadius = 20 }
        } else if let name = icons[id] {
            b.setTitle(nil, for: .normal)
            b.setImage(UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)), for: .normal)
            b.tintColor = KeyboardSettings.theme == .glass ? .label : AndroidStyle.ink
            b.accessibilityLabel = ["tools": "Tools", "clipboard": "Clipboard", "ai": "AI correction", "settings": "Settings", "next": "Next keyboard"][id]
        }
        b.tintColor = KeyboardSettings.theme == .glass ? .label : AndroidStyle.ink
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }
    private func updateShift() {
        guard !canvas.capsLocked else { return }
        guard bridge.allowsCapitalization() else { canvas.shifted = false; return }
        let before = bridge.before() ?? ""
        let trimmed = before.trimmingCharacters(in: .whitespaces)
        canvas.shifted = before.isEmpty || before.hasSuffix("\n") || (before.last?.isWhitespace == true && [".", "!", "?"].contains(trimmed.last.map(String.init) ?? ""))
    }
    func key(_ value: String) {
        if pendingInput { bufferedKeys.append((.key(value), bridge.documentID())); return }
        revision += 1
        if let word = swipeWord {
            if value.count == 1 && value.first?.isLetter == true && bridge.before()?.hasSuffix(word) == true { bridge.insert(" ") }
            if !["shift", "?123", "!?#", "=\\<", "ABC", "numeric", "emoji"].contains(value) { swipeWord = nil }
        }
        switch value {
        case "shift":
            if Date().timeIntervalSince(lastShift) < 0.35 { canvas.capsLocked.toggle(); canvas.shifted = canvas.capsLocked }
            else { canvas.capsLocked = false; canvas.shifted.toggle() }
            lastShift = Date(); return
        case "?123", "!?#": setPage(.symbols); return
        case "=\\<": setPage(.more); return
        case "ABC": setPage(.alphabet); return
        case "numeric": setPage(.numeric); return
        case "emoji": setPage(.emoji); return
        case "delete":
            if let u = undo, bridge.selected() == nil, bridge.before()?.hasSuffix(u.corrected + u.suffix) == true {
                for _ in (u.corrected + u.suffix) { bridge.delete() }; bridge.insert(u.original)
            } else { bridge.delete() }
            undo = nil
        case "space": insertBoundary(" ")
        case "return": insertBoundary("\n")
        default:
            undo = nil
            if [".", ",", "!", "?", ";", ":"].contains(value), canvas.page != .numeric { insertBoundary(value) }
            else {
                bridge.insert(canvas.shifted && value.first?.isLetter == true ? value.uppercased() : value)
                if !canvas.capsLocked { canvas.shifted = false }
            }
        }
        refreshSuggestions()
    }
    private func insertBoundary(_ boundary: String) {
        let before = bridge.before() ?? ""
        let after = bridge.after(), selected = bridge.selected(), documentID = bridge.documentID()
        let word = LanguageEngine.currentWord(before)
        undo = nil
        guard KeyboardSettings.correction, bridge.allowsCorrection(), selected == nil,
              !supplemental.contains(word.lowercased()), !word.isEmpty, let model = engine else {
            bridge.insert(boundary); updateShift(); return
        }
        // Corrections never block the touch thread. Later thumb input waits in
        // sequence until this edit is committed, avoiding space/letter races.
        pendingInput = true
        let previous = before.dropLast(word.count).split(whereSeparator: { !$0.isLetter }).last.map(String.init) ?? ""
        worker.async { [weak self] in
            let correction = model.correction(for: word, previous: previous)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.pendingInput = false
                if self.bridge.documentID() == documentID && self.bridge.before() == before && self.bridge.after() == after && self.bridge.selected() == selected {
                    if let correction = correction, correction != word {
                        for _ in word { self.bridge.delete() }; self.bridge.insert(correction)
                        self.undo = (word, correction, boundary)
                    }
                    self.bridge.insert(boundary); self.updateShift(); self.refreshSuggestions()
                }
                self.drainBufferedKeys()
            }
        }
    }
    private func drainBufferedKeys() {
        let buffered = bufferedKeys; bufferedKeys = []
        for (event, document) in buffered where bridge.documentID() == document {
            switch event { case .key(let key): self.key(key); case .swipe(let path): self.swipe(path); case .suggestion(let word): self.choose(word) }
        }
    }
    private func refreshSuggestions() {
        revision += 1; let ticket = revision
        let before = bridge.before() ?? "", word = LanguageEngine.currentWord(before)
        let previous = before.dropLast(word.count).split(whereSeparator: { !$0.isLetter && $0 != "'" }).last.map(String.init) ?? ""
        suggestionWork?.cancel()
        guard let model = engine else { showSuggestions([]); return }
        let language = language, checker = checker
        let job = DispatchWorkItem { [weak self] in
            var results = model.suggestions(for: word, previous: previous)
            if word.count > 1, word.count <= 32, word.allSatisfy({ $0.isLetter || $0 == "'" }) {
                let range = NSRange(location: 0, length: (word as NSString).length)
                let guesses = checker.guesses(forWordRange: range, in: word, language: language) ?? []
                let completions = checker.completions(forPartialWordRange: range, in: word, language: language) ?? []
                results += guesses.prefix(2) + completions.prefix(2)
            }
            var seen = Set<String>()
            let unique = results.filter { seen.insert($0.lowercased()).inserted }
            DispatchQueue.main.async {
                guard let self = self, self.revision == ticket else { return }
                self.showSuggestions(Array(unique.prefix(3)))
            }
        }
        suggestionWork = job; worker.asyncAfter(deadline: .now() + 0.025, execute: job)
    }
    private func showSuggestions(_ words: [String]) {
        suggestions = words
        let before = bridge.before() ?? ""
        let show = canvas.page == .alphabet && !words.isEmpty && !before.isEmpty && (before.last?.isLetter == true || before.last?.isWhitespace == true)
        suggestionBar.isHidden = !show; defaultTools.isHidden = show
        for v in suggestionBar.arrangedSubviews { suggestionBar.removeArrangedSubview(v); v.removeFromSuperview() }
        for w in words { suggestionBar.addArrangedSubview(button(w, id: "suggestion_\(w)") { [weak self] in self?.choose(w) }) }
    }
    private func choose(_ word: String) {
        if pendingInput { bufferedKeys.append((.suggestion(word), bridge.documentID())); return }
        let before = bridge.before() ?? ""
        let current = LanguageEngine.currentWord(before)
        for _ in current { bridge.delete() }
        bridge.insert(word + " "); undo = nil; updateShift(); refreshSuggestions()
    }
    private func swipe(_ path: [StrokePoint]) {
        if pendingInput { bufferedKeys.append((.swipe(path), bridge.documentID())); return }
        guard let engine = engine else { return }
        pendingInput = true
        let before = bridge.before(), after = bridge.after(), selected = bridge.selected(), documentID = bridge.documentID()
        let uppercase = canvas.shifted
        worker.async { [weak self] in
            let words = engine.swipe(path)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.pendingInput = false
                if self.bridge.documentID() == documentID && self.bridge.before() == before && self.bridge.after() == after && self.bridge.selected() == selected, let first = words.first {
                    if let last = before?.last, last.isLetter { self.bridge.insert(" ") }
                    let word = uppercase ? LanguageEngine.matchCase(first, "A") : first
                    self.bridge.insert(word); self.swipeWord = word
                    self.showSuggestions(words.map { uppercase ? LanguageEngine.matchCase($0, "A") : $0 })
                    self.canvas.shifted = self.canvas.capsLocked; self.undo = nil
                }
                self.drainBufferedKeys()
            }
        }
    }
    private func tool(_ action: String) {
        switch action {
        case "next": bridge.nextKeyboard()
        case "tools": showTools()
        case "settings": showSettings()
        case "clipboard": showClipboard()
        case "ai": showAI()
        case "translate": showTranslationLanguages()
        case "mic": showMessage("Use the iOS dictation microphone in the system area below this keyboard. Apple does not give keyboard extensions microphone access. If the system microphone is hidden, enable Dictation in iOS Settings → General → Keyboard.")
        default: break
        }
    }
    private func makePanel(_ title: String) -> UIStackView {
        panel?.removeFromSuperview()
        let backdrop = UIView(); backdrop.backgroundColor = KeyboardSettings.theme == .glass ? .secondarySystemBackground : UIColor(red:0.12,green:0.13,blue:0.17,alpha:1)
        backdrop.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(backdrop)
        NSLayoutConstraint.activate([backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor), backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor), backdrop.topAnchor.constraint(equalTo: view.topAnchor), backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor)])
        let close = button("\(title)  ·  Done", id: "panelDone") { [weak self] in self?.panel?.removeFromSuperview(); self?.panel = nil; self?.reloadSettings() }
        let scroll = UIScrollView(); scroll.translatesAutoresizingMaskIntoConstraints = false; backdrop.addSubview(scroll)
        NSLayoutConstraint.activate([scroll.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor, constant: 10), scroll.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor, constant: -10), scroll.topAnchor.constraint(equalTo: backdrop.topAnchor), scroll.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor)])
        let items = UIStackView(); items.axis = .vertical; items.spacing = 8; items.translatesAutoresizingMaskIntoConstraints = false; scroll.addSubview(items)
        NSLayoutConstraint.activate([items.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor), items.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor), items.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), items.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -8), items.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)])
        items.addArrangedSubview(close); close.heightAnchor.constraint(equalToConstant: 36).isActive = true
        panel = backdrop; return items
    }
    private func note(_ text: String) -> UILabel {
        let l = UILabel(); l.text = text; l.textColor = KeyboardSettings.theme == .glass ? .secondaryLabel : .lightGray; l.font = .systemFont(ofSize: 13); l.numberOfLines = 0; return l
    }
    private func showTools() {
        let p = makePanel("Tools")
        for (title, action) in [("123 · Numeric keypad", "numeric"), ("☻ · Emoji", "emoji"), ("▣ · Clipboard", "clipboard"), ("AI · Correct text", "ai"), ("Translate", "translate"), ("Next keyboard", "next"), ("⚙ · Settings", "settings")] {
            p.addArrangedSubview(button(title, id: "tool_\(action)") { [weak self] in
                if action == "numeric" || action == "emoji" { self?.setPage(action == "numeric" ? .numeric : .emoji); self?.panel?.removeFromSuperview(); self?.panel = nil }
                else { self?.tool(action) }
            })
        }
    }
    private func showSettings() {
        let p = makePanel("Settings")
        p.addArrangedSubview(note("English (India) · Offline typing. Letter keyboard height: \(Int(KeyboardSettings.height)) pt"))
        p.addArrangedSubview(note("Appearance"))
        let themes = UISegmentedControl(items:KeyboardTheme.allCases.map(\.title))
        themes.selectedSegmentIndex = KeyboardTheme.allCases.firstIndex(of:KeyboardSettings.theme) ?? 0
        themes.accessibilityIdentifier = "themePicker"
        themes.addAction(UIAction { [weak self,weak themes] _ in
            guard let themes = themes else { return }
            KeyboardSettings.theme = KeyboardTheme.allCases[themes.selectedSegmentIndex]
            self?.applyAppearance()
        },for:.valueChanged)
        p.addArrangedSubview(themes)
        let slider = UISlider(); slider.minimumValue = 240; slider.maximumValue = 420; slider.value = Float(KeyboardSettings.height); slider.accessibilityLabel = "Keyboard height"
        slider.addAction(UIAction { [weak slider] _ in if let slider = slider { KeyboardSettings.height = Double(slider.value) } }, for: .valueChanged)
        p.addArrangedSubview(slider)
        for (title, value, set) in [("Offline autocorrection", KeyboardSettings.correction, { KeyboardSettings.correction = $0 }), ("Swipe typing", KeyboardSettings.swipe, { KeyboardSettings.swipe = $0 }), ("Keypress pop-ups", KeyboardSettings.popups, { KeyboardSettings.popups = $0 }), ("Enable Gemini correction / translation", KeyboardSettings.ai, { KeyboardSettings.ai = $0 })] as [(String, Bool, (Bool) -> Void)] {
            let row = UIStackView(); row.axis = .horizontal
            let label = note(title); let toggle = UISwitch(); toggle.isOn = value; toggle.accessibilityLabel = title
            toggle.addAction(UIAction { _ in set(toggle.isOn) }, for: .valueChanged)
            row.addArrangedSubview(label); row.addArrangedSubview(toggle); p.addArrangedSubview(row)
        }
        p.addArrangedSubview(note("Gemini model: " + KeyboardSettings.model + "\n" + (APIKeyStore.load().isEmpty ? "No API key configured in this keyboard." : "API key configured. Key text is hidden.")))
        p.addArrangedSubview(button("Import Gemini API key from clipboard", id: "importGeminiKey") { [weak self] in
            guard let self = self else { return }
            guard self.bridge.fullAccess() else { self.showMessage("Enable Allow Full Access to import clipboard text."); return }
            guard let key = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty, key.count <= 512, !key.contains(where: { $0.isWhitespace }) else { self.showMessage("Copy your Gemini API key first, then import it here."); return }
            let status = APIKeyStore.save(key)
            self.showMessage(status == errSecSuccess ? "API key saved securely for this keyboard. Enable Gemini correction in settings when you want to use it." : "Could not save the key (\(status)). Check the signing configuration.")
        })
        p.addArrangedSubview(button("Import Gemini model ID from clipboard", id: "importGeminiModel") { [weak self] in
            guard let self = self else { return }
            guard self.bridge.fullAccess() else { self.showMessage("Enable Allow Full Access to import clipboard text."); return }
            guard let model = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !model.isEmpty, model.count <= 100, model.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == ".") }) else { self.showMessage("Copy a Gemini model ID, such as the model shown in Google AI Studio, then import it here."); return }
            KeyboardSettings.model = model; self.showSettings()
        })
        p.addArrangedSubview(button("Delete Gemini API key", id: "deleteGeminiKey") { [weak self] in
            let status = APIKeyStore.save("")
            self?.showMessage(status == errSecSuccess ? "API key deleted." : "Could not delete the key (\(status)).")
        })
        p.addArrangedSubview(note("Importing a key does not add it to clipboard history. The key is stored in iOS Keychain. You can also configure it in the app when host settings sharing is available. Network correction runs only when you tap Send to Gemini. Full Access is needed for Gemini and clipboard import."))
    }
    private func showClipboard() {
        clips.reload()
        let p = makePanel("Clipboard")
        p.addArrangedSubview(note("Tap to paste. Pin keeps an entry. Import reads the current clipboard only when tapped; iOS may ask permission. iOS does not allow background clipboard monitoring."))
        p.addArrangedSubview(button("Import current clipboard", id: "importClipboard") { [weak self] in
            guard let self = self else { return }
            guard self.bridge.fullAccess() else { self.showMessage("Enable Allow Full Access in iOS keyboard settings to import clipboard text."); return }
            if let text = UIPasteboard.general.string { self.clips.add(text, shared: true); self.showClipboard() }
        })
        p.addArrangedSubview(button("Clear unpinned", id: "clearClipboard") { [weak self] in
            guard let self = self else { return }; self.clips.entries.removeAll { !$0.pinned }; self.clips.save(shared: self.bridge.fullAccess()); self.showClipboard()
        })
        for entry in clips.entries {
            let row = UIStackView(); row.axis = .horizontal; row.spacing = 8
            let paste = button(String(entry.text.prefix(80)), id: "clip_\(entry.id)") { [weak self] in self?.bridge.insert(entry.text); self?.contextChanged() }
            paste.titleLabel?.numberOfLines = 2; paste.contentHorizontalAlignment = .left
            row.addArrangedSubview(paste)
            row.addArrangedSubview(button(entry.pinned ? "Unpin" : "Pin", id: "pin_\(entry.id)") { [weak self] in
                guard let self = self, let i = self.clips.entries.firstIndex(where: { $0.id == entry.id }) else { return }; self.clips.entries[i].pinned.toggle(); self.clips.save(shared: self.bridge.fullAccess()); self.showClipboard()
            })
            row.addArrangedSubview(button("×", id: "remove_\(entry.id)") { [weak self] in
                guard let self = self else { return }; self.clips.entries.removeAll { $0.id == entry.id }; self.clips.save(shared: self.bridge.fullAccess()); self.showClipboard()
            })
            p.addArrangedSubview(row)
        }
    }
    private func showMessage(_ message: String) { let p = makePanel("Keyboard"); p.addArrangedSubview(note(message)) }
    private func showTranslationLanguages() {
        let p = makePanel("Translate using Gemini")
        for language in ["English (India)", "Hindi", "Urdu", "Tamil", "Telugu", "Kannada", "Malayalam", "Marathi", "Bengali"] {
            p.addArrangedSubview(button(language, id: "translate_\(language)") { [weak self] in self?.showAI(targetLanguage: language) })
        }
    }
    private func showAI(targetLanguage: String? = nil) {
        let p = makePanel(targetLanguage.map { "Translate to " + $0 } ?? "Gemini correction")
        guard KeyboardSettings.ai else { p.addArrangedSubview(note("Enable Gemini correction in keyboard settings, then import your API key there or configure it in the app.")); return }
        guard bridge.fullAccess() else { p.addArrangedSubview(note("Enable Allow Full Access for network correction.")); return }
        let selected = bridge.selected()
        let text = selected ?? String((bridge.before() ?? "").suffix(4000))
        guard !text.isEmpty else { p.addArrangedSubview(note("Type or select text first.")); return }
        let before = bridge.before(), after = bridge.after()
        p.addArrangedSubview(note("The following text will be sent to Google using your key. Review the result before applying it."))
        p.addArrangedSubview(note(text))
        let send = button("Send to Gemini", id: "sendGemini") { [weak self] in
            guard let self = self, self.aiTask == nil else { return }
            self.showMessage("Correcting… You can keep typing; results will never overwrite changed text.")
            self.aiTask = Task { [weak self] in
                guard let self = self else { return }
                do {
                    let result = try await GeminiClient.correct(text, key: APIKeyStore.load(), model: KeyboardSettings.model, targetLanguage: targetLanguage)
                    guard !Task.isCancelled else { return }
                    self.aiResult = (text, result, selected != nil, before, after)
                    let panel = self.makePanel("Gemini result"); panel.addArrangedSubview(self.note(result))
                    panel.addArrangedSubview(self.button("Apply text", id: "applyGemini") { [weak self] in self?.applyAI() })
                } catch { self.showMessage(error.localizedDescription) }
                self.aiTask = nil
            }
        }
        p.addArrangedSubview(send)
    }
    private func applyAI() {
        guard let r = aiResult, bridge.before() == r.before, bridge.after() == r.after,
              r.selected ? bridge.selected() == r.original : bridge.selected() == nil && bridge.before()?.hasSuffix(r.original) == true else {
            showMessage("The text or cursor changed. Run correction again."); return
        }
        if !r.selected { for _ in r.original { bridge.delete() } }
        bridge.insert(r.result); aiResult = nil; panel?.removeFromSuperview(); panel = nil; contextChanged()
    }
}
