package com.spendchatapp.spendchat

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/**
 * Receives incoming SMS, keeps only transaction-looking messages, queues
 * them on-device and posts a "Transaction Detected" notification.
 * Nothing is saved as a transaction until the user confirms in the app.
 */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        if (!SmsStore.isEnabled(context)) return
        val messages = try {
            Telephony.Sms.Intents.getMessagesFromIntent(intent)
        } catch (e: Exception) {
            null
        } ?: return

        // Multi-part messages arrive as several PDUs from the same sender.
        val grouped = messages.filterNotNull().groupBy { it.originatingAddress ?: "" }
        for ((sender, parts) in grouped) {
            val body = parts.joinToString("") { it.messageBody ?: "" }
            if (!SmsStore.looksLikeTransaction(body)) continue
            val ts = parts.firstOrNull()?.timestampMillis ?: System.currentTimeMillis()
            val hash = SmsStore.add(context, sender, body, ts) ?: continue
            SmsNotifier.show(context, hash, body)
        }
    }
}

/** Handles the "Ignore" action without opening the app. */
class SmsActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val hash = intent.getStringExtra(MainActivity.EXTRA_HASH) ?: return
        SmsStore.markIgnored(context, hash)
        SmsNotifier.cancel(context, hash)
    }
}
