package so.dou.bilingual

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.mutableIntStateOf
import org.json.JSONArray
import org.json.JSONObject
import so.dou.bilingual.core.BarPlacement
import so.dou.bilingual.core.EmojiDeck
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.LanguageMode
import so.dou.bilingual.core.Lexicon
import so.dou.bilingual.core.LexiconEntry
import so.dou.bilingual.speech.SpeechModel

/**
 * What the app sets and the keyboard reads. On Android both are one app in one process, so
 * these are plain preferences; the keys are the ones the iOS app uses.
 */
object Settings {
    private lateinit var prefs: SharedPreferences

    fun init(context: Context) {
        prefs = context.applicationContext.getSharedPreferences("settings", Context.MODE_PRIVATE)
    }

    var completedOnboarding: Boolean
        get() = prefs.getBoolean("completedOnboarding", false)
        set(value) = prefs.edit().putBoolean("completedOnboarding", value).apply()

    var languages: List<Language>
        get() {
            val locales = android.os.LocaleList.getDefault()
            val tags = List(locales.size()) { locales[it].toLanguageTag() }
            return Language.pair(strings("keyboardLanguages"), Language.preferredPair(tags))
        }
        set(value) = setStrings("keyboardLanguages", value.map { it.rawValue })

    var languageMode: LanguageMode
        get() = LanguageMode.of(prefs.getString("languageMode", "") ?: "", languages)
        set(value) = prefs.edit().putString("languageMode", value.rawValue).apply()

    var speechModel: SpeechModel
        get() = SpeechModel.entries.firstOrNull { it.rawValue == prefs.getString("selectedEngine", "") } ?: SpeechModel.NANO
        set(value) = prefs.edit().putString("selectedEngine", value.rawValue).apply()

    var keyClicks by Flag("keyboardClicks")
    var autoCapitalize by Flag("keyboardAutoCapitalize")
    var periodShortcut by Flag("keyboardPeriodShortcut")
    var liveText by Flag("liveText")
    var cleanTranscript by Flag("cleanTranscript")
    var finalFullStop by Flag("finalFullStop")

    var lexiconEntries: List<LexiconEntry>
        get() =
            runCatching {
                    val array = JSONArray(prefs.getString("lexiconEntries", "[]"))
                    (0 until array.length()).map { entry(array.getJSONObject(it)) }
                }
                .getOrDefault(emptyList())
        set(value) = prefs.edit().putString("lexiconEntries", JSONArray(value.map(::json)).toString()).apply()

    /** Lines of the app that are switched off. */
    var lexiconDisabled: Set<String>
        get() = strings("lexiconDisabled").toSet()
        set(value) = setStrings("lexiconDisabled", value.sorted())

    /** Lines of the app the user deleted. */
    var lexiconRemoved: Set<String>
        get() = strings("lexiconRemoved").toSet()
        set(value) = setStrings("lexiconRemoved", value.sorted())

    /** Lines of the app the user rewrote, by the line's id. */
    var lexiconChanged: Map<String, LexiconEntry>
        get() =
            runCatching {
                    val all = JSONObject(prefs.getString("lexiconChanged", "{}") ?: "{}")
                    all.keys().asSequence().associateWith { entry(all.getJSONObject(it)) }
                }
                .getOrDefault(emptyMap())
        set(value) {
            val all = JSONObject()
            for ((id, entry) in value) all.put(id, json(entry))
            prefs.edit().putString("lexiconChanged", all.toString()).apply()
        }

    /** The round buttons beside the dictation bar, in order. */
    var barButtons: List<BarPlacement>
        get() = BarPlacement.list(if (prefs.contains("keyboardBarButtons")) strings("keyboardBarButtons") else null)
        set(value) = setStrings("keyboardBarButtons", value.map { it.stored })

    /** Before there was a strength, haptics were on or off (`keyboardHaptics`). */
    var hapticStrength: HapticStrength
        get() =
            HapticStrength.entries.firstOrNull { it.name.lowercase() == prefs.getString("keyboardHapticStrength", "") }
                ?: if (prefs.getBoolean("keyboardHaptics", true)) HapticStrength.MEDIUM else HapticStrength.OFF
        set(value) = prefs.edit().putString("keyboardHapticStrength", value.name.lowercase()).apply()

    /** What the keyboard's Saved phrases button offers, in the user's order. */
    var phrases: List<String>
        get() = strings("phrases")
        set(value) = setStrings("phrases", value.filter { it.isNotBlank() })

    /** Goes up when the keyboard adds a line, so an open screen does not write its old copy over it. */
    val keyboardWords = mutableIntStateOf(0)

    /** What Learnmoji remembers. */
    var emojiDeck: EmojiDeck
        get() =
            runCatching {
                    val json = JSONObject(prefs.getString("emojiDeck", "{}") ?: "{}")
                    val cards = json.optJSONObject("cards") ?: JSONObject()
                    EmojiDeck(
                        cards.keys().asSequence().associateWith {
                            val card = cards.getJSONObject(it)
                            EmojiDeck.Card(card.getInt("step"), card.getInt("due"))
                        },
                        json.optInt("newDay", -1), json.optInt("newCount"), json.optInt("streak"), json.optInt("lastFinished", -2),
                    )
                }
                .getOrDefault(EmojiDeck())
        set(value) {
            val cards = JSONObject()
            for ((symbol, card) in value.cards) cards.put(symbol, JSONObject().put("step", card.step).put("due", card.due))
            val json =
                JSONObject().put("cards", cards).put("newDay", value.newDay).put("newCount", value.newCount)
                    .put("streak", value.streak).put("lastFinished", value.lastFinished)
            prefs.edit().putString("emojiDeck", json.toString()).apply()
        }

    /** The next sequence to read aloud. */
    var emojiRiddle: Int
        get() = prefs.getInt("emojiRiddle", 0)
        set(value) = prefs.edit().putInt("emojiRiddle", value).apply()

    val lexicon: Lexicon
        get() = Lexicon(languages, lexiconEntries, lexiconDisabled + lexiconRemoved, lexiconChanged)

    private fun entry(json: JSONObject) = LexiconEntry(json.getString("spoken"), json.getString("written"), json.getString("id"))

    private fun json(entry: LexiconEntry) =
        JSONObject().put("id", entry.id).put("spoken", entry.spoken).put("written", entry.written)

    private fun strings(key: String): List<String> =
        runCatching {
                val array = JSONArray(prefs.getString(key, "[]"))
                (0 until array.length()).map { array.getString(it) }
            }
            .getOrDefault(emptyList())

    private fun setStrings(key: String, value: List<String>) =
        prefs.edit().putString(key, JSONArray(value).toString()).apply()

    /** On unless turned off. */
    private class Flag(private val key: String) {
        operator fun getValue(thisRef: Any?, property: Any?): Boolean = prefs.getBoolean(key, true)

        operator fun setValue(thisRef: Any?, property: Any?, value: Boolean) = prefs.edit().putBoolean(key, value).apply()
    }
}
