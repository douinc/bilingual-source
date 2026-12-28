package so.dou.bilingual.core

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import javax.imageio.ImageIO
import kotlin.math.abs
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class ReplayTest {
    @Test
    fun riddleClock() {
        val clock = RiddleClock()
        clock.start(0)
        clock.light(1, 1000)
        clock.stop(2000)
        assertEquals(2.0, clock.seconds(60_000), "it stands between dictations")
        clock.start(100_000)
        clock.light(1, 100_500)
        clock.light(3, 101_000)
        assertEquals(listOf(1.0, 2.0, 3.0), clock.lit)
    }

    @Test
    fun times() {
        assertEquals("12.346", Replay.milliseconds(12.3456))
        val steps = listOf(Replay.Step(0.0, 1), Replay.Step(1.0, 5), Replay.Step(2.0, 4))
        assertEquals(5, Replay.count(steps, 1.5))
        assertEquals(4, Replay.count(steps, 9.0))
        assertEquals(0, Replay.count(emptyList(), 1.0))
        val replay = Replay(Replay.Game.Speed("abcd", "", 5.0, 32.117, steps), Replay.Labels("", ""))
        val frames = replay.frames
        assertEquals(0.0, replay.clock(frames[1].moment))
        assertEquals(32.117, replay.clock(frames.last().moment))
        assertTrue(abs(frames.drop(1).sumOf { it.hundredths } / 100.0 - replay.length) < 0.06)
    }

    /** Java's own reader gets back every picture: flat ones, noise that fills the code table, small changes. */
    @Test
    fun gif() {
        val width = 97
        val height = 61
        val random = Random(1)
        val colors = IntArray(200) { random.nextInt(0x1000000) and 0xF8F8F8 or 0x040404 }
        val noise = IntArray(width * height) { colors[random.nextInt(colors.size)] }
        val pictures = listOf(
            IntArray(width * height) { colors[0] },
            noise,
            noise.copyOf().also { it[40 * width + 13] = colors[1] },
            noise.copyOf().also { it[40 * width + 13] = colors[1] },
            IntArray(width * height) { colors[it / width % 3] },
        ) + (1..12).map { size -> IntArray(width * height) { colors[(it / size) % 5] } }
        val bytes = ByteArrayOutputStream()
        GifWriter(bytes, width, height, pictures).apply {
            pictures.forEach { add(it, 5) }
            finish()
        }
        val reader = ImageIO.getImageReadersByFormatName("gif").next()
        reader.input = ImageIO.createImageInputStream(ByteArrayInputStream(bytes.toByteArray()))
        assertEquals(pictures.size, reader.getNumImages(true))
        val page = IntArray(width * height)
        for ((index, picture) in pictures.withIndex()) {
            val part = reader.read(index)
            val place = reader.getImageMetadata(index).getAsTree("javax_imageio_gif_image_1.0").firstChild.attributes
            val left = place.getNamedItem("imageLeftPosition").nodeValue.toInt()
            val top = place.getNamedItem("imageTopPosition").nodeValue.toInt()
            for (y in 0 until part.height) for (x in 0 until part.width) {
                val color = part.getRGB(x, y)
                if (color ushr 24 != 0) page[(top + y) * width + left + x] = color and 0xFFFFFF
            }
            assertTrue(page.contentEquals(picture), "picture $index")
        }
    }
}
