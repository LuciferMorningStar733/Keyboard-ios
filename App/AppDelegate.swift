import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { true }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UINavigationController(rootViewController: SettingsController())
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--reset-keyboard-settings") { KeyboardSettings.theme = .reference; KeyboardSettings.height = 300 }
        if args.contains("--appearance-dark") { window.overrideUserInterfaceStyle = .dark }
        if args.contains("--appearance-light") { window.overrideUserInterfaceStyle = .light }
        if args.contains("--clipboard-fixture") {
            UserDefaults.standard.removeObject(forKey:"clipboard"); KeyboardSettings.store.removeObject(forKey:"clipboard")
            UIPasteboard.general.string = "Clipboard verification"
        }
        #endif
        self.window = window; window.makeKeyAndVisible()
    }
}

final class SettingsController: UIViewController {
    private let text = UITextView()
    private let api = UITextField()
    private let model = UITextField()
    private var preview: KeyboardController?
    private var themeControl: UISegmentedControl?
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        themeControl?.selectedSegmentIndex = KeyboardTheme.allCases.firstIndex(of:KeyboardSettings.theme) ?? 0
    }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Rahman Keyboard"; view.backgroundColor = .systemBackground
        let scroll = UIScrollView(); scroll.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(scroll)
        NSLayoutConstraint.activate([scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)])
        let stack = UIStackView(); stack.axis = .vertical; stack.spacing = 14; stack.translatesAutoresizingMaskIntoConstraints = false; scroll.addSubview(stack)
        NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12), stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 18), stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -18), stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -18), stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -36)])
        func label(_ message: String) -> UILabel { let l = UILabel(); l.text = message; l.numberOfLines = 0; l.font = .systemFont(ofSize: 15); return l }
        func button(_ title: String, _ id: String, _ action: @escaping () -> Void) -> UIButton {
            let b = UIButton(type: .system); b.setTitle(title, for: .normal); b.accessibilityIdentifier = id; b.addAction(UIAction { _ in action() }, for: .touchUpInside); return b
        }
        stack.addArrangedSubview(label("1. Open iPhone Settings → General → Keyboard → Keyboards → Add New Keyboard → Rahman Keyboard.\n2. In any supported app, hold the globe and choose Rahman Keyboard.\n3. Full Access is optional for offline typing. Enable it for clipboard import and Gemini."))
        stack.addArrangedSubview(button("Open app settings", "openSettings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } })
        stack.addArrangedSubview(label("Keyboard appearance"))
        let themes = UISegmentedControl(items:KeyboardTheme.allCases.map(\.title))
        themes.selectedSegmentIndex = KeyboardTheme.allCases.firstIndex(of:KeyboardSettings.theme) ?? 0
        themes.accessibilityIdentifier = "hostThemePicker"; themeControl = themes
        themes.addAction(UIAction { [weak themes] _ in
            guard let themes = themes else { return }
            KeyboardSettings.theme = KeyboardTheme.allCases[themes.selectedSegmentIndex]
        },for:.valueChanged)
        stack.addArrangedSubview(themes)
        stack.addArrangedSubview(label("Try the installed keyboard here:"))
        text.font = .systemFont(ofSize: 20); text.layer.borderWidth = 1; text.layer.borderColor = UIColor.separator.cgColor; text.layer.cornerRadius = 10
        text.autocorrectionType = .default; text.accessibilityIdentifier = "typingField"; text.heightAnchor.constraint(equalToConstant: 120).isActive = true; stack.addArrangedSubview(text)
        stack.addArrangedSubview(button("Layout & typing preview", "openPreview") { [weak self] in self?.navigationController?.pushViewController(PreviewController(), animated: false) })
        stack.addArrangedSubview(label("Gemini (optional)\nOnly text you explicitly send is transmitted to Google. API usage can incur charges on your Google account. Your key is stored in the iOS Keychain."))
        api.placeholder = "Custom Gemini API key"; api.isSecureTextEntry = true; api.text = APIKeyStore.load(); api.borderStyle = .roundedRect; api.autocorrectionType = .no; api.autocapitalizationType = .none; api.accessibilityIdentifier = "geminiKey"; stack.addArrangedSubview(api)
        model.placeholder = "Gemini model ID"; model.text = KeyboardSettings.model; model.borderStyle = .roundedRect; model.autocapitalizationType = .none; model.autocorrectionType = .no; stack.addArrangedSubview(model)
        stack.addArrangedSubview(button("Save Gemini settings", "saveGemini") { [weak self] in
            guard let self = self else { return }
            let status = APIKeyStore.save(self.api.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
            KeyboardSettings.model = self.model.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "gemini-2.5-flash"
            let alert = UIAlertController(title: status == errSecSuccess ? "Saved" : "Keychain error", message: status == errSecSuccess ? "Enable Gemini in keyboard settings. If the keyboard cannot see this key, use its Import Gemini API key option." : "Could not save API key (\(status)). Check signing entitlements.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default)); self.present(alert, animated: true)
        })
        stack.addArrangedSubview(button("Open-source credits", "credits") { [weak self] in
            let notices = ["LEXICON-NOTICE", "BIGRAM-NOTICE", "ROBOTO-NOTICE"].compactMap { Bundle.main.url(forResource: $0, withExtension: "txt") }.compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n\n")
            let alert = UIAlertController(title: "Open-source credits", message: "Application code: MIT.\n\n" + notices, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Done", style: .default)); self?.present(alert, animated: true)
        })
        stack.addArrangedSubview(label("Clipboard history collects only text you import. Up to 50 entries, with pins and delete controls. iOS does not allow a keyboard to monitor every copy while inactive.\n\nSecure fields and some apps use Apple's keyboard. The bottom system area is controlled by iOS.\n\nThis is an independent keyboard. Gboard's proprietary models are not included; typing and swipe quality need device testing."))
    }
}

/// Exercises exactly the production rendering, input ordering and language model.
/// It does not impersonate an installed extension or verify cross-app behavior.
final class PreviewController: UIViewController {
    private let text = UITextView()
    private var keyboard: KeyboardController!
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Typing preview"; view.backgroundColor = .systemBackground
        text.font = .systemFont(ofSize: 21); text.autocorrectionType = .no; text.accessibilityIdentifier = "previewText"
        text.inputView = UIView(frame: .zero); text.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(text)
        let bridge = TextBridge()
        bridge.before = { [weak self] in
            guard let text = self?.text else { return nil }; return (text.text as NSString).substring(to: text.selectedRange.location)
        }
        bridge.after = { [weak self] in
            guard let text = self?.text else { return nil }; return (text.text as NSString).substring(from: NSMaxRange(text.selectedRange))
        }
        bridge.selected = { [weak self] in
            guard let text = self?.text, text.selectedRange.length > 0 else { return nil }; return (text.text as NSString).substring(with: text.selectedRange)
        }
        bridge.insert = { [weak self] in self?.text.insertText($0) }
        bridge.delete = { [weak self] in self?.text.deleteBackward() }
        bridge.move = { [weak self] offset in
            guard let text = self?.text, let position = text.position(from: text.selectedTextRange?.start ?? text.endOfDocument, offset: offset) else { return }; text.selectedTextRange = text.textRange(from: position, to: position)
        }
        bridge.fullAccess = { true }
        if ProcessInfo.processInfo.arguments.contains("--reference-search") {
            KeyboardSettings.height = 300; KeyboardSettings.theme = .reference
            bridge.returnLabel = { "search" }; bridge.allowsCapitalization = { false }
            text.text = "00"
        }
        keyboard = KeyboardController(bridge: bridge); addChild(keyboard); keyboard.view.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(keyboard.view); keyboard.didMove(toParent: self)
        let h = keyboard.view.heightAnchor.constraint(equalToConstant: CGFloat(KeyboardSettings.height)); h.isActive = true
        bridge.heightChanged = { h.constant = $0 }
        NSLayoutConstraint.activate([text.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), text.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12), text.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12), text.bottomAnchor.constraint(equalTo: keyboard.view.topAnchor, constant: -12), keyboard.view.leadingAnchor.constraint(equalTo: view.leadingAnchor), keyboard.view.trailingAnchor.constraint(equalTo: view.trailingAnchor), keyboard.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)])
        text.becomeFirstResponder()
    }
}
