package so.dou.bilingual.core

// Mirrors App/EmojiDeck.swift.

/**
 * Learnmoji's memory: which emoji the user can name, and when to ask for each again. Every
 * right answer in a row moves an emoji further off; a miss brings it back tomorrow.
 */
data class EmojiDeck(
    /** By `EmojiCatalog.plain`. */
    val cards: Map<String, Card> = emptyMap(),
    /** The day `newCount` is about. */
    val newDay: Int = -1,
    val newCount: Int = 0,
    val streak: Int = 0,
    val lastFinished: Int = -2,
) {
    /** `step`: right answers in a row, as an index into `WAITS`; 0 after a miss. `due`: the `EmojiGame.day` to ask again. */
    data class Card(val step: Int, val due: Int)

    /** How many emoji the user got right the last time they were asked. */
    val known: Int get() = cards.values.count { it.step > 0 }

    /** Days in a row, 0 once a day was missed. */
    fun streak(day: Int): Int = if (lastFinished >= day - 1) streak else 0

    /**
     * What to ask on `day`: the emoji that are due, longest overdue first, then a few new
     * ones in the order of `all`. `more` new ones are for someone who wants to go on.
     */
    fun queue(day: Int, all: List<String>, more: Boolean = false): List<String> {
        val due = all.mapNotNull { symbol -> cards[EmojiCatalog.plain(symbol)]?.let { symbol to it.due } }
            .filter { it.second <= day }.sortedBy { it.second }.take(REVIEWS_PER_SESSION).map { it.first }
        val room = if (more) NEW_PER_DAY else maxOf(0, NEW_PER_DAY - (if (newDay == day) newCount else 0))
        return due + all.asSequence().filter { EmojiCatalog.plain(it) !in cards }.take(room)
    }

    fun answer(symbol: String, right: Boolean, day: Int): EmojiDeck {
        val key = EmojiCatalog.plain(symbol)
        val old = cards[key]
        // Asked again in the same session after a miss: practice, it stays due tomorrow.
        if (old != null && old.due > day) return this
        val step = if (!right) 0 else if (old == null) KNOWN_STEP else minOf(old.step + 1, WAITS.lastIndex)
        val next = copy(cards = cards + (key to Card(step, day + WAITS[step])))
        return if (old != null) next else next.copy(newDay = day, newCount = if (newDay == day) newCount + 1 else 1)
    }

    /** Everything of `day` was answered. */
    fun finish(day: Int): EmojiDeck =
        if (lastFinished == day) this else copy(streak = streak(day) + 1, lastFinished = day)

    companion object {
        /** Days until an emoji comes back, by step. */
        val WAITS = listOf(1, 1, 2, 4, 8, 16, 32, 64)
        /** Known the first time it was asked: no need to see it again tomorrow. */
        const val KNOWN_STEP = 3
        const val NEW_PER_DAY = 5
        const val REVIEWS_PER_SESSION = 10
    }
}
