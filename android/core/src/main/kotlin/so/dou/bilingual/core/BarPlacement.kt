package so.dou.bilingual.core

/** What a round button beside the dictation bar does. */
enum class BarButton { DICTIONARY, PHRASES, PASTE }

/** Where a round button is: on one side of the bar, or not shown. */
enum class BarSide { LEFT, RIGHT, OFF }

/**
 * One round button and its place. In a list of them, the buttons of a side stand from left to
 * right in the list's order.
 */
data class BarPlacement(val button: BarButton, val side: BarSide) {
    val stored get() = "${button.name.lowercase()}:${side.name.lowercase()}"

    companion object {
        val standard =
            listOf(
                BarPlacement(BarButton.DICTIONARY, BarSide.LEFT), BarPlacement(BarButton.PHRASES, BarSide.OFF),
                BarPlacement(BarButton.PASTE, BarSide.RIGHT),
            )

        /** Every button once: as stored, then the ones it does not name, not shown. */
        fun list(stored: List<String>?): List<BarPlacement> {
            if (stored == null) return standard
            val named =
                stored.mapNotNull { item ->
                    val parts = item.split(":")
                    val button = BarButton.entries.firstOrNull { it.name.lowercase() == parts[0] }
                    val side = BarSide.entries.firstOrNull { it.name.lowercase() == parts.getOrNull(1) }
                    if (button == null || side == null) null else BarPlacement(button, side)
                }.distinctBy { it.button }
            return named + BarButton.entries.filter { button -> named.none { it.button == button } }.map { BarPlacement(it, BarSide.OFF) }
        }
    }
}

fun List<BarPlacement>.on(side: BarSide): List<BarButton> = filter { it.side == side }.map { it.button }
