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

    /** true یعنی رنگ‌ها عوض شده‌اند */
    fun setColors(c: Context, json: String): Boolean {
        if (prefs(c).getString("colors", "{}") == json) return false
        prefs(c).edit().putString("colors", json).apply()
        return true
    }

    /** رنگِ خودِ کار، وگرنه رنگِ کارِ مادر؛ null یعنی رنگی انتخاب نشده */
    fun colors(c: Context, task: String): IntArray? {
        val json = JSONObject(prefs(c).getString("colors", "{}") ?: "{}")
        val list = json.optJSONArray(task)
            ?: json.optJSONArray(task.substringBefore(" › "))
            ?: return null
        return IntArray(list.length()) { list.getLong(it).toInt() }
    }

    /** تایمرهای روشن: کار ← زمانِ شروع */
    fun running(c: Context): Map<String, Long> {
        val p = prefs(c)
        val json = JSONObject(p.getString("running", "{}") ?: "{}")
        val map = LinkedHashMap<String, Long>()
        for (k in json.keys()) map[k] = json.getLong(k)
        // تایمرِ مانده از نسخه‌ی قبل
        p.getString("task", null)?.let { map[it] = p.getLong("start", 0L) }
        return map
    }

    fun runningJson(c: Context): String = JSONObject(running(c)).toString()

    private fun saveRunning(c: Context, map: Map<String, Long>) {
        prefs(c).edit().putString("running", JSONObject(map).toString())
            .remove("task").remove("start").apply()
    }

    fun finished(c: Context): String = prefs(c).getString("finished", "[]") ?: "[]"

    /** بقیه‌ی تایمرها روشن می‌مانند */
    fun begin(c: Context, task: String) {
        val map = running(c)
        if (task !in map) saveRunning(c, map + (task to System.currentTimeMillis()))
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
        finish(c, task)
        savePinned(c, pinned(c) - task)
        // با ✕ شمارشِ دکمه صفر می‌شود
        prefs(c).edit().remove("held:$task").apply()
    }

    /** جمعِ زمانِ این دکمه تا آخرین توقف؛ ▶ از همین‌جا ادامه می‌دهد */
    fun held(c: Context, task: String): Long = prefs(c).getLong("held:$task", 0L)

    fun finish(c: Context, task: String) {
        val map = running(c)
        val start = map[task] ?: return
        val list = JSONArray(finished(c))
        val end = System.currentTimeMillis()
        list.put(JSONObject().put("task", task).put("start", start).put("end", end))
        prefs(c).edit().putLong("held:$task", held(c, task) + end - start)
            .putString("finished", list.toString()).apply()
        saveRunning(c, map - task)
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
            val running = TimerStore.running(this@TimerService)
            if (running.isEmpty()) return
            for ((task, start) in running) {
                bubbles[task]?.time?.text = clock(TimerStore.held(this@TimerService, task) +
                    System.currentTimeMillis() - start)
            }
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
        if (intent?.action == STOP) TimerStore.running(this).keys.forEach { TimerStore.finish(this, it) }
        sync()
        return START_STICKY
    }

    private fun foreground() {
        val notification = notification()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, notification)
        }
    }

    /** دکمه‌های روی صفحه را با وضعیتِ ذخیره‌شده یکی می‌کند */
    private fun sync() {
        val pinned = TimerStore.pinned(this).toMutableList()
        val running = TimerStore.running(this).keys
        // تایمرِ روشنی که از نسخه‌ی قبل مانده هم دکمه داشته باشد
        for (task in running) if (task !in pinned) pinned.add(task)
        if (pinned.isEmpty() || !Settings.canDrawOverlays(this)) {
            stopSelf()
            return
        }
        for (task in bubbles.keys.toList()) {
            if (task !in pinned) bubbles.remove(task)?.let { windows.removeView(it.box) }
        }
        for (task in pinned) {
            val b = bubbles[task] ?: create(task).also { bubbles[task] = it }
            val live = task in running
            b.box.background = bubbleBackground(task)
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

    private fun notification(): Notification {
        val running = TimerStore.running(this)
        val single = running.keys.singleOrNull()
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
            .setContentTitle(single ?: if (running.isEmpty()) "تایمر متوقف است" else "${running.size} تایمر روشن است")
            .setContentText(if (running.size > 1) running.keys.joinToString("، ") else null)
            .setOngoing(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open)
        if (single != null) {
            @Suppress("DEPRECATION")
            builder.setWhen(running.getValue(single) - TimerStore.held(this, single)).setUsesChronometer(true)
        }
        if (running.isNotEmpty()) {
            @Suppress("DEPRECATION")
            builder.addAction(0, if (running.size > 1) "توقفِ همه" else "توقف", stop)
        }
        return builder.build()
    }

    private fun label(size: Float) = TextView(this).apply {
        textSize = size
        setTextColor(Color.WHITE)
        gravity = Gravity.CENTER
    }

    /** همان گرادیانِ برنامه (از بالا-راست به پایین-چپ) */
    private fun bubbleBackground(task: String): GradientDrawable {
        val custom = TimerStore.colors(this, task)
        val branch = task.substringAfter(" › ", "")
        return GradientDrawable().apply {
            if (custom != null) {
                orientation = GradientDrawable.Orientation.TR_BL
                colors = custom
            } else {
                // اصلی سبز، وقفه نارنجی، اسکرول بنفش
                setColor(Color.parseColor(
                    if (branch.startsWith("⏸")) "#EED97706"
                    else if (branch.startsWith("📱")) "#EE7E22CE"
                    else "#EE178A7C"))
            }
            cornerRadius = 22 * resources.displayMetrics.density
        }
    }

    private fun create(task: String): Bubble {
        val dp = resources.displayMetrics.density
        fun px(v: Int) = (v * dp).toInt()
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(px(9), px(2), px(9), px(9))
            background = bubbleBackground(task)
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
        // کارِ مادر و زیرشاخه با هم («زبان › 📱 اینستاگرام»)؛ اسمِ بلند در دو سطر
        val name = label(12f).apply {
            text = task
            maxWidth = px(150)
            maxLines = 2
            ellipsize = android.text.TextUtils.TruncateAt.END
        }
        // دکمه‌ی پهنِ نیمه‌شفاف
        val button = label(16f).apply {
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#38FFFFFF"))
                cornerRadius = 14 * dp
            }
            setOnClickListener {
                // هر دکمه مستقل است
                if (task in TimerStore.running(this@TimerService)) TimerStore.finish(this@TimerService, task)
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
        fun slotX(n: Int) = px(175) * (n / 4)
        fun slotY(n: Int) = px(185) + px(154) * (n % 4)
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
