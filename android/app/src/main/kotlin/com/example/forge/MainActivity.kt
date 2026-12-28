package com.example.forge

import android.app.DownloadManager
import android.content.ComponentName
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import android.view.KeyEvent
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import java.io.File
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "forge/updates")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "installed" -> {
                            @Suppress("DEPRECATION")
                            val info = packageManager.getPackageInfo(packageName, 0)
                            @Suppress("DEPRECATION")
                            result.success(mapOf("version" to info.versionName, "code" to info.versionCode))
                        }
                        "download" -> {
                            val code = call.arguments as Int
                            require(code > 0)
                            val uri = Uri.parse("https://github.com/HogRider-999/FORGE/releases/download/android-$code/FORGE.apk")
                            result.success(download(uri, code))
                        }
                        "install" -> {
                            val path = call.arguments as String
                            result.success(installApk(path))
                        }
                        "downloads" -> {
                            startActivity(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS))
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("unavailable", "Android download service unavailable", null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "forge/display")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "setHighRefreshRate" -> {
                            val enabled = call.arguments as Boolean
                            val attrs = window.attributes
                            val maxRate = maxRefreshRate()
                            attrs.preferredRefreshRate = if (enabled) maxRate else 0f
                            window.attributes = attrs
                            result.success(maxRate)
                        }
                        "setRefreshRate" -> {
                            // User-chosen target (60/90/120 Hz), capped by
                            // what this display actually supports. Battery
                            // saver may still override it system-side.
                            val requested = (call.arguments as Number).toFloat()
                            val maxRate = maxRefreshRate()
                            val applied = requested.coerceIn(60f, maxRate)
                            val attrs = window.attributes
                            attrs.preferredRefreshRate = applied
                            window.attributes = attrs
                            result.success(
                                mapOf("max" to maxRate, "applied" to applied)
                            )
                        }
                        "displayInfo" -> {
                            result.success(mapOf("max" to maxRefreshRate()))
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("unavailable", "Display mode unavailable", null)
                }
            }
        // Rest-timer music disc: current track from the media session
        // (needs the user to grant notification access; see
        // MediaNotificationListener). Display-only, nothing stored.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "forge/media")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "state" -> result.success(mediaState())
                        "toggle" -> {
                            if (MediaNotificationListener.instance?.toggle() != true) {
                                dispatchMediaKey(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)
                            }
                            result.success(null)
                        }
                        "next" -> {
                            if (MediaNotificationListener.instance?.next() != true) {
                                dispatchMediaKey(KeyEvent.KEYCODE_MEDIA_NEXT)
                            }
                            result.success(null)
                        }
                        "openAccessSettings" -> {
                            openNotificationAccessSettings()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("unavailable", "Media session unavailable", null)
                }
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "forge/media/events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    MediaNotificationListener.eventSink = events
                    events?.success(mediaState())
                }

                override fun onCancel(arguments: Any?) {
                    MediaNotificationListener.eventSink = null
                }
            })
    }

    private fun mediaState(): Map<String, Any?> {
        val granted = NotificationManagerCompat
            .getEnabledListenerPackages(this)
            .contains(packageName)
        if (!granted) {
            return mapOf("accessGranted" to false, "playing" to false)
        }
        return MediaNotificationListener.lastState + ("accessGranted" to true)
    }

    private fun dispatchMediaKey(keyCode: Int) {
        val audio = getSystemService(AUDIO_SERVICE) as? AudioManager ?: return
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, keyCode))
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, keyCode))
    }

    private fun openNotificationAccessSettings() {
        // Android 11+ can deep-link straight to FORGE's own toggle.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val component =
                    ComponentName(this, MediaNotificationListener::class.java)
                startActivity(
                    Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                        .putExtra(
                            Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                            component.flattenToString()
                        )
                )
                return
            } catch (_: Exception) {
                // Fall through to the general list.
            }
        }
        try {
            startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        } catch (_: Exception) {
            startActivity(Intent(Settings.ACTION_SETTINGS))
        }
    }

    private fun maxRefreshRate(): Float {
        @Suppress("DEPRECATION")
        return windowManager.defaultDisplay.supportedModes
            .maxOfOrNull { it.refreshRate } ?: 60f
    }

    private fun installApk(path: String): Boolean {
        val file = File(path).canonicalFile
        val updatesDir = File(cacheDir, "updates").canonicalFile
        require(file.parentFile == updatesDir && file.isFile && file.name.endsWith(".apk"))
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(intent)
        return true
    }

    private fun download(uri: Uri, code: Int): Boolean {
        // Older Android versions require broad storage access for public Downloads.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val request = DownloadManager.Request(uri)
                    .setTitle("FORGE $code.apk")
                    .setMimeType("application/vnd.android.package-archive")
                    .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                    .setDestinationInExternalPublicDir(
                        Environment.DIRECTORY_DOWNLOADS, "FORGE-$code-${System.currentTimeMillis()}.apk"
                    )
                val manager = getSystemService(DownloadManager::class.java)
                if (manager.enqueue(request) > 0) return true
            } catch (_: Exception) {
                // A disabled system downloader can still be served by the browser.
            }
        }
        startActivity(Intent(Intent.ACTION_VIEW, uri))
        return false
    }
}
