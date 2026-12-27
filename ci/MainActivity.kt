package com.amirahmet.kassa

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Ловушка падений: причина записывается в файл, при следующем запуске приложение показывает её на экране.
 *  FragmentActivity нужна для входа по отпечатку (local_auth).
 *  Канал vault/link: звонок сразу, открыть чат в мессенджере, открыть приложение. */
class MainActivity : FlutterFragmentActivity() {
    private var pendingCall: String? = null
    private var link: String? = null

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
        link = intent?.dataString
        // Уведомления о заявках: канал с высокой важностью (всплывают сверху).
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            val nm = getSystemService(android.app.NotificationManager::class.java)
            nm?.createNotificationChannel(android.app.NotificationChannel("requests", "Заявки", android.app.NotificationManager.IMPORTANCE_HIGH))
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.dataString != null) link = intent.dataString
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vault/link").setMethodCallHandler { call, result ->
            when (call.method) {
                "call" -> result.success(phone(call.argument<String>("n") ?: ""))
                "open" -> result.success(view(call.argument<String>("u") ?: ""))
                "app" -> result.success(app(call.argument<String>("p") ?: ""))
                "initial" -> {
                    result.success(link)
                    link = null
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun start(i: Intent): Boolean = try {
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(i)
        true
    } catch (e: Throwable) {
        false
    }

    private fun phone(n: String): Boolean {
        if (n.isBlank()) return false
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED) {
            return start(Intent(Intent.ACTION_CALL, Uri.parse("tel:" + Uri.encode(n))))
        }
        pendingCall = n
        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.CALL_PHONE), 77)
        return true
    }

    @Suppress("DEPRECATION")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 77) return
        val n = pendingCall ?: return
        pendingCall = null
        val ok = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        // Без разрешения — хотя бы набранный номер в звонилке.
        start(Intent(if (ok) Intent.ACTION_CALL else Intent.ACTION_DIAL, Uri.parse("tel:" + Uri.encode(n))))
    }

    private fun view(u: String): Boolean = u.isNotBlank() && start(Intent(Intent.ACTION_VIEW, Uri.parse(u)))

    private fun app(p: String): Boolean {
        val i = packageManager.getLaunchIntentForPackage(p)
        if (i != null) return start(i)
        return view("market://details?id=$p") || view("https://play.google.com/store/apps/details?id=$p")
    }
}
