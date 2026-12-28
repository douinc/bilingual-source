package so.dou.bilingual.ime

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.InsetDrawable
import android.os.Build
import android.view.Gravity
import android.view.WindowInsets
import android.widget.FrameLayout
import kotlin.math.roundToInt
import so.dou.bilingual.core.BarButton
import so.dou.bilingual.core.BarPlacement
import so.dou.bilingual.core.BarSide
import so.dou.bilingual.core.on
import so.dou.bilingual.R
import so.dou.bilingual.uiText

/** The whole keyboard: the dictation bar, and over it the keys with room for their bubbles. */
class KeyboardView(context: Context) : FrameLayout(context) {
    private val metrics = Metrics.from(resources.configuration)
    val bar = DictationBarView(context)
    /** Circles on either side of the bar. They keep their places, so the bar never jumps. */
    private val rounds = BarButton.entries.associateWith { IconView(context) }
    private var placements = emptyList<BarPlacement>()
    private var content = BarContent()
    val keys = KeysView(context, metrics)
    private val dark = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    val correction = CorrectionBar(context, dark)
    val phrases = PhrasesPanel(context, dark)

    init {
        val density = resources.displayMetrics.density
        fun dp(value: Float) = (value * density).roundToInt()
        val colors = if (dark) intArrayOf(0xff262628.toInt(), 0xff1c1c1e.toInt())
                     else intArrayOf(0xffe5e7eb.toInt(), 0xffd2d5db.toInt())
        background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, colors)
        addView(bar)
        for ((kind, button) in rounds) {
            button.color = if (dark) Color.WHITE else Color.rgb(20, 20, 22)
            button.size = 17f
            val circle = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(if (dark) 0xff3d3d3f.toInt() else 0xfff9fafc.toInt())
                setStroke(maxOf(1, dp(0.7f)), if (dark) 0x39ffffff else 0xddffffff.toInt())
            }
            // The circle is smaller than the view, which takes taps around it too.
            button.background = InsetDrawable(circle, dp(ROUND_GAP / 2), dp((metrics.barHeight - ROUND) / 2), dp(ROUND_GAP / 2), dp((metrics.barHeight - ROUND) / 2))
            button.elevation = bar.elevation
            button.setOnClickListener { bar.listener?.barButtonTapped(kind) }
            addView(button)
        }
        placeButtons(BarPlacement.standard)
        keys.translationZ = bar.elevation
        addView(keys, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        correction.visibility = GONE
        correction.translationZ = bar.elevation
        addView(correction, LayoutParams(LayoutParams.MATCH_PARENT, dp(metrics.barHeight), Gravity.TOP).apply {
            setMargins(dp(6f), dp(metrics.top), dp(6f), 0)
        })
        phrases.visibility = GONE
        phrases.translationZ = bar.elevation
        addView(phrases, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT).apply {
            topMargin = dp(metrics.top + metrics.barHeight + metrics.barGap)
        })
    }

    /** Puts the round buttons on their sides, in order, and gives the bar the rest of the row. */
    fun placeButtons(new: List<BarPlacement>) {
        placements = new
        val density = resources.displayMetrics.density
        fun dp(value: Float) = (value * density).roundToInt()
        val left = new.on(BarSide.LEFT)
        val right = new.on(BarSide.RIGHT).reversed()
        val slot = ROUND + ROUND_GAP
        for ((kind, view) in rounds) {
            view.visibility = if (kind in left || kind in right) VISIBLE else GONE
            val onLeft = kind in left
            val index = maxOf(if (onLeft) left.indexOf(kind) else right.indexOf(kind), 0)
            view.layoutParams =
                LayoutParams(dp(slot), dp(metrics.barHeight), Gravity.TOP or if (onLeft) Gravity.LEFT else Gravity.RIGHT).apply {
                    val edge = dp(6f - ROUND_GAP / 2 + index * slot)
                    setMargins(if (onLeft) edge else 0, dp(metrics.top), if (onLeft) 0 else edge, 0)
                }
        }
        bar.layoutParams =
            LayoutParams(LayoutParams.MATCH_PARENT, dp(metrics.barHeight), Gravity.TOP).apply {
                setMargins(dp(6f + left.size * slot), dp(metrics.top), dp(6f + right.size * slot), 0)
            }
        renderButtons()
    }

    fun render(content: BarContent) {
        bar.render(content)
        this.content = content
        renderButtons()
    }

    private fun renderButtons() {
        for ((kind, view) in rounds) {
            val open = phrases.visibility == VISIBLE
            when (kind) {
                BarButton.PASTE -> view.show(kind.icon, R.string.ui_paste, content.canPaste)
                BarButton.DICTIONARY -> view.show(kind.icon, R.string.ui_add_to_dictionary, content.canCorrect)
                BarButton.PHRASES ->
                    view.show(if (open) Icon.KEYBOARD else kind.icon, if (open) R.string.ui_keyboard else R.string.ui_saved_phrases, content.isIdle)
            }
        }
    }

    private fun IconView.show(icon: Icon, label: Int, enabled: Boolean) {
        if (this.icon != icon) this.icon = icon
        // The words need the app's settings, which a view has once it is on screen.
        if (isAttachedToWindow) contentDescription = uiText(label)
        isEnabled = enabled
        alpha = if (enabled) 1f else 0.4f
    }

    /** The saved phrases in the keys' place, or `null` for the keys. */
    fun showPhrases(list: List<String>?) {
        if (list != null) phrases.show(list)
        phrases.visibility = if (list != null) VISIBLE else GONE
        keys.visibility = if (list != null) INVISIBLE else VISIBLE
        renderButtons()
    }

    fun showCorrection(show: Boolean) {
        correction.visibility = if (show) VISIBLE else GONE
        bar.visibility = if (show) INVISIBLE else VISIBLE
        for ((kind, view) in rounds) {
            view.visibility = if (show || placements.none { it.button == kind && it.side != BarSide.OFF }) GONE else VISIBLE
        }
    }

    private companion object {
        /** The circles, smaller than the bar is tall, and the space between them. */
        const val ROUND = 30f
        const val ROUND_GAP = 6f
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        renderButtons()
        requestApplyInsets()
    }

    @Suppress("DEPRECATION")
    override fun onApplyWindowInsets(insets: WindowInsets): WindowInsets {
        // Use only the space still occupied by system controls inside this input view.
        // Some IME windows already reserve it. The IME inset itself includes our keys.
        // When the keyboard draws the system's back and switch buttons (gesture navigation on
        // Samsung, for one), navigation bars cover only the handle; tappable elements cover
        // the buttons too.
        if (Build.VERSION.SDK_INT >= 30) {
            val bars = insets.getInsets(
                WindowInsets.Type.navigationBars() or WindowInsets.Type.tappableElement() or
                    WindowInsets.Type.displayCutout()
            )
            setPadding(bars.left, 0, bars.right, bars.bottom)
        } else {
            setPadding(insets.systemWindowInsetLeft, 0, insets.systemWindowInsetRight, insets.systemWindowInsetBottom)
        }
        return insets
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val height = (metrics.totalHeight * resources.displayMetrics.density).roundToInt()
        // Keep the keys at full height while the background extends behind the navigation bar.
        super.onMeasure(widthMeasureSpec, MeasureSpec.makeMeasureSpec(height + paddingBottom, MeasureSpec.EXACTLY))
    }
}

/** The drawing on a round button. */
val BarButton.icon: Icon
    get() =
        when (this) {
            BarButton.PASTE -> Icon.PASTE
            BarButton.DICTIONARY -> Icon.BOOK
            BarButton.PHRASES -> Icon.PHRASES
        }

/** Mirrors iOS KeyMetrics in dp. An unfolded phone still has room for full-height keys. */
data class Metrics(
    val keyHeight: Float, val rowGap: Float, val side: Float,
    val barHeight: Float, val top: Float,
) {
    val barGap = 8f
    val keysTop = top + barHeight + barGap
    // Match the side margins below the last row, above any system navigation inset.
    val totalHeight = keysTop + keyHeight * 4 + rowGap * 3 + side

    companion object {
        fun from(config: Configuration) = when {
            config.orientation == Configuration.ORIENTATION_LANDSCAPE && config.screenHeightDp < 500 ->
                Metrics(28f, 8f, 4f, 32f, 4f)
            config.screenWidthDp >= 410 -> Metrics(45f, 11f, 6.5f, 36f, 4f)
            config.screenWidthDp >= 375 -> Metrics(43f, 11f, 6.5f, 36f, 4f)
            else -> Metrics(39f, 10f, 3f, 40f, 5f)
        }
    }
}
