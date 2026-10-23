package com.subwatch.subwatch

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Two small things Flutter cannot do alone:
 *  - which of the named streaming apps are installed (only those listed in
 *    the manifest's <queries> are visible, by Android's own rule);
 *  - an image someone shared to SubWatch, copied into the app's cache so
 *    Dart can read it.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingShare: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "subwatch/device").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "installedPackages" -> {
                        val asked = call.argument<List<String>>("packages") ?: emptyList()
                        result.success(asked.filter { isInstalled(it) })
                    }
                    "takeSharedImage" -> {
                        result.success(pendingShare)
                        pendingShare = null
                    }
                    // Automatic detection (PaymentListener.kt).
                    "notificationAccess" -> result.success(
                        NotificationManagerCompat.getEnabledListenerPackages(this@MainActivity).contains(packageName),
                    )
                    "openNotificationAccess" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "takeDetected" -> result.success(PaymentListener.take(this@MainActivity))
                    else -> result.notImplemented()
                }
            }
        }
        pendingShare = sharedImagePath(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val path = sharedImagePath(intent) ?: return
        // The app was already open: hand the image over at once.
        channel?.invokeMethod("sharedImage", path)
    }

    private fun isInstalled(pkg: String): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(pkg, 0)
        }
        true
    } catch (e: PackageManager.NameNotFoundException) {
        false
    }

    private fun sharedImagePath(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND) return null
        if (intent.type?.startsWith("image/") != true) return null
        val uri: Uri = (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }) ?: return null
        return try {
            val out = File(cacheDir, "shared_${System.currentTimeMillis()}.img")
            val copied = contentResolver.openInputStream(uri)?.use { input ->
                out.outputStream().use { output -> input.copyTo(output) }
            } ?: return null
            // A screenshot is a few MB; anything far larger is not one.
            if (copied > 30L * 1024 * 1024) {
                out.delete()
                return null
            }
            out.absolutePath
        } catch (e: Exception) {
            null
        }
    }
}
