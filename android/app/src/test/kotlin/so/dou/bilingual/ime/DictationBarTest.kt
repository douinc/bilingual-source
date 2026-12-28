package so.dou.bilingual.ime

import android.app.Activity
import android.os.Looper
import android.view.MotionEvent
import android.view.View
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Robolectric
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import so.dou.bilingual.core.BarButton
import so.dou.bilingual.core.BarPlacement
import so.dou.bilingual.core.BarSide

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class DictationBarTest : DictationBarListener {
    private lateinit var keyboard: KeyboardView
    private val events = mutableListOf<String>()
    private var recording = false

    @Before
    fun setUp() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        keyboard = KeyboardView(activity)
        activity.setContentView(keyboard)
        keyboard.bar.listener = this
        render()
    }

    private fun render() {
        val look = if (recording) BarContent.Look.RECORDING else BarContent.Look.READY
        keyboard.render(BarContent(look, showsCancel = recording))
        keyboard.measure(View.MeasureSpec.makeMeasureSpec(1233, View.MeasureSpec.EXACTLY), 0)
        keyboard.layout(0, 0, keyboard.measuredWidth, keyboard.measuredHeight)
    }

    override fun barTapped() {
        events += if (recording) "stop" else "start"
        recording = !recording
        render()
    }

    override fun barHoldFinished() {
        events += "finish"
        recording = false
        render()
    }

    override fun barCancelTapped() {
        events += "cancel"
        recording = false
        render()
    }

    override fun barUndoTapped() = error("unexpected undo")
    override fun barOpenAppTapped() = error("unexpected app launch")
    override fun barButtonTapped(button: BarButton) {
        events += button.name.lowercase()
    }

    private fun touch(action: Int, ms: Long, x: Float = 600f, y: Float = 60f) {
        val event = MotionEvent.obtain(0L, ms, action, x, y, 0)
        keyboard.dispatchTouchEvent(event)
        event.recycle()
    }

    @Test
    fun quickTapKeepsRecordingUntilSecondTap() {
        touch(MotionEvent.ACTION_DOWN, 0)
        touch(MotionEvent.ACTION_UP, 349)
        assertEquals(listOf("start"), events)
        touch(MotionEvent.ACTION_DOWN, 0)
        touch(MotionEvent.ACTION_UP, 80)
        assertEquals(listOf("start", "stop"), events)
    }

    @Test
    fun holdRecordsFromTouchDownUntilRelease() {
        touch(MotionEvent.ACTION_DOWN, 0)
        assertEquals(listOf("start"), events)
        touch(MotionEvent.ACTION_UP, 350)
        assertEquals(listOf("start", "finish"), events)
    }

    @Test
    fun leavingTheBarOrLosingTheTouchDiscardsRecording() {
        touch(MotionEvent.ACTION_DOWN, 0)
        touch(MotionEvent.ACTION_UP, 800, y = 400f)
        touch(MotionEvent.ACTION_DOWN, 0)
        touch(MotionEvent.ACTION_CANCEL, 500)
        assertEquals(listOf("start", "cancel", "start", "cancel"), events)
    }

    @Test
    fun roundButtonsTakeTheirOwnTaps() {
        val (word, phrases, paste) = BarButton.entries
        fun tap(places: List<Pair<BarButton, BarSide>>, canPaste: Boolean, xDp: Float) {
            keyboard.placeButtons(places.map { BarPlacement(it.first, it.second) })
            keyboard.render(BarContent(BarContent.Look.READY, canPaste = canPaste, canCorrect = true, isIdle = true))
            keyboard.measure(View.MeasureSpec.makeMeasureSpec(1233, View.MeasureSpec.EXACTLY), 0)
            keyboard.layout(0, 0, keyboard.measuredWidth, keyboard.measuredHeight)
            val density = keyboard.resources.displayMetrics.density
            val x = if (xDp < 0) 1233 + xDp * density else xDp * density
            touch(MotionEvent.ACTION_DOWN, 0, x = x, y = 20 * density)
            touch(MotionEvent.ACTION_UP, 80, x = x, y = 20 * density)
            shadowOf(Looper.getMainLooper()).idle()
        }
        // Each side in the list's order, from left to right.
        val split = listOf(word to BarSide.LEFT, phrases to BarSide.RIGHT, paste to BarSide.RIGHT)
        tap(split, true, 21f)
        tap(split, true, -57f)
        tap(split, true, -21f)
        val row = listOf(paste to BarSide.LEFT, word to BarSide.LEFT, phrases to BarSide.LEFT)
        for (x in listOf(21f, 57f, 93f)) tap(row, true, x)
        assertEquals(listOf("dictionary", "phrases", "paste", "paste", "dictionary", "phrases"), events)
        events.clear()
        // With nothing to paste the button does nothing, and does not dictate either.
        tap(row, false, 21f)
        assertEquals(emptyList<String>(), events)
        // Turned off, its place is the bar's.
        tap(BarButton.entries.map { it to BarSide.OFF }, true, 21f)
        assertEquals(listOf("start"), events)
    }

    @Test
    fun cancelButtonTakesPriorityOverStop() {
        touch(MotionEvent.ACTION_DOWN, 0, x = 950f)
        touch(MotionEvent.ACTION_UP, 80, x = 950f)
        touch(MotionEvent.ACTION_DOWN, 0, x = 1030f)
        touch(MotionEvent.ACTION_UP, 80, x = 1030f)
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf("start", "cancel"), events)
    }
}
