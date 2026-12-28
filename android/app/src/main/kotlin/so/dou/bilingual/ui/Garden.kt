package so.dou.bilingual.ui

import so.dou.bilingual.uiText
import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.animation.*
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.File
import so.dou.bilingual.R
import so.dou.bilingual.Settings

private val day = lightColorScheme(
    primary = Color(0xFF1F5242), onPrimary = Color.White,
    background = Color(0xFFF1F5EF), surface = Color.White,
    surfaceContainer = Color.White, surfaceContainerHigh = Color.White,
    onSurface = Color(0xFF1D2923), onBackground = Color(0xFF1D2923),
    onSurfaceVariant = Color(0xFF53665D), outlineVariant = Color(0xFFD8E4DB),
    secondaryContainer = Color(0xFFDCEBE0), onSecondaryContainer = Color(0xFF1F5242),
)
private val night = darkColorScheme(
    primary = Color(0xFFB0DBC2), onPrimary = Color(0xFF123429),
    background = Color(0xFF0F1714), surface = Color(0xFF1B2823),
    surfaceContainer = Color(0xFF1B2823), surfaceContainerHigh = Color(0xFF23342D),
    onSurface = Color(0xFFEAF2ED), onBackground = Color(0xFFEAF2ED),
    onSurfaceVariant = Color(0xFFB4C6BB), outlineVariant = Color(0xFF344C40),
    secondaryContainer = Color(0xFF284437), onSecondaryContainer = Color(0xFFB0DBC2),
)

enum class Page { Home, Settings, Keyboard, Phrases, Dictionary, Emoji, Learn, Riddles, Speed, Welcome, Replay }

@Composable
fun GardenApp(activity: MainActivity, fromKeyboard: Boolean) {
    var page by rememberSaveable {
        mutableStateOf(if (fromKeyboard || Settings.completedOnboarding) Page.Home else Page.Welcome)
    }
    val keyboardRequest = activity.keyboardRequest
    LaunchedEffect(keyboardRequest) {
        if (keyboardRequest > 0) page = Page.Home
    }
    var keyboardParent by rememberSaveable { mutableStateOf(Page.Home) }
    fun navigate(to: Page) {
        if (to == Page.Keyboard) keyboardParent = page
        page = to
    }
    fun back() {
        page = when (page) {
            Page.Keyboard -> keyboardParent
            Page.Learn, Page.Riddles -> Page.Emoji
            Page.Phrases -> Page.Keyboard
            else -> Page.Home
        }
    }

    val selection = so.dou.bilingual.InterfaceLanguage.selection
    val direction = when (selection) {
        "ar" -> androidx.compose.ui.unit.LayoutDirection.Rtl
        "" -> androidx.compose.ui.platform.LocalLayoutDirection.current
        else -> androidx.compose.ui.unit.LayoutDirection.Ltr
    }
    androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalLayoutDirection provides direction) {
        androidx.compose.runtime.key(selection) { Pages(activity, page, ::back, ::navigate) { page = it } }
    }
}

@Composable
internal fun Pages(activity: MainActivity, page: Page, back: () -> Unit, navigate: (Page) -> Unit, finish: (Page) -> Unit) {
    MaterialTheme(colorScheme = if (isSystemInDarkTheme()) night else day) {
        val colors = MaterialTheme.colorScheme
        Surface(Modifier.fillMaxSize(), color = colors.background) {
            Box(Modifier.safeDrawingPadding(), contentAlignment = Alignment.TopCenter) {
                if (page == Page.Welcome || page == Page.Replay) {
                    OnboardingScreen(activity) {
                        Settings.completedOnboarding = true
                        finish(if (page == Page.Replay) Page.Settings else Page.Home)
                    }
                } else {
                    BackHandler(page != Page.Home) { back() }
                    Column(Modifier.widthIn(max = 620.dp).fillMaxSize()) {
                        if (page != Page.Home) {
                            Row(Modifier.padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                                IconButton(onClick = back) {
                                    Icon(Icons.AutoMirrored.Rounded.ArrowBack, uiText(R.string.ui_back), tint = colors.primary)
                                }
                                Text(when (page) {
                                    Page.Settings -> uiText(R.string.ui_settings)
                                    Page.Keyboard -> uiText(R.string.ui_keyboard)
                                    Page.Phrases -> uiText(R.string.ui_saved_phrases)
                                    Page.Dictionary -> uiText(R.string.ui_dictionary)
                                    Page.Emoji -> uiText(R.string.ui_emoji)
                                    Page.Learn -> uiText(R.string.ui_learnmoji)
                                    Page.Riddles -> uiText(R.string.ui_read_aloud)
                                    Page.Speed -> uiText(R.string.ui_speed_challenge)
                                    else -> page.name
                                }, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold,
                                    modifier = Modifier.semantics { heading() })
                            }
                        }
                        when (page) {
                            Page.Home -> HomeScreen(activity, navigate)
                            Page.Settings -> SettingsScreen(activity, navigate)
                            Page.Keyboard -> KeyboardScreen(navigate)
                            Page.Phrases -> PhrasesScreen()
                            Page.Dictionary -> DictionaryScreen(activity, navigate)
                            Page.Emoji -> EmojiScreen(navigate)
                            Page.Learn -> EmojiLearnScreen(activity, back)
                            Page.Riddles -> EmojiRiddleScreen(activity)
                            Page.Speed -> SpeedChallengeScreen(activity)
                            else -> Unit
                        }
                    }
                }
            }
        }
    }
}

// Some Samsung builds substitute the UI font for the generic serif family.
private val titleFont by lazy {
    val serif = File("/system/fonts/NotoSerif-Bold.ttf")
    if (serif.canRead()) FontFamily(Font(serif, weight = FontWeight.Bold)) else FontFamily.Serif
}

@Composable
fun GardenTitle(title: String, modifier: Modifier = Modifier) {
    Text(title, modifier.semantics { heading() }, fontFamily = titleFont,
        fontWeight = FontWeight.Bold, fontSize = 34.sp, lineHeight = 39.sp,
        color = MaterialTheme.colorScheme.primary)
}

@Composable
fun GardenPanel(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Surface(modifier.fillMaxWidth(), shape = RoundedCornerShape(23.dp),
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant), shadowElevation = 1.dp) {
        Column(content = content)
    }
}

@Composable
fun Destination(@DrawableRes icon: Int, title: String, detail: String? = null, enabled: Boolean = true, open: () -> Unit) {
    val green = MaterialTheme.colorScheme.primary
    Row(Modifier.fillMaxWidth().clickable(enabled = enabled, onClick = open).heightIn(min = 64.dp).padding(16.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Icon(painterResource(icon), null, tint = green)
        Text(title, Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
        detail?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = green)
    }
}

@Composable
fun Meadow(step: Int = 2) {
    Box(Modifier.fillMaxWidth().aspectRatio(360f / 118f).clipToBounds()) {
        Image(painterResource(R.drawable.garden_hills), null, Modifier.fillMaxSize())
        listOf(R.drawable.garden_ferns, R.drawable.garden_flowers).forEachIndexed { index, image ->
            AnimatedVisibility(step > index, enter = slideInVertically(tween(480)) { it } + fadeIn(),
                exit = slideOutVertically(tween(300)) { it } + fadeOut()) {
                Image(painterResource(image), null, Modifier.fillMaxSize())
            }
        }
    }
}
