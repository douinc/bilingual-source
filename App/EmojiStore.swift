import Foundation

/// What the emoji games remember, on this device only. Only the app reads it.
enum EmojiStore {
    private static var defaults: UserDefaults { .standard }

    static var deck: EmojiDeck {
        get { defaults.data(forKey: "emojiDeck").flatMap { try? JSONDecoder().decode(EmojiDeck.self, from: $0) } ?? EmojiDeck() }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "emojiDeck") }
    }

    /// What Learnmoji asks today: the most wanted emoji first, then all the others.
    static func queue(more: Bool = false) -> [String] {
        let deck = deck
        var all = EmojiCatalog.popular
        // The whole list is only needed once the popular ones have all been asked.
        if all.filter({ deck.cards[EmojiCatalog.plain($0)] == nil }).count < EmojiDeck.newPerDay,
           let language = SharedSettings.languages.first {
            let popular = Set(all.map(EmojiCatalog.plain))
            all += EmojiCatalog.table(for: language).lines.map(\.symbol).filter { !popular.contains(EmojiCatalog.plain($0)) }
        }
        return deck.queue(day: EmojiGame.day(), all: all, more: more)
    }

    /// The next sequence to read aloud.
    static var riddle: Int {
        get { defaults.integer(forKey: "emojiRiddle") }
        set { defaults.set(newValue, forKey: "emojiRiddle") }
    }
}
