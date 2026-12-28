import Foundation

/// The interface preference is independent of the keyboard's two input languages.
enum UIStrings {
    static let preference = "interfaceLanguage"
    static let choices = ["en", "ko", "ja", "zh-Hans", "zh-Hant", "es", "fr", "de", "it", "pt", "nl", "ar", "el", "pl", "vi"]

    static func name(_ code: String) -> String {
        let locale = Locale(identifier: code)
        return locale.localizedString(forIdentifier: code)?.capitalized(with: locale) ?? code
    }

    static func resolve(_ selection: String, preferred: [String] = Locale.preferredLanguages) -> String {
        if choices.contains(selection) { return selection }
        for tag in preferred {
            let locale = Locale(identifier: tag)
            guard let code = locale.language.languageCode?.identifier else { continue }
            if code == "zh" { return locale.language.script?.identifier == "Hant" ? "zh-Hant" : "zh-Hans" }
            if choices.contains(code) { return code }
        }
        return "en"
    }

    static func text(_ key: String) -> String {
        let code = resolve(AppGroup.defaults.string(forKey: preference) ?? "")
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return Bundle.main.localizedString(forKey: key, value: nil, table: nil) }
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }
}
