package so.dou.bilingual.ui

import so.dou.bilingual.uiText
import so.dou.bilingual.R
import android.Manifest
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings as SystemSettings
import android.view.inputmethod.InputMethodManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.FileProvider
import java.io.File
import so.dou.bilingual.speech.Dictation
import so.dou.bilingual.speech.ModelDownload

/**
 * The app: sets the keyboard up, holds its settings and the dictionary, and can dictate by
 * itself, which is where the keyboard's "Open app" button leads when dictating there fails.
 */
class MainActivity : ComponentActivity(), Dictation.Listener {
    /** Counts up when something outside Compose changed, so the screens read it again. */
    var revision by mutableIntStateOf(0)
        private set

    /** The last thing dictated in the app, or what went wrong. */
    var result by mutableStateOf("")
        private set
    var failure by mutableStateOf<String?>(null)
        private set

    /** A game on screen takes what is dictated, instead of the draft. */
    var game: ((String) -> Unit)? = null

    private val handler = Handler(Looper.getMainLooper())
    private val tick =
        object : Runnable {
            override fun run() {
                Dictation.tick()
                if (Dictation.state == Dictation.State.RECORDING) revision += 1
                handler.postDelayed(this, 100)
            }
        }
    private val askMicrophone = registerForActivityResult(ActivityResultContracts.RequestPermission()) { revision += 1 }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        result = savedInstanceState?.getString("draft").orEmpty()
        setContent { GardenApp(this, intent.action == OPEN_FROM_KEYBOARD) }
    }

    var keyboardRequest by mutableIntStateOf(0)
        private set

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == OPEN_FROM_KEYBOARD) keyboardRequest++
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString("draft", result)
    }

    fun editDraft(text: String) {
        result = text
    }

    companion object {
        const val OPEN_FROM_KEYBOARD = "so.dou.bilingual.OPEN_FROM_KEYBOARD"
    }

    override fun onResume() {
        super.onResume()
        Dictation.add(this)
        ModelDownload.onChange = { revision += 1 }
        Dictation.preload()
        handler.post(tick)
        revision += 1
    }

    override fun onPause() {
        super.onPause()
        handler.removeCallbacks(tick)
        ModelDownload.onChange = null
        // A dictation started here ends with the screen: no microphone behind the user's back.
        Dictation.remove(this)
    }

    /** Coming back from the system's settings or the keyboard picker. */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) revision += 1
    }

    override fun dictationChanged() {
        revision += 1
    }

    override fun dictationFinished(outcome: Dictation.Outcome) {
        when (outcome) {
            is Dictation.Outcome.Text -> {
                failure = null
                game?.let { return it(outcome.text) }
                result = if (result.isEmpty()) outcome.text else result + " " + outcome.text
                failure = null
            }
            Dictation.Outcome.Nothing -> failure = uiText(R.string.ui_no_speech_heard)
            is Dictation.Outcome.Failed -> failure = outcome.message
        }
    }

    fun toggleDictation() {
        when (Dictation.state) {
            Dictation.State.IDLE -> {
                failure = null
                Dictation.start(this)
            }
            Dictation.State.RECORDING -> Dictation.finish()
            Dictation.State.TRANSCRIBING -> {}
        }
    }

    fun clearResult() {
        result = ""
        failure = null
    }

    // Setting up

    val microphoneAllowed: Boolean
        get() = checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private val inputMethods get() = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager

    /** Switched on in the system's list of keyboards. */
    val keyboardEnabled: Boolean
        get() = inputMethods.enabledInputMethodList.any { it.packageName == packageName }

    /** The keyboard that is in use now. */
    val keyboardSelected: Boolean
        get() =
            SystemSettings.Secure.getString(contentResolver, SystemSettings.Secure.DEFAULT_INPUT_METHOD)
                ?.startsWith("$packageName/") == true

    fun requestMicrophone() = askMicrophone.launch(Manifest.permission.RECORD_AUDIO)

    fun openKeyboardSettings() = startActivity(Intent(SystemSettings.ACTION_INPUT_METHOD_SETTINGS))

    fun chooseKeyboard() = inputMethods.showInputMethodPicker()

    fun copy(text: String) {
        (getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("Bilingual", text))
    }

    /** Offers a game's result to the user's other apps: its GIF, or without one the words alone. */
    fun share(text: String, gif: File?) {
        val send = Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_TEXT, text)
        if (gif == null) {
            send.type = "text/plain"
        } else {
            val uri = FileProvider.getUriForFile(this, "$packageName.shared", gif)
            send.setType("image/gif").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            // The system's sheet shows the picture from here.
            send.clipData = ClipData.newRawUri(null, uri)
        }
        startActivity(Intent.createChooser(send, null))
    }

    fun pasted(): String =
        (getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).primaryClip?.takeIf { it.itemCount > 0 }
            ?.getItemAt(0)?.coerceToText(this)?.toString() ?: ""
}
