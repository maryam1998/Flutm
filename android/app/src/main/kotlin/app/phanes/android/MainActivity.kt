package app.phanes.android

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
}
