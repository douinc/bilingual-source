package so.dou.bilingual.speech

import so.dou.bilingual.uiText
import so.dou.bilingual.R
import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.util.concurrent.Executors
import so.dou.bilingual.Settings
import so.dou.bilingual.core.Audio
import so.dou.bilingual.core.TextCleanup

/**
 * One dictation at a time, for the keyboard and for the app: the microphone, then the model.
 *
 * An Android keyboard may record and has the app's memory, so there is no session in the
 * app to hand the work to as on iOS: the keyboard and the app are one process and share this
 * object, and the model is loaded once for both.
 *
 * Everything here is called on the main thread, and calls back on it.
 */
object Dictation {
    enum class State { IDLE, RECORDING, TRANSCRIBING }

    sealed class Outcome {
        data class Text(val text: String) : Outcome()
        data object Nothing : Outcome()
        data class Failed(val message: String) : Outcome()
    }

    /** Why a dictation cannot start; the app is where each is put right. */
    enum class Blocker(private val label: Int, private val reason: Int) {
        MICROPHONE(R.string.ui_tap_to_allow_the_microphone, R.string.ui_the_microphone_is_not_allowed_yet),
        MODEL(R.string.ui_tap_to_download_the_speech_model, R.string.ui_the_speech_model_is_not_on_this);
        val message get() = uiText(label)
        val failure get() = uiText(reason)
    }

    private lateinit var context: Context
    private lateinit var nano: Pair<ModelStore, SpeechEngine>
    private lateinit var tiny: Pair<TinyStore, SpeechEngine>

    private fun parts(model: SpeechModel): Pair<ModelFiles, SpeechEngine> = if (model == SpeechModel.TINY) tiny else nano

    fun store(model: SpeechModel): ModelFiles = parts(model).first

    /** Of the model in use. */
    val store: ModelFiles get() = store(Settings.speechModel)
    val engine: SpeechEngine get() = parts(Settings.speechModel).second

    private val main = Handler(Looper.getMainLooper())

    /** One thread for every pass of the model, so two never run at once. */
    private val worker = Executors.newSingleThreadExecutor { Thread(it, "speech") }
    private val recorder = Recorder()

    var state = State.IDLE
        private set

    /** What was heard so far, while recording. */
    var partial = ""
        private set
    private var startedAt = 0L

    /** How long the last finished recording was. */
    var lastSeconds = 0.0
        private set

    /** Counts dictations, so a result that comes after a cancel is dropped. */
    private var generation = 0
    private var livePassRunning = false
    private var liveAudioAt = 0.0

    /** Whoever shows dictations: the keyboard while it is up, the app while it is open. */
    interface Listener {
        /** Something to show changed. */
        fun dictationChanged()

        /** The dictation this listener started is over. */
        fun dictationFinished(outcome: Outcome)
    }

    private val listeners = LinkedHashSet<Listener>()

    /** Who started the running dictation, and gets its text. */
    private var owner: Listener? = null

    fun add(listener: Listener) {
        listeners += listener
    }

    /** A listener that goes away takes its running dictation with it: no microphone left open. */
    fun remove(listener: Listener) {
        listeners -= listener
        if (owner === listener) cancel()
    }

    private fun changed() = listeners.toList().forEach { it.dictationChanged() }

    fun init(context: Context) {
        this.context = context.applicationContext
        nano = ModelStore(this.context).let { it to CohereEngine(it) }
        tiny = TinyStore(this.context).let { it to TinyEngine(it) }
    }

    val level: Float get() = recorder.level
    val elapsedSeconds: Int get() = if (state == State.RECORDING) ((System.currentTimeMillis() - startedAt) / 1000).toInt() else 0

    val blocker: Blocker?
        get() =
            when {
                context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED ->
                    Blocker.MICROPHONE
                !store.isDownloaded -> Blocker.MODEL
                else -> null
            }

    /** Changes the model, between dictations. One is in memory at a time: the other gives its back. */
    fun use(model: SpeechModel) {
        if (state != State.IDLE || model == Settings.speechModel) return
        val old = engine
        Settings.speechModel = model
        worker.execute { old.unload() }
        preload()
        changed()
    }

    fun delete(model: SpeechModel) {
        if (state != State.IDLE) return
        val (files, engine) = parts(model)
        worker.execute {
            engine.unload()
            files.delete()
            main.post { changed() }
        }
    }

    /** Has the model in memory before the first dictation. */
    fun preload() {
        val engine = engine
        if (blocker != null || engine.isLoaded) return
        worker.execute {
            runCatching { engine.load() }.onFailure { Log.w(TAG, "loading the model failed", it) }
        }
    }

    /** Lets the model go, when nothing has dictated for a while: it is the app's largest piece of memory. */
    fun unloadIfIdle() {
        if (state != State.IDLE) return
        val engine = engine
        worker.execute { if (state == State.IDLE) engine.unload() }
    }

    fun start(by: Listener) {
        if (state != State.IDLE) return
        owner = by
        blocker?.let {
            finish(Outcome.Failed(it.failure))
            return
        }
        try {
            recorder.start()
        } catch (error: Exception) {
            Log.w(TAG, "the microphone failed", error)
            finish(Outcome.Failed(uiText(R.string.ui_the_microphone_did_not_start_another_app)))
            return
        }
        generation += 1
        partial = ""
        liveAudioAt = 0.0
        startedAt = System.currentTimeMillis()
        state = State.RECORDING
        preload()
        changed()
    }

    /**
     * Called several times a second by whoever shows the dictation: starts a pass over what
     * was said so far when the last one is done and there is a second of new speech. The
     * text is only shown; what is inserted comes from the whole recording.
     */
    fun tick() {
        if (state != State.RECORDING) return
        if (recorder.seconds > MAX_SECONDS) {
            finish()
            return
        }
        val engine = engine
        if (!Settings.liveText || livePassRunning || !engine.isLoaded) return
        val seconds = recorder.seconds
        if (seconds - liveAudioAt < 1.0 || seconds > LIVE_SECONDS) return
        liveAudioAt = seconds
        livePassRunning = true
        val current = generation
        val audio = recorder.snapshot()
        val language = Settings.languageMode
        val pair = Settings.languages
        val clean = Settings.cleanTranscript
        val fullStop = Settings.finalFullStop
        val lexicon = Settings.lexicon
        worker.execute {
            val text =
                runCatching { lexicon.apply(TextCleanup.finish(engine.transcribe(audio, language, pair, clean), fullStop)) }
                    .getOrDefault("")
            main.post {
                livePassRunning = false
                if (current == generation && state == State.RECORDING && text.isNotEmpty()) {
                    partial = text
                    changed()
                }
            }
        }
    }

    /** Stops recording and transcribes. */
    fun finish() {
        if (state != State.RECORDING) return
        lastSeconds = recorder.seconds
        val audio = recorder.stop()
        partial = ""
        if (audio.size < Audio.SAMPLE_RATE / 5) {
            state = State.IDLE
            finish(Outcome.Nothing)
            return
        }
        state = State.TRANSCRIBING
        changed()
        val engine = engine
        val current = generation
        val language = Settings.languageMode
        val pair = Settings.languages
        val clean = Settings.cleanTranscript
        val fullStop = Settings.finalFullStop
        val lexicon = Settings.lexicon
        worker.execute {
            val outcome =
                try {
                    val text = lexicon.apply(TextCleanup.finish(engine.transcribe(audio, language, pair, clean), fullStop))
                    if (text.isEmpty()) Outcome.Nothing else Outcome.Text(text)
                } catch (error: OutOfMemoryError) {
                    Outcome.Failed(uiText(R.string.ui_not_enough_memory_to_transcribe))
                } catch (error: Throwable) {
                    Log.w(TAG, "transcribing failed", error)
                    Outcome.Failed(uiText(R.string.ui_transcription_failed) + " ${error.javaClass.simpleName}")
                }
            main.post {
                if (current != generation) return@post
                state = State.IDLE
                finish(outcome)
            }
        }
    }

    /** Throws the dictation away. */
    fun cancel() {
        if (state == State.IDLE) return
        generation += 1
        recorder.stop()
        partial = ""
        state = State.IDLE
        owner = null
        changed()
    }

    private fun finish(outcome: Outcome) {
        val owner = owner
        this.owner = null
        owner?.dictationFinished(outcome)
        changed()
    }

    private const val TAG = "Dictation"

    /** A recording left running ends by itself. */
    private const val MAX_SECONDS = 300.0

    /** Past this a pass takes too long to be worth showing; the text just stops moving. */
    private const val LIVE_SECONDS = 28.0
}
