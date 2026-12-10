package com.spendchatapp.spendchat

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

object SmsNotifier {
    private const val CHANNEL_ID = "sms_detected"

    private fun notificationId(hash: String): Int = 7_000_000 + (hash.hashCode() and 0xFFFFF)

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Detected transactions",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply { description = "Bank and card SMS detected on this device" }
        manager.createNotificationChannel(channel)
    }

    private fun activityIntent(context: Context, action: String, hash: String, requestCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(MainActivity.EXTRA_ACTION, action)
            putExtra(MainActivity.EXTRA_HASH, hash)
        }
        return PendingIntent.getActivity(
            context, requestCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun show(context: Context, hash: String, body: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return

        ensureChannel(context)
        val id = notificationId(hash)
        val amount = SmsStore.extractAmount(body) ?: "Amount"
        val direction = if (SmsStore.isCredit(body)) "credited" else "debited"

        val ignoreIntent = Intent(context, SmsActionReceiver::class.java).apply {
            putExtra(MainActivity.EXTRA_HASH, hash)
        }
        val ignorePending = PendingIntent.getBroadcast(
            context, id * 4 + 3, ignoreIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_spendchat)
            .setContentTitle("Transaction Detected")
            .setContentText("$amount $direction · tap to review")
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(activityIntent(context, "review", hash, id * 4))
            .addAction(0, "Save", activityIntent(context, "save", hash, id * 4 + 1))
            .addAction(0, "Edit", activityIntent(context, "edit", hash, id * 4 + 2))
            .addAction(0, "Ignore", ignorePending)
            .build()

        try {
            NotificationManagerCompat.from(context).notify(id, notification)
        } catch (e: SecurityException) {
            // Notification permission revoked; the message stays queued in-app.
        }
    }

    fun cancel(context: Context, hash: String) {
        if (hash.isEmpty()) return
        NotificationManagerCompat.from(context).cancel(notificationId(hash))
    }
}
