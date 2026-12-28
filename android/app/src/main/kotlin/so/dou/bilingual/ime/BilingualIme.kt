package so.dou.bilingual.ime

import so.dou.bilingual.uiText
import so.dou.bilingual.R
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.inputmethodservice.InputMethodService
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.text.InputType
import so.dou.bilingual.core.BarButton
import so.dou.bilingual.core.Correction
import so.dou.bilingual.core.saying
import so.dou.bilingual.Haptics
import so.dou.bilingual.Settings
import so.dou.bilingual.core.KeyAction
import so.dou.bilingual.core.KeyboardLayout
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.switchLabel
import so.dou.bilingual.speech.Dictation
import so.dou.bilingual.ui.MainActivity

/**
 * The keyboard. It types, and it dictates by itself: an Android keyboard may use the
 * microphone and has the app's memory, so the recording and the model run right here, in
 * the one process the keyboard and the app share. The app is only needed to set things up,
 * and it is where the bar sends the user when something fails.
 */
class BilingualIme : InputMethodService(), KeysListener, DictationBarListener, Dictation.Listener {
    private lateinit var typist: Typist
    private var view: KeyboardView? = null
    private val handler = Handler(Looper.getMainLooper())
    private var ticking = false

    private var notice: String? = null
    private var noticeUntil = 0L

    /** The notice tells of a failure: the bar offers the app beside it. */
    private var noticeOffersApp = false
    private var lastInserted: String? = null

    /** The misheard word being corrected in the bar, and what is typed for it. */
    private var correction: Correction? = null
    private var draft: Draft? = null

    private val prefs by lazy { getSharedPreferences("keyboard", Context.MODE_PRIVATE) }
    private val audio by lazy { getSystemService(Context.AUDIO_SERVICE) as AudioManager }

    private val tick =
        object : Runnable {
            override fun run() {
                if (!ticking) return
                Dictation.tick()
                if (notice != null && SystemClock.uptimeMillis() > noticeUntil) notice = null
                renderBar()
                handler.postDelayed(this, 80)
            }
        }
    private val unload = Runnable { Dictation.unloadIfIdle() }

    override fun onCreate() {
        super.onCreate()
        Settings.init(this)
        val languages = Settings.languages
        val last = Language.of(prefs.getString("lastLanguage", "") ?: "")
        val field =
            object : Typist.Field {
                override val connection get() = draft ?: currentInputConnection
                override val editor get() = draft?.editor ?: currentInputEditorInfo

                override fun sendKey(code: Int) {
                    draft?.sendKey(code) ?: sendDownUpKeyEvents(code)
                }
            }
        typist = Typist(field, last?.takeIf { it in languages } ?: languages[0])
        typist.languages = languages
    }

    override fun onCreateInputView(): View {
        // A new view for a new look: the system calls this again when dark mode changes.
        val view = KeyboardView(this)
        view.keys.listener = this
        view.bar.listener = this
        view.correction.cancel.setOnClickListener {
            haptic()
            endCorrection()
        }
        view.correction.save.setOnClickListener {
            haptic()
            saveCorrection()
        }
        view.phrases.onPick = ::insertPhrase
        view.placeButtons(Settings.barButtons)
        // A correction does not outlive the view it was typed in.
        draft = null
        correction = null
        this.view = view
        refreshKeys()
        renderBar()
        return view
    }

    /** A keyboard, not a text box that covers the app when the phone lies on its side. */
    override fun onEvaluateFullscreenMode() = false

    override fun onStartInputView(info: EditorInfo?, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        clipboard.removePrimaryClipChangedListener(clipChanged)
        clipboard.addPrimaryClipChangedListener(clipChanged)
        endCorrection()
        view?.showPhrases(null)
        // The app's settings, read each time the keyboard appears.
        val languages = Settings.languages
        typist.languages = languages
        typist.autoCapitalize = Settings.autoCapitalize
        typist.periodShortcut = Settings.periodShortcut
        view?.placeButtons(Settings.barButtons)
        if (typist.language !in languages) typist.setLanguage(languages[0])
        typist.fieldStarted()
        lastInserted = null
        refreshKeys()

        // The keyboard on screen is the one the shared dictation reports to.
        Dictation.add(this)
        handler.removeCallbacks(unload)
        Dictation.preload()
        ticking = true
        handler.removeCallbacks(tick)
        handler.post(tick)
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        super.onFinishInputView(finishingInput)
        endCorrection()
        clipboard.removePrimaryClipChangedListener(clipChanged)
        ticking = false
        handler.removeCallbacks(tick)
        // The microphone must not stay open behind a keyboard that is gone.
        Dictation.remove(this)
        handler.postDelayed(unload, UNLOAD_AFTER)
    }

    override fun onFinishInput() {
        super.onFinishInput()
        typist.finishComposing()
    }

    override fun onUpdateSelection(
        oldSelStart: Int, oldSelEnd: Int, newSelStart: Int, newSelEnd: Int, candidatesStart: Int, candidatesEnd: Int,
    ) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        // The report is about the field, not the draft.
        if (draft != null) return
        val shift = typist.shift
        typist.selectionChanged(newSelStart, newSelEnd, candidatesEnd)
        if (typist.shift != shift) refreshKeys()
    }

    private fun refreshKeys() {
        view?.keys?.setRows(
            KeyboardLayout.rows(
                language = typist.language,
                page = typist.page,
                shift = typist.shift,
                switchLabel = typist.languages.switchLabel,
                returnLabel = typist.returnLabel,
            )
        )
    }

    // The keys

    override fun keyDown(action: KeyAction) {
        if (Settings.keyClicks) {
            audio.playSoundEffect(
                when (action) {
                    KeyAction.Delete -> AudioManager.FX_KEYPRESS_DELETE
                    KeyAction.Space -> AudioManager.FX_KEYPRESS_SPACEBAR
                    KeyAction.Enter -> AudioManager.FX_KEYPRESS_RETURN
                    else -> AudioManager.FX_KEYPRESS_STANDARD
                }
            )
        }
        haptic()
    }

    override fun keyCommitted(action: KeyAction) {
        typist.handle(action)
        when (action) {
            KeyAction.Shift, is KeyAction.Page -> {}
            KeyAction.SwitchLanguage -> prefs.edit().putString("lastLanguage", typist.language.rawValue).apply()
            // The user typed: the last dictation is no longer what undo would take out.
            // In the bar's own draft, typing changes nothing in the field.
            else -> if (draft == null) lastInserted = null
        }
        refreshKeys()
    }

    override fun deleteRepeated(count: Int) {
        // Held long enough, delete takes whole words.
        if (count >= 24) typist.deleteWord() else typist.handle(KeyAction.Delete)
        if (draft == null) lastInserted = null
        refreshKeys()
    }

    override fun alternateChanged() = haptic()

    override fun trackpadBegan() {
        typist.beginTrackpad()
        haptic()
    }

    override fun trackpadMoved(steps: Int, rows: Int) = typist.moveCursor(steps, rows)

    override fun trackpadEnded() {
        typist.updateAutoShift()
        refreshKeys()
    }

    private fun haptic() {
        view?.let { Haptics.tap(it) }
    }

    // The bar

    override fun barHoldFinished() {
        Dictation.finish()
        haptic()
    }

    /** Also used by accessibility clicks, which have no press duration. */
    override fun barTapped() {
        when (Dictation.state) {
            Dictation.State.RECORDING -> Dictation.finish()
            Dictation.State.TRANSCRIBING -> return
            Dictation.State.IDLE ->
                if (Dictation.blocker != null) {
                    show(uiText(R.string.ui_opening_bilingual_to_set_up_dictation))
                    openApp()
                } else {
                    notice = null
                    Dictation.start(this)
                }
        }
        haptic()
        renderBar()
    }

    override fun barCancelTapped() {
        haptic()
        Dictation.cancel()
        renderBar()
    }

    /** Takes the last dictation out again. */
    override fun barUndoTapped() {
        val text = lastInserted ?: return
        haptic()
        if (!typist.removeDictation(text)) show(uiText(R.string.ui_the_text_changed_since_the_dictation))
        lastInserted = null
        refreshKeys()
        renderBar()
    }

    override fun barButtonTapped(button: BarButton) {
        haptic()
        when (button) {
            BarButton.PASTE -> paste()
            BarButton.DICTIONARY -> beginCorrection()
            BarButton.PHRASES -> view?.let { it.showPhrases(if (it.phrases.visibility == View.VISIBLE) null else Settings.phrases) }
        }
    }

    private fun insertPhrase(phrase: String) {
        view?.showPhrases(null)
        typist.finishComposing()
        currentInputConnection?.commitText(phrase, 1)
        lastInserted = null
        haptic()
        typist.updateAutoShift()
        refreshKeys()
    }

    /** A password is not shown in the bar, and is no word for the dictionary. */
    private val isPassword: Boolean
        get() {
            val type = currentInputEditorInfo?.inputType ?: 0
            val variation = type and InputType.TYPE_MASK_VARIATION
            return when (type and InputType.TYPE_MASK_CLASS) {
                InputType.TYPE_CLASS_TEXT ->
                    variation == InputType.TYPE_TEXT_VARIATION_PASSWORD || variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD ||
                        variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
                InputType.TYPE_CLASS_NUMBER -> variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD
                else -> false
            }
        }

    private fun beginCorrection() {
        val keyboard = view ?: return
        if (isPassword) return
        typist.finishComposing()
        val field = currentInputConnection
        val found = Correction.of(field?.getSelectedText(0)?.toString(), field?.getTextBeforeCursor(200, 0)?.toString())
        if (found == null) {
            show(uiText(R.string.ui_select_word))
            renderBar()
            return
        }
        keyboard.showPhrases(null)
        val new = Draft(keyboard, changed = { draft?.let { keyboard.correction.render(found.heard, it) } }, done = ::saveCorrection)
        correction = found
        draft = new
        keyboard.correction.render(found.heard, new)
        keyboard.showCorrection(true)
        typist.fieldStarted()
        refreshKeys()
    }

    private fun endCorrection() {
        if (draft == null) return
        typist.finishComposing()
        draft = null
        correction = null
        view?.showCorrection(false)
        typist.fieldStarted()
        refreshKeys()
    }

    /** Adds the line to the dictionary and corrects the word in the field. */
    private fun saveCorrection() {
        val found = correction ?: return
        val written = draft?.text?.trim().orEmpty()
        if (written.isEmpty()) return
        endCorrection()
        val entry = found.entry(written) ?: return
        Settings.lexiconEntries = Settings.lexiconEntries.saying(entry.spoken, entry.written)
        Settings.keyboardWords.intValue += 1
        currentInputConnection?.let { replace(it, found, written) }
        lastInserted = null
        show("${uiText(R.string.ui_added)}: ${entry.spoken} → ${entry.written}")
        typist.updateAutoShift()
        refreshKeys()
        renderBar()
    }

    private val clipboard get() = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    private val clipChanged = ClipboardManager.OnPrimaryClipChangedListener { renderBar() }

    /** Whether the clipboard holds text. Its description says so; the text itself is not read. */
    private val canPaste: Boolean
        get() = runCatching { clipboard.primaryClipDescription?.hasMimeType("text/*") == true }.getOrDefault(false)

    /** Writes the clipboard's text at the cursor. The clipboard is read here and nowhere else. */
    private fun paste() {
        val text = runCatching { clipboard.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(this) }.getOrNull()
        if (!text.isNullOrEmpty()) {
            currentInputConnection?.commitText(text, 1)
            lastInserted = null
            refreshKeys()
        }
        renderBar()
    }

    /** The button beside a failure: straight to the app, where dictating can be put right or done. */
    override fun barOpenAppTapped() = openApp()

    private fun openApp() {
        startActivity(Intent(this, MainActivity::class.java)
            .setAction(MainActivity.OPEN_FROM_KEYBOARD)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
    }

    override fun dictationChanged() = renderBar()

    override fun dictationFinished(outcome: Dictation.Outcome) {
        when (outcome) {
            is Dictation.Outcome.Text -> {
                lastInserted = typist.insertDictation(outcome.text)
                notice = null
                refreshKeys()
            }
            Dictation.Outcome.Nothing -> show(uiText(R.string.ui_no_speech_heard))
            is Dictation.Outcome.Failed -> show(outcome.message, offersApp = true)
        }
        renderBar()
    }

    /** `offersApp`: something failed here, and the bar gets a button that opens the app. */
    private fun show(text: String, offersApp: Boolean = false) {
        notice = text
        noticeOffersApp = offersApp
        noticeUntil = SystemClock.uptimeMillis() + if (offersApp) 8000 else 4000
    }

    private fun renderBar() {
        val keyboard = view ?: return
        keyboard.render(
            when (Dictation.state) {
                Dictation.State.RECORDING -> {
                    val seconds = Dictation.elapsedSeconds
                    val heard = Dictation.partial
                    BarContent(
                        look = BarContent.Look.RECORDING,
                        text = heard.ifEmpty { uiText(R.string.ui_listening_status) },
                        isTranscript = heard.isNotEmpty(),
                        elapsed = "%d:%02d".format(seconds / 60, seconds % 60),
                        // One value per bar: tallest in the middle, each with a life of its
                        // own, as a voice looks.
                        levels = BAR_SHAPE.map { (Dictation.level * it * (0.55f + Math.random().toFloat() * 0.55f)).coerceAtMost(1f) },
                        showsCancel = true,
                    )
                }
                Dictation.State.TRANSCRIBING -> BarContent(look = BarContent.Look.TRANSCRIBING, text = uiText(R.string.ui_transcribing_status))
                Dictation.State.IDLE -> {
                    val blocker = Dictation.blocker
                    BarContent(
                        look = if (blocker != null) BarContent.Look.OFF else BarContent.Look.READY,
                        text = notice ?: blocker?.message ?: uiText(R.string.ui_tap_or_hold_to_dictate),
                        showsUndo = lastInserted != null,
                        canPaste = canPaste,
                        canCorrect = !isPassword,
                        isIdle = true,
                        showsOpenApp = notice != null && noticeOffersApp,
                    )
                }
            }
        )
    }

    companion object {
        /** Writes `text` where the misheard word stands, if it still does. */
        internal fun replace(field: InputConnection, word: Correction, text: String) {
            val there =
                if (word.isSelection) field.getSelectedText(0)?.toString()
                else field.getTextBeforeCursor(word.original.length, 0)?.toString()
            if (there != word.original) return
            field.beginBatchEdit()
            if (!word.isSelection) field.deleteSurroundingText(word.original.length, 0)
            field.commitText(word.lead + text + word.tail, 1)
            field.endBatchEdit()
        }

        private val BAR_SHAPE = listOf(0.5f, 0.8f, 1f, 0.8f, 0.5f)

        /** How long the model stays in memory after the keyboard went away. */
        private const val UNLOAD_AFTER = 120_000L
    }
}
