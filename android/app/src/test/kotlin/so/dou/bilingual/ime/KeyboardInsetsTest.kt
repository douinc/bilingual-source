package so.dou.bilingual.ime

import android.content.res.Configuration
import android.graphics.Insets
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-xxhdpi")
class KeyboardInsetsTest {
    private val keyboard = KeyboardView(RuntimeEnvironment.getApplication())

    private fun layout(insets: WindowInsets) {
        keyboard.dispatchApplyWindowInsets(insets)
        keyboard.measure(View.MeasureSpec.makeMeasureSpec(1233, View.MeasureSpec.EXACTLY), 0)
        keyboard.layout(0, 0, keyboard.measuredWidth, keyboard.measuredHeight)
    }

    @Test
    fun bottomMarginMatchesSidesAtEveryKeyboardSize() {
        for ((width, height) in listOf(360 to 800, 390 to 840, 430 to 920, 840 to 390)) {
            val config = Configuration().apply {
                screenWidthDp = width
                screenHeightDp = height
                orientation = if (width > height) Configuration.ORIENTATION_LANDSCAPE else Configuration.ORIENTATION_PORTRAIT
            }
            val metrics = Metrics.from(config)
            val lastRowBottom = metrics.keysTop + 4 * metrics.keyHeight + 3 * metrics.rowGap
            assertEquals(metrics.side, metrics.totalHeight - lastRowBottom, 0.001f)
        }
    }

    @Test
    fun systemControlsGetTheirOwnSpaceWithoutChangingKeyHeight() {
        val clear = WindowInsets.Builder().build()
        layout(clear)
        val height = keyboard.height
        val barTop = keyboard.bar.top
        for (bottom in listOf(144, 144, 72, 0)) {
            layout(
                WindowInsets.Builder()
                    .setInsets(WindowInsets.Type.navigationBars(), Insets.of(0, 0, 0, bottom))
                    .setInsets(WindowInsets.Type.ime(), Insets.of(0, 0, 0, height + bottom))
                    .build()
            )
            assertEquals(height + bottom, keyboard.height)
            assertEquals(height, keyboard.keys.height)
            assertEquals(keyboard.height - bottom, keyboard.keys.bottom)
            assertEquals(barTop, keyboard.bar.top)
        }
    }

    @Test
    fun keyboardDrawnNavigationButtonsGetTheirFullHeight() {
        // A Galaxy Z Fold in gesture navigation: a 39 px handle, 126 px of back and switch buttons.
        layout(WindowInsets.Builder().build())
        val height = keyboard.height
        layout(
            WindowInsets.Builder()
                .setInsets(WindowInsets.Type.navigationBars(), Insets.of(0, 0, 0, 39))
                .setInsets(WindowInsets.Type.tappableElement(), Insets.of(0, 0, 0, 126))
                .build()
        )
        assertEquals(height + 126, keyboard.height)
        assertEquals(height, keyboard.keys.bottom)
    }

    @Test
    fun bottomRowReceivesTouchesButSystemControlsDoNotType() {
        layout(WindowInsets.Builder().setInsets(WindowInsets.Type.navigationBars(), Insets.of(0, 0, 0, 144)).build())
        fun down(y: Float): Boolean {
            val event = MotionEvent.obtain(0, 0, MotionEvent.ACTION_DOWN, 600f, y, 0)
            return keyboard.dispatchTouchEvent(event).also { event.recycle() }
        }
        assertFalse(down(keyboard.height - 72f))
        assertTrue(down(keyboard.height - 144f - 60f))
    }

    @Test
    @Config(qualifiers = "w891dp-h411dp-land-xxhdpi")
    fun sideNavigationBarMovesBothKeysAndDictationBar() {
        layout(WindowInsets.Builder().build())
        val right = keyboard.bar.right
        val height = keyboard.height
        layout(WindowInsets.Builder().setInsets(WindowInsets.Type.navigationBars(), Insets.of(0, 0, 120, 0)).build())
        assertEquals(1233 - 120, keyboard.keys.right)
        assertEquals(right - 120, keyboard.bar.right)
        assertEquals(height, keyboard.height)
    }

    @Suppress("DEPRECATION")
    @Test
    @Config(sdk = [29])
    fun legacySystemWindowInsetsKeepTheBottomRowClear() {
        layout(WindowInsets.Builder().build())
        val height = keyboard.height
        layout(WindowInsets.Builder().setSystemWindowInsets(Insets.of(0, 80, 0, 126)).build())
        assertEquals(height + 126, keyboard.height)
        assertEquals(height, keyboard.keys.bottom)
    }
}
