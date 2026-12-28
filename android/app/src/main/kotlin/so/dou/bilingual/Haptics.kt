package so.dou.bilingual

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.view.HapticFeedbackConstants
import android.view.View

/** How strongly keys and buttons tap back. */
enum class HapticStrength { OFF, LIGHT, MEDIUM, STRONG }

object Haptics {
    /** One tap. Medium is the phone's own tap for a key; the others are a weaker and a stronger one. */
    fun tap(view: View, strength: HapticStrength = Settings.hapticStrength) {
        when (strength) {
            HapticStrength.OFF -> {}
            HapticStrength.MEDIUM -> view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
            HapticStrength.LIGHT, HapticStrength.STRONG -> vibrate(view.context, strength == HapticStrength.STRONG)
        }
    }

    @Suppress("DEPRECATION")
    private fun vibrate(context: Context, strong: Boolean) {
        val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator ?: return
        val effect =
            if (Build.VERSION.SDK_INT >= 29) {
                VibrationEffect.createPredefined(if (strong) VibrationEffect.EFFECT_HEAVY_CLICK else VibrationEffect.EFFECT_TICK)
            } else {
                VibrationEffect.createOneShot(if (strong) 25 else 8, if (strong) 255 else 60)
            }
        // As touch feedback, so the phone's own switch for that still counts.
        if (Build.VERSION.SDK_INT >= 33) {
            vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
        } else {
            vibrator.vibrate(effect, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).build())
        }
    }
}
