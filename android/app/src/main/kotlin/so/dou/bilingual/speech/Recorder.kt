package so.dou.bilingual.speech

import so.dou.bilingual.uiText
import so.dou.bilingual.R
import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import kotlin.concurrent.thread
import kotlin.math.sqrt
import so.dou.bilingual.core.Audio
import so.dou.bilingual.core.LevelMeter

/** The microphone: 16 kHz mono, kept in memory until the dictation ends. */
class Recorder {
    private var record: AudioRecord? = null
    private var worker: Thread? = null
    private val lock = Any()
    private var samples = FloatArray(Audio.SAMPLE_RATE * 30)
    private var count = 0
    private val meter = LevelMeter()

    @Volatile private var running = false

    /** 0...1, for the bar's meter. */
    @Volatile
    var level = 0f
        private set

    val seconds: Double get() = synchronized(lock) { count.toDouble() / Audio.SAMPLE_RATE }

    /** Throws when the microphone cannot be had: no permission, or another app holds it. */
    @SuppressLint("MissingPermission")
    fun start() {
        stop()
        val minimum =
            AudioRecord.getMinBufferSize(Audio.SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        check(minimum > 0) { uiText(R.string.ui_this_phone_does_not_record_at_16) }
        val record =
            AudioRecord(
                // Tuned for speech recognition: no noise suppression that eats quiet words.
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                Audio.SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                maxOf(minimum, Audio.SAMPLE_RATE),
            )
        if (record.state != AudioRecord.STATE_INITIALIZED) {
            record.release()
            error(uiText(R.string.ui_the_microphone_did_not_start))
        }
        record.startRecording()
        if (record.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            record.release()
            error(uiText(R.string.ui_the_microphone_did_not_start))
        }
        synchronized(lock) { count = 0 }
        meter.reset()
        level = 0f
        running = true
        this.record = record
        worker =
            thread(name = "recorder") {
                val buffer = ShortArray(Audio.SAMPLE_RATE / 20)
                while (running) {
                    val read = record.read(buffer, 0, buffer.size)
                    if (read <= 0) break
                    var sum = 0.0
                    synchronized(lock) {
                        if (count + read > samples.size) samples = samples.copyOf(samples.size * 2)
                        for (i in 0 until read) {
                            val value = buffer[i] / 32768f
                            samples[count + i] = value
                            sum += value * value
                        }
                        count += read
                    }
                    meter.add(sqrt(sum / read).toFloat(), read.toDouble() / Audio.SAMPLE_RATE)
                    level = meter.level
                }
            }
    }

    /** What was recorded so far. */
    fun snapshot(): FloatArray = synchronized(lock) { samples.copyOf(count) }

    /** Ends the recording and returns it. */
    fun stop(): FloatArray {
        running = false
        val record = record ?: return FloatArray(0)
        this.record = null
        runCatching { record.stop() }
        worker?.join(500)
        worker = null
        record.release()
        level = 0f
        return snapshot()
    }
}
