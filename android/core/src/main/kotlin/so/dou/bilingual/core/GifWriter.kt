package so.dou.bilingual.core

import java.io.OutputStream

/**
 * Writes an animated GIF that loops for ever; Android has no encoder of its own. All pictures
 * share one table of 255 colours, and each stores only what changed since the one before.
 *
 * `samples` are pictures (0xRRGGBB pixels) that between them show the colours of all.
 */
class GifWriter(private val out: OutputStream, private val width: Int, private val height: Int, samples: List<IntArray>) {
    private val palette = palette(samples)

    /** The nearest colour of the table for each colour of 5 bits a channel, once it was asked. */
    private val nearest = IntArray(1 shl 15) { -1 }
    private var last: ByteArray? = null

    init {
        out.write("GIF89a".toByteArray(Charsets.US_ASCII))
        short(width)
        short(height)
        out.write(byteArrayOf(0xF7.toByte(), 0, 0))
        for (index in 0 until 256) {
            val color = palette.getOrElse(index) { 0 }
            out.write(color shr 16 and 0xFF)
            out.write(color shr 8 and 0xFF)
            out.write(color and 0xFF)
        }
        // Loop for ever.
        out.write(byteArrayOf(0x21, 0xFF.toByte(), 11))
        out.write("NETSCAPE2.0".toByteArray(Charsets.US_ASCII))
        out.write(byteArrayOf(3, 1, 0, 0, 0))
    }

    /** Adds a picture that stays for `hundredths` of a second. */
    fun add(pixels: IntArray, hundredths: Int) {
        require(pixels.size == width * height)
        val now = ByteArray(pixels.size) { index(pixels[it]).toByte() }
        val before = last
        last = now
        var top = 0
        var bottom = height - 1
        var left = 0
        var right = width - 1
        if (before != null) {
            fun same(x: Int, y: Int) = now[y * width + x] == before[y * width + x]
            while (top < bottom && (0 until width).all { same(it, top) }) top++
            while (bottom > top && (0 until width).all { same(it, bottom) }) bottom--
            while (left < right && (top..bottom).all { same(left, it) }) left++
            while (right > left && (top..bottom).all { same(right, it) }) right--
        }
        // Kept for the next picture to draw on; what did not change is transparent.
        out.write(byteArrayOf(0x21, 0xF9.toByte(), 4, 0x05))
        short(hundredths)
        out.write(TRANSPARENT)
        out.write(0)
        out.write(0x2C)
        short(left)
        short(top)
        short(right - left + 1)
        short(bottom - top + 1)
        out.write(0)
        val area = ByteArray((right - left + 1) * (bottom - top + 1))
        var at = 0
        for (y in top..bottom) for (x in left..right) {
            val pixel = y * width + x
            area[at++] = if (before != null && now[pixel] == before[pixel]) TRANSPARENT.toByte() else now[pixel]
        }
        compress(area)
    }

    fun finish() {
        out.write(0x3B)
        out.flush()
    }

    private fun short(value: Int) {
        out.write(value and 0xFF)
        out.write(value shr 8 and 0xFF)
    }

    private fun index(color: Int): Int {
        val bin = bin(color)
        if (nearest[bin] < 0) {
            // The middle of the bin stands for all of it.
            val r = (bin shr 10 and 31) * 8 + 4
            val g = (bin shr 5 and 31) * 8 + 4
            val b = (bin and 31) * 8 + 4
            var best = Int.MAX_VALUE
            for ((index, entry) in palette.withIndex()) {
                val dr = (entry shr 16 and 0xFF) - r
                val dg = (entry shr 8 and 0xFF) - g
                val db = (entry and 0xFF) - b
                val distance = 3 * dr * dr + 4 * dg * dg + 2 * db * db
                if (distance < best) {
                    best = distance
                    nearest[bin] = index
                }
            }
        }
        return nearest[bin]
    }

    /** GIF's LZW: codes of 9 to 12 bits, in blocks of up to 255 bytes. */
    private fun compress(data: ByteArray) {
        out.write(8)
        val block = ByteArray(255)
        var filled = 0
        var bits = 0
        var held = 0
        fun byte(value: Int) {
            block[filled++] = value.toByte()
            if (filled == 255) {
                out.write(255)
                out.write(block, 0, 255)
                filled = 0
            }
        }
        var size = 9
        fun code(value: Int) {
            bits = bits or (value shl held)
            held += size
            while (held >= 8) {
                byte(bits and 0xFF)
                bits = bits ushr 8
                held -= 8
            }
        }
        // What follows a code: `table[code * 256 + byte]` is the code of both, or 0.
        val table = ShortArray(4096 * 256)
        var next = 258
        code(CLEAR)
        var prefix = data[0].toInt() and 0xFF
        for (at in 1 until data.size) {
            val value = data[at].toInt() and 0xFF
            val known = table[prefix * 256 + value].toInt()
            if (known != 0) {
                prefix = known
                continue
            }
            code(prefix)
            if (next < 4096) {
                table[prefix * 256 + value] = next.toShort()
                if (next == 1 shl size) size++
                next++
            } else {
                code(CLEAR)
                table.fill(0)
                next = 258
                size = 9
            }
            prefix = value
        }
        code(prefix)
        // The reader has made one more code by now, and may read the end with one more bit.
        if (next == 1 shl size && size < 12) size++
        code(END)
        if (held > 0) byte(bits and 0xFF)
        if (filled > 0) {
            out.write(filled)
            out.write(block, 0, filled)
        }
        out.write(0)
    }

    private class Box(val bins: List<Int>, val counts: IntArray) {
        val weight = bins.sumOf { counts[it].toLong() }
        private val spans = intArrayOf(10, 5, 0).map { shift -> bins.maxOf { it shr shift and 31 } - bins.minOf { it shr shift and 31 } }
        val shift = intArrayOf(10, 5, 0)[spans.indexOf(spans.max())]
        val span = spans.max()
    }

    private companion object {
        const val TRANSPARENT = 255
        const val CLEAR = 256
        const val END = 257

        fun bin(color: Int) = (color shr 9 and 0x7C00) or (color shr 6 and 0x3E0) or (color shr 3 and 0x1F)

        /** Up to 255 colours that stand for all of the samples': median cut, and the mean of each part. */
        fun palette(samples: List<IntArray>): IntArray {
            val counts = IntArray(1 shl 15)
            val sums = LongArray(3 shl 15)
            for (pixels in samples) for (color in pixels) {
                val bin = bin(color)
                counts[bin]++
                sums[bin * 3] += (color shr 16 and 0xFF).toLong()
                sums[bin * 3 + 1] += (color shr 8 and 0xFF).toLong()
                sums[bin * 3 + 2] += (color and 0xFF).toLong()
            }
            val boxes = mutableListOf(Box(counts.indices.filter { counts[it] > 0 }, counts))
            while (boxes.size < TRANSPARENT) {
                // A page is mostly its background: the root keeps that from taking all the cuts.
                val box = boxes.filter { it.span > 0 }.maxByOrNull { it.span * Math.sqrt(it.weight.toDouble()) } ?: break
                val sorted = box.bins.sortedBy { it shr box.shift and 31 }
                var weight = 0L
                var cut = 0
                while (cut < sorted.size - 1 && weight * 2 < box.weight) weight += counts[sorted[cut++]]
                // Between two values, so the parts do not overlap.
                val value = sorted[cut] shr box.shift and 31
                val first = sorted.indexOfFirst { it shr box.shift and 31 == value }
                val split = if (first > 0) first else sorted.indexOfFirst { it shr box.shift and 31 > value }
                boxes.remove(box)
                boxes += Box(sorted.subList(0, split), counts)
                boxes += Box(sorted.subList(split, sorted.size), counts)
            }
            return IntArray(boxes.size) { index ->
                val box = boxes[index]
                fun mean(channel: Int) = (box.bins.sumOf { sums[it * 3 + channel] } / box.weight).toInt()
                mean(0) shl 16 or (mean(1) shl 8) or mean(2)
            }
        }
    }
}
