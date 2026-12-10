package com.spendchatapp.spendchat

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest

/**
 * Small on-device queue for SMS captured while the Flutter engine is not
 * running. Dart drains it with `takePending` when the app opens.
 */
object SmsStore {
    private const val PREFS = "spendchat_sms"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_PENDING = "pending"
    private const val KEY_IGNORED = "ignored"
    private const val MAX_QUEUE = 200

    private val amountRegex = Regex("(?i)(rs\\.?|inr|₹)\\s*[0-9][0-9,]*(\\.[0-9]{1,2})?")
    private val verbRegex = Regex(
        "(?i)\\b(debited|credited|spent|paid|withdrawn|purchase|sent|received|deposited|transferred|refund|reversed|charged)\\b"
    )
    private val rejectRegex = Regex(
        "(?i)\\botp\\b|one[\\s-]time password|verification code|will be debited|is due|due on|due by|" +
            "minimum (amount )?due|requested money|collect request|pre-?approved|\\boffer\\b|\\bdeclined\\b|\\bfailed\\b"
    )

    /** Same check as the Dart parser's pre-filter; Dart does full parsing. */
    fun looksLikeTransaction(body: String): Boolean =
        !rejectRegex.containsMatchIn(body) && amountRegex.containsMatchIn(body) && verbRegex.containsMatchIn(body)

    fun extractAmount(body: String): String? = amountRegex.find(body)?.value

    fun isCredit(body: String): Boolean {
        val lower = body.lowercase()
        val c = listOf("credited", "received", "deposited", "refund").mapNotNull { lower.indexOf(it).takeIf { i -> i >= 0 } }.minOrNull()
        val d = listOf("debited", "spent", "paid", "withdrawn", "purchase", "sent").mapNotNull { lower.indexOf(it).takeIf { i -> i >= 0 } }.minOrNull()
        return c != null && (d == null || c < d)
    }

    fun hash(sender: String, body: String): String {
        val digest = MessageDigest.getInstance("SHA-1")
            .digest("${sender.trim().lowercase()}|${body.trim()}".toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }

    fun isEnabled(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_ENABLED, false)

    fun setEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_ENABLED, enabled).apply()
    }

    /** Adds a message; returns its hash, or null if it was already queued. */
    @Synchronized
    fun add(context: Context, sender: String, body: String, receivedAt: Long): String? {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val queue = JSONArray(prefs.getString(KEY_PENDING, "[]"))
        val h = hash(sender, body)
        for (i in 0 until queue.length()) {
            if (queue.optJSONObject(i)?.optString("hash") == h) return null
        }
        queue.put(
            JSONObject()
                .put("hash", h)
                .put("sender", sender)
                .put("body", body)
                .put("receivedAt", receivedAt)
        )
        val trimmed = if (queue.length() > MAX_QUEUE) {
            val t = JSONArray()
            for (i in queue.length() - MAX_QUEUE until queue.length()) t.put(queue.get(i))
            t
        } else queue
        prefs.edit().putString(KEY_PENDING, trimmed.toString()).apply()
        return h
    }

    @Synchronized
    fun markIgnored(context: Context, hash: String) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val queue = JSONArray(prefs.getString(KEY_PENDING, "[]"))
        val kept = JSONArray()
        for (i in 0 until queue.length()) {
            val o = queue.optJSONObject(i) ?: continue
            if (o.optString("hash") != hash) kept.put(o)
        }
        val ignored = JSONArray(prefs.getString(KEY_IGNORED, "[]")).put(hash)
        prefs.edit()
            .putString(KEY_PENDING, kept.toString())
            .putString(KEY_IGNORED, ignored.toString())
            .apply()
    }

    /** Returns {"pending": [...], "ignored": [...]} and clears both lists. */
    @Synchronized
    fun takePending(context: Context): Map<String, Any> {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val queue = JSONArray(prefs.getString(KEY_PENDING, "[]"))
        val ignored = JSONArray(prefs.getString(KEY_IGNORED, "[]"))
        val pending = ArrayList<Map<String, Any>>()
        for (i in 0 until queue.length()) {
            val o = queue.optJSONObject(i) ?: continue
            pending.add(
                mapOf(
                    "hash" to o.optString("hash"),
                    "sender" to o.optString("sender"),
                    "body" to o.optString("body"),
                    "receivedAt" to o.optLong("receivedAt")
                )
            )
        }
        val ignoredList = ArrayList<String>()
        for (i in 0 until ignored.length()) ignoredList.add(ignored.optString(i))
        prefs.edit().putString(KEY_PENDING, "[]").putString(KEY_IGNORED, "[]").apply()
        return mapOf("pending" to pending, "ignored" to ignoredList)
    }
}
