package so.dou.bilingual.ui

import java.io.File
import kotlin.math.pow
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import so.dou.bilingual.core.Language
import so.dou.bilingual.core.Passage
import so.dou.bilingual.core.Replay

/** Writes the GIFs that a shared game sends to build/replays, to look at without a phone. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ReplayPictureTest {
    private fun speed(passage: Passage, speaking: Double, typing: Double, labels: Replay.Labels): Replay {
        val count = passage.text.length
        val typed = (1..count).map { Replay.Step(typing * (it.toDouble() / count).pow(1.1), it) }
        return Replay(Replay.Game.Speed(passage.text, passage.source, speaking, typing, typed), labels)
    }

    @Test
    fun gifs() {
        val english = Replay.Labels("Speed challenge", "faster by voice", "Speaking", "Typing", "4.3×")
        val korean = Replay.Labels("스피드 챌린지", "목소리가 더 빨라요", "말하기", "타이핑", "3.1×")
        val samples = mapOf(
            "speed-en" to speed(Passage.all(listOf(Language.ENGLISH, Language.KOREAN))[2], 7.482, 32.117, english),
            "speed-ko" to speed(Passage.all(listOf(Language.KOREAN, Language.ENGLISH))[0], 6.204, 19.351, korean),
            "speed-ar" to speed(Passage.all(listOf(Language.ARABIC, Language.ENGLISH))[0], 5.113, 16.002, english),
            "emoji-5" to Replay(
                Replay.Game.Emoji(listOf("🤝", "💪", "🚀", "💯", "🔥"),
                    listOf("handshake emoji", "muscle emoji", "rocket emoji", "hundred emoji", "fire emoji"), listOf(1.1, 2.0, 3.2, 4.4, 5.127)),
                Replay.Labels("Read emoji aloud", "You got it")),
        )
        val folder = File("build/replays").apply { mkdirs() }
        for ((name, replay) in samples) {
            val file = File(folder, "$name.gif")
            val began = System.currentTimeMillis()
            ReplayGif.write(RuntimeEnvironment.getApplication(), replay, file)
            println("$name: ${file.length() / 1000} kB, ${System.currentTimeMillis() - began} ms")
            assertTrue("$name is too big to send", file.length() in 10_000..3_000_000)
        }
    }
}
