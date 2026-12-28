package so.dou.bilingual.ime

import android.os.SystemClock
import android.text.InputType
import android.view.KeyEvent
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import so.dou.bilingual.core.HangulComposer
import so.dou.bilingual.core.KeyAction
import so.dou.bilingual.core.KeyPage
import so.dou.bilingual.core.KeyboardLayout
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.isCJK
import so.dou.bilingual.core.Lexicon
import so.dou.bilingual.core.ShiftState

/**
 * Turns keys into edits of the text field: Hangul composition, shift, automatic capitals,
 * the double-space full stop, and the cursor moves of the space bar.
 *
 * The open Hangul syllable is the field's composing text, which is what Android has for it:
 * the field underlines it and replaces it as it grows.
 */
class Typist(private val host: Field, language: Language) {
    /** The text field as the keyboard reaches it. */
    interface Field {
        val connection: InputConnection?
        val editor: EditorInfo?

        /** Presses and releases a key as a hardware keyboard would. */
        fun sendKey(code: Int)
    }

    var language = language
        private set

    /** The two languages the language key switches between. */
    var languages = Language.defaultPair
    var autoCapitalize = true
    var periodShortcut = true
    var page = KeyPage.LETTERS
        private set
    var shift = ShiftState.OFF
        private set

    private val composer = HangulComposer()
    private var lastShiftTap = 0L
    private var lastKeystroke = 0L
    private var lastSpace = 0L

    private val connection: InputConnection? get() = host.connection
    private val editor: EditorInfo? get() = host.editor
    private val now: Long get() = SystemClock.uptimeMillis()

    fun setLanguage(new: Language) {
        if (new == language) return
        finishComposing()
        language = new
        page = KeyPage.LETTERS
        shift = ShiftState.OFF
        updateAutoShift()
    }

    /** A new field: nothing of the last one is open any more. */
    fun fieldStarted() {
        composer.reset()
        page = KeyPage.LETTERS
        if (shift != ShiftState.LOCKED) shift = ShiftState.OFF
        updateAutoShift()
    }

    // Keys

    fun handle(action: KeyAction) {
        when (action) {
            is KeyAction.Character -> type(action.text)
            KeyAction.Space -> typeSpace()
            KeyAction.Enter -> enter()
            KeyAction.Delete -> delete()
            KeyAction.Shift -> tapShift()
            is KeyAction.Page -> page = action.page
            KeyAction.SwitchLanguage -> setLanguage(languages.firstOrNull { it != language } ?: language)
        }
        if (action != KeyAction.Shift) lastKeystroke = now
        if (action != KeyAction.Space) lastSpace = 0
    }

    private fun type(text: String) {
        val jamo = text.singleOrNull()
        if (language == Language.KOREAN && page == KeyPage.LETTERS && jamo != null && HangulComposer.isJamo(jamo)) {
            val step = composer.input(jamo)
            connection?.let {
                it.beginBatchEdit()
                if (step.committed.isNotEmpty()) it.commitText(step.committed, 1)
                it.setComposingText(step.composing, 1)
                it.endBatchEdit()
            }
            if (shift == ShiftState.ONCE) shift = ShiftState.OFF
            return
        }
        finishComposing()
        connection?.commitText(text, 1)
        if (shift == ShiftState.ONCE) shift = ShiftState.OFF
        // An apostrophe is part of a word: back to the letters.
        if (text == "'" && page != KeyPage.LETTERS) page = KeyPage.LETTERS
        updateAutoShift()
    }

    private fun typeSpace() {
        finishComposing()
        val connection = connection ?: return
        val before = connection.getTextBeforeCursor(3, 0)?.toString() ?: ""
        // Two spaces after a word make a full stop.
        val previous = before.dropLast(1).lastOrNull()
        if (
            periodShortcut && lastSpace != 0L && now - lastSpace < 700 && before.endsWith(" ") &&
                !before.endsWith("  ") && previous != null && previous.isLetterOrDigit()
        ) {
            connection.beginBatchEdit()
            connection.deleteSurroundingText(1, 0)
            connection.commitText(if (language.usesHan) "。" else ". ", 1)
            connection.endBatchEdit()
            lastSpace = 0
        } else {
            connection.commitText(" ", 1)
            lastSpace = now
        }
        if (page != KeyPage.LETTERS) page = KeyPage.LETTERS
        updateAutoShift()
    }

    private fun enter() {
        finishComposing()
        val editor = editor
        val action = (editor?.imeOptions ?: 0) and EditorInfo.IME_MASK_ACTION
        val plain = editor == null || (editor.imeOptions and EditorInfo.IME_FLAG_NO_ENTER_ACTION) != 0
        if (!plain && action != EditorInfo.IME_ACTION_NONE && action != EditorInfo.IME_ACTION_UNSPECIFIED) {
            connection?.performEditorAction(action)
        } else {
            host.sendKey(KeyEvent.KEYCODE_ENTER)
        }
        updateAutoShift()
    }

    private fun delete() {
        val step = composer.backspace()
        if (step != null) {
            // An emptied syllable leaves no composing text behind.
            if (step.composing.isEmpty()) connection?.commitText("", 1) else connection?.setComposingText(step.composing, 1)
        } else {
            // As a hardware key: the field deletes a whole emoji, or its selection.
            host.sendKey(KeyEvent.KEYCODE_DEL)
        }
        updateAutoShift()
    }

    /** Deletes back to the start of the word, for a delete key held long. */
    fun deleteWord() {
        finishComposing()
        val connection = connection ?: return
        val before = connection.getTextBeforeCursor(40, 0)?.toString() ?: ""
        var index = before.length
        while (index > 0 && before[index - 1].isWhitespace()) index -= 1
        while (index > 0 && !before[index - 1].isWhitespace()) index -= 1
        val count = before.length - index
        if (count > 0) connection.deleteSurroundingText(count, 0) else host.sendKey(KeyEvent.KEYCODE_DEL)
        updateAutoShift()
    }

    private fun tapShift() {
        val time = now
        if (!language.hasCase || page != KeyPage.LETTERS) {
            shift = if (shift == ShiftState.OFF) ShiftState.ONCE else ShiftState.OFF
            return
        }
        if (shift == ShiftState.LOCKED) {
            shift = ShiftState.OFF
            lastShiftTap = 0
            return
        }
        // A second tap soon after the first, with no key in between, locks capitals.
        if (lastShiftTap != 0L && time - lastShiftTap < 400 && lastKeystroke < lastShiftTap) {
            shift = ShiftState.LOCKED
            lastShiftTap = 0
            return
        }
        shift = if (shift == ShiftState.OFF) ShiftState.ONCE else ShiftState.OFF
        lastShiftTap = time
    }

    /** Closes the open syllable where it stands. */
    fun finishComposing() {
        if (!composer.isComposing) return
        composer.reset()
        connection?.finishComposingText()
    }

    // Dictation

    /** Inserts dictated text and returns what went in, with the space it may have needed. */
    fun insertDictation(text: String): String? {
        val connection = connection ?: return null
        finishComposing()
        var out = text
        // Dictated text continues what is there: separate it from the word before.
        // Not behind "(" and not before "!" or ")", which the dictionary writes.
        val last = connection.getTextBeforeCursor(1, 0)?.lastOrNull()
        val first = out.firstOrNull()
        if (last != null && !Lexicon.joinsToNext(last) && first != null && !Lexicon.joinsToPrevious(first) &&
            !(languages.any { it.usesHan } && last.isCJK && first.isCJK)
        ) {
            out = " $out"
        }
        connection.commitText(out, 1)
        updateAutoShift()
        return out
    }

    /** Takes `text` out again if the cursor is still right behind it. */
    fun removeDictation(text: String): Boolean {
        val connection = connection ?: return false
        finishComposing()
        if (connection.getTextBeforeCursor(text.length, 0)?.toString() != text) return false
        connection.deleteSurroundingText(text.length, 0)
        updateAutoShift()
        return true
    }

    // Following the field

    /**
     * The field reported its cursor. If it is no longer right behind the open syllable (the
     * user tapped elsewhere, or the app cleared its field after sending), the syllable is
     * let go.
     */
    fun selectionChanged(selectionStart: Int, selectionEnd: Int, composingEnd: Int) {
        if (composer.isComposing && (selectionStart != selectionEnd || selectionEnd != composingEnd)) {
            composer.reset()
            connection?.finishComposingText()
        }
        updateAutoShift()
    }

    /**
     * Whether the next letter starts with a capital, as the field asks for it and the text
     * before the cursor has it. Returns whether shift changed.
     */
    fun updateAutoShift(): Boolean {
        val old = shift
        if (!language.hasCase || page != KeyPage.LETTERS || shift == ShiftState.LOCKED) {
            if (language == Language.KOREAN && page == KeyPage.LETTERS && shift == ShiftState.LOCKED) shift = ShiftState.OFF
            return shift != old
        }
        // Without automatic capitals only the user's own shift counts.
        if (!autoCapitalize) return false
        val type = editor?.inputType ?: InputType.TYPE_NULL
        val capital =
            type and InputType.TYPE_MASK_CLASS == InputType.TYPE_CLASS_TEXT &&
                (connection?.getCursorCapsMode(type) ?: 0) != 0
        shift = if (capital) ShiftState.ONCE else ShiftState.OFF
        return shift != old
    }

    /** The word on the return key for what the field does with it; `null` for a plain return. */
    val returnLabel: String?
        get() {
            val editor = editor ?: return null
            if (editor.imeOptions and EditorInfo.IME_FLAG_NO_ENTER_ACTION != 0) return null
            val kind =
                when (editor.imeOptions and EditorInfo.IME_MASK_ACTION) {
                    EditorInfo.IME_ACTION_GO -> KeyboardLayout.ReturnKind.GO
                    EditorInfo.IME_ACTION_SEARCH -> KeyboardLayout.ReturnKind.SEARCH
                    EditorInfo.IME_ACTION_SEND -> KeyboardLayout.ReturnKind.SEND
                    EditorInfo.IME_ACTION_DONE -> KeyboardLayout.ReturnKind.DONE
                    EditorInfo.IME_ACTION_NEXT -> KeyboardLayout.ReturnKind.NEXT
                    else -> return null
                }
            return KeyboardLayout.returnLabel(kind, language)
        }

    // The space bar as a trackpad

    fun beginTrackpad() = finishComposing()

    /** Moves the cursor by characters and by lines; right and down are positive. */
    fun moveCursor(steps: Int, rows: Int) {
        repeat(kotlin.math.abs(steps)) {
            host.sendKey(if (steps > 0) KeyEvent.KEYCODE_DPAD_RIGHT else KeyEvent.KEYCODE_DPAD_LEFT)
        }
        repeat(kotlin.math.abs(rows)) {
            host.sendKey(if (rows > 0) KeyEvent.KEYCODE_DPAD_DOWN else KeyEvent.KEYCODE_DPAD_UP)
        }
    }
}
