package so.dou.bilingual.speech

import so.dou.bilingual.uiText
import so.dou.bilingual.R
import com.k2fsa.sherpa.onnx.OfflineCohereTranscribeModelConfig
import com.k2fsa.sherpa.onnx.OfflineModelConfig
import com.k2fsa.sherpa.onnx.OfflineRecognizer
import com.k2fsa.sherpa.onnx.OfflineRecognizerConfig
import so.dou.bilingual.core.Audio
import so.dou.bilingual.core.AudioChunker
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.compactHint
import so.dou.bilingual.core.LanguageMode
import so.dou.bilingual.core.Scripts

/** The speech models the app can run. The stored names are the ones the iOS app uses. */
enum class SpeechModel(val rawValue: String, val title: String) {
    NANO("cohereNano", "Cohere Transcribe 2 Nano"),
    TINY("tinyASR", "TinyASR"),
}

/** Turns recorded speech into text, on the phone. */
interface SpeechEngine {
    val isLoaded: Boolean

    /** Loads the model from the files on the phone; it never downloads. */
    fun load()

    fun unload()

    /** `samples` are 16 kHz mono, in -1...1. Blocks until the text is there. */
    fun transcribe(samples: FloatArray, language: LanguageMode, pair: List<Language>, clean: Boolean): String
}

/**
 * Cohere Transcribe 2 Nano through sherpa-onnx (ONNX Runtime on the CPU). The iOS app runs
 * the same model through Core ML.
 *
 * One difference from iOS: this pipeline has no language detection, the model must be told a
 * language. On the app's mixed Korean and English test clips (run through this library on a
 * desktop, 2026-12-14) the English label wrote five of five as spoken but for one word
 * ("회의록" as "payroll"), while the Korean label wrote English words in Hangul on one clip
 * ("스프린트", "폴 리퀘스트") and dropped a short "nice" on another. So "mixed" is transcribed
 * with the English label for that pair. Other pairs use the first language. Retry with
 * the other hint if the transcript uses an unexpected script.
 */
class CohereEngine(private val store: ModelStore) : SpeechEngine {
    private var recognizer: OfflineRecognizer? = null

    override val isLoaded: Boolean get() = recognizer != null

    /** The language and the mode here are only defaults: each pass sets its own. */
    private fun config() =
        OfflineRecognizerConfig(
            modelConfig =
                OfflineModelConfig(
                    cohereTranscribe =
                        OfflineCohereTranscribeModelConfig(
                            encoder = store.file("encoder.onnx").path,
                            decoder = store.file("decoder.onnx").path,
                            language = "en",
                            usePunct = true,
                            useItn = true,
                        ),
                    tokens = store.file("tokens.txt").path,
                    numThreads = THREADS,
                    debug = false,
                )
        )

    @Synchronized
    override fun load() {
        if (recognizer != null) return
        check(store.isDownloaded) { uiText(R.string.ui_the_speech_model_is_not_on_this) }
        recognizer = OfflineRecognizer(null, config())
    }

    @Synchronized
    override fun unload() {
        recognizer?.release()
        recognizer = null
    }

    @Synchronized
    override fun transcribe(samples: FloatArray, language: LanguageMode, pair: List<Language>, clean: Boolean): String {
        load()
        var audio = samples
        // The model invents sentences on very short audio: give it at least a second.
        if (audio.size < Audio.SAMPLE_RATE) audio = audio.copyOf(Audio.SAMPLE_RATE)
        return when (language) {
            is LanguageMode.Only -> run(audio, language.language, clean)
            LanguageMode.Mixed -> {
                val label = pair.compactHint
                val text = run(audio, label, clean)
                if (Scripts.hasOtherScript(text, pair)) run(audio, pair.first { it != label }, clean) else text
            }
        }
    }

    private fun run(audio: FloatArray, language: Language, clean: Boolean): String {
        val recognizer = recognizer ?: error(uiText(R.string.ui_the_speech_model_is_not_loaded))
        // The model takes 35 s at a time. A longer dictation is cut at its pauses, so no
        // text has to be merged.
        val pieces = AudioChunker.split(audio, Audio.SAMPLE_RATE, maxSeconds = 28, searchSeconds = 10)
        return pieces.joinToString(if (language.usesHan) "" else " ") { piece ->
            val stream = recognizer.createStream()
            try {
                stream.setOption("language", language.code)
                // sherpa-onnx's name for the model's "clean" mode; off is verbatim.
                stream.setOption("use_itn", if (clean) "1" else "0")
                stream.acceptWaveform(piece, Audio.SAMPLE_RATE)
                recognizer.decode(stream)
                recognizer.getResult(stream).text.trim()
            } finally {
                stream.release()
            }
        }
    }

    companion object {
        /** The big cores of a phone; more threads fight the small ones for the same work. */
        private const val THREADS = 4
    }
}
