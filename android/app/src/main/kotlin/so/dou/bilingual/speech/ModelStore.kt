package so.dou.bilingual.speech

import so.dou.bilingual.uiText
import so.dou.bilingual.R
import android.content.Context
import java.io.File
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL

/** The files a speech model needs on the phone. */
interface ModelFiles {
    val isDownloaded: Boolean

    /** The size of the whole download. */
    val totalBytes: Long

    /**
     * Downloads what is missing. `progress` gets the bytes there are and the bytes there will
     * be. Blocks: call it off the main thread.
     */
    fun download(progress: (done: Long, total: Long) -> Unit, isCancelled: () -> Boolean)

    fun delete()
}

/**
 * The files of Cohere Transcribe 2 Nano as sherpa-onnx takes them: an ONNX export with
 * 4-bit weights, about 480 MB, kept in the app's files and out of backups.
 *
 * DOU's compact repack of a community export (Apache-2.0, like the model) stores each
 * shared decoder tensor once. It is pinned to one revision, so what is downloaded cannot
 * change under the app.
 */
class ModelStore(context: Context) : ModelFiles {
    data class Part(val name: String, val bytes: Long)

    val directory = File(context.noBackupFilesDir, "models/cohere-transcribe-2-nano-int4")

    /** Written after a download finished, so an interrupted one is not taken for a model. */
    private val marker = File(directory, ".complete")

    /** Names the revision a partial download came from, so another revision never resumes it. */
    private val partial = File(directory, ".revision")

    override val totalBytes: Long get() = TOTAL_BYTES

    override val isDownloaded: Boolean get() = marker.exists()

    fun file(name: String) = File(directory, name)

    override fun delete() {
        directory.deleteRecursively()
    }

    /** Goes on where an earlier try stopped. */
    override fun download(progress: (done: Long, total: Long) -> Unit, isCancelled: () -> Boolean) {
        if (!marker.exists() && (!partial.exists() || partial.readText() != REVISION)) {
            directory.deleteRecursively()
        }
        directory.mkdirs()
        if (!marker.exists()) partial.writeText(REVISION)
        var done = PARTS.sumOf { minOf(file(it.name).length(), it.bytes) }
        progress(done, TOTAL_BYTES)
        for (part in PARTS) {
            val target = file(part.name)
            if (target.length() == part.bytes) continue
            if (target.length() > part.bytes) {
                done -= part.bytes
                target.delete()
            }
            val connection = URL("$BASE/${part.name}").openConnection() as HttpURLConnection
            connection.connectTimeout = 20_000
            connection.readTimeout = 30_000
            val have = target.length()
            if (have > 0) connection.setRequestProperty("Range", "bytes=$have-")
            try {
                val code = connection.responseCode
                if (code != 200 && code != 206) error(uiText(R.string.ui_the_download_failed) + " $code · ${part.name}")
                RandomAccessFile(target, "rw").use { out ->
                    // A server that ignores the range sends the whole file again.
                    if (code == 200) {
                        out.setLength(0)
                        done -= have
                    }
                    out.seek(out.length())
                    connection.inputStream.use { input ->
                        val buffer = ByteArray(1 shl 16)
                        while (true) {
                            if (isCancelled()) return
                            val read = input.read(buffer)
                            if (read < 0) break
                            out.write(buffer, 0, read)
                            done += read
                            progress(done, TOTAL_BYTES)
                        }
                    }
                }
            } finally {
                connection.disconnect()
            }
            if (target.length() != part.bytes) error(uiText(R.string.ui_download_verification_failed) + " ${part.name}")
        }
        marker.writeText(REVISION)
    }

    companion object {
        const val REPOSITORY = "douinc/cohere-transcribe-2.0-nano-sherpa-onnx-compact"
        const val REVISION = "ce314e84b6375d25219ad377a70b16bfa87210be"
        private const val BASE = "https://huggingface.co/$REPOSITORY/resolve/$REVISION"

        val PARTS =
            listOf(
                Part("tokens.txt", 207_432),
                Part("encoder.onnx", 378_953),
                Part("decoder.onnx", 362_558),
                Part("decoder.onnx.data", 103_862_272),
                Part("encoder.onnx.data", 375_134_208),
            )
        val TOTAL_BYTES = PARTS.sumOf { it.bytes }
    }
}
