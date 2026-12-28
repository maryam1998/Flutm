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
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.animation.AlphaAnimation
import android.view.animation.Animation
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs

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
        handler.removeCallbacks(tick)
        tick.run()
        return START_STICKY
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
        fun shape(color: String, radius: Float) = GradientDrawable().apply {
            setColor(Color.parseColor(color))
            cornerRadius = radius * dp
        }

        // کارتِ کپسولی با گرادیان، خطِ نازکِ روشن و سایه
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(px(14), px(8), px(8), px(8))
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.parseColor("#F5203B41"), Color.parseColor("#F5102427"))
            ).apply {
                cornerRadius = 32 * dp
                setStroke(px(1), Color.parseColor("#6647D7C2"))
            }
            elevation = 8 * dp
        }

        // نقطه‌ی چشمک‌زن: تایمر روشن است
        val dot = View(this).apply {
            background = shape("#47D7C2", 4f)
            startAnimation(AlphaAnimation(1f, 0.25f).apply {
                duration = 800
                repeatCount = Animation.INFINITE
                repeatMode = Animation.REVERSE
            })
        }

        time = label(19f).apply {
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            fontFeatureSettings = "tnum"
            textDirection = View.TEXT_DIRECTION_LTR
            includeFontPadding = false
        }
        name = label(11f).apply {
            setTextColor(Color.parseColor("#B8D9D5"))
            maxWidth = px(130)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        val texts = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            addView(time)
            addView(name)
        }

        // دکمه‌ی گردِ توقف
        val stop = FrameLayout(this).apply {
            background = shape("#E5484D", 19f)
            contentDescription = "توقف تایمر"
            addView(
                View(this@TimerService).apply { background = shape("#FFFFFF", 3f) },
                FrameLayout.LayoutParams(px(12), px(12), Gravity.CENTER)
            )
            setOnClickListener {
                TimerStore.finish(this@TimerService)
                stopSelf()
            }
        }

        box.addView(dot, LinearLayout.LayoutParams(px(8), px(8)))
        box.addView(texts, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply {
            marginStart = px(10)
            marginEnd = px(12)
        })
        box.addView(stop, LinearLayout.LayoutParams(px(38), px(38)))

        // حاشیه‌ی دورِ کارت تا سایه بریده نشود
        val root = FrameLayout(this).apply {
            setPadding(px(8), px(8), px(8), px(10))
            clipToPadding = false
            addView(box)
        }

        val manager = getSystemService(WINDOW_SERVICE) as WindowManager
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            x = px(8)
            y = px(120)
        }

        // کشیدن: جابه‌جایی و چسبیدن به لبه — تپ: کوچک/بزرگ شدن
        val slop = ViewConfiguration.get(this).scaledTouchSlop
        var downX = 0f
        var downY = 0f
        var startX = 0
        var startY = 0
        var moved = false
        var mini = false
        fun snap() {
            if (!root.isAttachedToWindow) return
            val screen = resources.displayMetrics.widthPixels
            params.x = if (params.x + root.width / 2 < screen / 2) 0 else screen - root.width
            manager.updateViewLayout(root, params)
        }
        box.setOnTouchListener { _, e ->
            when (e.action) {
                MotionEvent.ACTION_DOWN -> {
                    downX = e.rawX
                    downY = e.rawY
                    startX = params.x
                    startY = params.y
                    moved = false
                }
                MotionEvent.ACTION_MOVE -> {
                    if (abs(e.rawX - downX) > slop || abs(e.rawY - downY) > slop) moved = true
                    if (moved) {
                        params.x = startX + (e.rawX - downX).toInt()
                        params.y = startY + (e.rawY - downY).toInt()
                        manager.updateViewLayout(root, params)
                    }
                }
                MotionEvent.ACTION_UP -> {
                    if (!moved) {
                        mini = !mini
                        val v = if (mini) View.GONE else View.VISIBLE
                        name?.visibility = v
                        stop.visibility = v
                    }
                    // بعد از چیدمانِ تازه، دوباره به لبه بچسبد
                    root.post { snap() }
                }
            }
            true
        }
        manager.addView(root, params)
        bubble = root
    }

    companion object {
        const val STOP = "app.phanes.android.STOP_TIMER"
        private const val CHANNEL = "floating_timer"
        private const val ID = 4101
    }
}
