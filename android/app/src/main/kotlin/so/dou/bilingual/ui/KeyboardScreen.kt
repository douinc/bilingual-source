package so.dou.bilingual.ui

import so.dou.bilingual.uiText
import so.dou.bilingual.R
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import android.graphics.Paint
import android.graphics.RectF
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material3.IconButton
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.LayoutDirection
import so.dou.bilingual.HapticStrength
import so.dou.bilingual.Haptics
import so.dou.bilingual.core.BarButton
import so.dou.bilingual.core.BarPlacement
import so.dou.bilingual.core.BarSide
import so.dou.bilingual.core.on
import so.dou.bilingual.ime.icon
import so.dou.bilingual.Settings
import so.dou.bilingual.InterfaceLanguage
import so.dou.bilingual.core.Language

/** The keyboard's two languages and how its keys behave. The keyboard reads these each time it appears. */
@Composable
fun KeyboardScreen(navigate: (Page) -> Unit) {
    var pair by remember { mutableStateOf(Settings.languages) }
    Column(
        Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Section(uiText(R.string.ui_languages)) {
            LanguageRows(pair) {
                pair = it
                Settings.languages = it
            }
            Text(
                pair.typingGuide + " " + uiText(R.string.ui_the_keyboard_remembers_your_last_choice),
                style = MaterialTheme.typography.bodySmall,
            )
        }
        Section(uiText(R.string.ui_keys)) {
            var strength by remember { mutableStateOf(Settings.hapticStrength) }
            val view = LocalView.current
            Choice(uiText(R.string.ui_haptics), strength, HapticStrength.entries, { it.title }) {
                strength = it
                Settings.hapticStrength = it
                // Let the choice be felt.
                Haptics.tap(view, it)
            }
            Toggle(uiText(R.string.ui_key_sounds), uiText(R.string.ui_follow_the_phone_s_touch_sounds_setting), { Settings.keyClicks }) { Settings.keyClicks = it }
            Toggle(uiText(R.string.ui_automatic_capitals), null, { Settings.autoCapitalize }) { Settings.autoCapitalize = it }
            Toggle(uiText(R.string.ui_double_space_for_a_full_stop), null, { Settings.periodShortcut }) { Settings.periodShortcut = it }
            Text(
                uiText(R.string.ui_key_help),
                style = MaterialTheme.typography.bodySmall,
            )
        }
        Section(uiText(R.string.ui_bar_buttons)) {
            var buttons by remember { mutableStateOf(Settings.barButtons) }
            fun save(new: List<BarPlacement>) {
                buttons = new
                Settings.barButtons = new
            }
            BarPreview(buttons)
            buttons.forEachIndexed { index, item ->
                fun swap(other: Int) = save(buttons.toMutableList().also { it[index] = buttons[other]; it[other] = item })
                Choice(
                    item.button.title, item.side, BarSide.entries, { it.title },
                    trailing = {
                        IconButton({ swap(index - 1) }, enabled = index > 0) {
                            Icon(Icons.Rounded.KeyboardArrowUp, uiText(R.string.ui_move_up) + ": " + item.button.title)
                        }
                        IconButton({ swap(index + 1) }, enabled = index < buttons.lastIndex) {
                            Icon(Icons.Rounded.KeyboardArrowDown, uiText(R.string.ui_move_down) + ": " + item.button.title)
                        }
                    },
                ) { side -> save(buttons.map { if (it.button == item.button) it.copy(side = side) else it }) }
            }
            TextButton({ navigate(Page.Phrases) }) { Text(uiText(R.string.ui_saved_phrases)) }
            Text(uiText(R.string.ui_bar_buttons_help), style = MaterialTheme.typography.bodySmall)
        }
    }
}

private val BarButton.title: String
    get() = uiText(
        when (this) {
            BarButton.PASTE -> R.string.ui_paste
            BarButton.DICTIONARY -> R.string.ui_add_to_dictionary
            BarButton.PHRASES -> R.string.ui_saved_phrases
        }
    )

private val BarSide.title: String
    get() = uiText(
        when (this) {
            BarSide.LEFT -> R.string.ui_left
            BarSide.RIGHT -> R.string.ui_right
            BarSide.OFF -> R.string.ui_off
        }
    )

private val HapticStrength.title: String
    get() = uiText(
        when (this) {
            HapticStrength.OFF -> R.string.ui_off
            HapticStrength.LIGHT -> R.string.ui_light
            HapticStrength.MEDIUM -> R.string.ui_medium
            HapticStrength.STRONG -> R.string.ui_strong
        }
    )

/** The row above the keys as it will look. */
@Composable
private fun BarPreview(buttons: List<BarPlacement>) {
    val colors = MaterialTheme.colorScheme
    @Composable
    fun circles(side: BarSide) {
        for (button in buttons.on(side)) {
            Canvas(Modifier.size(30.dp).background(colors.secondaryContainer, CircleShape)) {
                val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = colors.onSecondaryContainer.toArgb() }
                button.icon.draw(drawContext.canvas.nativeCanvas, RectF(0f, 0f, size.width, size.height), 17.dp.toPx(), paint)
            }
        }
    }
    // Left is left in every language.
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Row(
            Modifier.fillMaxWidth().clearAndSetSemantics {},
            horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            circles(BarSide.LEFT)
            Box(Modifier.weight(1f).height(36.dp).background(colors.secondaryContainer, CircleShape), Alignment.Center) {
                Text(uiText(R.string.ui_dictate), color = colors.onSecondaryContainer, style = MaterialTheme.typography.labelLarge)
            }
            circles(BarSide.RIGHT)
        }
    }
}

/** A row that opens a menu of choices. */
@Composable
private fun <T> Choice(
    title: String, current: T, choices: List<T>, name: (T) -> String, trailing: @Composable () -> Unit = {}, choose: (T) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(title, Modifier.weight(1f))
        Box {
            TextButton({ open = true }) {
                Text(name(current))
                Icon(Icons.Rounded.KeyboardArrowDown, null)
            }
            DropdownMenu(open, { open = false }) {
                for (choice in choices) {
                    DropdownMenuItem({ Text(name(choice)) }, {
                        open = false
                        choose(choice)
                    })
                }
            }
        }
        trailing()
    }
}

@Composable
fun LanguagePicker(current: Language, choose: (Language) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        TextButton(onClick = { open = true }) {
            Text(current.displayName)
            Icon(Icons.Rounded.KeyboardArrowDown, null)
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            for (language in Language.entries) {
                DropdownMenuItem(
                    text = { Text(language.displayName) },
                    onClick = {
                        open = false
                        choose(language)
                    },
                )
            }
        }
    }
}

@Composable
fun InterfacePicker() {
    var expanded by remember { mutableStateOf(false) }
    Box {
        TextButton(onClick = { expanded = true }, modifier = Modifier.fillMaxWidth()) {
            Text(uiText(R.string.ui_app_language), Modifier.weight(1f))
            Text(InterfaceLanguage.title(InterfaceLanguage.selection))
            Icon(Icons.Rounded.KeyboardArrowDown, null)
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            for (tag in listOf("") + InterfaceLanguage.choices) {
                DropdownMenuItem(text = { Text(InterfaceLanguage.title(tag)) }, onClick = {
                    expanded = false
                    InterfaceLanguage.select(tag)
                })
            }
        }
    }
}
