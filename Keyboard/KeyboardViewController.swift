import UIKit

final class KeyboardViewController: UIInputViewController {
    private let model = KeyboardModel()
    private lazy var typist = Typist(language: languages[0])
    private var languages = Language.preferredPair()
    private var clicksOn = true
    private let content = UIView()
    private let bar = DictationBar()
    private let keys = KeysView()
    private let correctionBar = CorrectionBar()
    private let phrases = PhrasesPanel()
    /// The misheard word being corrected in the bar.
    private var correction: Correction?
    private var heightConstraint: NSLayoutConstraint?
    private var metrics = KeyMetrics.forKeyboard(width: 390, landscape: false)
    private let haptics = Haptics()

    private static let lastLanguageKey = "lastLanguage"

    override func viewDidLoad() {
        super.viewDidLoad()
        model.controller = self
        typist.controller = self
        model.onChange = { [weak self] in
            guard let self else { return }
            self.bar.render(self.model.barContent)
        }
        bar.delegate = self
        keys.delegate = self

        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content)
        content.addSubview(bar)
        // Above the bar, so the bubble of a top-row key shows over it.
        content.addSubview(keys)
        content.addSubview(correctionBar)
        content.addSubview(phrases)
        correctionBar.isHidden = true
        phrases.isHidden = true
        correctionBar.onCancel = { [weak self] in self?.endCorrection() }
        correctionBar.onPress = { [weak self] in self?.haptic() }
        correctionBar.onSave = { [weak self] in self?.saveCorrection() }
        phrases.onPick = { [weak self] phrase in
            guard let self else { return }
            self.showPhrases(false)
            self.typist.insertPlain(phrase)
            self.model.forgetDictation()
            self.haptic()
            self.refreshKeys()
        }

        // iOS first lays a keyboard out at a height of its own for a frame or two. The
        // content keeps its height on the bottom edge; only the top yields.
        let height = content.heightAnchor.constraint(equalToConstant: metrics.totalHeight)
        height.priority = .init(999)
        heightConstraint = height
        let top = content.topAnchor.constraint(equalTo: view.topAnchor)
        top.priority = .defaultHigh
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            content.topAnchor.constraint(greaterThanOrEqualTo: view.topAnchor),
            top,
            height,
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Nothing here asks the text field anything: see `fieldReady`.
        fieldReady = false
        typist.canReadField = false
        loadSettings()
        typist.setLanguage(startLanguage)
        typist.updateAutoShift()
        refreshKeys()
        model.local.attach(to: view)
        model.start()
    }

    /// Whether the text field may be asked for its text and settings. While the keyboard
    /// comes up, UIKit is still handing its state over on another thread, and asking then
    /// crashed in `-[_UITextDocumentInterface _controllerState]` (seen on an iPhone, in a
    /// process 1.4 s old). The first report from the field, or the keyboard having
    /// appeared, makes it safe.
    private var fieldReady = false
    private var lastShowsGlobe = true

    private func fieldBecameReady() {
        guard !fieldReady else { return }
        fieldReady = true
        typist.canReadField = true
        // A field for an address or a user name takes Latin letters only.
        switch textDocumentProxy.keyboardType ?? .default {
        case .asciiCapable, .URL, .emailAddress:
            if let latin = languages.first(where: \.typesLatin) { typist.setLanguage(latin) }
        default: break
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // iOS holds back touches near the screen's edges while it checks for a system
        // gesture, which makes the outer keys late. (From OpenWhispr's keyboard.)
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
        haptics.prepare()
        model.prepareLocal()
        // A field's settings can arrive after viewWillAppear without a textDidChange.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.view.window != nil else { return }
            self.fieldBecameReady()
            self.typist.updateAutoShift()
            self.refreshKeys()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        endCorrection()
        showPhrases(false)
        keys.reset()
        model.stop()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        model.memoryWarning()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = view.bounds.width
        guard width > 0 else { return }
        let new = KeyMetrics.forKeyboard(width: width, landscape: width > 480)
        if new != metrics {
            metrics = new
            heightConstraint?.constant = new.totalHeight
            refreshKeys()
        }
        bar.frame = CGRect(x: 0, y: metrics.top, width: content.bounds.width, height: metrics.barHeight)
        keys.roomAbove = metrics.top + metrics.barHeight + metrics.barGap
        keys.frame = CGRect(
            x: 0, y: metrics.top + metrics.barHeight + metrics.barGap, width: content.bounds.width,
            height: metrics.keysHeight)
        correctionBar.frame = bar.frame
        phrases.frame = keys.frame
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        fieldBecameReady()
        typist.contextChanged()
        refreshKeys()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        fieldBecameReady()
        typist.contextChanged()
        refreshKeys()
    }

    /// What the user chose in the app. Without Full Access the keyboard cannot read it and
    /// uses the phone’s preferred pair.
    private func loadSettings() {
        guard hasFullAccess else { return }
        languages = SharedSettings.languages
        haptics.strength = SharedSettings.hapticStrength
        clicksOn = SharedSettings.keyClicks
        typist.languages = languages
        typist.autoCapitalize = SharedSettings.autoCapitalize
        typist.periodShortcut = SharedSettings.periodShortcut
        model.buttons = SharedSettings.barButtons
    }

    private var startLanguage: Language {
        let last = UserDefaults.standard.string(forKey: Self.lastLanguageKey).flatMap(Language.init)
        if let last, languages.contains(last) { return last }
        return languages[0]
    }

    private func refreshKeys() {
        keys.show(
            KeyboardLayout.rows(
                language: typist.language, page: typist.page, shift: typist.shift,
                switchLabel: languages.switchLabel, showsGlobe: showsGlobe, returnLabel: returnLabel),
            metrics: metrics)
    }

    private var showsGlobe: Bool {
        if fieldReady { lastShowsGlobe = needsInputModeSwitchKey }
        return lastShowsGlobe
    }

    private var returnLabel: String? {
        if correction != nil { return KeyboardLayout.returnLabel(.done, language: typist.language) }
        guard fieldReady else { return nil }
        let kind: KeyboardLayout.ReturnKind
        switch textDocumentProxy.returnKeyType ?? .default {
        case .go: kind = .go
        case .search, .google, .yahoo: kind = .search
        case .send: kind = .send
        case .done: kind = .done
        case .next: kind = .next
        case .join: kind = .join
        default: return nil
        }
        return KeyboardLayout.returnLabel(kind, language: typist.language)
    }

    /// Brings the app to the front to start a session. A keyboard has no API for this: the
    /// application object up the responder chain opens the link.
    func openApp() {
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let current = responder {
            if current is UIApplication, current.responds(to: selector), let method = current.method(for: selector) {
                typealias Open = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                unsafeBitCast(method, to: Open.self)(current, selector, AppLink.startSession as NSURL, [:], nil)
                return
            }
            responder = current.next
        }
    }

    func insertDictation(_ text: String) -> String? {
        let inserted = typist.insertDictation(text)
        refreshKeys()
        return inserted
    }

    // MARK: - Correcting a word

    private func beginCorrection() {
        guard fieldReady else { return }
        guard let found = Correction(
            selected: textDocumentProxy.selectedText, before: textDocumentProxy.documentContextBeforeInput)
        else {
            model.show(UIStrings.text("ui_select_word"))
            return
        }
        showPhrases(false)
        correction = found
        let draft = DraftProxy()
        draft.onChange = { [weak self, weak draft] in
            guard let self, let draft else { return }
            self.correctionBar.render(heard: found.heard, draft: draft)
        }
        typist.setDraft(draft)
        correctionBar.render(heard: found.heard, draft: draft)
        correctionBar.isHidden = false
        bar.isHidden = true
        refreshKeys()
    }

    private func endCorrection() {
        guard correction != nil else { return }
        correction = nil
        typist.setDraft(nil)
        correctionBar.isHidden = true
        bar.isHidden = false
        refreshKeys()
    }

    /// Adds the line to the dictionary and corrects the word in the field.
    private func saveCorrection() {
        guard let correction, let written = typist.draft?.text.trimmingCharacters(in: .whitespaces) else { return }
        guard !written.isEmpty else { return }
        endCorrection()
        guard let entry = correction.entry(writing: written) else { return }
        SharedSettings.lexiconEntries = SharedSettings.lexiconEntries.saying(entry.spoken, writes: entry.written)
        postDarwin(BridgeName.lexicon)
        typist.replace(correction, with: written)
        model.forgetDictation()
        model.show("\(UIStrings.text("ui_added")): \(entry.spoken) → \(entry.written)")
        refreshKeys()
    }

    private func showPhrases(_ show: Bool) {
        if show { phrases.phrases = SharedSettings.phrases }
        phrases.isHidden = !show
        keys.isHidden = show
        model.showsPhrases = show
        bar.render(model.barContent)
    }

    func haptic() {
        guard hasFullAccess else { return }
        haptics.tap()
    }
}

extension KeyboardViewController: KeysViewDelegate {
    func keysView(_ view: KeysView, did event: KeyEvent) {
        switch event {
        case .down:
            if clicksOn { UIDevice.current.playInputClick() }
            haptic()
        case .alternateChanged:
            if hasFullAccess { haptics.selectionChanged() }
        case .commit(.enter) where correction != nil:
            saveCorrection()
        case let .commit(action):
            typist.handle(action)
            // Typing in the bar changes nothing in the field.
            if correction != nil {
                refreshKeys()
                return
            }
            switch action {
            case .shift, .page, .globe: break
            case .language: UserDefaults.standard.set(typist.language.rawValue, forKey: Self.lastLanguageKey)
            default: model.forgetDictation()
            }
            refreshKeys()
        case let .deleteRepeat(count):
            // Held long enough, delete takes whole words.
            if count >= 24 { typist.deleteWord() } else { typist.handle(.delete) }
            if correction == nil { model.forgetDictation() }
            refreshKeys()
        case .trackpadBegan:
            typist.beginTrackpad()
            if hasFullAccess { haptics.selectionChanged() }
        case let .trackpadMoved(steps, rows):
            typist.moveCursor(steps, rows: rows)
        case .trackpadEnded:
            typist.endTrackpad()
            refreshKeys()
        }
    }
}

extension KeyboardViewController: DictationBarDelegate {
    func barPressBegan() { model.barPressBegan() }
    func barPressMoved(inside: Bool) { model.barPressMoved(inside: inside) }
    func barPressEnded(inside: Bool) { model.barPressEnded(inside: inside) }
    func barCancelTapped() { model.cancel() }
    func barUndoTapped() { model.undo() }
    func barButtonPressed() { haptic() }
    func barButtonTapped(_ button: BarButton) {
        switch button {
        case .paste: model.paste()
        case .dictionary: beginCorrection()
        case .phrases: showPhrases(phrases.isHidden)
        }
    }
}

extension KeyboardViewController: UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}
