import Foundation

/// Builds Hangul syllables from the keys of the two-set (두벌식) layout.
///
/// It holds the one syllable that is still open. Each key answers with the text that is now
/// finished and the new open syllable; the caller replaces what it showed for the old one.
struct HangulComposer {
    /// What a key changed.
    struct Step: Equatable {
        /// Text that no later key will change.
        var committed: String
        /// The open syllable after this key; empty when there is none.
        var composing: String
    }

    private var initial: Character?
    private var vowel: Character?
    private var final: Character?

    var isComposing: Bool { initial != nil || vowel != nil }

    /// The open syllable as it is shown.
    var composing: String {
        guard let vowel else { return initial.map(String.init) ?? "" }
        guard let initial else { return String(vowel) }
        guard let i = Self.initials.firstIndex(of: initial), let v = Self.vowels.firstIndex(of: vowel) else {
            return String(initial) + String(vowel)
        }
        let f = final.flatMap { Self.finals.firstIndex(of: $0) } ?? 0
        let scalar = 0xAC00 + (i * 21 + v) * 28 + f
        return String(Character(UnicodeScalar(scalar)!))
    }

    static func isJamo(_ character: Character) -> Bool {
        initials.contains(character) || vowels.contains(character)
    }

    mutating func reset() {
        initial = nil
        vowel = nil
        final = nil
    }

    /// Types one jamo key.
    mutating func input(_ jamo: Character) -> Step {
        Self.vowels.contains(jamo) ? inputVowel(jamo) : inputConsonant(jamo)
    }

    /// Takes the last key of the open syllable back. `nil` when no syllable is open.
    mutating func backspace() -> Step? {
        guard isComposing else { return nil }
        if let current = final {
            final = Self.finalPairs.first { $0.joined == current }?.first
        } else if let current = vowel {
            vowel = Self.vowelPairs.first { $0.joined == current }?.first
        } else {
            initial = nil
        }
        return Step(committed: "", composing: composing)
    }

    private mutating func inputConsonant(_ consonant: Character) -> Step {
        if initial != nil, vowel != nil {
            if let current = final {
                if let joined = Self.finalPairs.first(where: { $0.first == current && $0.second == consonant })?.joined {
                    final = joined
                    return Step(committed: "", composing: composing)
                }
            } else if Self.finals.contains(consonant) {
                final = consonant
                return Step(committed: "", composing: composing)
            }
        }
        // Nothing to join: the open syllable is finished and the consonant opens the next.
        let done = composing
        reset()
        initial = consonant
        return Step(committed: done, composing: composing)
    }

    private mutating func inputVowel(_ key: Character) -> Step {
        guard let current = vowel else {
            // An initial alone takes the vowel; with nothing open the vowel stands alone.
            vowel = key
            return Step(committed: "", composing: composing)
        }
        if let current = final {
            // The final consonant, or the second half of a double one, moves on to open the
            // next syllable: 각 + ㅏ = 가가, 닭 + ㅏ = 달가.
            let pair = Self.finalPairs.first { $0.joined == current }
            final = pair?.first
            let done = composing
            reset()
            initial = pair?.second ?? current
            vowel = key
            return Step(committed: done, composing: composing)
        }
        if let joined = Self.vowelPairs.first(where: { $0.first == current && $0.second == key })?.joined {
            vowel = joined
            return Step(committed: "", composing: composing)
        }
        let done = composing
        reset()
        vowel = key
        return Step(committed: done, composing: composing)
    }

    private static let initials = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
    private static let vowels = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
    /// Index 0 is "no final consonant".
    private static let finals = Array(" ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")

    private typealias Pair = (first: Character, second: Character, joined: Character)
    private static let vowelPairs: [Pair] = [
        ("ㅗ", "ㅏ", "ㅘ"), ("ㅗ", "ㅐ", "ㅙ"), ("ㅗ", "ㅣ", "ㅚ"), ("ㅜ", "ㅓ", "ㅝ"), ("ㅜ", "ㅔ", "ㅞ"),
        ("ㅜ", "ㅣ", "ㅟ"), ("ㅡ", "ㅣ", "ㅢ"),
    ]
    private static let finalPairs: [Pair] = [
        ("ㄱ", "ㅅ", "ㄳ"), ("ㄴ", "ㅈ", "ㄵ"), ("ㄴ", "ㅎ", "ㄶ"), ("ㄹ", "ㄱ", "ㄺ"), ("ㄹ", "ㅁ", "ㄻ"),
        ("ㄹ", "ㅂ", "ㄼ"), ("ㄹ", "ㅅ", "ㄽ"), ("ㄹ", "ㅌ", "ㄾ"), ("ㄹ", "ㅍ", "ㄿ"), ("ㄹ", "ㅎ", "ㅀ"),
        ("ㅂ", "ㅅ", "ㅄ"),
    ]
}
