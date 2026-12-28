import Foundation

/// The rules of the emoji games and the speed challenge. No views, no storage.
enum EmojiGame {
    /// The emoji of a text in order, without variation selectors.
    static func emoji(in text: String) -> [String] {
        text.compactMap { character in
            let emoji = character.unicodeScalars.contains {
                $0.value == 0x20E3 || (!$0.isASCII && $0.properties.isEmoji)
            }
            return emoji ? EmojiCatalog.plain(String(character)) : nil
        }
    }

    /// Whether a line of the dictionary writes nothing but emoji: such a line is listed with
    /// the emoji, not with the words. "©" and "→" are signs unless written as emoji.
    static func isEmoji(_ written: String) -> Bool {
        let text = written.filter { !$0.isWhitespace }
        guard let first = text.unicodeScalars.first, emoji(in: text).count == text.count else { return false }
        let sign = [0xA9, 0xAE, 0x2122, 0x2139, 0x203C, 0x2049, 0x24C2].contains(first.value)
            || (0x2194...0x21AA).contains(first.value) || (0x25AA...0x25FC).contains(first.value)
        return !sign || text.unicodeScalars.contains { $0.value == 0xFE0F }
    }

    /// The emoji a transcript names: what the dictionary writes for it, and for a guess
    /// the bare name too ("melting face" for "melting face emoji").
    static func named(_ transcript: String, lexicon: Lexicon, languages: [Language]) -> [String] {
        let text = transcript.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var found = emoji(in: lexicon.apply(text))
        let bare = text.trimmingCharacters(in: CharacterSet(charactersIn: ".。!?！？,，、 "))
        guard !bare.isEmpty else { return found }
        for language in languages {
            let table = EmojiCatalog.table(for: language)
            let words = Lexicon.normalize(EmojiCatalog.command(bare, in: language))
                .split(whereSeparator: \.isWhitespace).map(String.init)
            if let index = table.index(of: words) {
                let symbol = EmojiCatalog.plain(table.lines[index].symbol)
                if !found.contains(symbol) { found.append(symbol) }
            }
        }
        return found
    }

    /// Whether a transcript is a fair guess at `symbol`: its command, its name, or at least
    /// half of its name ("beer" for "beer mug", "녹는" for "녹는 얼굴").
    static func isGuess(_ transcript: String, for symbol: String, lexicon: Lexicon, languages: [Language]) -> Bool {
        let wanted = EmojiCatalog.plain(symbol)
        if named(transcript, lexicon: lexicon, languages: languages).contains(wanted) { return true }
        func letters(_ text: String) -> String { Lexicon.normalize(text).filter { $0.isLetter || $0.isNumber } }
        for language in languages {
            let affix = letters(EmojiCatalog.command("", in: language))
            let said = letters(transcript).replacingOccurrences(of: affix, with: "")
            guard said.count >= 2, let line = EmojiCatalog.table(for: language).line(for: symbol) else { continue }
            for phrase in line.spoken {
                let name = letters(phrase).replacingOccurrences(of: affix, with: "")
                if name.contains(said), said.count * 2 >= name.count { return true }
            }
        }
        return false
    }

    /// The language of a pair a guess was said in, by its script.
    static func language(of text: String, in pair: [Language]) -> Language {
        // Latin letters are in no one's way: a language that writes its own script is asked first.
        let own = pair.first { language in
            (!language.typesLatin || language.usesHan) && text.unicodeScalars.contains { scalar in
                scalar.properties.isAlphabetic && !scalar.isASCII && ![language].hasOtherScript(String(scalar))
            }
        }
        return own ?? pair.first { $0.typesLatin && !$0.usesHan } ?? pair.first ?? .english
    }

    /// How many emoji of `sequence` were said, from its start and in order.
    static func lit(_ sequence: [String], said: [String]) -> Int {
        var count = 0
        for symbol in said where count < sequence.count && symbol == EmojiCatalog.plain(sequence[count]) {
            count += 1
        }
        return count
    }

    /// Days since 1 January 2026 where the user is: what Learnmoji counts in.
    static func day(_ date: Date = Date(), calendar: Calendar = .current) -> Int {
        let start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? date
        return calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day ?? 0
    }

    /// How much of `target` was said, 0...1: its letters found in order in `said`.
    static func accuracy(target: String, said: String) -> Double {
        func letters(_ text: String) -> [Character] {
            Array(Lexicon.normalize(text).filter { $0.isLetter || $0.isNumber })
        }
        let a = letters(target), b = letters(said)
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var row = [Int](repeating: 0, count: b.count + 1)
        for x in a {
            var diagonal = 0
            for (j, y) in b.enumerated() {
                let above = row[j + 1]
                row[j + 1] = x == y ? diagonal + 1 : max(above, row[j])
                diagonal = above
            }
        }
        return Double(row[b.count]) / Double(a.count)
    }
}
