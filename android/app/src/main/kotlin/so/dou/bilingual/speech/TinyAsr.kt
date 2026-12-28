package so.dou.bilingual.speech

import android.content.Context
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.zip.GZIPInputStream
import org.json.JSONArray
import so.dou.bilingual.R
import so.dou.bilingual.Settings
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.LanguageMode
import so.dou.bilingual.uiText

/** The library of Vendor/tinyasr, through cpp/tinyasr_jni.c. Not thread-safe per handle. */
internal object TinyAsr {
    init {
        System.loadLibrary("tinyasr_jni")
    }

    external fun load(model: String, vad: String, threads: Int): Long

    external fun free(models: Long)

    /** Pieces of the recording, each a JSON array of words in UTF-8. `hints` is UTF-8 that ends in a zero. */
    external fun recognize(models: Long, language: String, hints: ByteArray, samples: FloatArray): Array<ByteArray>

    external fun loadDetector(model: ByteArray, vad: ByteArray, threads: Int): Long

    external fun freeDetector(detector: Long)

    /** Which of the comma-separated languages is spoken; null when no speech is heard. */
    external fun detect(detector: Long, languages: String, samples: FloatArray): String?
}

/**
 * TinyASR's files: a model for each of the user's languages (some share one), one that tells
 * speech from silence and one that tells languages apart. Another pair may need another download.
 *
 * They come from a storage bucket, which has no revisions, so each file is checked against its
 * hash: what the app runs cannot change under it.
 */
class TinyStore(context: Context) : ModelFiles {
    class Part(val name: String, val bytes: Long, val sha256: String)

    val directory = File(context.noBackupFilesDir, "models/tinyasr")

    fun file(part: Part) = File(directory, part.name)

    private val needed get() = needed(Settings.languages)

    /** A file gets its name only after it was checked, so one that is there is whole. */
    override val isDownloaded: Boolean get() = needed.all { file(it).exists() }

    override val totalBytes: Long get() = needed.sumOf { it.bytes }

    override fun delete() {
        directory.deleteRecursively()
    }

    override fun download(progress: (done: Long, total: Long) -> Unit, isCancelled: () -> Boolean) {
        directory.mkdirs()
        val parts = needed
        val total = parts.sumOf { it.bytes }
        var done = parts.filter { file(it).exists() }.sumOf { it.bytes }
        progress(done, total)
        for (part in parts) {
            if (file(part).exists()) continue
            val packed = File(directory, "${part.name}.gz.part")
            val unpacked = File(directory, "${part.name}.part")
            try {
                val hash = MessageDigest.getInstance("SHA-256")
                val connection = URL("$BASE/${part.name}.gz").openConnection() as HttpURLConnection
                connection.connectTimeout = 20_000
                connection.readTimeout = 30_000
                try {
                    val code = connection.responseCode
                    if (code != 200) error(uiText(R.string.ui_the_download_failed) + " $code · ${part.name}")
                    packed.outputStream().use { out ->
                        connection.inputStream.use { input ->
                            val buffer = ByteArray(1 shl 16)
                            while (true) {
                                if (isCancelled()) return
                                val read = input.read(buffer)
                                if (read < 0) break
                                out.write(buffer, 0, read)
                                hash.update(buffer, 0, read)
                                done += read
                                progress(done, total)
                            }
                        }
                    }
                } finally {
                    connection.disconnect()
                }
                if (hash.digest().joinToString("") { "%02x".format(it) } != part.sha256) {
                    error(uiText(R.string.ui_download_verification_failed) + " ${part.name}")
                }
                GZIPInputStream(packed.inputStream()).use { input -> unpacked.outputStream().use { input.copyTo(it) } }
                check(unpacked.renameTo(file(part))) { uiText(R.string.ui_the_download_failed) + " ${part.name}" }
            } finally {
                packed.delete()
                unpacked.delete()
            }
        }
    }

    companion object {
        /** Do not replace these files in the bucket: apps already installed would refuse the new ones. */
        private const val BASE = "https://huggingface.co/buckets/douinc/TinyASR-bucket/resolve/models"

        val VAD = Part("silero_vad.onnx", 1_936_861, "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13")
        val DETECTOR = Part("tinylid.bin", 3_877_996, "40237963d6012b31ac8a62a3efe887f0a1a1a07ed6dd99bf0b3e48b739029876")
        private val ROMANCE = Part("en-es-it-pt.tzf", 32_201_841, "7f2dcfcf16abd076769291aff538afa48ae08697c1ec69b90c7b9896f28b2e20")
        private val FRENCH_GERMAN = Part("fr-de.tzf", 32_274_593, "bad824503ae2250abab9004e36e863746e540209e01200a2294314e185a6b226")
        private val KOREAN = Part("ko.tzf", 37_771_646, "90628502ceb88b0d06f7d47a0d01f2a2c5be7ff5df940050c8a58837396a24f0")
        private val NORDIC = Part("nl-sv-no-da-is-af.tzf", 38_278_216, "f3953e13b986071c11fc333ae6d9ca973fc0a67e9364fb5203e4ac7082e8d234")
        private val ARABIC = Part("ar.tzf", 31_288_180, "ab77dcb6a17fd2b4b0d0ecf1534f6b1147ab28dbabcd6e5a4c4340bdd5eeb4e3")
        private val GREEK = Part("el.tzf", 35_845_004, "d3f8672c1908d2bcc34c92ee33b32ea89deea0c0e94559b923d5b4a7f3cc2361")
        private val SLAVIC = Part("pl-cs-sk.tzf", 31_813_763, "66ecf9a7b787e9dc77e8b1eb56357e38f309101ea8c531825b34961f8da891fd")
        private val VIETNAMESE = Part("vi.tzf", 36_794_068, "57435cb0ccc03aabd571b15fe550dcb5474f7abc75d4e7f541aaa7d5cf6d25fe")
        private val JAPANESE = Part("ja.tzf", 38_764_152, "a45ae9ceefd835f445129186d305162ee40a2c7603b2c8bd762e4a51cbb303d7")
        private val CHINESE = Part("zh.tzf", 37_248_428, "533cd1ccf30fc6f4e0308dfa81f80f0323bacc51a927c1850a24e7a8e176bb59")

        fun model(language: Language): Part =
            when (language) {
                Language.KOREAN -> KOREAN
                Language.ENGLISH, Language.SPANISH, Language.ITALIAN, Language.PORTUGUESE -> ROMANCE
                Language.FRENCH, Language.GERMAN -> FRENCH_GERMAN
                Language.DUTCH -> NORDIC
                Language.ARABIC -> ARABIC
                Language.GREEK -> GREEK
                Language.POLISH -> SLAVIC
                Language.VIETNAMESE -> VIETNAMESE
                Language.JAPANESE -> JAPANESE
                Language.CHINESE -> CHINESE
            }

        /** As the models name it. */
        fun code(language: Language) = if (language == Language.CHINESE) "zh-Hans" else language.code

        fun needed(pair: List<Language>): List<Part> = pair.map(::model).distinct() + VAD + DETECTOR
    }
}

/**
 * TinyASR: a tenth of Nano's size, but its library hears one language per pass. For a language
 * with its own script and English ([TinyMix.applies]), the language's own model goes first: it also
 * writes the English in between, but misspells it. Where that happened the English model hears the
 * recording too, and its words replace those. On 506 recordings of HiKE (real Korean and English
 * mixed, 2026-12-28) this made 24% errors, against 31% for the model of whichever language was
 * detected. Any other pair gets the model of the detected language, and words in the other may be
 * lost.
 */
class TinyEngine(private val store: TinyStore) : SpeechEngine {
    /** By file name. Read on the main thread, changed on the speech thread. */
    private val models = ConcurrentHashMap<String, Long>()
    @Volatile private var detector = 0L

    override val isLoaded: Boolean get() = isLoaded(Settings.languages)

    private fun isLoaded(pair: List<Language>) = detector != 0L && pair.all { models.containsKey(TinyStore.model(it).name) }

    @Synchronized
    override fun load() = load(Settings.languages)

    private fun load(pair: List<Language>) {
        if (isLoaded(pair)) return
        val wanted = pair.map(TinyStore::model).distinct()
        check((wanted + TinyStore.VAD + TinyStore.DETECTOR).all { store.file(it).exists() }) {
            uiText(R.string.ui_the_speech_model_is_not_on_this)
        }
        // The languages may have changed: let go of what the new pair does not use.
        for (name in models.keys - wanted.map { it.name }.toSet()) models.remove(name)?.let(TinyAsr::free)
        val vad = store.file(TinyStore.VAD)
        for (part in wanted) {
            if (!models.containsKey(part.name)) models[part.name] = TinyAsr.load(store.file(part).path, vad.path, THREADS)
        }
        if (detector == 0L) {
            detector = TinyAsr.loadDetector(store.file(TinyStore.DETECTOR).readBytes(), vad.readBytes(), THREADS)
        }
    }

    @Synchronized
    override fun unload() {
        for (name in models.keys.toList()) models.remove(name)?.let(TinyAsr::free)
        val old = detector
        detector = 0L
        if (old != 0L) TinyAsr.freeDetector(old)
    }

    /** It has no "clean" mode: fillers stay in. */
    @Synchronized
    override fun transcribe(samples: FloatArray, language: LanguageMode, pair: List<Language>, clean: Boolean): String {
        load(pair)
        if (language is LanguageMode.Only) return TinyMix.text(run(samples, language.language))
        if (TinyMix.applies(pair)) {
            val own = run(samples, TinyMix.first(pair))
            return TinyMix.text(if (TinyMix.needsEnglish(own)) TinyMix.merge(own, run(samples, Language.ENGLISH)) else own)
        }
        val heard = TinyAsr.detect(detector, pair.joinToString(",", transform = TinyStore::code), samples) ?: return ""
        val order = pair.sortedByDescending { TinyStore.code(it) == heard }
        return order.firstNotNullOfOrNull { TinyMix.text(run(samples, it)).ifEmpty { null } } ?: ""
    }

    private fun run(samples: FloatArray, language: Language): List<TinyWord> {
        val handle = models[TinyStore.model(language).name] ?: error(uiText(R.string.ui_the_speech_model_is_not_loaded))
        val hints = (TinyMix.hints(Settings.lexiconEntries.map { it.written }) + "\u0000").toByteArray()
        return TinyMix.words(TinyAsr.recognize(handle, TinyStore.code(language), hints, samples).map { String(it, Charsets.UTF_8) })
    }

    companion object {
        /** More threads than a phone has fast cores make it slower: each step waits for the slowest. */
        private const val THREADS = 2
    }
}

/** A word and when it was said, in seconds. One marked "join" follows without a space. */
internal data class TinyWord(val text: String, val start: Double, val end: Double, val join: Boolean = false)

/**
 * Puts the English model's words where the other language's model wrote English. `TinyMix` in the
 * iOS app does the same.
 */
internal object TinyMix {
    private val ownScript = setOf(Language.KOREAN, Language.JAPANESE, Language.CHINESE, Language.ARABIC, Language.GREEK)

    fun applies(pair: List<Language>) = Language.ENGLISH in pair && pair.any { it in ownScript }

    /** The language whose model hears a recording first. */
    fun first(pair: List<Language>) = pair.firstOrNull { it in ownScript } ?: pair[0]

    /** One English word alone is left as it is: replacing those made no fewer errors. */
    fun needsEnglish(own: List<TinyWord>) = own.none { hasOwn(it.text) } || runs(own).any { it.count() > 1 }

    fun merge(own: List<TinyWord>, english: List<TinyWord>): List<TinyWord> {
        // Nothing in the language's own script: the recording is in English.
        if (own.none { hasOwn(it.text) }) return english.ifEmpty { own }
        val out = mutableListOf<TinyWord>()
        var next = 0
        for (run in runs(own)) {
            val size = run.count()
            if (size < 2) continue
            val span = own[run.first].start..own[run.last].end
            val heard = english.filter { (it.start + it.end) / 2 in span }.toMutableList()
            // Far more or fewer words: the English model heard something else there.
            if (heard.size * 2 < size || heard.size > size * 2) continue
            heard[0] = heard[0].copy(join = own[run.first].join)
            // A particle stays on the word it belongs to: "control에".
            val last = own[run.last].text
            val particle = last.indexOfFirst(::isOwn)
            if (particle >= 0) {
                val word = heard.last()
                heard[heard.lastIndex] = word.copy(text = word.text.trimEnd { !it.isLetterOrDigit() } + last.substring(particle))
            }
            out += own.subList(next, run.first)
            out += heard
            next = run.last + 1
        }
        return out + own.subList(next, own.size)
    }

    /**
     * What the user's dictionary writes, for the models to listen for. On 200 recordings of HiKE,
     * with most of the English words in the dictionary, it took the errors from 25% to 20%; words
     * that were not said did no harm. The library uses 32, so the newest go first. Symbols and
     * whole sentences are not words to listen for.
     */
    fun hints(written: List<String>): String =
        written.asReversed()
            .map { entry -> entry.split(Regex("\\s+")).filter { it.isNotEmpty() } }
            .filter { it.size <= 3 }
            .flatten()
            .filter { word -> word.count(Char::isLetter) >= 3 }
            .distinct()
            .take(32)
            .joinToString(" ")

    fun words(pieces: List<String>): List<TinyWord> =
        pieces.map(::JSONArray).flatMap { words ->
            List(words.length()) {
                val word = words.getJSONObject(it)
                TinyWord(word.getString("text"), word.getDouble("start"), word.getDouble("end"), word.optBoolean("join"))
            }
        }

    fun text(words: List<TinyWord>): String {
        val out = StringBuilder()
        for (word in words) {
            if (out.isNotEmpty() && !word.join) out.append(' ')
            out.append(word.text)
        }
        return out.toString().trim()
    }

    /** Neighbouring words with Latin letters. One that ends in the other script ends its run. */
    private fun runs(words: List<TinyWord>): List<IntRange> {
        val found = mutableListOf<IntRange>()
        var at = 0
        while (at < words.size) {
            val start = at
            while (at < words.size && words[at].text.any { it in 'a'..'z' || it in 'A'..'Z' }) {
                at++
                if (hasOwn(words[at - 1].text)) break
            }
            if (at > start) found += start until at else at++
        }
        return found
    }

    private fun isOwn(letter: Char) = letter.isLetter() && letter.code > 0x24F

    private fun hasOwn(text: String) = text.any(::isOwn)
}
