package so.dou.bilingual

import android.content.Context
import android.content.res.Configuration
import androidx.annotation.StringRes
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.util.Locale

/** Shared by Compose, the IME and background services. Never change Locale.getDefault(). */
object InterfaceLanguage {
    val choices = listOf("en", "ko", "ja", "zh-Hans", "zh-Hant", "es", "fr", "de", "it", "pt", "nl", "ar", "el", "pl", "vi")
    private const val preference = "interfaceLanguage"
    private lateinit var app: Context
    @Volatile private lateinit var localized: Context
    var selection by mutableStateOf("")
        private set

    fun init(context: Context) {
        app = context.applicationContext
        val saved = app.getSharedPreferences("settings", Context.MODE_PRIVATE).getString(preference, "").orEmpty()
        selection = saved.takeIf { it in choices }.orEmpty()
        refresh()
    }

    fun refresh() {
        localized = if (selection.isEmpty()) app else app.createConfigurationContext(
            Configuration().apply { setLocale(Locale.forLanguageTag(selection)) }
        )
    }

    fun select(tag: String) {
        require(tag.isEmpty() || tag in choices)
        app.getSharedPreferences("settings", Context.MODE_PRIVATE).edit().putString(preference, tag).apply()
        selection = tag
        refresh()
    }

    fun title(tag: String): String {
        if (tag.isEmpty()) return uiText(R.string.ui_follow_device_language)
        val locale = Locale.forLanguageTag(tag)
        return locale.getDisplayName(locale).replaceFirstChar { it.titlecase(locale) }
    }

    fun text(@StringRes id: Int): String = localized.getString(id)
}

fun uiText(@StringRes id: Int): String = InterfaceLanguage.text(id)
