import SwiftUI

@main
struct BilingualApp: App {
    @AppStorage(UIStrings.preference, store: AppGroup.defaults) private var interfaceLanguage = ""
    @StateObject private var session = DictationSession.shared
    @StateObject private var engines = EngineManager.shared

    #if DEBUG
    init() {
        // A launch override for completedOnboarding would also mask writes during the test.
        if UserDefaults.standard.bool(forKey: "resetOnboarding") {
            UserDefaults.standard.removeObject(forKey: "completedOnboarding")
        }
    }
    #endif

    /// A screen that shows the dictionary must not write its old copy over the keyboard's line.
    private static var keyboardAddedWord: DarwinObserver?

    var body: some Scene {
        WindowGroup {
            let code = UIStrings.resolve(interfaceLanguage)
            RootView()
                .environment(\.locale, Locale(identifier: code))
                .environment(\.layoutDirection, code == "ar" ? .rightToLeft : .leftToRight)
                .environmentObject(session)
                .environmentObject(engines)
                .task {
                    print("STATE mic=\(DictationSession.microphoneGranted()) keyboardAdded=\(Setup.keyboardAdded) fullAccess=\(KeyboardReport.hasFullAccess) engine=\(engines.selected.rawValue)")
                    AppLog.moveOldKeyboardLog()
                    Self.keyboardAddedWord = DarwinObserver(BridgeName.lexicon) {
                        NotificationCenter.default.post(name: .lexiconChanged, object: nil)
                    }
                    // Test hook: the keyboard, too, transcribes the clip given with `-injectClip`.
                    SharedSettings.injectedClip = UserDefaults.standard.string(forKey: "injectClip")
                    // Test hook: `-setInKeyboard NO` turns the keyboard's own dictation off.
                    if UserDefaults.standard.object(forKey: "setInKeyboard") != nil {
                        SharedSettings.inKeyboardDictation = UserDefaults.standard.bool(forKey: "setInKeyboard")
                    }
                    // Test hook: `-setLanguages korean,english` sets the keyboard's two languages.
                    if let list = UserDefaults.standard.string(forKey: "setLanguages") {
                        let pair = list.split(separator: ",").compactMap { Language(rawValue: String($0)) }
                        if pair.count == 2 { SharedSettings.languages = pair }
                    }
                    // Test hook: `-autostartSession YES` starts a session at launch, if the
                    // microphone is already allowed (it never brings up the permission alert).
                    if UserDefaults.standard.bool(forKey: "autostartSession"), DictationSession.microphoneGranted() {
                        await session.start()
                    }
                    await MemProbe.runIfRequested()
                    await AutoBench.runIfRequested()
                }
        }
    }
}

/// Test hook: `-autobench cohereNano,apple` runs the bundled clips through those
/// engines at launch and prints the results; `-autobenchExit YES` ends the app afterwards.
enum AutoBench {
    @MainActor
    static func runIfRequested() async {
        let defaults = UserDefaults.standard
        guard let list = defaults.string(forKey: "autobench") else { return }
        let ids = list.split(separator: ",").compactMap { EngineID(rawValue: String($0)) }
        let languages = (defaults.string(forKey: "autobenchLanguages") ?? "mixed,korean,english")
            .split(separator: ",").compactMap { LanguageMode(rawValue: String($0)) }
        let runner = BenchRunner()
        await runner.run(engines: ids, languages: languages)
        if defaults.bool(forKey: "autobenchExit") { exit(0) }
    }
}

enum AppLog {
    /// The keyboard's log used to be at the top of the shared container, where it cannot be
    /// copied off the phone: move it under Library/Logs.
    static func moveOldKeyboardLog() {
        guard let container = AppGroup.containerURL else { return }
        let old = container.appendingPathComponent("keyboard.log")
        let logs = container.appendingPathComponent("Library/Logs", isDirectory: true)
        guard FileManager.default.fileExists(atPath: old.path) else { return }
        try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        let target = logs.appendingPathComponent("keyboard-old.log")
        try? FileManager.default.removeItem(at: target)
        try? FileManager.default.moveItem(at: old, to: target)
    }
}
