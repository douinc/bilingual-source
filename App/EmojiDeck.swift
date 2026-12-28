import Foundation

/// Learnmoji's memory: which emoji the user can name, and when to ask for each again.
/// Every right answer in a row moves an emoji further off; a miss brings it back tomorrow.
/// Mirrored by EmojiDeck.kt on Android.
struct EmojiDeck: Codable, Equatable {
    struct Card: Codable, Equatable {
        /// Right answers in a row, as an index into `EmojiDeck.waits`; 0 after a miss.
        var step: Int
        /// The `EmojiGame.day` to ask again.
        var due: Int
    }

    /// Days until an emoji comes back, by step.
    static let waits = [1, 1, 2, 4, 8, 16, 32, 64]
    /// Known the first time it was asked: no need to see it again tomorrow.
    static let knownStep = 3
    static let newPerDay = 5
    static let reviewsPerSession = 10

    /// By `EmojiCatalog.plain`.
    var cards: [String: Card] = [:]
    /// The day `newCount` is about.
    var newDay = -1
    var newCount = 0
    var streak = 0
    var lastFinished = -2

    /// How many emoji the user got right the last time they were asked.
    var known: Int { cards.values.filter { $0.step > 0 }.count }

    /// Days in a row, 0 once a day was missed.
    func streak(on day: Int) -> Int { lastFinished >= day - 1 ? streak : 0 }

    /// What to ask on `day`: the emoji that are due, longest overdue first, then a few new
    /// ones in the order of `all`. `more` new ones are for someone who wants to go on.
    func queue(day: Int, all: [String], more: Bool = false) -> [String] {
        let due = all.enumerated()
            .compactMap { index, symbol in cards[EmojiCatalog.plain(symbol)].map { (symbol, $0.due, index) } }
            .filter { $0.1 <= day }
            .sorted { ($0.1, $0.2) < ($1.1, $1.2) }
            .prefix(Self.reviewsPerSession).map(\.0)
        let room = more ? Self.newPerDay : max(0, Self.newPerDay - (newDay == day ? newCount : 0))
        return due + all.lazy.filter { cards[EmojiCatalog.plain($0)] == nil }.prefix(room)
    }

    mutating func answer(_ symbol: String, right: Bool, day: Int) {
        let key = EmojiCatalog.plain(symbol)
        let old = cards[key]
        // Asked again in the same session after a miss: practice, it stays due tomorrow.
        if let old, old.due > day { return }
        if old == nil {
            newCount = newDay == day ? newCount + 1 : 1
            newDay = day
        }
        let step = !right ? 0 : old.map { min($0.step + 1, Self.waits.count - 1) } ?? Self.knownStep
        cards[key] = Card(step: step, due: day + Self.waits[step])
    }

    /// Everything of `day` was answered.
    mutating func finish(day: Int) {
        guard lastFinished != day else { return }
        streak = streak(on: day) + 1
        lastFinished = day
    }
}
