package so.dou.bilingual.ime

import android.text.InputType
import android.text.Selection
import android.view.KeyEvent
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.widget.EditText
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import so.dou.bilingual.core.Correction
import so.dou.bilingual.core.KeyAction
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.ShiftState

/** The typing logic against Android's own text field and its input connection. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class TypistTest {
    private lateinit var edit: EditText
    private lateinit var typist: Typist
    private val info = EditorInfo()

    @Before
    fun setUp() {
        edit = EditText(RuntimeEnvironment.getApplication())
        edit.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
        val connection: InputConnection = edit.onCreateInputConnection(info)!!
        val field =
            object : Typist.Field {
                override val connection = connection
                override val editor = info

                override fun sendKey(code: Int) {
                    edit.onKeyDown(code, KeyEvent(KeyEvent.ACTION_DOWN, code))
                    edit.onKeyUp(code, KeyEvent(KeyEvent.ACTION_UP, code))
                }
            }
        typist = Typist(field, Language.KOREAN)
        typist.languages = listOf(Language.KOREAN, Language.ENGLISH)
    }

    private val text get() = edit.text.toString()

    /** Types each character as a key; "<" is delete and " " the space bar. */
    private fun type(keys: String) {
        for (key in keys) {
            typist.handle(
                when (key) {
                    '<' -> KeyAction.Delete
                    ' ' -> KeyAction.Space
                    else -> KeyAction.Character(key.toString())
                }
            )
        }
    }

    @Test
    fun hangulIsComposedInTheField() {
        type("ㅇㅏㄴㄴㅕㅇㅎㅏㅅㅔㅇㅛ")
        assertEquals("안녕하세요", text)
        type(" ㄷㅏㄹㄱㅇㅣ")
        assertEquals("안녕하세요 닭이", text)
    }

    @Test
    fun deleteTakesTheSyllableApartThenWholeCharacters() {
        type("ㄱㅏ ㄷㅏㄹㄱ<<")
        assertEquals("가 다", text)
        type("<<")
        assertEquals("가 ", text)
        type("<<")
        assertEquals("", text)
    }

    @Test
    fun aMovedCursorLetsTheSyllableGo() {
        type("ㄱㅏㄴ")
        assertEquals("간", text)
        // The user taps at the start of the field.
        typist.finishComposing()
        Selection.setSelection(edit.text, 0)
        typist.selectionChanged(0, 0, -1)
        type("ㄴㅏ")
        assertEquals("나간", text)
    }

    @Test
    fun englishCapitalsAndTheFullStop() {
        typist.handle(KeyAction.SwitchLanguage)
        assertEquals(Language.ENGLISH, typist.language)
        assertEquals(ShiftState.ONCE, typist.shift)
        type("Hi")
        assertEquals(ShiftState.OFF, typist.shift)
        // Two spaces after a word make a full stop, and the next letter is a capital.
        type("  ")
        assertEquals("Hi. ", text)
        assertEquals(ShiftState.ONCE, typist.shift)
    }

    @Test
    fun dictationMeetsTheTextAndCanBeTakenBack() {
        type("ㅇㅏㄴㄴㅕㅇ")
        val inserted = typist.insertDictation("오늘 미팅에서 deployment pipeline 얘기했는데")
        assertEquals(" 오늘 미팅에서 deployment pipeline 얘기했는데", inserted)
        assertEquals("안녕 오늘 미팅에서 deployment pipeline 얘기했는데", text)
        // A mark the dictionary wrote joins the word before it.
        assertEquals("!", typist.insertDictation("!"))
        assertTrue(typist.removeDictation("!"))
        assertTrue(typist.removeDictation(inserted!!))
        assertEquals("안녕", text)
        assertFalse(typist.removeDictation("없는 글"))
    }

    @Test
    fun heldDeleteTakesWords() {
        typist.handle(KeyAction.SwitchLanguage)
        type("one two three")
        typist.deleteWord()
        assertEquals("one two ", text)
        typist.deleteWord()
        assertEquals("one ", text)
    }

    /** What is typed in the bar goes to the draft, with Hangul, delete, the cursor and "done". */
    @Test
    fun theDraftTakesTheKeys() {
        var changes = 0
        var done = 0
        val draft = Draft(edit, { changes += 1 }, { done += 1 })
        val field =
            object : Typist.Field {
                override val connection = draft
                override val editor = draft.editor

                override fun sendKey(code: Int) = draft.sendKey(code)
            }
        val drafting = Typist(field, Language.KOREAN)
        drafting.languages = typist.languages
        fun keys(text: String) = text.forEach { drafting.handle(if (it == '<') KeyAction.Delete else KeyAction.Character(it.toString())) }
        keys("ㄱㅏㄴㅏㄷ<<")
        assertEquals("가ㄴ", draft.text)
        keys("<<")
        assertEquals("", draft.text)
        drafting.handle(KeyAction.SwitchLanguage)
        assertEquals(ShiftState.OFF, drafting.shift)
        keys("Kubrnetes")
        drafting.moveCursor(-6, 0)
        keys("e")
        assertEquals("Kubernetes", draft.text)
        assertEquals(4, draft.cursor)
        drafting.handle(KeyAction.Enter)
        assertEquals(1, done)
        assertTrue(changes > 10)
        assertEquals("", text)
    }

    @Test
    fun aCorrectionReplacesTheWord() {
        val connection = edit.onCreateInputConnection(EditorInfo())!!
        fun correct(selection: IntRange?) {
            edit.setText("오늘 쿠버네티스를, ")
            if (selection == null) edit.setSelection(edit.text.length) else edit.setSelection(selection.first, selection.last + 1)
            val word = Correction.of(connection.getSelectedText(0)?.toString(), connection.getTextBeforeCursor(200, 0)?.toString())!!
            BilingualIme.replace(connection, word, if (selection == null) "Kubernetes를" else "Kubernetes")
            assertEquals("오늘 Kubernetes를, ", text)
        }
        correct(null)
        correct(3..7)
        // The text changed meanwhile: it is left alone.
        BilingualIme.replace(connection, Correction("없는", "", "", false), "x")
        assertEquals("오늘 Kubernetes를, ", text)
    }
}
