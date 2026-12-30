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
        val list = pinned(c)
        if (task !in list) savePinned(c, list + task)
    }

    /** کارهایی که دکمه‌شان روی صفحه می‌ماند (تا ✕ زده شود) */
    fun pinned(c: Context): List<String> {
        val list = JSONArray(prefs(c).getString("pinned", "[]") ?: "[]")
        return (0 until list.length()).map { list.getString(it) }
    }

    private fun savePinned(c: Context, list: List<String>) {
        prefs(c).edit().putString("pinned", JSONArray(list).toString()).apply()
    }

    fun unpin(c: Context, task: String) {
        if (task(c) == task) finish(c)
        savePinned(c, pinned(c) - task)
        // با ✕ شمارشِ دکمه صفر می‌شود
        prefs(c).edit().remove("held:$task").apply()
    }

    /** جمعِ زمانِ این دکمه تا آخرین توقف؛ ▶ از همین‌جا ادامه می‌دهد */
    fun held(c: Context, task: String): Long = prefs(c).getLong("held:$task", 0L)

    fun finish(c: Context) {
        val task = task(c) ?: return
        val list = JSONArray(finished(c))
        val end = System.currentTimeMillis()
        list.put(JSONObject().put("task", task).put("start", start(c)).put("end", end))
        prefs(c).edit().putLong("held:$task", held(c, task) + end - start(c))
            .remove("task").remove("start").putString("finished", list.toString()).apply()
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

    private class Bubble(
        val box: LinearLayout,
        val time: TextView,
        val button: TextView,
        val params: WindowManager.LayoutParams
    )

    private val bubbles = LinkedHashMap<String, Bubble>()

    private val windows get() = getSystemService(WINDOW_SERVICE) as WindowManager

    private val tick = object : Runnable {
        override fun run() {
            val task = TimerStore.task(this@TimerService) ?: return
            bubbles[task]?.time?.text = clock(TimerStore.held(this@TimerService, task) +
                System.currentTimeMillis() - TimerStore.start(this@TimerService))
            handler.postDelayed(this, 1000)
        }
    }

    private fun clock(ms: Long): String {
        val s = ms / 1000
        val text = String.format(java.util.Locale.US, "%02d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
        return text.map { if (it.isDigit()) '۰' + (it - '0') else it }.joinToString("")
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // سرویسِ پیش‌زمینه باید فوراً اعلانش را نشان دهد
        foreground()
        if (intent?.action == STOP) TimerStore.finish(this)
        sync()
        return START_STICKY
    }

    private fun foreground() {
        val notification = notification(TimerStore.task(this))
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, notification)
        }
    }

    /** دکمه‌های روی صفحه را با وضعیتِ ذخیره‌شده یکی می‌کند */
    private fun sync() {
        val pinned = TimerStore.pinned(this).toMutableList()
        val running = TimerStore.task(this)
        // تایمرِ روشنی که از نسخه‌ی قبل مانده هم دکمه داشته باشد
        if (running != null && running !in pinned) pinned.add(running)
        if (pinned.isEmpty() || !Settings.canDrawOverlays(this)) {
            stopSelf()
            return
        }
        for (task in bubbles.keys.toList()) {
            if (task !in pinned) bubbles.remove(task)?.let { windows.removeView(it.box) }
        }
        for (task in pinned) {
            val b = bubbles[task] ?: create(task).also { bubbles[task] = it }
            val live = task == running
            // ▶ به شکلِ متن، نه ایموجی
            b.button.text = if (live) "■" else "▶\uFE0E"
            b.button.contentDescription = if (live) "توقف" else "شروع"
            if (!live) b.time.text = clock(TimerStore.held(this, task))
        }
        foreground()
        handler.removeCallbacks(tick)
        tick.run()
    }

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        for (b in bubbles.values) windows.removeView(b.box)
        bubbles.clear()
        super.onDestroy()
    }

    private fun notification(task: String?): Notification {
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
        builder
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle(task ?: "تایمر متوقف است")
            .setOngoing(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open)
        if (task != null) {
            @Suppress("DEPRECATION")
            builder.setWhen(TimerStore.start(this) - TimerStore.held(this, task)).setUsesChronometer(true).addAction(0, "توقف", stop)
        }
        return builder.build()
    }

    private fun label(size: Float) = TextView(this).apply {
        textSize = size
        setTextColor(Color.WHITE)
        gravity = Gravity.CENTER
    }

    private fun create(task: String): Bubble {
        val dp = resources.displayMetrics.density
        fun px(v: Int) = (v * dp).toInt()
        val branch = task.substringAfter(" › ", "")
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(px(9), px(2), px(9), px(9))
            background = GradientDrawable().apply {
                // اصلی سبز، وقفه نارنجی، اسکرول بنفش
                setColor(Color.parseColor(
                    if (branch.startsWith("⏸")) "#EED97706"
                    else if (branch.startsWith("📱")) "#EE7E22CE"
                    else "#EE178A7C"))
                cornerRadius = 22 * dp
            }
        }
        val close = label(13f).apply {
            text = "✕"
            contentDescription = "بستن"
            setPadding(px(10), px(4), 0, px(2))
            setOnClickListener {
                TimerStore.unpin(this@TimerService, task)
                sync()
            }
        }
        val time = label(20f).apply { setPadding(px(7), 0, px(7), 0) }
        // پهنای دکمه همیشه به اندازه‌ی زمان؛ اسمِ بلند با … کوتاه می‌شود
        val name = label(12f).apply {
            // فقط اسمِ خودِ زیرشاخه (بدون کارِ مادر و ایموجی)
            text = if (branch.isEmpty()) task else branch.substringAfter(" ")
            maxWidth = time.paint.measureText("۰۰:۰۰:۰۰").toInt()
            maxLines = 1
            ellipsize = android.text.TextUtils.TruncateAt.END
        }
        // دکمه‌ی پهنِ نیمه‌شفاف
        val button = label(16f).apply {
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#38FFFFFF"))
                cornerRadius = 14 * dp
            }
            setOnClickListener {
                // فقط یک تایمر می‌شمارد؛ قبلی خودش ثبت و متوقف می‌شود
                if (TimerStore.task(this@TimerService) == task) TimerStore.finish(this@TimerService)
                else TimerStore.begin(this@TimerService, task)
                sync()
            }
        }
        box.addView(close, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { gravity = Gravity.RIGHT })
        // پهنای دکمه از زمان و اسم گرفته می‌شود، نه از ✕
        // (پیش‌فرضِ ستون MATCH_PARENT است و همه را به باریکیِ ✕ درمی‌آورد)
        fun wrap() = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        box.addView(time, wrap())
        box.addView(name, wrap())
        box.addView(button, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, px(40)
        ).apply { topMargin = px(8) })

        // اولین جای خالی: از پایین به بالا، بعد ستونِ بعدی
        val prefs = getSharedPreferences("floating_timer", Context.MODE_PRIVATE)
        val used = bubbles.values.map { it.params.x to it.params.y }
        var slot = 0
        fun slotX(n: Int) = px(120) * (n / 4)
        fun slotY(n: Int) = px(185) + px(136) * (n % 4)
        while (used.any { Math.abs(it.first - slotX(slot)) < px(60) && Math.abs(it.second - slotY(slot)) < px(90) }) slot++
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.BOTTOM or Gravity.RIGHT
            // جایی که کاربر قبلاً گذاشته
            x = prefs.getInt("x:$task", slotX(slot))
            y = prefs.getInt("y:$task", slotY(slot))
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
                    windows.updateViewLayout(box, params)
                }
                MotionEvent.ACTION_UP ->
                    prefs.edit().putInt("x:$task", params.x).putInt("y:$task", params.y).apply()
            }
            true
        }
        windows.addView(box, params)
        return Bubble(box, time, button, params)
    }

    companion object {
        const val STOP = "app.phanes.android.STOP_TIMER"
        private const val CHANNEL = "floating_timer"
        private const val ID = 4101
    }
}
