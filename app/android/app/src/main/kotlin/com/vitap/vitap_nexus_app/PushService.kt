package com.vitap.vitap_nexus_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * Friend-message alerts. The server wakes this phone with the sender's username only (never the
 * message) and the notification is built here, so it follows the person's own switch in Social
 * settings. Alerts are off until that switch is on.
 */
object MessageAlerts {
    private const val PREFS = "FlutterSharedPreferences"
    private const val ENABLED = "flutter.social_push"
    private const val SENDERS = "nexus.alert_senders"
    private const val CHANNEL = "nexus_messages"
    const val OPEN_EXTRA = "nexus_open"

    fun enabled(ctx: Context): Boolean =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(ENABLED, false)

    private fun countKey(from: String) = "nexus.alert_count_$from"

    /** A short, safe username: letters, digits and underscores only. */
    fun clean(raw: String?): String? {
        val s = raw?.filter { it.isLetterOrDigit() || it == '_' }?.take(20)
        return if (s.isNullOrEmpty()) null else s
    }

    fun post(ctx: Context, from: String) {
        if (!enabled(ctx) || !Reminders.canNotify(ctx)) return
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val count = prefs.getInt(countKey(from), 0) + 1
        prefs.edit()
            .putInt(countKey(from), count)
            .putStringSet(SENDERS, (prefs.getStringSet(SENDERS, emptySet()) ?: emptySet()) + from)
            .apply()

        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Friend messages", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "When a friend sends you a message in Social mode"
                },
            )
        }
        val launch = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)?.apply {
            putExtra(OPEN_EXTRA, "social")
        }
        val open = launch?.let {
            PendingIntent.getActivity(ctx, from.hashCode(), it, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }
        val text = if (count == 1) "New message" else "$count new messages"
        val n = NotificationCompat.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_nexus)
            .setContentTitle("@$from")
            .setContentText(text)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        try {
            NotificationManagerCompat.from(ctx).notify(from.hashCode(), n)
        } catch (_: SecurityException) {
        }
    }

    /** Called when the person opens Social: the alerts have been seen. */
    fun clear(ctx: Context) {
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val senders = prefs.getStringSet(SENDERS, emptySet()) ?: emptySet()
        val edit = prefs.edit()
        val nm = NotificationManagerCompat.from(ctx)
        for (s in senders) {
            nm.cancel(s.hashCode())
            edit.remove(countKey(s))
        }
        edit.remove(SENDERS).apply()
    }
}

class PushService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        val from = MessageAlerts.clean(message.data["from"]) ?: return
        MessageAlerts.post(applicationContext, from)
    }

    // A new push address is registered the next time the app opens.
    override fun onNewToken(token: String) {}
}
