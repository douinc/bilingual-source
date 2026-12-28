package so.dou.bilingual.ime

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF

/** The few drawings the keyboard needs, as strokes on a 24 by 24 grid. */
enum class Icon {
    SHIFT, SHIFT_ON, CAPS_LOCK, DELETE, RETURN, MIC, MIC_OFF, CLOSE, UNDO, PASTE, CHECK, BOOK, PHRASES, KEYBOARD;

    /** Draws it centred in `box`, `size` wide, in the paint's colour. */
    fun draw(canvas: Canvas, box: RectF, size: Float, paint: Paint) {
        val scale = size / 24f
        val stroke = Paint(paint).apply {
            style = Paint.Style.STROKE
            strokeWidth = 1.8f
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        val fill = Paint(paint).apply { style = Paint.Style.FILL }
        canvas.save()
        canvas.translate(box.centerX() - size / 2, box.centerY() - size / 2)
        canvas.scale(scale, scale)
        when (this) {
            SHIFT, SHIFT_ON, CAPS_LOCK -> {
                val arrow = Path().apply {
                    moveTo(12f, 3.5f); lineTo(20f, 12f); lineTo(15.5f, 12f)
                    lineTo(15.5f, if (this@Icon == CAPS_LOCK) 16f else 19.5f)
                    lineTo(8.5f, if (this@Icon == CAPS_LOCK) 16f else 19.5f)
                    lineTo(8.5f, 12f); lineTo(4f, 12f); close()
                }
                if (this != SHIFT) canvas.drawPath(arrow, fill)
                canvas.drawPath(arrow, stroke)
                if (this == CAPS_LOCK) canvas.drawRoundRect(8.5f, 18.5f, 15.5f, 20.5f, 0.8f, 0.8f, fill)
            }
            DELETE -> {
                val body = Path().apply {
                    moveTo(8.5f, 5.5f); lineTo(21f, 5.5f); lineTo(21f, 18.5f); lineTo(8.5f, 18.5f)
                    lineTo(2.5f, 12f); close()
                }
                canvas.drawPath(body, stroke)
                canvas.drawLine(11.5f, 9.5f, 16.5f, 14.5f, stroke)
                canvas.drawLine(16.5f, 9.5f, 11.5f, 14.5f, stroke)
            }
            RETURN -> {
                val path = Path().apply {
                    moveTo(19f, 6f); lineTo(19f, 13f); lineTo(5.5f, 13f)
                    moveTo(9.5f, 9f); lineTo(5.5f, 13f); lineTo(9.5f, 17f)
                }
                canvas.drawPath(path, stroke)
            }
            MIC, MIC_OFF -> {
                canvas.drawRoundRect(9f, 3f, 15f, 14f, 3f, 3f, fill)
                canvas.drawArc(6f, 6f, 18f, 17.5f, 0f, 180f, false, stroke)
                canvas.drawLine(12f, 17.5f, 12f, 21f, stroke)
                if (this == MIC_OFF) canvas.drawLine(4.5f, 3.5f, 19.5f, 20.5f, stroke.apply { strokeWidth = 2.2f })
            }
            CLOSE -> {
                canvas.drawLine(7f, 7f, 17f, 17f, stroke)
                canvas.drawLine(17f, 7f, 7f, 17f, stroke)
            }
            UNDO -> {
                val path = Path().apply {
                    moveTo(8f, 5f); lineTo(4f, 9f); lineTo(8f, 13f)
                    moveTo(4f, 9f); lineTo(14f, 9f)
                    arcTo(9f, 9f, 19f, 19f, -90f, 180f, false)
                    lineTo(9f, 19f)
                }
                canvas.drawPath(path, stroke)
            }
            CHECK -> {
                canvas.drawLine(5f, 12.5f, 10f, 17.5f, stroke)
                canvas.drawLine(10f, 17.5f, 19f, 7f, stroke)
            }
            BOOK -> {
                // A closed book: the cover, its spine, and a plus.
                canvas.drawRoundRect(5f, 3.5f, 19f, 20.5f, 2f, 2f, stroke)
                canvas.drawLine(8f, 3.5f, 8f, 20.5f, stroke)
                canvas.drawLine(13.5f, 9f, 13.5f, 15f, stroke)
                canvas.drawLine(10.5f, 12f, 16.5f, 12f, stroke)
            }
            PHRASES -> {
                // Lines of text beside a bar, as a quotation is set.
                canvas.drawLine(5f, 5f, 5f, 19f, stroke)
                canvas.drawLine(9.5f, 7f, 19.5f, 7f, stroke)
                canvas.drawLine(9.5f, 12f, 19.5f, 12f, stroke)
                canvas.drawLine(9.5f, 17f, 15.5f, 17f, stroke)
            }
            KEYBOARD -> {
                canvas.drawRoundRect(2.5f, 6f, 21.5f, 18f, 2f, 2f, stroke)
                for (x in listOf(6.5f, 10.2f, 13.8f, 17.5f)) canvas.drawCircle(x, 10f, 0.9f, fill)
                canvas.drawLine(8f, 14.5f, 16f, 14.5f, stroke)
            }
            PASTE -> {
                // A clipboard: the board, its clip, and two lines of text.
                canvas.drawRoundRect(5.5f, 5f, 18.5f, 20.5f, 2f, 2f, stroke)
                canvas.drawRoundRect(9f, 3f, 15f, 6.5f, 1f, 1f, fill)
                canvas.drawLine(9f, 11.5f, 15f, 11.5f, stroke)
                canvas.drawLine(9f, 15.5f, 13.5f, 15.5f, stroke)
            }
        }
        canvas.restore()
    }
}
