package so.dou.bilingual

import android.app.Application
import so.dou.bilingual.speech.Dictation

class BilingualApp : Application() {
    override fun onCreate() {
        super.onCreate()
        InterfaceLanguage.init(this)
        Settings.init(this)
        Dictation.init(this)
    }
}
