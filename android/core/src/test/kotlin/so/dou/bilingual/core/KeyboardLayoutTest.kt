package so.dou.bilingual.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class KeyboardLayoutTest {
    @Test
    fun languageSwitchIsDirectlyBesideSpaceOnEveryPage() {
        for (language in Language.defaultPair) {
            for (page in KeyPage.entries) {
                val bottom = KeyboardLayout.rows(language, page, ShiftState.OFF, Language.defaultPair.switchLabel, null).last()
                assertEquals(2, bottom.leading.size)
                assertEquals(KeyAction.SwitchLanguage, bottom.leading.last().action)
                assertEquals("한/영", bottom.leading.last().label)
                assertEquals(KeyAction.Space, bottom.center.single().action)
                assertTrue(bottom.center.single().fills)
            }
        }
    }
}
