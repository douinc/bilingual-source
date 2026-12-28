package so.dou.bilingual.speech

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import so.dou.bilingual.Settings
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.LanguageMode
import so.dou.bilingual.core.LexiconEntry

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class TinyAsrTest {
    @Test
    fun joinsWords() {
        val pieces = listOf(
            """[{"text":"먼","start":0,"end":1},{"text":"저","start":1,"end":2,"join":true},{"text":"끝","start":2,"end":3}]""",
            """[{"text":"ok.","start":3,"end":4}]""", "[]",
        )
        assertEquals("먼저 끝 ok.", TinyMix.text(TinyMix.words(pieces)))
    }

    private fun words(vararg texts: String) = texts.mapIndexed { i, text -> TinyWord(text, i.toDouble(), i + 1.0) }

    @Test
    fun mergesTheEnglishModelsWords() {
        val own = words("환자의", "viron", "signs,", "bolid", "controle에", "nise", "끝.")
        val heard = words("Hwanja", "vital", "signs", "bleeding", "control.", "nice", "good")
        assertEquals("환자의 vital signs bleeding control에 nise 끝.", TinyMix.text(TinyMix.merge(own, heard)))
        assertEquals(own, TinyMix.merge(own, emptyList()))
        assertEquals("hello", TinyMix.text(TinyMix.merge(words("helo"), words("hello"))))
        assertFalse(TinyMix.needsEnglish(words("완전", "nice")))
        assertTrue(TinyMix.needsEnglish(own) && TinyMix.needsEnglish(emptyList()))
        assertTrue(TinyMix.applies(listOf(Language.ENGLISH, Language.KOREAN)))
        assertFalse(TinyMix.applies(listOf(Language.FRENCH, Language.ENGLISH)))
        assertEquals(Language.KOREAN, TinyMix.first(listOf(Language.ENGLISH, Language.KOREAN)))
    }

    @Test
    fun hintsAreTheNewestWords() {
        val written = listOf("Kubernetes", "!", "ㅋㅋ", "pull request", "my long address in Seoul", "Kubernetes")
        assertEquals("Kubernetes pull request", TinyMix.hints(written))
        assertEquals("", TinyMix.hints(emptyList()))
        val many = TinyMix.hints(List(40) { "word${it + 1}" }).split(" ")
        assertEquals(32, many.size)
        assertEquals("word40", many.first())
    }

    @Test
    fun everyLanguageHasAModel() {
        for (language in Language.entries) assertEquals(64, TinyStore.model(language).sha256.length)
        assertEquals(3, TinyStore.needed(listOf(Language.SPANISH, Language.ENGLISH)).size)
        assertEquals(4, TinyStore.needed(listOf(Language.KOREAN, Language.ENGLISH)).size)
    }

    /** Runs where scripts/test-tinyasr.sh android put the library and the models. */
    @Test
    fun transcribes() {
        val models = System.getProperty("tinyasr.models")
        assumeTrue(models != null)
        val pair = listOf(Language.KOREAN, Language.ENGLISH)
        Settings.languages = pair
        val store = TinyStore(RuntimeEnvironment.getApplication())
        assertFalse(store.isDownloaded)
        File(models!!).copyRecursively(store.directory)
        assertTrue(store.isDownloaded)
        val engine = TinyEngine(store)
        fun say(clip: String, mode: LanguageMode) = engine.transcribe(clip(clip), mode, pair, true).also { println("$clip: $it") }
        assertEquals("내일 오후 3시에 강남역에서 만나서 같이 저녁 먹을까요?", say("ko1", LanguageMode.Mixed))
        assertEquals("Let's schedule the design review for Thursday afternoon and share the notes with the team.", say("en1", LanguageMode.Mixed))
        for (clip in listOf("mix1", "mix2", "mix3", "mix4", "mixshort")) assertTrue(say(clip, LanguageMode.Mixed).isNotEmpty())
        assertEquals("", engine.transcribe(FloatArray(32_000), LanguageMode.Mixed, pair, true))
        Settings.lexiconEntries = listOf("deploy", "staging", "deployment pipeline", "Kubernetes").map { LexiconEntry(it, it) }
        for (clip in listOf("mix1", "mix2", "ko1", "en1")) say(clip, LanguageMode.Mixed)
        Settings.lexiconEntries = emptyList()
        assertTrue(engine.isLoaded)
        Settings.languages = listOf(Language.FRENCH, Language.GERMAN)
        assertFalse(engine.isLoaded)
        engine.unload()
        store.delete()
        assertFalse(store.directory.exists())
    }

    private fun clip(name: String): FloatArray {
        val bytes = File("../../Resources/BenchClips/$name.wav").readBytes()
        return FloatArray((bytes.size - 44) / 2) {
            ((bytes[44 + it * 2].toInt() and 0xff) or (bytes[45 + it * 2].toInt() shl 8)) / 32768f
        }
    }
}
