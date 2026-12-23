package com.amirahmet.kassa

import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import java.io.File

/** Ловушка падений: причина записывается в файл, при следующем запуске приложение показывает её на экране.
 *  FragmentActivity нужна для входа по отпечатку (local_auth). */
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        val prev = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            try {
                File(filesDir, "crash.txt").writeText("Android:\n" + android.util.Log.getStackTraceString(e))
            } catch (x: Throwable) {
                // ничего: главное — не мешать системе
            }
            prev?.uncaughtException(t, e)
        }
        super.onCreate(savedInstanceState)
    }
}
