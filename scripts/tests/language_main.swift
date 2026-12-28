import Foundation

let tags = ["ru", "zh-Hant-TW", "zh_CN", "ja-JP", "en-US"]
let pair = Language.preferredPair(tags)
precondition(pair == [.chinese, .japanese])
precondition(Language.preferredPair(["pt-BR"]) == [.portuguese, .english])
precondition(Language.preferredPair([]) == [.english, .korean])
precondition(Language.pair(stored: ["spanish", "french"], preferred: tags) == [.spanish, .french])
precondition(Language.pair(stored: ["korean", "korean"], preferred: tags) == pair)
let original: [Language] = [.korean, .english]
precondition(original.compactHint == .english)
precondition([Language.japanese, .english].compactHint == .japanese)

let codes = "ar de el en es fr it ja ko nl pl pt vi zh".components(separatedBy: " ")
let samples = "العربية Über Ελληνικά hello España français città 日本語 한국어 één Łódź coração Việt 中文".components(separatedBy: " ")
let required = ["ar": "أضظة", "el": "άςω", "pl": "ąćęłńóśźż", "vi": "đắệởữ", "ja": "あがっんぴ"]
precondition(Language.allCases.map(\.code).sorted() == codes)
for (code, sample) in zip(codes, samples) {
    let language = Language.allCases.first { $0.code == code }!
    precondition(![language].hasOtherScript(sample), sample)
    let rows = KeyboardLayout.rows(language: language, page: .letters, shift: .off,
                                   switchLabel: "A/B", showsGlobe: false, returnLabel: nil)
    precondition(rows.count == 4 && rows.last?.leading.last?.action == .language)
    let keys = rows.prefix(3).flatMap(\.center).flatMap { $0.alternates + [$0.label] }
    for letter in required[code] ?? "" {
        precondition(keys.contains(String(letter)), "\(code) \(letter)")
    }
}
precondition([Language.chinese].hasOtherScript("かな"))
precondition(original.hasOtherScript("漢字"))
precondition(original.hasOtherScript("العربية"))
precondition(Alternates.katakana("あ") == "ア")
print("All 14 language checks passed")
