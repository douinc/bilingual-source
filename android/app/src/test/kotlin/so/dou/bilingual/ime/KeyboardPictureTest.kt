package so.dou.bilingual.ime

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import so.dou.bilingual.core.BarPlacement
import so.dou.bilingual.core.KeyPage
import so.dou.bilingual.core.KeyboardLayout
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.ShiftState

/**
 * Draws the keyboard with Android's real drawing code and saves the pictures under
 * build/keyboard-pictures, to look at without a phone.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class KeyboardPictureTest {
    private fun picture(name: String, language: Language, page: KeyPage, shift: ShiftState, bar: BarContent, prepare: (KeyboardView) -> Unit = {}) {
        val context = RuntimeEnvironment.getApplication()
        val view = KeyboardView(context)
        view.keys.setRows(
            KeyboardLayout.rows(language, page, shift, "한/영", returnLabel = null)
        )
        view.render(bar)
        prepare(view)
        val width = context.resources.displayMetrics.widthPixels
        view.measure(
            View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED),
        )
        view.layout(0, 0, view.measuredWidth, view.measuredHeight)
        val bitmap = Bitmap.createBitmap(view.measuredWidth, view.measuredHeight, Bitmap.Config.ARGB_8888)
        view.draw(Canvas(bitmap))
        val folder = File("build/keyboard-pictures").apply { mkdirs() }
        File(folder, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        assertTrue(view.measuredHeight > 0)
    }

    @Test
    fun pictures() {
        picture("korean-ready", Language.KOREAN, KeyPage.LETTERS, ShiftState.OFF, BarContent(BarContent.Look.READY, "Tap or hold to dictate", canPaste = true, canCorrect = true, isIdle = true, showsUndo = true))
        picture(
            "english-recording", Language.ENGLISH, KeyPage.LETTERS, ShiftState.ONCE,
            BarContent(
                BarContent.Look.RECORDING, "오늘 미팅에서 deployment pipeline", isTranscript = true, elapsed = "0:07",
                levels = listOf(0.3f, 0.6f, 0.9f, 0.5f, 0.2f), showsCancel = true,
            ),
        )
        picture(
            "numbers-failed", Language.KOREAN, KeyPage.NUMBERS, ShiftState.OFF,
            BarContent(BarContent.Look.READY, "The microphone did not start. Another app may be using it.", showsOpenApp = true),
        )
        picture("german-off", Language.GERMAN, KeyPage.LETTERS, ShiftState.LOCKED, BarContent(BarContent.Look.OFF, "Tap to download the speech model"))
        val ready = BarContent(BarContent.Look.READY, "Tap or hold to dictate", canPaste = true, canCorrect = true, isIdle = true)
        picture("phrases", Language.KOREAN, KeyPage.LETTERS, ShiftState.OFF, ready) {
            it.placeButtons(BarPlacement.list(listOf("dictionary:left", "phrases:right", "paste:right")))
            it.showPhrases(listOf("서울시 종로구 세종대로 1", "me@example.com", "지금 가는 중이에요. 10분 뒤에 도착해요!"))
        }
        picture("correction", Language.ENGLISH, KeyPage.LETTERS, ShiftState.OFF, ready) {
            val draft = Draft(it, {}, {})
            draft.commitText("Kuber", 1)
            it.correction.render("쿠버네티스", draft)
            it.showCorrection(true)
        }
    }
}
