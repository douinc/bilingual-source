package so.dou.bilingual.ime

import so.dou.bilingual.uiText
import so.dou.bilingual.R
import so.dou.bilingual.core.BarButton
import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView

/** What the bar shows. */
data class BarContent(
    val look: Look = Look.OFF,
    val text: String = "",
    /** `text` is what was heard so far, not a status. */
    val isTranscript: Boolean = false,
    val elapsed: String? = null,
    /** 0...1, one for each bar of the meter. */
    val levels: List<Float> = emptyList(),
    val showsCancel: Boolean = false,
    val showsUndo: Boolean = false,
    /** Something failed: a button that opens the app, in the undo button's place. */
    val showsOpenApp: Boolean = false,
    /** There is text on the clipboard, and nothing is being dictated. */
    val canPaste: Boolean = false,
    /** A word may be corrected: nothing is being dictated, and the field is no password. */
    val canCorrect: Boolean = false,
    /** Nothing is being dictated. */
    val isIdle: Boolean = false,
) {
    enum class Look {
        /** Dictating needs something set up in the app first. */
        OFF,
        READY,
        RECORDING,
        TRANSCRIBING,
    }
}

interface DictationBarListener {
    fun barTapped()

    fun barHoldFinished()

    fun barCancelTapped()

    fun barUndoTapped()

    fun barOpenAppTapped()

    fun barButtonTapped(button: BarButton)
}

/**
 * The strip above the keys: tap twice for hands-free dictation or hold until done. It arranges itself around the thumb: tapped on its right half, the time, the
 * wave and the text start from the left end and the buttons sit on the right; tapped on the
 * left half, it is the other way round.
 */
class DictationBarView(context: Context) : FrameLayout(context) {
    var listener: DictationBarListener? = null

    private val density = resources.displayMetrics.density
    private fun dp(value: Float) = (value * density).toInt()

    private val dark = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    private val sage = if (dark) Color.rgb(186, 214, 158) else Color.rgb(38, 82, 51)
    private val ink = if (dark) Color.WHITE else Color.rgb(20, 20, 22)
    private val quiet = if (dark) Color.argb(150, 255, 255, 255) else Color.argb(150, 20, 20, 22)

    private val capsule = GradientDrawable().apply {
        cornerRadius = dp(24f).toFloat()
        setStroke(maxOf(1, dp(0.7f)), if (dark) 0x39ffffff else 0xddffffff.toInt())
    }
    private val status = LinearLayout(context)
    private val row = LinearLayout(context)
    private val lead = FrameLayout(context)
    private val icon = IconView(context)
    private val meter = MeterView(context, sage)
    private val spinner = ProgressBar(context)
    private val label = TextView(context)
    private val elapsed = TextView(context)
    private val cancel = IconView(context)
    private val undo = IconView(context)
    private val openApp = TextView(context)
    private var content: BarContent? = null

    init {
        background = capsule
        elevation = dp(2f).toFloat()
        row.setPadding(dp(6f), 0, dp(6f), 0)
        status.gravity = Gravity.CENTER
        row.orientation = LinearLayout.HORIZONTAL
        row.gravity = Gravity.CENTER_VERTICAL
        addView(row, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))

        elapsed.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
        elapsed.typeface = Typeface.MONOSPACE
        elapsed.setTextColor(quiet)
        elapsed.setPaddingRelative(dp(8f), 0, 0, 0)
        row.addView(elapsed, LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT))

        lead.addView(icon, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        lead.addView(meter, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        lead.addView(spinner, LayoutParams(dp(20f), dp(20f), Gravity.CENTER))
        row.addView(status, LinearLayout.LayoutParams(0, LayoutParams.MATCH_PARENT, 1f))
        status.addView(lead, LinearLayout.LayoutParams(dp(32f), LayoutParams.MATCH_PARENT))

        label.ellipsize = TextUtils.TruncateAt.START
        label.maxLines = 2
        label.includeFontPadding = false
        status.addView(label, LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT))

        openApp.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
        openApp.typeface = Typeface.DEFAULT_BOLD
        openApp.setTextColor(sage)
        openApp.setPadding(dp(10f), dp(4f), dp(8f), dp(4f))
        openApp.background =
            GradientDrawable().apply {
                cornerRadius = dp(16f).toFloat()
                setColor(Color.argb(46, Color.red(sage), Color.green(sage), Color.blue(sage)))
            }
        openApp.setOnClickListener { listener?.barOpenAppTapped() }
        row.addView(
            openApp,
            LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT).apply {
                marginStart = dp(8f)
                marginEnd = 0
            },
        )

        cancel.icon = Icon.CLOSE
        cancel.color = ink
        cancel.setOnClickListener { listener?.barCancelTapped() }
        row.addView(cancel, LinearLayout.LayoutParams(dp(44f), LayoutParams.MATCH_PARENT))

        undo.icon = Icon.UNDO
        undo.color = ink
        undo.setOnClickListener { listener?.barUndoTapped() }
        row.addView(undo, LinearLayout.LayoutParams(dp(44f), LayoutParams.MATCH_PARENT))

        // The bar itself is the button; its own buttons take their taps first.
        setOnClickListener { listener?.barTapped() }
        isMotionEventSplittingEnabled = false
        render(BarContent())
    }

    private var pointer = MotionEvent.INVALID_POINTER_ID
    private var initialLook: BarContent.Look? = null

    // Child controls get first refusal. Only a press on the bar itself moves them.
    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        openApp.text = uiText(R.string.ui_open_app)
        openApp.contentDescription = uiText(R.string.ui_open_bilingual)
        cancel.contentDescription = uiText(R.string.ui_cancel_dictation)
        undo.contentDescription = uiText(R.string.ui_undo_dictation)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                pointer = event.getPointerId(0)
                initialLook = content?.look
                row.layoutDirection = if (event.x < width / 2f) LAYOUT_DIRECTION_RTL else LAYOUT_DIRECTION_LTR
                // Capture the first syllable even before we know this is a hold.
                if (initialLook == BarContent.Look.READY) performClick()
            }
            MotionEvent.ACTION_POINTER_UP, MotionEvent.ACTION_UP -> {
                val index = event.actionIndex
                if (event.getPointerId(index) != pointer) return true
                val inside = event.getX(index) in -dp(20f).toFloat()..(width + dp(20f)).toFloat() &&
                    event.getY(index) in -dp(28f).toFloat()..(height + dp(28f)).toFloat()
                endPress(inside, event.eventTime - event.downTime)
            }
            MotionEvent.ACTION_CANCEL -> endPress(false, 0)
        }
        return true
    }

    private fun endPress(inside: Boolean, duration: Long) {
        val start = initialLook
        initialLook = null
        pointer = MotionEvent.INVALID_POINTER_ID
        if (start == BarContent.Look.READY && content?.look == BarContent.Look.RECORDING) {
            if (!inside) listener?.barCancelTapped()
            else if (duration >= HOLD_MS) listener?.barHoldFinished()
        } else if (inside && start == content?.look &&
            (start == BarContent.Look.RECORDING || start == BarContent.Look.OFF)
        ) {
            performClick()
        }
    }

    override fun onDetachedFromWindow() {
        endPress(false, 0)
        super.onDetachedFromWindow()
    }

    private companion object {
        const val HOLD_MS = 350L
    }

    fun render(new: BarContent) {
        if (new == content) return
        val previousLook = content?.look
        content = new
        val recording = new.look == BarContent.Look.RECORDING

        icon.icon = if (new.look == BarContent.Look.OFF) Icon.MIC_OFF else Icon.MIC
        icon.color = if (new.look == BarContent.Look.READY) sage else quiet
        icon.visibility = if (recording || new.look == BarContent.Look.TRANSCRIBING) INVISIBLE else VISIBLE
        meter.visibility = if (recording) VISIBLE else INVISIBLE
        meter.levels = new.levels
        spinner.visibility = if (new.look == BarContent.Look.TRANSCRIBING) VISIBLE else INVISIBLE
        if (new.look != previousLook) {
            capsule.colors = when {
                recording && dark -> intArrayOf(0xff495847.toInt(), 0xff334332.toInt())
                recording -> intArrayOf(0xffe2efdc.toInt(), 0xffcddfc7.toInt())
                dark -> intArrayOf(0xff464649.toInt(), 0xff343436.toInt())
                else -> intArrayOf(Color.WHITE, 0xfff3f5f8.toInt())
            }
        }

        label.text = new.text
        contentDescription = new.text
        label.setTextSize(TypedValue.COMPLEX_UNIT_SP, if (new.isTranscript) 14f else if (new.text.length > 30) 13f else 16f)
        label.typeface = if (new.isTranscript) Typeface.DEFAULT else Typeface.create("sans-serif-medium", Typeface.NORMAL)
        label.setTextColor(
            if (new.isTranscript || new.look == BarContent.Look.READY || recording) ink else quiet
        )
        // Keep the mic and title together. Live text starts opposite the thumb.
        status.layoutDirection = if (recording) LAYOUT_DIRECTION_INHERIT else LAYOUT_DIRECTION_LTR
        status.gravity = if (recording) Gravity.CENTER_VERTICAL or Gravity.START else Gravity.CENTER
        label.gravity = Gravity.CENTER_VERTICAL or Gravity.START
        label.textDirection = View.TEXT_DIRECTION_FIRST_STRONG
        label.maxLines = if (recording) 1 else 2
        label.ellipsize = if (recording) TextUtils.TruncateAt.START else TextUtils.TruncateAt.END

        elapsed.text = new.elapsed ?: ""
        elapsed.visibility = if (new.elapsed == null) GONE else VISIBLE
        cancel.visibility = if (new.showsCancel) VISIBLE else GONE
        openApp.visibility = if (new.showsOpenApp && !new.showsCancel) VISIBLE else GONE
        undo.visibility = if (new.showsUndo && !new.showsCancel && !new.showsOpenApp) VISIBLE else GONE
    }
}

/** One of the keyboard's drawings as a view. */
class IconView(context: Context) : View(context) {
    var icon: Icon = Icon.MIC
        set(value) {
            field = value
            invalidate()
        }
    var color: Int = Color.BLACK
        set(value) {
            field = value
            invalidate()
        }
    /** How large it is drawn, in dp. */
    var size = 20f
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val box = RectF()

    override fun onDraw(canvas: Canvas) {
        paint.color = color
        box.set(0f, 0f, width.toFloat(), height.toFloat())
        icon.draw(canvas, box, size * resources.displayMetrics.density, paint)
    }
}

/** The input level as five bars, tallest in the middle. */
class MeterView(context: Context, color: Int) : View(context) {
    var levels: List<Float> = emptyList()
        set(value) {
            field = value
            invalidate()
        }
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    override fun onDraw(canvas: Canvas) {
        val density = resources.displayMetrics.density
        val bar = 3f * density
        val gap = 2.5f * density
        val total = BARS * bar + (BARS - 1) * gap
        val start = (width - total) / 2
        for (index in 0 until BARS) {
            val level = levels.getOrElse(index) { 0f }.coerceIn(0f, 1f)
            val tall = 4 * density + level * (height - 16 * density)
            val x = start + index * (bar + gap)
            canvas.drawRoundRect(x, (height - tall) / 2, x + bar, (height + tall) / 2, bar / 2, bar / 2, paint)
        }
    }

    companion object {
        const val BARS = 5
    }
}
