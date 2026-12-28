package so.dou.bilingual.ui

import so.dou.bilingual.uiText
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import so.dou.bilingual.R
import so.dou.bilingual.Settings
import so.dou.bilingual.core.LanguageMode
import so.dou.bilingual.speech.Dictation
import so.dou.bilingual.speech.ModelDownload
import so.dou.bilingual.speech.SpeechModel

@Composable
fun HomeScreen(activity: MainActivity, navigate: (Page) -> Unit) {
    val colors = MaterialTheme.colorScheme
    val focus = LocalFocusManager.current
    var focused by remember { mutableStateOf(false) }
    var confirmClear by rememberSaveable { mutableStateOf(false) }
    val revision = activity.revision
    val steps = remember(revision) { setupSteps(activity).filterNot { it.done } }
    val pair = remember { Settings.languages }
    val state = Dictation.state
    val idle = state == Dictation.State.IDLE
    val blocked = remember(revision) { Dictation.blocker != null }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            GardenTitle("Bilingual", Modifier.weight(1f))
            FilledTonalIconButton({ navigate(Page.Settings) }, enabled = idle) {
                Icon(Icons.Outlined.Settings, uiText(R.string.ui_settings))
            }
        }
        GardenPanel {
            Row(Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 10.dp),
                horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                FilledTonalButton({ navigate(Page.Keyboard) }, Modifier.weight(1f, fill = false),
                    enabled = idle, contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)) {
                    Icon(painterResource(R.drawable.ic_language), null, Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(pair.joinToString(" · ") { it.displayName })
                    Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, Modifier.size(18.dp))
                }
                if (focused) TextButton({ focus.clearFocus() }) { Text(uiText(R.string.ui_done)) }
            }
            BasicTextField(
                value = activity.result, onValueChange = activity::editDraft,
                modifier = Modifier.fillMaxWidth().onFocusChanged { focused = it.isFocused }.padding(20.dp),
                minLines = 3, maxLines = 8,
                textStyle = MaterialTheme.typography.titleLarge.copy(color = colors.onSurface),
                cursorBrush = SolidColor(colors.primary),
                decorationBox = { field ->
                    Box {
                        if (activity.result.isEmpty()) Text(uiText(R.string.ui_write_or_dictate_here),
                            style = MaterialTheme.typography.titleLarge, color = colors.onSurfaceVariant)
                        field()
                    }
                },
            )
            if (activity.result.isNotEmpty()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 10.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                    TextButton({ activity.copy(activity.result) }) {
                        Icon(painterResource(R.drawable.ic_copy), null, Modifier.size(18.dp))
                        Text(" " + uiText(R.string.ui_copy))
                    }
                    TextButton({ confirmClear = true }, enabled = idle) { Text(uiText(R.string.ui_new_note)) }
                }
            } else if (!focused) Meadow()
            HorizontalDivider()
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (state == Dictation.State.RECORDING) {
                    LinearProgressIndicator(progress = { Dictation.level }, modifier = Modifier.fillMaxWidth())
                    if (Dictation.partial.isNotBlank()) Text(Dictation.partial)
                }
                activity.failure?.let { Text(it, color = colors.error) }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(when (state) {
                            Dictation.State.RECORDING -> uiText(R.string.ui_listening) + " · ${Dictation.elapsedSeconds}s"
                            Dictation.State.TRANSCRIBING -> uiText(R.string.ui_transcribing_status)
                            else -> if (blocked) uiText(R.string.ui_finish_setup) else uiText(R.string.ui_ready_to_dictate)
                        }, color = colors.primary, fontWeight = FontWeight.SemiBold)
                        Caption(uiText(R.string.ui_on_this_device))
                    }
                    Button(onClick = { focus.clearFocus(); activity.toggleDictation() },
                        enabled = !blocked && state != Dictation.State.TRANSCRIBING,
                        colors = ButtonDefaults.buttonColors(containerColor = if (idle) colors.primary else colors.error)) {
                        Icon(painterResource(if (idle) R.drawable.ic_mic else R.drawable.ic_stop), null, Modifier.size(20.dp))
                        Text(if (idle) " " + uiText(R.string.ui_dictate) else if (state == Dictation.State.RECORDING) " " + uiText(R.string.ui_stop) else " " + uiText(R.string.ui_working_status))
                    }
                }
            }
        }
        // What Learnmoji asks next.
        val nextEmoji = remember { learnQueue().firstOrNull() }
        GardenPanel {
            Destination(R.drawable.ic_book, uiText(R.string.ui_dictionary), enabled = idle) { navigate(Page.Dictionary) }
            HorizontalDivider()
            Destination(R.drawable.ic_emoji, uiText(R.string.ui_emoji),
                listOfNotNull(nextEmoji, uiText(R.string.ui_learnmoji)).joinToString(" "), enabled = idle) { navigate(Page.Emoji) }
            HorizontalDivider()
            Destination(R.drawable.ic_bolt, uiText(R.string.ui_speed_challenge), enabled = idle) { navigate(Page.Speed) }
        }
        if (steps.isNotEmpty()) Section(uiText(R.string.ui_finish_setup)) {
            for (step in steps) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(step.title, fontWeight = FontWeight.Medium)
                        step.detail?.let { Caption(it) }
                    }
                    step.action?.let { TextButton(it) { Text(step.button) } }
                }
                step.progress?.let { LinearProgressIndicator(progress = { it }, modifier = Modifier.fillMaxWidth()) }
            }
        }
    }
    if (confirmClear) AlertDialog(onDismissRequest = { confirmClear = false },
        title = { Text(uiText(R.string.ui_clear_this_draft)) },
        confirmButton = { TextButton({ activity.clearResult(); confirmClear = false }) { Text(uiText(R.string.ui_clear_draft)) } },
        dismissButton = { TextButton({ confirmClear = false }) { Text(uiText(R.string.ui_cancel)) } })
}

@Composable
fun SettingsScreen(activity: MainActivity, navigate: (Page) -> Unit) {
    val uriHandler = androidx.compose.ui.platform.LocalUriHandler.current
    val pair = Settings.languages
    var mode by remember { mutableStateOf(Settings.languageMode) }
    Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)) {
        GardenPanel {
            InterfacePicker()
            HorizontalDivider()
            Destination(R.drawable.ic_keyboard, uiText(R.string.ui_keyboard), pair.joinToString(" · ") { it.displayName }) { navigate(Page.Keyboard) }
            HorizontalDivider()
            Destination(R.drawable.ic_replay, uiText(R.string.ui_replay_onboarding)) { navigate(Page.Replay) }
            HorizontalDivider()
            TextButton(onClick = { uriHandler.openUri("https://bilingual.dou.so/privacy/") }) { Text(uiText(R.string.ui_privacy_policy)) }
            HorizontalDivider()
            TextButton(onClick = { uriHandler.openUri("https://github.com/douinc/bilingual-source") }) { Text(uiText(R.string.ui_source_code_and_licenses)) }
        }
        Section(uiText(R.string.ui_speech_model)) {
            key(activity.revision) {
                SpeechModel.entries.forEachIndexed { index, model ->
                    if (index > 0) HorizontalDivider()
                    ModelRow(model)
                }
            }
        }
        Section(uiText(R.string.ui_speech)) {
            for (choice in LanguageMode.choices(pair)) {
                TextButton(onClick = { mode = choice; Settings.languageMode = choice }, modifier = Modifier.fillMaxWidth()) {
                    Text(choice.title(pair), Modifier.weight(1f))
                    if (choice == mode) Icon(Icons.Outlined.Check, uiText(R.string.ui_selected))
                }
            }
            HorizontalDivider()
            Toggle(uiText(R.string.ui_tidy_transcript), uiText(R.string.ui_leave_out_fillers_and_false_starts), { Settings.cleanTranscript }) { Settings.cleanTranscript = it }
            Toggle(uiText(R.string.ui_end_with_a_full_stop), uiText(R.string.ui_off_chat_messages_end_without_one), { Settings.finalFullStop }) { Settings.finalFullStop = it }
            Toggle(uiText(R.string.ui_show_text_while_speaking), uiText(R.string.ui_uses_more_battery_while_recording), { Settings.liveText }) { Settings.liveText = it }
        }
    }
}

@Composable
private fun ModelRow(model: SpeechModel) {
    val store = Dictation.store(model)
    val download = ModelDownload.state
    val mine = ModelDownload.model == model
    val idle = Dictation.state == Dictation.State.IDLE
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(model.title, Modifier.weight(1f), fontWeight = FontWeight.Medium)
        Text("${store.totalBytes / 1_000_000} MB", style = MaterialTheme.typography.bodySmall)
    }
    if (model == SpeechModel.TINY) {
        Text(uiText(R.string.ui_experimental), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.tertiary)
    }
    Caption(uiText(if (model == SpeechModel.TINY) R.string.ui_tinyasr_summary else R.string.ui_nano_summary))
    if (mine && download is ModelDownload.State.Failed) Text(download.message, color = MaterialTheme.colorScheme.error)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
        if (mine && download is ModelDownload.State.Running) {
            LinearProgressIndicator(progress = { download.done.toFloat() / download.total }, modifier = Modifier.weight(1f))
            TextButton({ ModelDownload.cancel() }) { Text(uiText(R.string.ui_stop)) }
        } else if (!store.isDownloaded) {
            FilledTonalButton({ ModelDownload.start(model) }, enabled = download !is ModelDownload.State.Running) {
                Text(uiText(R.string.ui_download))
            }
        } else {
            if (model == Settings.speechModel) Text(uiText(R.string.ui_in_use), color = MaterialTheme.colorScheme.primary)
            else Button({ Dictation.use(model) }, enabled = idle) { Text(uiText(R.string.ui_use)) }
            TextButton({ Dictation.delete(model) }, enabled = idle) { Text(uiText(R.string.ui_delete)) }
        }
    }
}

@Composable
fun Caption(text: String) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

private class Step(
    val title: String,
    val done: Boolean,
    val detail: String? = null,
    val button: String = "",
    val progress: Float? = null,
    val action: (() -> Unit)? = null,
)

private fun setupSteps(activity: MainActivity): List<Step> {
    val megabytes = Dictation.store.totalBytes / 1_000_000
    val download = ModelDownload.state.takeIf { ModelDownload.model == Settings.speechModel }
    val model =
        when {
            Dictation.store.isDownloaded -> Step(uiText(R.string.ui_speech_model), done = true)
            download is ModelDownload.State.Running ->
                Step(
                    uiText(R.string.ui_speech_model), done = false,
                    detail = "${download.done / 1_000_000} / ${download.total / 1_000_000} MB",
                    button = uiText(R.string.ui_stop), progress = download.done.toFloat() / download.total,
                ) { ModelDownload.cancel() }
            else ->
                Step(
                    uiText(R.string.ui_speech_model), done = false,
                    detail = (download as? ModelDownload.State.Failed)?.message ?: uiText(R.string.ui_download_over_wi_fi) + " ($megabytes MB)",
                    button = uiText(R.string.ui_download),
                ) { ModelDownload.start() }
        }
    val enabled = activity.keyboardEnabled
    return listOf(
        Step(uiText(R.string.ui_turn_the_keyboard_on), enabled, uiText(R.string.ui_in_the_system_s_list_of_keyboards), uiText(R.string.ui_open)) {
            activity.openKeyboardSettings()
        },
        Step(uiText(R.string.ui_choose_bilingual), !enabled || activity.keyboardSelected, uiText(R.string.ui_choose_bilingual_as_the_keyboard_in_use), uiText(R.string.ui_choose)) {
            activity.chooseKeyboard()
        },
        Step(uiText(R.string.ui_allow_the_microphone), activity.microphoneAllowed, uiText(R.string.ui_used_only_while_you_dictate), uiText(R.string.ui_allow)) {
            activity.requestMicrophone()
        },
        model,
    )
}

@Composable
fun Section(title: String, content: @Composable () -> Unit) {
    GardenPanel {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            content()
        }
    }
}

/** A switch for a setting that is on unless turned off. */
@Composable
fun Toggle(title: String, detail: String?, read: () -> Boolean, write: (Boolean) -> Unit) {
    var on by rememberSaveable { mutableStateOf(read()) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title)
            detail?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
        }
        Spacer(Modifier.width(12.dp))
        Switch(checked = on, onCheckedChange = {
            on = it
            write(it)
        })
    }
}
