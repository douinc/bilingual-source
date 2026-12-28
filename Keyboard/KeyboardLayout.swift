#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

enum KeyPage: Equatable {
    case letters
    case numbers
    case symbols
}

enum ShiftState: Equatable {
    case off
    /// For the next letter only.
    case once
    case locked
}

enum KeyAction: Equatable {
    case character(String)
    case shift
    case delete
    case space
    case enter
    /// Switches between the two languages' letters, in place.
    case language
    /// The system's next keyboard.
    case globe
    case page(KeyPage)
}

struct Key: Equatable {
    var action: KeyAction
    var label: String
    /// An SF Symbol to show instead of the label.
    var symbol: String?
    /// Width in letter keys.
    var units: CGFloat = 1
    /// Takes the room the other keys of its row leave.
    var fills = false
    /// What holding the key offers, as é on e.
    var alternates: [String] = []

    var isCharacter: Bool {
        if case .character = action { return true }
        return false
    }

    static func character(_ text: String, units: CGFloat = 1) -> Key {
        Key(action: .character(text), label: text, units: units)
    }
}

/// One row: keys at the left edge, keys in the middle, keys at the right edge.
struct KeyRow: Equatable {
    var leading: [Key] = []
    var center: [Key]
    var trailing: [Key] = []
}

/// The letters a held key offers.
enum Alternates {
    private static let latin: [Character: String] = [
        "a": "àáâäæãåā", "c": "çćč", "e": "èéêëēėę", "i": "îïíīįì", "l": "ł", "n": "ñń",
        "o": "ôöòóœøōõ", "s": "ßśš", "u": "ûüùúū", "y": "ÿ", "z": "žźż",
    ]
    /// The ones a language uses, which come first.
    private static let preferred: [Language: String] = [
        .spanish: "áéíóúüñ", .french: "éèêëàâçîïôœùûüÿæ", .german: "äöüß", .italian: "àèéìòù",
        .portuguese: "ãõáâàçéêíóôú", .dutch: "éëèïóöüá", .polish: "ąćęłńóśźż",
    ]
    private static let variants: [Language: [Character: String]] = [
        .polish: ["a": "ąàáâäæãå"],
        .greek: [
            "α": "ά", "ε": "έ", "η": "ή", "ι": "ίϊΐ", "ο": "ό",
            "υ": "ύϋΰ", "ω": "ώ"
        ],
        .arabic: [
            "ا": "أإآٱ", "ب": "پ", "ت": "ة", "ج": "چ", "ك": "گ",
            "ي": "ىئ", "و": "ؤ", "ر": "ز", "ه": "ة", "ف": "ڤ",
            "س": "ش"
        ],
        .vietnamese: [
            "a": "áàảãạ", "ă": "ắằẳẵặ", "â": "ấầẩẫậ", "e": "éèẻẽẹ", "ê": "ếềểễệ",
            "i": "íìỉĩị", "o": "óòỏõọ", "ô": "ốồổỗộ", "ơ": "ớờởỡợ", "u": "úùủũụ",
            "ư": "ứừửữự", "y": "ýỳỷỹỵ"
        ],
        .japanese: [
            "あ": "ぁ", "い": "ぃ", "う": "ぅゔ", "え": "ぇ", "お": "ぉ",
            "か": "が", "き": "ぎ", "く": "ぐ", "け": "げ", "こ": "ご",
            "さ": "ざ", "し": "じ", "す": "ず", "せ": "ぜ", "そ": "ぞ",
            "た": "だ", "ち": "ぢ", "つ": "っづ", "て": "で", "と": "ど",
            "な": "にぬねの", "ば": "びぶべぼ", "ぱ": "ぴぷぺぽ", "は": "ひふへほ", "ま": "みむめも", "や": "ゆよゃゅょ", "ら": "りるれろ",
            "わ": "をゎ", "ん": "、。", "ー": "・「」"
        ],
    ]

    static func katakana(_ letter: Character) -> String {
        let value = letter.unicodeScalars.first!.value
        guard (0x3041...0x3096).contains(value) else { return String(letter) }
        return String(UnicodeScalar(value + 0x60)!)
    }

    private static let symbols: [Character: String] = [
        "?": "¿", "!": "¡", "'": "’‘`", "\"": "”“„«»", "-": "–—•", ".": "…", "/": "\\", "&": "§",
        "%": "‰", "0": "°", "$": "₩€£¥", "₩": "$€£¥", "€": "$₩£¥",
    ]
    static let korean: [Character: Character] = [
        "ㅂ": "ㅃ", "ㅈ": "ㅉ", "ㄷ": "ㄸ", "ㄱ": "ㄲ", "ㅅ": "ㅆ", "ㅐ": "ㅒ", "ㅔ": "ㅖ",
    ]

    static func letters(_ character: Character, language: Language, shifted: Bool) -> [String] {
        if language == .korean {
            guard !shifted, let double = korean[character] else { return [] }
            return [String(double)]
        }
        if language == .japanese {
            return (variants[language]?[character] ?? "").map { shifted ? katakana($0) : String($0) }
        }
        guard let all = variants[language]?[character] ?? latin[character] else { return [] }
        let first = (preferred[language] ?? "").filter { all.contains($0) }
        let ordered = first + all.filter { !first.contains($0) }
        return ordered.map { letter in
            let upper = String(letter).uppercased()
            return shifted && upper.count == 1 ? upper : String(letter)
        }
    }

    static func symbol(_ character: Character) -> [String] {
        (symbols[character] ?? "").map { String($0) }
    }
}

enum KeyboardLayout {
    private static let qwerty = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]

    private static func letterRows(_ language: Language) -> [String] {
        switch language {
        case .korean: return ["ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ", "ㅁㄴㅇㄹㅎㅗㅓㅏㅣ", "ㅋㅌㅊㅍㅠㅜㅡ"]
        case .greek: return ["ςερτυθιοπ", "ασδφγηξκλ", "ζχψωβνμ"]
        case .arabic: return ["ضصثقفغعهخحجد", "شسيبلاتنمكطذ", "ئءؤرىةوزظ"]
        case .vietnamese: return ["qwertyuiopươ", "asdfghjklđăâ", "zxcvbnmêô"]
        case .japanese: return ["あいうえおかきくけこば", "さしすせそたちつてとぱ", "なはまやらわんー"]
        case .spanish: return ["qwertyuiop", "asdfghjklñ", "zxcvbnm"]
        case .french: return ["azertyuiop", "qsdfghjklm", "wxcvbn'"]
        case .german: return ["qwertzuiopü", "asdfghjklöä", "yxcvbnm"]
        case .english, .italian, .portuguese, .dutch, .polish, .chinese: return qwerty
        }
    }

    private static func currency(_ language: Language) -> Character {
        switch language {
        case .korean: return "₩"
        case .english: return "$"
        case .japanese, .chinese: return "¥"
        case .vietnamese: return "₫"
        case .arabic: return "﷼"
        default: return "€"
        }
    }

    private static func symbolKeys(_ text: String, units: CGFloat = 1) -> [Key] {
        text.map { character in
            var key = Key.character(String(character), units: units)
            key.alternates = Alternates.symbol(character)
            return key
        }
    }

    static func rows(
        language: Language, page: KeyPage, shift: ShiftState, switchLabel: String, showsGlobe: Bool,
        returnLabel: String?
    ) -> [KeyRow] {
        let delete = Key(action: .delete, label: "delete", symbol: "delete.left", units: 1.3)
        let punctuation: String
        switch language {
        case .arabic: punctuation = ".،؟!'"
        case .chinese: punctuation = "。，？！'"
        case .japanese: punctuation = "。、？！'"
        default: punctuation = ".,?!'"
        }
        var rows: [KeyRow]
        switch page {
        case .letters:
            let shifted = shift != .off
            let letters = letterRows(language).map { row in
                row.map { character -> Key in
                    var text = String(character)
                    if shifted {
                        if language == .korean {
                            text = String(Alternates.korean[character] ?? character)
                        } else if language == .arabic {
                            text = Alternates.letters(character, language: language, shifted: false).first ?? text
                        } else if language == .japanese {
                            text = Alternates.katakana(character)
                        } else if text.uppercased().count == 1 {
                            text = text.uppercased()
                        }
                    }
                    var key = Key.character(text)
                    key.alternates =
                        character.isLetter
                        ? Alternates.letters(character, language: language, shifted: shifted)
                        : Alternates.symbol(character)
                    return key
                }
            }
            let shiftSymbol = shift == .locked ? "capslock.fill" : shift == .once ? "shift.fill" : "shift"
            rows = [
                KeyRow(center: letters[0]),
                KeyRow(center: letters[1]),
                KeyRow(
                    leading: [Key(action: .shift, label: "shift", symbol: shiftSymbol, units: 1.3)],
                    center: letters[2], trailing: [delete]),
            ]
        case .numbers:
            rows = [
                KeyRow(center: symbolKeys("1234567890")),
                KeyRow(center: symbolKeys("-/:;()" + String(currency(language)) + "&@\"")),
                KeyRow(
                    leading: [Key(action: .page(.symbols), label: "#+=", units: 1.3)],
                    center: symbolKeys(punctuation, units: 1.4), trailing: [delete]),
            ]
        case .symbols:
            let others = "$₩€¥".filter { $0 != currency(language) }.prefix(3)
            rows = [
                KeyRow(center: symbolKeys("[]{}#%^*+=")),
                KeyRow(center: symbolKeys("_\\|~<>" + String(others) + "•")),
                KeyRow(
                    leading: [Key(action: .page(.numbers), label: "123", units: 1.3)],
                    center: symbolKeys(punctuation, units: 1.4), trailing: [delete]),
            ]
        }

        let lettersLabel = language.lettersLabel
        var leading = [
            page == .letters
                ? Key(action: .page(.numbers), label: "123", units: 1.25)
                : Key(action: .page(.letters), label: lettersLabel, units: 1.25),
            // Together as wide as Apple's one "123" key, so the space bar is where theirs is.
            Key(action: .language, label: switchLabel, units: 1.25),
        ]
        if showsGlobe { leading.append(Key(action: .globe, label: "next keyboard", symbol: "globe", units: 1.1)) }
        var enter = Key(action: .enter, label: returnLabel ?? "return", symbol: "return", units: 2.5)
        if returnLabel != nil { enter.symbol = nil }
        rows.append(
            KeyRow(
                leading: leading, center: [Key(action: .space, label: language.name, fills: true)],
                trailing: [enter]))
        return rows
    }

    /// The word on the return key for what the field does with it; `nil` for a plain return.
    static func returnLabel(_ kind: ReturnKind, language: Language) -> String {
        let words: [String]
        switch language {
        case .korean: words = ["이동", "검색", "보내기", "완료", "다음", "가입"]
        case .english: words = ["go", "search", "send", "done", "next", "join"]
        case .spanish: words = ["ir", "buscar", "enviar", "listo", "siguiente", "unirse"]
        case .french: words = ["accéder", "rechercher", "envoyer", "terminé", "suivant", "rejoindre"]
        case .german: words = ["Öffnen", "Suchen", "Senden", "Fertig", "Weiter", "Verbinden"]
        case .italian: words = ["vai", "cerca", "invia", "fine", "avanti", "accedi"]
        case .portuguese: words = ["ir", "buscar", "enviar", "ok", "seguinte", "entrar"]
        case .dutch: words = ["ga", "zoek", "stuur", "gereed", "volgende", "deelnemen"]
        case .arabic: words = ["انتقال", "بحث", "إرسال", "تم", "التالي", "انضمام"]
        case .greek: words = ["Μετάβαση", "Αναζήτηση", "Αποστολή", "Τέλος", "Επόμενο", "Σύνδεση"]
        case .polish: words = ["Idź", "Szukaj", "Wyślij", "Gotowe", "Dalej", "Dołącz"]
        case .vietnamese: words = ["Đi", "Tìm", "Gửi", "Xong", "Tiếp", "Tham gia"]
        case .japanese: words = ["移動", "検索", "送信", "完了", "次へ", "参加"]
        case .chinese: words = ["前往", "搜索", "发送", "完成", "下一步", "加入"]
        }
        return words[kind.rawValue]
    }

    enum ReturnKind: Int {
        case go, search, send, done, next, join
    }
}

/// Where the keys are, for one keyboard width.
///
/// The keys match Apple's own keyboard, measured on an iPhone 18 Pro (402 pt wide, iOS 27):
/// 6.5 pt at the sides, keys 33.5 by 43 pt, 6 pt between keys and 11 pt between rows.
///
/// The last row has the same clearance below it as the outer keys have on either side.
struct KeyMetrics: Equatable {
    var keyHeight: CGFloat
    var rowGap: CGFloat
    var keyGap: CGFloat = 6
    var side: CGFloat
    var barHeight: CGFloat
    /// Between the bar and the first row.
    var barGap: CGFloat = 8
    var top: CGFloat

    static func forKeyboard(width: CGFloat, landscape: Bool) -> KeyMetrics {
        if landscape {
            return KeyMetrics(keyHeight: 28, rowGap: 8, side: 4, barHeight: 32, top: 4)
        }
        if width >= 410 {
            return KeyMetrics(keyHeight: 45, rowGap: 11, side: 6.5, barHeight: 36, top: 4)
        }
        if width >= 375 {
            return KeyMetrics(keyHeight: 43, rowGap: 11, side: 6.5, barHeight: 36, top: 4)
        }
        return KeyMetrics(keyHeight: 39, rowGap: 10, side: 3, barHeight: 40, top: 5)
    }

    var keysHeight: CGFloat { keyHeight * 4 + rowGap * 3 }
    /// The whole keyboard: the dictation bar, the four rows and the padding around them.
    var totalHeight: CGFloat { top + barHeight + barGap + keysHeight + side }
}
