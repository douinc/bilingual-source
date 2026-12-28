package so.dou.bilingual.ui

import android.Manifest
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import android.view.inputmethod.InputMethodInfo
import android.view.inputmethod.InputMethodManager
import androidx.activity.compose.setContent
import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import so.dou.bilingual.Settings
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.LexiconEntry
import so.dou.bilingual.ime.BilingualIme
import so.dou.bilingual.speech.ModelStore

/**
 * Draws the app's screens with Android's real drawing code and saves the pictures under
 * build/screen-pictures, to look at without a phone. Google Play refuses pictures more than
 * twice as tall as wide.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "w411dp-h822dp-xxhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ScreenPictureTest {
    @Test
    fun pictures() {
        val activity = Robolectric.buildActivity(MainActivity::class.java).setup().get()
        Settings.languages = listOf(Language.KOREAN, Language.ENGLISH)
        Settings.lexiconEntries = listOf(LexiconEntry("멍멍이", "🐶"), LexiconEntry("쿠버네티스", "Kubernetes"))
        Settings.phrases = listOf("서울시 종로구 세종대로 1", "me@example.com")
        // As on a phone that is set up: the microphone allowed, the model there, the keyboard on.
        shadowOf(activity.application).grantPermissions(Manifest.permission.RECORD_AUDIO)
        ModelStore(activity).directory.apply { mkdirs() }.resolve(".complete").writeText("")
        val keyboards = activity.getSystemService(InputMethodManager::class.java)
        shadowOf(keyboards).setEnabledInputMethodInfoList(
            listOf(InputMethodInfo(activity.packageName, BilingualIme::class.java.name, "Bilingual", null)))
        android.provider.Settings.Secure.putString(activity.contentResolver,
            android.provider.Settings.Secure.DEFAULT_INPUT_METHOD, "${activity.packageName}/.ime.BilingualIme")
        val pages = Page.entries - Page.Welcome - Page.Replay - Page.Settings
        for (page in pages) {
            activity.setContent { Pages(activity, page, {}, {}, {}) }
            shadowOf(Looper.getMainLooper()).idle()
            val view = activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            view.draw(Canvas(bitmap))
            val folder = File("build/screen-pictures").apply { mkdirs() }
            File(folder, "${page.name.lowercase()}.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
            assertTrue(view.height > 0)
        }
    }
}
