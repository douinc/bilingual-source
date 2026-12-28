package so.dou.bilingual.speech

import so.dou.bilingual.uiText
import so.dou.bilingual.R
import android.os.Handler
import android.os.Looper
import kotlin.concurrent.thread

/** The one download of the speech model, which goes on while the app's screens come and go. */
object ModelDownload {
    sealed class State {
        data object Idle : State()
        data class Running(val done: Long, val total: Long) : State()
        data class Failed(val message: String) : State()
    }

    var state: State = State.Idle
        private set
    var onChange: (() -> Unit)? = null

    private val main = Handler(Looper.getMainLooper())
    @Volatile private var cancelled = false

    fun start() {
        if (state is State.Running) return
        cancelled = false
        set(State.Running(0, ModelStore.TOTAL_BYTES))
        val store = Dictation.store
        thread(name = "model-download") {
            var last = 0L
            val result = runCatching {
                store.download(
                    progress = { done, total ->
                        // A few times a second is enough for a progress bar.
                        val now = System.currentTimeMillis()
                        if (now - last > 200) {
                            last = now
                            main.post { if (state is State.Running) set(State.Running(done, total)) }
                        }
                    },
                    isCancelled = { cancelled },
                )
            }
            main.post {
                val error = result.exceptionOrNull()
                set(if (error == null || cancelled) State.Idle else State.Failed(error.message ?: uiText(R.string.ui_the_download_failed)))
                if (store.isDownloaded) Dictation.preload()
            }
        }
    }

    /** Stops; what is there stays, and the next start goes on from it. */
    fun cancel() {
        cancelled = true
    }

    private fun set(new: State) {
        state = new
        onChange?.invoke()
    }
}
