package so.dou.bilingual.core

/** Cuts a long recording into pieces a speech model takes, at its pauses. */
object AudioChunker {
    /**
     * Pieces of at most `maxSeconds`. Each cut is at the quietest tenth of a second in the
     * last `searchSeconds` before the limit, which in dictated speech is a pause.
     */
    fun split(samples: FloatArray, sampleRate: Int, maxSeconds: Int, searchSeconds: Int): List<FloatArray> {
        val max = maxSeconds * sampleRate
        if (samples.size <= max) return listOf(samples)
        val frame = sampleRate / 10
        val pieces = mutableListOf<FloatArray>()
        var start = 0
        while (samples.size - start > max) {
            val limit = start + max
            var best = limit
            var quietest = Float.MAX_VALUE
            var at = limit - searchSeconds * sampleRate
            while (at + frame <= limit) {
                var energy = 0f
                for (i in at until at + frame) energy += samples[i] * samples[i]
                // Of equally quiet moments the latest: fewer pieces.
                if (energy <= quietest) {
                    quietest = energy
                    best = at + frame / 2
                }
                at += frame
            }
            pieces += samples.copyOfRange(start, best)
            start = best
        }
        pieces += samples.copyOfRange(start, samples.size)
        return pieces
    }
}
