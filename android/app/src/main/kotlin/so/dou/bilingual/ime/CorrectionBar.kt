package so.dou.bilingual.ime

import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.text.InputType
import android.text.Selection
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.TextUtils
import android.text.style.ForegroundColorSpan
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.BaseInputConnection
import android.view.inputmethod.EditorInfo
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import so.dou.bilingual.R
import so.dou.bilingual.uiText

/**
 * The few characters being typed in the keyboard's own bar. The typist writes to it as to any
 * text field, so Hangul, shift and the cursor work the same.
 */
class Draft(view: View, private val changed: () -> Unit, private val done: () -> Unit) : BaseInputConnection(view, true) {
    val editor =
        EditorInfo().apply {
            // Names decide their own capitals: none are asked for.
            inputType = InputType.TYPE_CLASS_TEXT
            imeOptions = EditorInfo.IME_ACTION_DONE
        }
    private val content get() = editable!!
    val text get() = content.toString()
    val cursor get() = Selection.getSelectionEnd(content).coerceIn(0, content.length)

    init {
        Selection.setSelection(content, 0)
    }

    override fun commitText(text: CharSequence, newCursorPosition: Int): Boolean {
        if (content.length + text.length > MAX_LENGTH) return true
        return super.commitText(text, newCursorPosition).also { changed() }
    }

    override fun setComposingText(text: CharSequence, newCursorPosition: Int): Boolean {
        if (content.length + text.length > MAX_LENGTH) return true
        return super.setComposingText(text, newCursorPosition).also { changed() }
    }

    override fun deleteSurroundingText(beforeLength: Int, afterLength: Int): Boolean =
        super.deleteSurroundingText(beforeLength, afterLength).also { changed() }

    override fun performEditorAction(actionCode: Int): Boolean {
        done()
        return true
    }

    /** The keys the typist sends to a field as a hardware keyboard would. */
    fun sendKey(code: Int) {
        when (code) {
            KeyEvent.KEYCODE_DEL -> deleteSurroundingTextInCodePoints(1, 0)
            KeyEvent.KEYCODE_DPAD_LEFT -> Selection.setSelection(content, (cursor - 1).coerceAtLeast(0))
            KeyEvent.KEYCODE_DPAD_RIGHT -> Selection.setSelection(content, (cursor + 1).coerceAtMost(content.length))
        }
        changed()
    }

    private companion object {
        const val MAX_LENGTH = 80
    }
}

/**
 * Takes the dictation bar's place while a misheard word is corrected: the word as heard, the
 * spelling being typed, and buttons to save or leave.
 */
class CorrectionBar(context: Context, dark: Boolean) : LinearLayout(context) {
    val cancel = IconView(context)
    val save = IconView(context)
    val label = TextView(context)
    private val ink = if (dark) Color.WHITE else Color.rgb(20, 20, 22)
    private val quiet = if (dark) Color.argb(150, 255, 255, 255) else Color.argb(150, 20, 20, 22)
    private val accent = if (dark) Color.rgb(186, 214, 158) else Color.rgb(38, 82, 51)

    init {
        val density = resources.displayMetrics.density
        fun dp(value: Float) = (value * density).toInt()
        gravity = Gravity.CENTER_VERTICAL
        background = GradientDrawable().apply {
            cornerRadius = dp(24f).toFloat()
            setColor(if (dark) 0xff3d3d3f.toInt() else 0xfff9fafc.toInt())
            setStroke(maxOf(1, dp(0.7f)), if (dark) 0x39ffffff else 0xddffffff.toInt())
        }
        elevation = dp(2f).toFloat()
        cancel.icon = Icon.CLOSE
        cancel.color = ink
        save.icon = Icon.CHECK
        save.color = accent
        label.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
        label.typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        label.gravity = Gravity.CENTER
        label.maxLines = 1
        label.ellipsize = TextUtils.TruncateAt.START
        addView(cancel, LayoutParams(dp(44f), LayoutParams.MATCH_PARENT))
        addView(label, LayoutParams(0, LayoutParams.MATCH_PARENT, 1f))
        addView(save, LayoutParams(dp(44f), LayoutParams.MATCH_PARENT))
        // Nothing behind it is touched through it.
        isClickable = true
    }

    fun render(heard: String, draft: Draft) {
        cancel.contentDescription = uiText(R.string.ui_cancel)
        save.contentDescription = uiText(R.string.ui_save)
        save.isEnabled = draft.text.isNotBlank()
        save.alpha = if (save.isEnabled) 1f else 0.4f
        val line = SpannableStringBuilder()
        fun add(text: String, color: Int) {
            val start = line.length
            line.append(text)
            line.setSpan(ForegroundColorSpan(color), start, line.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        add("$heard  →  ", quiet)
        add(draft.text.take(draft.cursor), ink)
        add("|", accent)
        add(draft.text.drop(draft.cursor), ink)
        if (draft.text.isEmpty()) add(" " + uiText(R.string.ui_correct_spelling), quiet)
        label.text = line
        label.contentDescription = "$heard → ${draft.text}"
    }
}

/** The user's saved phrases in the keys' place. A tap writes one. */
class PhrasesPanel(context: Context, private val dark: Boolean) : ScrollView(context) {
    var onPick: (String) -> Unit = {}
    val list = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }

    init {
        isFillViewport = true
        isClickable = true
        addView(list, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))
    }

    fun show(phrases: List<String>) {
        val density = resources.displayMetrics.density
        fun dp(value: Float) = (value * density).toInt()
        val ink = if (dark) Color.WHITE else Color.rgb(20, 20, 22)
        list.removeAllViews()
        fun row(text: String) =
            TextView(context).apply {
                this.text = text
                setTextColor(ink)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
                setPadding(dp(16f), dp(12f), dp(16f), dp(12f))
            }
        if (phrases.isEmpty()) {
            list.gravity = Gravity.CENTER
            list.addView(row(uiText(R.string.ui_phrases_empty)).apply { gravity = Gravity.CENTER; alpha = 0.7f })
            return
        }
        list.gravity = Gravity.TOP
        for (phrase in phrases) {
            val button = row(phrase).apply {
                maxLines = 2
                ellipsize = TextUtils.TruncateAt.END
                background = GradientDrawable().apply {
                    cornerRadius = dp(8f).toFloat()
                    setColor(if (dark) 0xff4a4a4d.toInt() else Color.WHITE)
                }
                setOnClickListener { onPick(phrase) }
            }
            list.addView(button, LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT).apply {
                setMargins(dp(6f), dp(3f), dp(6f), dp(3f))
            })
        }
        scrollTo(0, 0)
    }
}
