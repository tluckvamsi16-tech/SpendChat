package com.spendchatapp.spendchat

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * FlutterFragmentActivity is required by local_auth (biometric prompt).
 * Hosts the `spendchat/sms` channel used for on-device SMS detection.
 */
class MainActivity : FlutterFragmentActivity() {

    companion object {
        private const val CHANNEL = "spendchat/sms"
        private const val SMS_PERMISSION_REQUEST = 4711
        const val EXTRA_ACTION = "ep_sms_action"
        const val EXTRA_HASH = "ep_sms_hash"
    }

    private var channel: MethodChannel? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var launchAction: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        launchAction = extractAction(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "hasPermission" -> result.success(hasSmsPermission())
                    "requestPermission" -> requestSmsPermission(result)
                    "setEnabled" -> {
                        SmsStore.setEnabled(this, call.argument<Boolean>("enabled") ?: false)
                        result.success(null)
                    }
                    "takePending" -> result.success(SmsStore.takePending(this))
                    "readInbox" -> {
                        val since = call.argument<Number>("since")?.toLong() ?: 0L
                        val limit = call.argument<Number>("limit")?.toInt() ?: 500
                        result.success(readInbox(since, limit))
                    }
                    "takeLaunchAction" -> {
                        result.success(launchAction)
                        launchAction = null
                    }
                    "cancelNotification" -> {
                        SmsNotifier.cancel(this, call.argument<String>("hash") ?: "")
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("sms_error", e.message, null)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = extractAction(intent) ?: return
        val ch = channel
        if (ch != null) {
            ch.invokeMethod("onNotificationAction", action)
        } else {
            launchAction = action
        }
    }

    private fun extractAction(intent: Intent?): Map<String, String>? {
        val action = intent?.getStringExtra(EXTRA_ACTION) ?: return null
        val hash = intent.getStringExtra(EXTRA_HASH) ?: return null
        intent.removeExtra(EXTRA_ACTION)
        return mapOf("action" to action, "hash" to hash)
    }

    private fun hasSmsPermission(): Boolean =
        ContextCompat.checkSelfPermission(this, Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED

    private fun requestSmsPermission(result: MethodChannel.Result) {
        if (hasSmsPermission()) {
            result.success(true)
            return
        }
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.RECEIVE_SMS, Manifest.permission.READ_SMS),
            SMS_PERMISSION_REQUEST
        )
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SMS_PERMISSION_REQUEST) {
            pendingPermissionResult?.success(hasSmsPermission())
            pendingPermissionResult = null
        }
    }

    private fun readInbox(since: Long, limit: Int): List<Map<String, Any>> {
        if (!hasSmsPermission()) return emptyList()
        val out = ArrayList<Map<String, Any>>()
        val projection = arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE)
        contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            projection,
            "${Telephony.Sms.DATE} >= ?",
            arrayOf(since.toString()),
            "${Telephony.Sms.DATE} DESC"
        )?.use { cursor ->
            val iAddr = cursor.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
            val iBody = cursor.getColumnIndexOrThrow(Telephony.Sms.BODY)
            val iDate = cursor.getColumnIndexOrThrow(Telephony.Sms.DATE)
            var scanned = 0
            while (cursor.moveToNext() && out.size < limit && scanned < limit * 10) {
                scanned++
                val body = cursor.getString(iBody) ?: continue
                if (!SmsStore.looksLikeTransaction(body)) continue
                val sender = cursor.getString(iAddr) ?: ""
                out.add(
                    mapOf(
                        "hash" to SmsStore.hash(sender, body),
                        "sender" to sender,
                        "body" to body,
                        "receivedAt" to cursor.getLong(iDate)
                    )
                )
            }
        }
        return out
    }
}
