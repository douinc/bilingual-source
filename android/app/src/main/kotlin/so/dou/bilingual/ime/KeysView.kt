package so.dou.bilingual.ime

import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Handler
import android.os.Looper
import android.view.MotionEvent
import android.view.View
import kotlin.math.abs
import so.dou.bilingual.core.Key
import so.dou.bilingual.core.KeyAction
import so.dou.bilingual.core.KeyIcon
import so.dou.bilingual.core.KeyRow

interface KeysListener {
    /** A finger came down on a key: the moment for the click and the tick. */
    fun keyDown(action: KeyAction)

    fun keyCommitted(action: KeyAction)

    /** The delete key is held; `count` is how many times it has repeated. */
    fun deleteRepeated(count: Int)

    fun alternateChanged()

    fun trackpadBegan()

    fun trackpadMoved(steps: Int, rows: Int)

    fun trackpadEnded()
}

/**
 * The keys: drawn on one canvas, and all their touches routed here.
 *
 * A key is typed when the finger lifts, or when the next finger lands, so fast two-thumb
 * typing keeps its order. The gaps between keys belong to the nearest key.
 *
 * The view covers the whole keyboard, the dictation bar included, so that the bubble of a
 * first-row key and a held key's accents have room above the keys; touches above the keys
 * are left to the bar underneath.
 */
class KeysView(context: Context, private val metrics: Metrics) : View(context) {
    var listener: KeysListener? = null

    /** Where the keys start, below the dictation bar. */
    private val keysTop = metrics.keysTop * resources.displayMetrics.density

    private class Placed(val key: Key, val frame: RectF, val row: Int)

    private class Touch(var key: Placed) {
        var alternates: List<String> = emptyList()
        var alternateFrames: List<RectF> = emptyList()
        var selected = 0
        var trackpad = false
        var lastX = 0f
        var lastY = 0f
        var carryX = 0f
        var carryY = 0f
        var hold: Runnable? = null
    }

    private var rows: List<KeyRow> = emptyList()
    private var placed: List<Placed> = emptyList()
    private val touches = LinkedHashMap<Int, Touch>()
    private val handler = Handler(Looper.getMainLooper())
    private var deleteCount = 0
    private var deleteRepeat: Runnable? = null
    private var trackpadOn = false

    private val density = resources.displayMetrics.density
    private fun dp(value: Float) = value * density

    private val dark: Boolean
        get() = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES

    private val keyPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val shadowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER }

    fun setRows(new: List<KeyRow>) {
        if (new == rows) return
        rows = new
        place()
        invalidate()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) = place()

    // Where the keys are

    private fun place() {
        if (width == 0 || rows.isEmpty()) return
        val side = dp(metrics.side)
        val gap = dp(6f)
        val keyHeight = dp(metrics.keyHeight)
        val rowGap = dp(metrics.rowGap)
        // Ten letters fill a row; a layout with eleven (German) has narrower keys.
        val columns = maxOf(10, rows.dropLast(1).maxOfOrNull { it.center.size } ?: 10)
        val unit = (width - 2 * side - (columns - 1) * gap) / columns
        fun widthOf(key: Key) = key.units * unit + (key.units - 1) * gap

        val out = ArrayList<Placed>()
        rows.forEachIndexed { index, row ->
            val top = keysTop + index * (keyHeight + rowGap)
            var left = side
            for (key in row.leading) {
                val w = widthOf(key)
                out += Placed(key, RectF(left, top, left + w, top + keyHeight), index)
                left += w + gap
            }
            var right = width - side
            for (key in row.trailing.reversed()) {
                val w = widthOf(key)
                out += Placed(key, RectF(right - w, top, right, top + keyHeight), index)
                right -= w + gap
            }
            val filler = row.center.singleOrNull { it.fills }
            if (filler != null) {
                out += Placed(filler, RectF(left, top, right, top + keyHeight), index)
            } else {
                val total = row.center.sumOf { widthOf(it).toDouble() }.toFloat() + (row.center.size - 1) * gap
                // In the middle of the keyboard, unless the keys at the edges are in the way.
                var x = (width - total) / 2
                if (x < left || x + total > right) x = left + (right - left - total) / 2
                for (key in row.center) {
                    val w = widthOf(key)
                    out += Placed(key, RectF(x, top, x + w, top + keyHeight), index)
                    x += w + gap
                }
            }
        }
        placed = out
    }

    /** The key a touch belongs to: the nearest one in the nearest row. */
    private fun keyAt(x: Float, y: Float): Placed? {
        if (placed.isEmpty()) return null
        val step = dp(metrics.keyHeight + metrics.rowGap)
        val row = ((y - keysTop + dp(metrics.rowGap) / 2) / step).toInt().coerceIn(0, rows.size - 1)
        return placed.filter { it.row == row }.minByOrNull {
            when {
                x < it.frame.left -> it.frame.left - x
                x > it.frame.right -> x - it.frame.right
                else -> 0f
            }
        }
    }

    // Touches

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                val index = event.actionIndex
                // Above the keys is the dictation bar's.
                if (event.getY(index) < keysTop - dp(metrics.barGap) / 2) {
                    return event.actionMasked != MotionEvent.ACTION_DOWN
                }
                down(event.getPointerId(index), event.getX(index), event.getY(index))
            }
            MotionEvent.ACTION_MOVE ->
                for (index in 0 until event.pointerCount) {
                    move(event.getPointerId(index), event.getX(index), event.getY(index))
                }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> up(event.getPointerId(event.actionIndex))
            MotionEvent.ACTION_CANCEL -> {
                for (id in touches.keys.toList()) release(id, commit = false)
            }
        }
        return true
    }

    private fun down(id: Int, x: Float, y: Float) {
        // The finger before this one has typed its key.
        for (other in touches.keys.toList()) {
            val touch = touches[other] ?: continue
            if (touch.key.key.isCharacter || touch.key.key.action == KeyAction.Space) release(other, commit = true)
        }
        val key = keyAt(x, y) ?: return
        val touch = Touch(key)
        touch.lastX = x
        touch.lastY = y
        touches[id] = touch
        listener?.keyDown(key.key.action)
        begin(touch)
        invalidate()
    }

    /** A finger is newly on this key. */
    private fun begin(touch: Touch) {
        touch.hold?.let(handler::removeCallbacks)
        touch.hold = null
        val key = touch.key.key
        when {
            key.action == KeyAction.Delete -> {
                listener?.keyCommitted(KeyAction.Delete)
                deleteCount = 0
                scheduleDelete(400)
            }
            key.action == KeyAction.Space ->
                touch.hold = Runnable { startTrackpad(touch) }.also { handler.postDelayed(it, 350) }
            key.alternates.isNotEmpty() ->
                touch.hold = Runnable { showAlternates(touch) }.also { handler.postDelayed(it, 400) }
        }
    }

    private fun move(id: Int, x: Float, y: Float) {
        val touch = touches[id] ?: return
        if (touch.trackpad) {
            // A character for every 9 dp sideways, a line for every 26 dp up or down.
            touch.carryX += x - touch.lastX
            touch.carryY += y - touch.lastY
            touch.lastX = x
            touch.lastY = y
            val steps = (touch.carryX / dp(9f)).toInt()
            val lines = (touch.carryY / dp(26f)).toInt()
            touch.carryX -= steps * dp(9f)
            touch.carryY -= lines * dp(26f)
            if (steps != 0 || lines != 0) listener?.trackpadMoved(steps, lines)
            return
        }
        if (touch.alternates.isNotEmpty()) {
            val selected =
                touch.alternateFrames.indices.minByOrNull { abs(touch.alternateFrames[it].centerX() - x) } ?: 0
            if (selected != touch.selected) {
                touch.selected = selected
                listener?.alternateChanged()
                invalidate()
            }
            return
        }
        val key = keyAt(x, y) ?: return
        if (key !== touch.key) {
            // The finger slid on to another key: that one is typed.
            if (touch.key.key.action == KeyAction.Delete) stopDelete()
            touch.key = key
            begin(touch)
            invalidate()
        }
    }

    private fun up(id: Int) = release(id, commit = true)

    private fun release(id: Int, commit: Boolean) {
        val touch = touches.remove(id) ?: return
        touch.hold?.let(handler::removeCallbacks)
        val key = touch.key.key
        when {
            touch.trackpad -> {
                trackpadOn = false
                listener?.trackpadEnded()
            }
            key.action == KeyAction.Delete -> stopDelete()
            !commit -> {}
            touch.alternates.isNotEmpty() -> listener?.keyCommitted(KeyAction.Character(touch.alternates[touch.selected]))
            else -> listener?.keyCommitted(key.action)
        }
        invalidate()
    }

    private fun scheduleDelete(delay: Long) {
        val repeat = Runnable {
            deleteCount += 1
            listener?.deleteRepeated(deleteCount)
            // Faster the longer it is held, and then whole words at a slower beat.
            scheduleDelete(if (deleteCount < 6) 90 else if (deleteCount < 18) 60 else if (deleteCount < 24) 40 else 180)
        }
        deleteRepeat = repeat
        handler.postDelayed(repeat, delay)
    }

    private fun stopDelete() {
        deleteRepeat?.let(handler::removeCallbacks)
        deleteRepeat = null
    }

    private fun startTrackpad(touch: Touch) {
        // Only with the space bar alone under a finger.
        if (touches.size != 1) return
        touch.trackpad = true
        touch.carryX = 0f
        touch.carryY = 0f
        trackpadOn = true
        listener?.trackpadBegan()
        invalidate()
    }

    private fun showAlternates(touch: Touch) {
        val key = touch.key
        val all = key.key.alternates
        val cell = maxOf(key.frame.width(), dp(34f))
        val total = cell * all.size
        // Over the key, as far as the keyboard's edges allow.
        val left = (key.frame.centerX() - cell / 2).coerceIn(dp(2f), maxOf(dp(2f), width - dp(2f) - total))
        val bottom = key.frame.top - dp(6f)
        val top = bottom - key.frame.height()
        touch.alternates = all
        touch.alternateFrames = all.indices.map { RectF(left + it * cell, top, left + (it + 1) * cell, bottom) }
        // The one nearest the finger is the first offered.
        touch.selected = touch.alternateFrames.indices.minByOrNull { abs(touch.alternateFrames[it].centerX() - key.frame.centerX()) } ?: 0
        listener?.alternateChanged()
        invalidate()
    }

    override fun onDetachedFromWindow() {
        super.onDetachedFromWindow()
        stopDelete()
        touches.values.forEach { it.hold?.let(handler::removeCallbacks) }
        touches.clear()
        trackpadOn = false
    }

    // Drawing

    override fun onDraw(canvas: Canvas) {
        val dark = dark
        val letter = if (dark) Color.argb(66, 255, 255, 255) else Color.WHITE
        val special = if (dark) Color.argb(31, 255, 255, 255) else Color.argb(71, 128, 128, 128)
        val pressed = if (dark) Color.argb(102, 255, 255, 255) else Color.argb(31, 128, 128, 128)
        val ink = if (dark) Color.WHITE else Color.rgb(20, 20, 22)
        val compact = metrics.keyHeight < 30f
        val radius = dp(if (compact) 6f else 8f)
        shadowPaint.color = Color.argb(if (dark) 0 else 56, 0, 0, 0)
        val held = touches.values.map { it.key }

        for (item in placed) {
            val key = item.key
            val frame = item.frame
            val down = held.any { it === item }
            canvas.drawRoundRect(frame.left, frame.top + dp(1f), frame.right, frame.bottom + dp(1f), radius, radius, shadowPaint)
            keyPaint.color = when {
                key.isCharacter -> letter
                down -> pressed
                key.action == KeyAction.Space || key.icon == KeyIcon.SHIFT_ON || key.icon == KeyIcon.CAPS_LOCK -> letter
                else -> special
            }
            canvas.drawRoundRect(frame, radius, radius, keyPaint)
            // While the space bar moves the cursor the keys say nothing.
            if (trackpadOn) continue
            textPaint.color = ink
            val icon = key.icon
            if (icon != null) {
                glyph(icon).draw(canvas, frame, dp(if (compact) 19f else 23f), textPaint)
            } else {
                textPaint.typeface = Typeface.DEFAULT
                textPaint.textSize =
                    when {
                        !key.isCharacter -> dp(16f)
                        key.label.firstOrNull()?.isLowerCase() == true -> dp(25f)
                        else -> dp(22f)
                    }
                if (compact) textPaint.textSize *= 0.85f
                if (key.action == KeyAction.Space) textPaint.color = if (dark) Color.argb(150, 255, 255, 255) else Color.argb(130, 20, 20, 22)
                fit(key.label, frame.width() - dp(6f))
                canvas.drawText(key.label, frame.centerX(), baseline(frame), textPaint)
            }
        }

        // What a finger covers is shown above it.
        val bubble = if (dark) Color.rgb(107, 107, 110) else Color.WHITE
        for (touch in touches.values) {
            val key = touch.key
            if (touch.trackpad || !key.key.isCharacter) continue
            keyPaint.color = bubble
            shadowPaint.color = Color.argb(64, 0, 0, 0)
            if (touch.alternates.isNotEmpty()) {
                val first = touch.alternateFrames.first()
                val last = touch.alternateFrames.last()
                val box = RectF(first.left, first.top, last.right, last.bottom)
                canvas.drawRoundRect(box.left, box.top + dp(1.5f), box.right, box.bottom + dp(1.5f), radius, radius, shadowPaint)
                canvas.drawRoundRect(box, radius, radius, keyPaint)
                touch.alternates.forEachIndexed { index, text ->
                    val cell = touch.alternateFrames[index]
                    if (index == touch.selected) {
                        keyPaint.color = Color.rgb(0, 122, 255)
                        canvas.drawRoundRect(cell.left + dp(2f), cell.top + dp(2f), cell.right - dp(2f), cell.bottom - dp(2f), radius, radius, keyPaint)
                        keyPaint.color = bubble
                    }
                    textPaint.color = if (index == touch.selected) Color.WHITE else ink
                    textPaint.textSize = dp(24f)
                    canvas.drawText(text, cell.centerX(), baseline(cell), textPaint)
                }
            } else {
                val w = maxOf(key.frame.width() + dp(16f), dp(48f))
                val left = (key.frame.centerX() - w / 2).coerceIn(dp(1f), width - dp(1f) - w)
                val box = RectF(left, maxOf(0f, key.frame.top - dp(54f)), left + w, key.frame.top - dp(4f))
                canvas.drawRoundRect(box.left, box.top + dp(1.5f), box.right, box.bottom + dp(1.5f), radius, radius, shadowPaint)
                canvas.drawRoundRect(box, radius, radius, keyPaint)
                textPaint.color = ink
                textPaint.textSize = dp(34f)
                canvas.drawText(key.key.label, box.centerX(), baseline(box), textPaint)
            }
        }
    }

    private fun glyph(icon: KeyIcon): Icon =
        when (icon) {
            KeyIcon.SHIFT -> Icon.SHIFT
            KeyIcon.SHIFT_ON -> Icon.SHIFT_ON
            KeyIcon.CAPS_LOCK -> Icon.CAPS_LOCK
            KeyIcon.DELETE -> Icon.DELETE
            KeyIcon.RETURN -> Icon.RETURN
        }

    /** A label too wide for its key gets smaller. */
    private fun fit(text: String, room: Float) {
        val wide = textPaint.measureText(text)
        if (wide > room) textPaint.textSize = maxOf(textPaint.textSize * room / wide, dp(10f))
    }

    private fun baseline(frame: RectF): Float = frame.centerY() - (textPaint.ascent() + textPaint.descent()) / 2
}
