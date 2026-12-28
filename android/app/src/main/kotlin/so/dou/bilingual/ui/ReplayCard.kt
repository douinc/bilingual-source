package so.dou.bilingual.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.text.LineBreakConfig
import android.graphics.text.LineBreaker
import android.os.Build
import android.provider.Settings as SystemSettings
import android.text.SpannableString
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.style.ForegroundColorSpan
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.File
import kotlin.math.PI
import kotlin.math.sin
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import so.dou.bilingual.R
import so.dou.bilingual.core.GifWriter
import so.dou.bilingual.core.Replay
import so.dou.bilingual.uiText

// Mirrors App/Views/ReplayCard.swift.

/**
 * Draws a replay at any moment, in a square of `SIDE` units: a quiet dark page, small type, one
 * accent. The same picture is on the screen and in the GIF.
 */
class ReplayPainter(context: Context, private val replay: Replay) {
    private val leaves = context.getDrawable(R.drawable.garden_bilingualleaves)?.mutate()
    private val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG)
    private val grey = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(0f) })

    // The passage, laid out once: its letters only change colour.
    private val letters = SpannableString((replay.game as? Replay.Game.Speed)?.passage.orEmpty())
    private val layout: StaticLayout = run {
        // Arabic letters join: a font of equal widths would stretch them.
        val arabic = letters.any { it.code in 0x0590..0x08FF }
        var size = 22f
        var made: StaticLayout
        do {
            val text = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
                textSize = size
                typeface = if (arabic) Typeface.DEFAULT else MEDIUM
                color = FAINT
            }
            made = StaticLayout.Builder.obtain(letters, 0, letters.length, text, (SIDE - 2 * MARGIN).toInt())
                .setLineSpacing(size * 0.35f, 1f).setIncludePad(false).setBreakStrategy(LineBreaker.BREAK_STRATEGY_SIMPLE)
                .setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_LTR)
                .apply {
                    // Korean lines break between words.
                    if (Build.VERSION.SDK_INT >= 33) {
                        setLineBreakConfig(LineBreakConfig.Builder().setLineBreakWordStyle(LineBreakConfig.LINE_BREAK_WORD_STYLE_PHRASE).build())
                    }
                }.build()
            size -= 1f
        } while (made.height > 134 && size >= 11f)
        made
    }

    /** Draws onto a canvas that is `SIDE` units wide. */
    fun draw(canvas: Canvas, moment: Double) {
        paint.color = PAGE
        canvas.drawRect(0f, 0f, SIDE, SIDE, paint)
        leaves?.setBounds(MARGIN.toInt(), 24, MARGIN.toInt() + 20, 44)
        leaves?.draw(canvas)
        text(canvas, "bilingual", 13f, MEDIUM, QUIET, MARGIN + 26, 34f)
        text(canvas, replay.labels.title, 11f, REGULAR, QUIET, SIDE - MARGIN, 34f, 190f, Paint.Align.RIGHT)
        val clock = replay.clock(moment)
        val result = replay.result(moment)
        when (val game = replay.game) {
            is Replay.Game.Speed -> {
                passage(canvas, if (game.speaking > 0) minOf(clock / game.speaking, 1.0) else 1.0, Replay.count(game.typed, clock), result == 0.0)
                text(canvas, game.source, 10f, REGULAR, FAINT, MARGIN, 214f)
                timer(canvas, replay.labels.speaking, minOf(clock, game.speaking), clock >= game.speaking, MARGIN, ACCENT)
                timer(canvas, replay.labels.typing, minOf(clock, game.typing), clock >= game.typing, SIDE / 2 + 6, BRIGHT)
                val end = text(canvas, replay.labels.headline, 30f, BOLD, faded(ACCENT, result), MARGIN, 303f, 150f)
                text(canvas, replay.labels.verdict, 13f, MEDIUM, faded(BRIGHT, result), end + 12, 305f, SIDE - MARGIN - end - 12)
            }
            is Replay.Game.Emoji -> {
                emoji(canvas, game, moment)
                text(canvas, Replay.milliseconds(clock), 46f, BOLD, if (result > 0) ACCENT else BRIGHT, SIDE / 2, 238f, align = Paint.Align.CENTER)
                text(canvas, "✓ " + replay.labels.verdict, 14f, MEDIUM, faded(BRIGHT, result), SIDE / 2, 286f, align = Paint.Align.CENTER)
            }
        }
        text(canvas, "bilingual.dou.so", 10f, REGULAR, QUIET, SIDE / 2, 338f, align = Paint.Align.CENTER)
    }

    private fun faded(color: Int, alpha: Double) = color and 0xFFFFFF or ((alpha * 255).toInt() shl 24)

    private fun passage(canvas: Canvas, voice: Double, typed: Int, running: Boolean) {
        val spoken = (voice * letters.length).toInt()
        val keyed = minOf(typed, letters.length)
        letters.getSpans(0, letters.length, ForegroundColorSpan::class.java).forEach(letters::removeSpan)
        if (spoken > keyed) letters.setSpan(ForegroundColorSpan(ACCENT), keyed, spoken, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        if (keyed > 0) letters.setSpan(ForegroundColorSpan(BRIGHT), 0, keyed, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        canvas.save()
        canvas.translate(MARGIN, 68f)
        layout.draw(canvas)
        if (running) {
            if (spoken < letters.length) caret(canvas, spoken, ACCENT)
            if (keyed < letters.length) caret(canvas, keyed, BRIGHT)
        }
        canvas.restore()
    }

    private fun caret(canvas: Canvas, index: Int, color: Int) {
        val line = layout.getLineForOffset(index)
        val x = layout.getPrimaryHorizontal(index)
        val base = layout.getLineBaseline(line).toFloat()
        paint.color = color
        canvas.drawRoundRect(x - 1.5f, base + layout.paint.ascent(), x + 0.5f, base + layout.paint.descent(), 1f, 1f, paint)
    }

    private fun timer(canvas: Canvas, label: String, seconds: Double, done: Boolean, x: Float, color: Int) {
        text(canvas, label, 11f, REGULAR, QUIET, x, 238f, 140f)
        text(canvas, Replay.milliseconds(seconds), 27f, BOLD, if (done) color else faded(color, 0.75), x, 262f, 144f)
    }

    private fun emoji(canvas: Canvas, game: Replay.Game.Emoji, moment: Double) {
        val slot = minOf((SIDE - 2 * MARGIN) / game.symbols.size, 84f)
        val left = (SIDE - slot * game.symbols.size) / 2
        var said: String? = null
        for ((index, symbol) in game.symbols.withIndex()) {
            val glow = replay.glow(index, moment)
            if (glow > 0) said = game.phrases.getOrNull(index)
            // Past its size and back: it pops.
            val scale = (0.84 + 0.16 * glow + 0.18 * sin(glow * PI)).toFloat()
            canvas.save()
            canvas.translate(left + slot * (index + 0.5f), 128f)
            canvas.scale(scale, scale)
            for (lit in listOf(false, true)) {
                val alpha = if (lit) glow else 0.4 * (1 - glow)
                if (alpha <= 0) continue
                paint.colorFilter = if (lit) null else grey
                text(canvas, symbol, slot * 0.62f, REGULAR, faded(BRIGHT, alpha), 0f, 0f, align = Paint.Align.CENTER)
            }
            paint.colorFilter = null
            canvas.restore()
        }
        said?.let { text(canvas, "“$it”", 13f, REGULAR, QUIET, SIDE / 2, 190f, align = Paint.Align.CENTER) }
    }

    /** One line of text around `middle`; it shrinks to fit `width`. Returns where it ends. */
    private fun text(
        canvas: Canvas, string: String, size: Float, face: Typeface, color: Int, x: Float, middle: Float,
        width: Float = SIDE - 2 * MARGIN, align: Paint.Align = Paint.Align.LEFT,
    ): Float {
        paint.typeface = face
        paint.textSize = size
        paint.color = color
        var length = paint.measureText(string)
        if (length > width) {
            paint.textSize = maxOf(size * width / length * 0.99f, 6f)
            length = paint.measureText(string)
        }
        val left = when (align) {
            Paint.Align.RIGHT -> x - length
            Paint.Align.CENTER -> x - length / 2
            else -> x
        }
        canvas.drawText(string, left, middle - (paint.ascent() + paint.descent()) / 2, paint)
        return left + length
    }

    companion object {
        const val SIDE = 360f
        private const val MARGIN = 28f
        private const val PAGE = 0xFF0F1714.toInt()
        private const val FAINT = 0xFF4A5E54.toInt()
        private const val QUIET = 0xFF7D9487.toInt()
        private const val BRIGHT = 0xFFEBF2ED.toInt()
        private const val ACCENT = 0xFF8CE0AD.toInt()
        private val REGULAR = Typeface.MONOSPACE
        private val MEDIUM = Typeface.create(Typeface.MONOSPACE, 500, false)
        private val BOLD = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
    }
}

object ReplayGif {
    private const val PIXELS = 540

    /** Writes the GIF, in place of the one before. Takes a moment: not for the main thread. */
    fun write(context: Context, replay: Replay, file: File, goOn: () -> Unit = {}) {
        val painter = ReplayPainter(context, replay)
        val bitmap = Bitmap.createBitmap(PIXELS, PIXELS, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(PIXELS / ReplayPainter.SIDE, PIXELS / ReplayPainter.SIDE)
        fun picture(moment: Double) = IntArray(PIXELS * PIXELS).also {
            painter.draw(canvas, moment)
            bitmap.getPixels(it, 0, PIXELS, 0, 0, PIXELS, PIXELS)
        }
        file.outputStream().buffered().use { out ->
            // Nothing lit, half of it and all of it show every colour there is.
            val samples = listOf(0.0, replay.length - Replay.HOLD * 1.5, replay.length)
            val gif = GifWriter(out, PIXELS, PIXELS, samples.map(::picture))
            for (frame in replay.frames) {
                goOn()
                gif.add(picture(frame.moment), frame.hundredths)
            }
            gif.finish()
        }
        bitmap.recycle()
    }
}

/** The replay, playing, and under it the button that sends it as a GIF. */
@Composable
fun ReplayCard(activity: MainActivity, replay: Replay, message: String) {
    val context = LocalContext.current
    val painter = remember(replay) { ReplayPainter(context, replay) }
    // The system's "remove animations" shows the result, still.
    val still = remember { SystemSettings.Global.getFloat(context.contentResolver, SystemSettings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    var moment by remember(replay) { mutableDoubleStateOf(replay.length) }
    if (!still) LaunchedEffect(replay) {
        val began = withFrameMillis { it }
        while (true) withFrameMillis { moment = (it - began) / 1000.0 % replay.length }
    }
    var gif by remember(replay) { mutableStateOf<File?>(null) }
    var failed by remember(replay) { mutableStateOf(false) }
    LaunchedEffect(replay) {
        try {
            gif = withContext(Dispatchers.Default) {
                val folder = File(context.cacheDir, "shared").apply { mkdirs() }
                // An app may still be reading the last one: only older ones go.
                folder.listFiles()?.filter { it.lastModified() < System.currentTimeMillis() - 3_600_000 }?.forEach(File::delete)
                File(folder, "bilingual-${System.currentTimeMillis()}.gif").also { ReplayGif.write(context, replay, it) { ensureActive() } }
            }
        } catch (error: CancellationException) {
            throw error
        } catch (_: Exception) {
            // No room for the file, for one: the words can still go.
            failed = true
        }
    }
    val spoken = listOf(replay.labels.headline, replay.labels.verdict, Replay.milliseconds(replay.seconds) + " s")
        .filter { it.isNotEmpty() }.joinToString(" ")
    Canvas(Modifier.fillMaxWidth().aspectRatio(1f).clip(RoundedCornerShape(26.dp)).semantics { contentDescription = spoken }) {
        drawIntoCanvas { canvas ->
            val native = canvas.nativeCanvas
            native.save()
            native.scale(size.width / ReplayPainter.SIDE, size.width / ReplayPainter.SIDE)
            painter.draw(native, moment)
            native.restore()
        }
    }
    OutlinedButton({ activity.share(message, gif) }, Modifier.fillMaxWidth().heightIn(min = 52.dp), enabled = gif != null || failed) {
        if (gif != null || failed) Text(uiText(R.string.ui_share)) else CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
    }
}

/** A running time with its milliseconds. `seconds` is asked at every frame while it runs. */
@Composable
fun RunningTime(running: Boolean, seconds: () -> Double) {
    val latest by rememberUpdatedState(seconds)
    var shown by remember { mutableDoubleStateOf(seconds()) }
    LaunchedEffect(running) {
        shown = latest()
        while (running) withFrameMillis { shown = latest() }
    }
    Text(Replay.milliseconds(maxOf(shown, 0.0)), Modifier.clearAndSetSemantics {}, fontFamily = FontFamily.Monospace,
        fontWeight = FontWeight.SemiBold, fontSize = 38.sp,
        color = if (running) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant)
}
