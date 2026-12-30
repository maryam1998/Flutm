package app.phanes.android

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject

/** وضعیتِ تایمر روی دستگاه؛ با بسته‌شدنِ برنامه از بین نمی‌رود. */
object TimerStore {
    private fun prefs(c: Context) = c.getSharedPreferences("floating_timer", Context.MODE_PRIVATE)

    fun task(c: Context): String? = prefs(c).getString("task", null)
    fun start(c: Context): Long = prefs(c).getLong("start", 0L)
    fun finished(c: Context): String = prefs(c).getString("finished", "[]") ?: "[]"

    /** تایمرِ قبلی (اگر باشد) ثبت و تایمرِ تازه شروع می‌شود */
    fun begin(c: Context, task: String) {
        finish(c)
        prefs(c).edit().putString("task", task).putLong("start", System.currentTimeMillis()).apply()
    }

    fun finish(c: Context) {
        val task = task(c) ?: return
        val list = JSONArray(finished(c))
        list.put(JSONObject().put("task", task).put("start", start(c)).put("end", System.currentTimeMillis()))
        prefs(c).edit().remove("task").remove("start").putString("finished", list.toString()).apply()
    }

    /** برنامه این تعداد جلسه را ذخیره کرده است */
    fun ack(c: Context, count: Int) {
        val list = JSONArray(finished(c))
        val rest = JSONArray()
        for (i in count until list.length()) rest.put(list.get(i))
        prefs(c).edit().putString("finished", rest.toString()).apply()
    }
}

/** تایمرِ شناور: روی همه‌ی برنامه‌ها، با نامِ کار زیرِ زمان. */
class TimerService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var bubble: View? = null
    private var time: TextView? = null
    private var name: TextView? = null

    private val tick = object : Runnable {
        override fun run() {
            val s = (System.currentTimeMillis() - TimerStore.start(this@TimerService)) / 1000
            val text = String.format(java.util.Locale.US, "%02d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
            time?.text = text.map { if (it.isDigit()) '۰' + (it - '0') else it }.joinToString("")
            handler.postDelayed(this, 1000)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val stop = intent?.action == STOP
        val task = TimerStore.task(this)
        // سرویسِ پیش‌زمینه باید فوراً اعلانش را نشان دهد
        val notification = notification(task ?: "تایمر")
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, notification)
        }
        if (stop || task == null) {
            if (stop) TimerStore.finish(this)
            stopSelf()
            return START_NOT_STICKY
        }
        show()
        name?.text = task
        paint(task)
        handler.removeCallbacks(tick)
        tick.run()
        return START_STICKY
    }

    /** رنگِ دکمه مثلِ دسته‌ی کار: اصلی سبز، وقفه کرم، اسکرول بنفش */
    private fun paint(task: String) {
        val box = bubble as? LinearLayout ?: return
        val branch = task.substringAfter(" › ", "")
        val pause = branch.startsWith("⏸")
        val scroll = branch.startsWith("📱")
        val background = box.background as GradientDrawable
        background.setColor(
            Color.parseColor(if (pause) "#F5FFF8E1" else if (scroll) "#EE7E22CE" else "#EE178A7C")
        )
        // روی کرم، خطِ دور تا دکمه در صفحه‌ی روشن گم نشود
        val line = (2 * resources.displayMetrics.density).toInt()
        background.setStroke(if (pause) line else 0, Color.parseColor("#D97706"))
        val ink = if (pause) Color.parseColor("#92400E") else Color.WHITE
        for (i in 0 until box.childCount) (box.getChildAt(i) as? TextView)?.setTextColor(ink)
    }

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        bubble?.let { (getSystemService(WINDOW_SERVICE) as WindowManager).removeView(it) }
        bubble = null
        super.onDestroy()
    }

    private fun notification(task: String): Notification {
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(CHANNEL, "تایمر", NotificationManager.IMPORTANCE_LOW)
            (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(channel)
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(
            this, 1, Intent(this, TimerService::class.java).setAction(STOP), PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        return builder
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle(task)
            .setWhen(TimerStore.start(this))
            .setUsesChronometer(true)
            .setOngoing(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open)
            .addAction(0, "توقف", stop)
            .build()
    }

    private fun label(size: Float) = TextView(this).apply {
        textSize = size
        setTextColor(Color.WHITE)
        gravity = Gravity.CENTER
    }

    private fun show() {
        if (bubble != null || !Settings.canDrawOverlays(this)) return
        val dp = resources.displayMetrics.density
        fun px(v: Int) = (v * dp).toInt()
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(px(16), px(8), px(16), px(8))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#EE178A7C"))
                cornerRadius = 18 * dp
            }
        }
        time = label(20f)
        name = label(12f).apply { maxWidth = px(160) }
        val stop = label(13f).apply {
            text = "■"
            setPadding(px(12), px(6), px(12), 0)
            setOnClickListener {
                TimerStore.finish(this@TimerService)
                stopSelf()
            }
        }
        box.addView(time)
        box.addView(name)
        box.addView(stop)

        val manager = getSystemService(WINDOW_SERVICE) as WindowManager
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.BOTTOM or Gravity.RIGHT
            x = 0
            y = px(185)
        }
        // با انگشت جابه‌جا می‌شود
        var dx = 0f
        var dy = 0f
        box.setOnTouchListener { _, e ->
            when (e.action) {
                MotionEvent.ACTION_DOWN -> {
                    dx = e.rawX + params.x
                    dy = e.rawY + params.y
                }
                MotionEvent.ACTION_MOVE -> {
                    params.x = (dx - e.rawX).toInt()
                    params.y = (dy - e.rawY).toInt()
                    manager.updateViewLayout(box, params)
                }
            }
            true
        }
        manager.addView(box, params)
        bubble = box
    }

    companion object {
        const val STOP = "app.phanes.android.STOP_TIMER"
        private const val CHANNEL = "floating_timer"
        private const val ID = 4101
    }
}
