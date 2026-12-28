package so.dou.bilingual.core

import kotlin.math.sin
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class AudioChunkerTest {
    @Test
    fun shortAudioStaysWhole() {
        val audio = FloatArray(16_000 * 20) { 0.1f }
        assertEquals(1, AudioChunker.split(audio, 16_000, 28, 10).size)
    }

    @Test
    fun cutsAtThePause() {
        // 60 s of tone with silence from 24.0 to 24.5 s and from 50.0 to 50.5 s.
        val rate = 16_000
        val audio = FloatArray(rate * 60) { sin(it * 0.05).toFloat() * 0.5f }
        for (pause in listOf(24.0, 50.0)) {
            for (i in (pause * rate).toInt() until ((pause + 0.5) * rate).toInt()) audio[i] = 0f
        }
        val pieces = AudioChunker.split(audio, rate, 28, 10)
        assertEquals(3, pieces.size)
        assertEquals(audio.size, pieces.sumOf { it.size })
        assertTrue(pieces.all { it.size <= 28 * rate })
        val firstCut = pieces[0].size / rate.toDouble()
        val secondCut = (pieces[0].size + pieces[1].size) / rate.toDouble()
        assertTrue(firstCut in 24.0..24.5, "first cut at $firstCut")
        assertTrue(secondCut in 50.0..50.5, "second cut at $secondCut")
    }
}
