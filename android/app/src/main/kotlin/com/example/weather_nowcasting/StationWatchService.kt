package com.example.weather_nowcasting

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

class StationWatchService : Service() {
    @Volatile
    private var running = false
    private var worker: Thread? = null
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        acquireWake()
        startInForeground("Đang theo dõi trạm")
        if (!running) {
            running = true
            worker = Thread { loop() }.also { it.start() }
        }
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val restart = Intent(applicationContext, StationWatchService::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            startForegroundService(restart)
        } else {
            startService(restart)
        }
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        running = false
        worker?.interrupt()
        wakeLock?.let { if (it.isHeld) it.release() }
        super.onDestroy()
    }

    private fun acquireWake() {
        val pm = getSystemService(PowerManager::class.java)
        if (wakeLock == null) {
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "weather:watch")
            wakeLock?.setReferenceCounted(false)
        }
        if (wakeLock?.isHeld != true) wakeLock?.acquire()
    }

    private fun startInForeground(text: String) {
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            val ongoing = NotificationChannel(
                ONGOING_CHANNEL,
                "Theo dõi trạm",
                NotificationManager.IMPORTANCE_LOW,
            )
            val alarm = NotificationChannel(
                ALARM_CHANNEL,
                "Cảnh báo trạm",
                NotificationManager.IMPORTANCE_MAX,
            )
            alarm.enableVibration(true)
            alarm.vibrationPattern = longArrayOf(0, 400, 200, 400)
            alarm.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            val sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            alarm.setSound(
                sound,
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            manager.createNotificationChannel(ongoing)
            manager.createNotificationChannel(alarm)
        }
        val notification = base(ONGOING_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_weather)
            .setContentTitle("Đang theo dõi trạm")
            .setContentText(text)
            .setContentIntent(openApp(0))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(
                ONGOING_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
            )
        } else {
            startForeground(ONGOING_ID, notification)
        }
    }

    private fun loop() {
        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        var lastRank = prefs.getInt(KEY_RANK, Int.MIN_VALUE)
        var lastStatus = prefs.getString(KEY_STATUS, "") ?: ""
        var lastWater = prefs.getFloat(KEY_WATER, 0f).toDouble()
        var sun = prefs.getBoolean(KEY_SUN, false)
        var pressureDropLatched = prefs.getBoolean(KEY_PRESSURE_DROP, false)
        var primed = lastRank != Int.MIN_VALUE
        while (running && !Thread.currentThread().isInterrupted) {
            try {
                val body = fetch()
                if (body != null && body != "null") {
                    val json = JSONObject(body)
                    val rank = json.optInt("alert_rank", 0)
                    val status = json.optString("status", "")
                    val title = json.optString("title", "Trạm thời tiết")
                    val message = json.optString("message", "")
                    val sunNow = json.optBoolean("sun_alert", false)
                    val water = json.optDouble("water", 0.0)
                    val pressureError = json.optBoolean("pressure_error", true)
                    val pressure = json.optDouble("pressure", 0.0)
                    val pressureDelta = json.optDouble("pressure_delta", 0.0)
                    val pressureFalling = !pressureError && pressureDelta <= -1.5
                    var sent = false
                    if (primed && status != lastStatus) {
                        when (status) {
                            "pre_rain", "raining", "flood" -> {
                                alert((System.currentTimeMillis() % 100000).toInt() + 8000, title, message)
                                sent = true
                            }
                        }
                    }
                    if (!sent && primed && water > 1.0 && lastWater <= 1.0) {
                        alert(
                            (System.currentTimeMillis() % 100000).toInt() + 8000,
                            "TRỜI ĐANG CÓ MƯA",
                            "Que đo đã chạm nước. Hãy mang theo áo mưa khi ra ngoài.",
                        )
                        sent = true
                    }
                    if (primed && sunNow && !sun) {
                        alert(
                            SUN_ID,
                            json.optString("sun_title", "TRỜI QUÁ NẮNG"),
                            json.optString("sun_message", "Hạn chế ra nắng gắt."),
                        )
                    }
                    if (primed &&
                        pressureFalling &&
                        !pressureDropLatched &&
                        status != "raining" &&
                        status != "flood"
                    ) {
                        val deltaAbs = kotlin.math.abs(pressureDelta)
                        alert(
                            PRESSURE_ID,
                            "ÁP SUẤT ĐANG GIẢM",
                            "Áp suất ${"%.1f".format(pressure)} hPa, giảm ${"%.1f".format(deltaAbs)} hPa. Có thể sắp mưa.",
                        )
                        pressureDropLatched = true
                    } else if (!pressureFalling) {
                        pressureDropLatched = false
                    }
                    primed = true
                    lastRank = rank
                    lastStatus = status
                    lastWater = water
                    sun = sunNow
                    prefs.edit()
                        .putInt(KEY_RANK, rank)
                        .putString(KEY_STATUS, status)
                        .putFloat(KEY_WATER, water.toFloat())
                        .putBoolean(KEY_SUN, sunNow)
                        .putBoolean(KEY_PRESSURE_DROP, pressureDropLatched)
                        .apply()
                    val manager = getSystemService(NotificationManager::class.java)
                    manager.notify(
                        ONGOING_ID,
                        base(ONGOING_CHANNEL)
                            .setSmallIcon(R.drawable.ic_stat_weather)
                            .setContentTitle("Đang theo dõi trạm")
                            .setContentText(title)
                            .setContentIntent(openApp(0))
                            .setOngoing(true)
                            .setOnlyAlertOnce(true)
                            .build(),
                    )
                }
            } catch (_: Exception) {
            }
            try {
                Thread.sleep(3000)
            } catch (_: InterruptedException) {
                break
            }
        }
    }

    private fun fetch(): String? {
        val connection = URL(WEATHER_URL).openConnection() as HttpURLConnection
        connection.connectTimeout = 8000
        connection.readTimeout = 8000
        connection.requestMethod = "GET"
        return try {
            if (connection.responseCode != 200) {
                null
            } else {
                connection.inputStream.bufferedReader().readText()
            }
        } finally {
            connection.disconnect()
        }
    }

    private fun alert(id: Int, title: String, body: String) {
        val popup = Intent(this, AlertActivity::class.java)
        popup.putExtra("title", title)
        popup.putExtra("body", body)
        popup.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val fullScreen = PendingIntent.getActivity(
            this,
            id,
            popup,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = base(ALARM_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_weather)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(fullScreen)
            .setFullScreenIntent(fullScreen, true)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(false)
            .build()
        getSystemService(NotificationManager::class.java).notify(id, notification)
        try {
            wakeScreen()
        } catch (_: Exception) {
        }
    }

    @Suppress("DEPRECATION")
    private fun wakeScreen() {
        val pm = getSystemService(PowerManager::class.java)
        val screen = pm.newWakeLock(
            PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
            "weather:popup",
        )
        screen.acquire(5000)
    }

    private fun base(channel: String): Notification.Builder {
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(this, channel)
        } else {
            Notification.Builder(this)
        }
        if (Build.VERSION.SDK_INT < 26) {
            builder.setPriority(Notification.PRIORITY_MAX)
        }
        return builder
    }

    private fun openApp(request: Int): PendingIntent {
        val intent = Intent(this, MainActivity::class.java)
        intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        return PendingIntent.getActivity(
            this,
            request,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    companion object {
        private const val WEATHER_URL =
            "https://arduino-weather-station-2173f-default-rtdb.asia-southeast1.firebasedatabase.app/current_weather.json"
        private const val PREFS = "station_watch"
        private const val KEY_RANK = "rank"
        private const val KEY_STATUS = "status"
        private const val KEY_WATER = "water"
        private const val KEY_SUN = "sun"
        private const val KEY_PRESSURE_DROP = "pressure_drop"
        private const val CLOUD_ID = 7402
        private const val ONGOING_CHANNEL = "station_watch_v3"
        private const val ALARM_CHANNEL = "station_alarm_v5"
        private const val ONGOING_ID = 7400
        private const val RAIN_ID = 7401
        private const val SUN_ID = 7403
        private const val PRESSURE_ID = 7404
    }
}
