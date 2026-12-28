import Foundation

/// Identifiers and storage shared by the app and the keyboard extension.
enum AppGroup {
    static let id = "group.so.dou.bilingual"
    static let keyboardBundleID = "so.dou.bilingual.keyboard"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: id) ?? .standard
    }

    /// `nil` in a keyboard without Full Access.
    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    }

    static var resultURL: URL? { containerURL?.appendingPathComponent("result.json") }
    static var partialURL: URL? { containerURL?.appendingPathComponent("partial.txt") }
}

/// The text of the dictation that is still being spoken, for the keyboard to show.
enum PartialText {
    static func load() -> String {
        guard let url = AppGroup.partialURL, let data = try? Data(contentsOf: url) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func save(_ text: String) {
        guard let url = AppGroup.partialURL else { return }
        try? Data(text.utf8).write(to: url, options: .atomic)
    }
}

/// How the speech model is told which language to expect.
enum LanguageMode: Hashable, Identifiable {
    /// The two languages mixed in one sentence: the model detects the language.
    case mixed
    case only(Language)

    var id: String { rawValue }

    var rawValue: String {
        switch self {
        case .mixed: return "mixed"
        case let .only(language): return language.rawValue
        }
    }

    init?(rawValue: String) {
        if rawValue == "mixed" {
            self = .mixed
        } else if let language = Language(rawValue: rawValue) {
            self = .only(language)
        } else {
            return nil
        }
    }

    /// The choices for a pair of languages: both, or one of them.
    static func choices(for pair: [Language]) -> [LanguageMode] {
        [.mixed] + pair.map { .only($0) }
    }

    func title(for pair: [Language]) -> String {
        switch self {
        case .mixed: return pair.map(\.name).joined(separator: " + ")
        case let .only(language): return language.name
        }
    }
}

enum AppLink {
    /// What the keyboard opens when it needs the app's session: the app comes to the front
    /// and starts one.
    static let startSession = URL(string: "bilingual://session")!
}

/// Settings both processes read. The app writes them; the keyboard reads them each time it
/// appears (without Full Access it cannot, and uses the defaults).
enum SharedSettings {
    private static let languageKey = "languageMode"
    private static let pairKey = "keyboardLanguages"

    /// The two languages of the keyboard, also the ones dictation expects.
    static var languages: [Language] {
        get {
            Language.pair(stored: AppGroup.defaults.stringArray(forKey: pairKey) ?? [])
        }
        set { AppGroup.defaults.set(newValue.map(\.rawValue), forKey: pairKey) }
    }

    static var languageMode: LanguageMode {
        get {
            let mode = LanguageMode(rawValue: AppGroup.defaults.string(forKey: languageKey) ?? "") ?? .mixed
            if case let .only(language) = mode, !languages.contains(language) { return .mixed }
            return mode
        }
        set { AppGroup.defaults.set(newValue.rawValue, forKey: languageKey) }
    }

    /// Before there was a strength, haptics were on or off (`keyboardHaptics`).
    static var hapticStrength: HapticStrength {
        get {
            HapticStrength(rawValue: AppGroup.defaults.string(forKey: "keyboardHapticStrength") ?? "")
                ?? (flag("keyboardHaptics") ? .medium : .off)
        }
        set { AppGroup.defaults.set(newValue.rawValue, forKey: "keyboardHapticStrength") }
    }

    static var keyClicks: Bool {
        get { flag("keyboardClicks") }
        set { AppGroup.defaults.set(newValue, forKey: "keyboardClicks") }
    }

    static var autoCapitalize: Bool {
        get { flag("keyboardAutoCapitalize") }
        set { AppGroup.defaults.set(newValue, forKey: "keyboardAutoCapitalize") }
    }

    static var periodShortcut: Bool {
        get { flag("keyboardPeriodShortcut") }
        set { AppGroup.defaults.set(newValue, forKey: "keyboardPeriodShortcut") }
    }

    /// The round buttons beside the dictation bar, in order.
    static var barButtons: [BarPlacement] {
        get { BarPlacement.list(stored: AppGroup.defaults.stringArray(forKey: "keyboardBarButtons")) }
        set { AppGroup.defaults.set(newValue.map(\.stored), forKey: "keyboardBarButtons") }
    }

    /// What the keyboard's Saved phrases button offers, in the user's order.
    static var phrases: [String] {
        get { AppGroup.defaults.stringArray(forKey: "phrases") ?? [] }
        set {
            let kept = newValue.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            AppGroup.defaults.set(kept, forKey: "phrases")
        }
    }

    /// Dictate in the keyboard itself when the app's microphone session is not running.
    static var inKeyboardDictation: Bool {
        get { flag("inKeyboardDictation") }
        set { AppGroup.defaults.set(newValue, forKey: "inKeyboardDictation") }
    }

    /// Which model that uses: TinyASR, or else Nano. The other one stands in until it is downloaded.
    static var tinyInKeyboard: Bool {
        get { flag("tinyInKeyboard") }
        set { AppGroup.defaults.set(newValue, forKey: "tinyInKeyboard") }
    }

    /// Show the text while the user is still speaking.
    static var liveText: Bool {
        get { flag("liveText") }
        set { AppGroup.defaults.set(newValue, forKey: "liveText") }
    }

    /// Leave out filler words and repetitions.
    static var cleanTranscript: Bool {
        get { flag("cleanTranscript") }
        set { AppGroup.defaults.set(newValue, forKey: "cleanTranscript") }
    }

    /// End a dictation with the model's full stop. Off, the last one is left out: in chat it
    /// reads as stern.
    static var finalFullStop: Bool {
        get { flag("finalFullStop") }
        set { AppGroup.defaults.set(newValue, forKey: "finalFullStop") }
    }

    /// Test hook: the keyboard transcribes this clip of the app instead of the microphone.
    /// When the keyboard last sent the user to the app for a session it could not start
    /// itself. The app's Start session button glows while this is recent.
    static var sessionRequested: Date? {
        get { AppGroup.defaults.object(forKey: "sessionRequested") as? Date }
        set { AppGroup.defaults.set(newValue, forKey: "sessionRequested") }
    }

    static var injectedClip: String? {
        get { AppGroup.defaults.string(forKey: "injectClip") }
        set { AppGroup.defaults.set(newValue, forKey: "injectClip") }
    }

    /// The user's own lines of the dictionary.
    static var lexiconEntries: [LexiconEntry] {
        get {
            guard let data = AppGroup.defaults.data(forKey: "lexiconEntries") else { return [] }
            return (try? JSONDecoder().decode([LexiconEntry].self, from: data)) ?? []
        }
        set { AppGroup.defaults.set(try? JSONEncoder().encode(newValue), forKey: "lexiconEntries") }
    }

    /// The lines the app brings along that the user turned off (`LexiconPreset.id`).
    static var lexiconDisabled: Set<String> {
        get { Set(AppGroup.defaults.stringArray(forKey: "lexiconDisabled") ?? []) }
        set { AppGroup.defaults.set(newValue.sorted(), forKey: "lexiconDisabled") }
    }

    /// The lines the app brings along that the user deleted (`LexiconPreset.id`). Kept apart
    /// from the ones turned off: a deleted line is not listed, and can be brought back.
    static var lexiconRemoved: Set<String> {
        get { Set(AppGroup.defaults.stringArray(forKey: "lexiconRemoved") ?? []) }
        set { AppGroup.defaults.set(newValue.sorted(), forKey: "lexiconRemoved") }
    }

    /// The lines the app brings along that the user rewrote, by `LexiconPreset.id`.
    static var lexiconChanged: [String: LexiconEntry] {
        get {
            guard let data = AppGroup.defaults.data(forKey: "lexiconChanged") else { return [:] }
            return (try? JSONDecoder().decode([String: LexiconEntry].self, from: data)) ?? [:]
        }
        set { AppGroup.defaults.set(try? JSONEncoder().encode(newValue), forKey: "lexiconChanged") }
    }

    /// On unless it was turned off.
    private static func flag(_ key: String) -> Bool {
        AppGroup.defaults.object(forKey: key) as? Bool ?? true
    }
}

extension Lexicon {
    /// The dictionary as it is set now, for the user's two languages.
    static var current: Lexicon {
        Lexicon(
            languages: SharedSettings.languages, entries: SharedSettings.lexiconEntries,
            disabled: SharedSettings.lexiconDisabled.union(SharedSettings.lexiconRemoved),
            changed: SharedSettings.lexiconChanged)
    }
}

/// What the keyboard tells the app each time it appears with Full Access. A file, not a
/// default: the app reads it fresh while both are running.
struct KeyboardReport: Codable {
    var fullAccess: Bool
    var seen: Date

    private static var url: URL? { AppGroup.containerURL?.appendingPathComponent("keyboard.json") }

    static func load() -> KeyboardReport? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(KeyboardReport.self, from: data)
    }

    func save() {
        guard let url = Self.url, let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static var hasFullAccess: Bool { load()?.fullAccess ?? false }
}

/// One finished dictation, written by the app for the keyboard to insert.
struct DictationResult: Codable, Equatable {
    var seq: UInt16
    var text: String
    var engine: String
    var audioSeconds: Double
    var processSeconds: Double
    var date: Date
    var error: String?

    static func load() -> DictationResult? {
        guard let url = AppGroup.resultURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(DictationResult.self, from: data)
    }

    func save() {
        guard let url = AppGroup.resultURL, let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
