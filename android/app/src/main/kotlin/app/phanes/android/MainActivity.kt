package app.phanes.android

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // تایمرِ شناور (lib/services/floating_timer.dart)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "phanes/timer")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> result.success(startTimer(call.argument<String>("task") ?: ""))
                    "stop" -> {
                        TimerStore.finish(this, call.argument<String>("task") ?: "")
                        // دکمه‌ها روی صفحه می‌مانند تا ✕ زده شود
                        if (TimerStore.pinned(this).isEmpty()) {
                            stopService(Intent(this, TimerService::class.java))
                        } else {
                            runService()
                        }
                        result.success(null)
                    }
                    "state" -> {
                        // اگر سیستم سرویس را بسته باشد، با باز شدنِ برنامه برمی‌گردد
                        if (call.argument<Boolean>("revive") == true &&
                            (TimerStore.running(this).isNotEmpty() || TimerStore.pinned(this).isNotEmpty())
                        ) {
                            runService()
                        }
                        result.success(
                            mapOf(
                                "running" to TimerStore.runningJson(this),
                                "finished" to TimerStore.finished(this)
                            )
                        )
                    }
                    "colors" -> {
                        val changed = TimerStore.setColors(this, call.argument<String>("json") ?: "{}")
                        // دکمه‌های روی صفحه همان لحظه رنگ عوض می‌کنند
                        if (changed && TimerStore.pinned(this).isNotEmpty() && Settings.canDrawOverlays(this)) {
                            runService()
                        }
                        result.success(null)
                    }
                    "ack" -> {
                        TimerStore.ack(this, call.argument<Int>("count") ?: 0)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // فشرده‌سازی WebP برای عکس‌های «آینه‌ی تصمیم» (lib/services/webp_io.dart)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "phanes/webp")
            .setMethodCallHandler { call, result ->
                if (call.method != "encode") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("bytes")
                val quality = call.argument<Int>("quality") ?: 80
                thread {
                    var out: ByteArray? = null
                    try {
                        val bitmap = bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
                        if (bitmap != null) {
                            @Suppress("DEPRECATION")
                            val format = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                                Bitmap.CompressFormat.WEBP_LOSSY
                            } else {
                                Bitmap.CompressFormat.WEBP
                            }
                            val stream = ByteArrayOutputStream()
                            if (bitmap.compress(format, quality, stream)) out = stream.toByteArray()
                            bitmap.recycle()
                        }
                    } catch (_: Throwable) {
                        // خطا یا کمبودِ حافظه: برنامه همان JPEG را نگه می‌دارد
                    }
                    runOnUiThread { result.success(out) }
                }
            }
    }

    /** false یعنی هنوز اجازه‌ی «نمایش روی برنامه‌های دیگر» داده نشده */
    private fun startTimer(task: String): Boolean {
        if (!Settings.canDrawOverlays(this)) {
            startActivity(
                Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))
            )
            return false
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 4101)
        }
        TimerStore.begin(this, task)
        runService()
        return true
    }

    private fun runService() {
        val intent = Intent(this, TimerService::class.java)
        if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
    }
}
