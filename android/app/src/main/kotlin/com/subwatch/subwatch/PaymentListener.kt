package com.subwatch.subwatch

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONObject
import java.io.File

/**
 * Automatic detection. Android calls this for every notification once the
 * person has granted SubWatch "Notification access" in Settings — and only
 * then. A notification is KEPT only when it mentions an amount of money AND
 * either a service SubWatch knows or a subscription word (AutoPay, mandate,
 * renew…): an ordinary UPI payment to a shop or a person is never stored.
 * What is kept stays in the app's private files until SubWatch reads it,
 * then it is deleted. Nothing leaves the phone.
 */
class PaymentListener : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val n = sbn ?: return
        if (n.packageName == packageName) return
        val extras = n.notification?.extras ?: return
        val text = listOfNotNull(
            extras.getCharSequence(Notification.EXTRA_TITLE),
            extras.getCharSequence(Notification.EXTRA_TEXT),
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT),
        ).joinToString("\n").trim()
        if (text.isEmpty() || !worthKeeping(text)) return
        append(applicationContext, n.packageName, n.postTime, text.take(600))
    }

    companion object {
        private const val FILE = "detected_notifications.jsonl"
        private const val MAX_LINES = 300

        private val money = Regex("(₹|\\brs\\.?\\s*[0-9]|\\binr\\s*[0-9])", RegexOption.IGNORE_CASE)

        // Keep in step with Preset.keywords in lib/data/presets.dart.
        private val services = listOf(
            "netflix", "prime video", "amazon prime", "primevideo", "hotstar", "youtube premium",
            "xstream", "google one", "chatgpt", "openai", "spotify", "zee5", "sonyliv", "sony liv",
            "jiocinema", "apple", "icloud", "disney",
        )
        private val words = listOf(
            "autopay", "auto pay", "auto-pay", "mandate", "subscription", "renew", "membership",
            "recurring", "standing instruction", "e-mandate",
        )

        // Not a payment that went through (OTPs, failures, refunds, money
        // received, the notice before an AutoPay). Keep in step with
        // _notAPayment in lib/services/auto_detect.dart.
        private val notAPayment = Regex(
            "\\botp\\b|one[ -]time password|do not share|\\bfailed\\b|declined|unsuccessful|could not be|refund|revers|cashback" +
                "|will be (?:debited|charged|deducted|paid)|to be (?:debited|charged)|pre-?debit|is due\\b|due on|upcoming|scheduled" +
                "|received from|credited to your|credited to a/?c",
            RegexOption.IGNORE_CASE,
        )

        fun worthKeeping(text: String): Boolean {
            val lower = text.lowercase()
            if (!money.containsMatchIn(lower)) return false
            if (notAPayment.containsMatchIn(lower)) return false
            return services.any { lower.contains(it) } || words.any { lower.contains(it) }
        }

        @Synchronized
        fun append(context: Context, pkg: String, at: Long, text: String) {
            try {
                val f = File(context.filesDir, FILE)
                val line = JSONObject().put("package", pkg).put("at", at).put("text", text).toString()
                val lines = if (f.exists()) f.readLines().takeLast(MAX_LINES - 1) else emptyList()
                f.writeText((lines + line).joinToString("\n") + "\n")
            } catch (e: Exception) {
                // A lost notification is a missed suggestion, never a crash.
            }
        }

        /** Everything kept so far, and the file emptied. */
        @Synchronized
        fun take(context: Context): List<Map<String, Any>> {
            val f = File(context.filesDir, FILE)
            if (!f.exists()) return emptyList()
            val out = mutableListOf<Map<String, Any>>()
            try {
                for (line in f.readLines()) {
                    if (line.isBlank()) continue
                    val o = JSONObject(line)
                    out.add(mapOf("package" to o.getString("package"), "at" to o.getLong("at"), "text" to o.getString("text")))
                }
            } catch (e: Exception) {
                // A damaged line ends the read; what was read is still used.
            }
            f.delete()
            return out
        }
    }
}
