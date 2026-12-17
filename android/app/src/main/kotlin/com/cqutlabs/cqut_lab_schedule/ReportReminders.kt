package com.cqutlabs.cqut_lab_schedule

import android.Manifest
import android.app.*
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

class ReportReminders(private val context: Context) {
    private val prefs = context.getSharedPreferences("report_reminders", Context.MODE_PRIVATE)
    private val notifications = context.getSystemService(NotificationManager::class.java)
    private val alarms = context.getSystemService(AlarmManager::class.java)
    private val alarmIntent get() = PendingIntent.getBroadcast(
        context, 0, Intent(context, ReportReceiver::class.java), PendingIntent.FLAG_IMMUTABLE
    )

    private fun allowed(): Boolean = notifications.areNotificationsEnabled() &&
        (Build.VERSION.SDK_INT < 26 ||
            notifications.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE)

    private var pendingRequest: MethodChannel.Result? = null

    fun completeRequest(requestCode: Int) {
        if (requestCode != NOTIFICATION_REQUEST) return
        val result = pendingRequest ?: return
        pendingRequest = null
        result.success(allowed())
    }

    @Suppress("DEPRECATION")
    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "cqut/report_reminders").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "status" -> result.success(mapOf(
                        "seen" to prefs.contains("enabled"),
                        "enabled" to prefs.getBoolean("enabled", false),
                        "allowed" to allowed(),
                    ))
                    "sync", "enable", "disable" -> {
                        if (pendingRequest != null && call.method != "sync") {
                            result.error("busy", "正在设置通知权限", null)
                            return@setMethodCallHandler
                        }
                        val edit = prefs.edit()
                        if (call.method != "sync") {
                            edit.putBoolean("enabled", call.method == "enable")
                        }
                        edit.apply()
                        if (prefs.getBoolean("enabled", false)) {
                            val entries = call.argument<Map<String, String>>("entries")!!
                            prefs.edit().putString("entries", JSONObject(entries).toString()).apply()
                            if (Build.VERSION.SDK_INT >= 26) {
                                notifications.createNotificationChannel(NotificationChannel(
                                    CHANNEL, "物理实验报告提醒", NotificationManager.IMPORTANCE_DEFAULT
                                ))
                            }
                        } else {
                            prefs.edit().remove("entries").apply()
                        }
                        refresh()
                        if (call.method == "enable" && !allowed()) {
                            if (Build.VERSION.SDK_INT >= 33 &&
                                (!prefs.getBoolean("asked", false) ||
                                    activity.shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS))) {
                                prefs.edit().putBoolean("asked", true).apply()
                                activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_REQUEST)
                            } else {
                                val settings = if (Build.VERSION.SDK_INT >= 26) {
                                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                        .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
                                } else {
                                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                        android.net.Uri.parse("package:" + activity.packageName))
                                }
                                activity.startActivityForResult(settings, NOTIFICATION_REQUEST)
                            }
                            pendingRequest = result
                        } else {
                            result.success(call.method == "enable")
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (e: RuntimeException) {
                result.error("reminders", e.message, null)
            }
        }
    }

    fun refresh() {
        if (!prefs.getBoolean("enabled", false)) {
            alarms.cancel(alarmIntent)
            notifications.cancel(NOTICE)
            return
        }
        val entries = JSONObject(prefs.getString("entries", "{}")!!)
        val now = System.currentTimeMillis()
        val times = entries.keys().asSequence().map { it.toLong() }.sorted().toList()
        val next = times.firstOrNull { it > now }
        if (next == null) {
            alarms.cancel(alarmIntent)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, alarmIntent)
        }
        // Catch up after a reboot or late import only until midnight in China.
        val due = times.lastOrNull { it <= now } ?: return
        if (now - due >= 16 * 3600000L || prefs.getLong("last", 0) == due || !allowed()) return
        val body = entries.getString(due.toString())
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL)
            else Notification.Builder(context)
        val notice = builder.setSmallIcon(R.drawable.ic_report)
            .setContentTitle("物理实验报告明天截止")
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(open).setAutoCancel(true).build()
        try {
            notifications.notify(NOTICE, notice)
            prefs.edit().putLong("last", due).apply()
        } catch (_: SecurityException) {
            // Permission may have been revoked since the check.
        }
    }

    private companion object {
        const val NOTIFICATION_REQUEST = 4911
        const val CHANNEL = "physics_reports"
        const val NOTICE = 4911
    }
}

class ReportReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        ReportReminders(context).refresh()
    }
}
