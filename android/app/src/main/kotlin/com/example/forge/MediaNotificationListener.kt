package com.example.forge

import android.content.ComponentName
import android.graphics.Bitmap
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import io.flutter.plugin.common.EventChannel
import java.io.ByteArrayOutputStream

/**
 * Reads the phone's active media session so the rest-timer vinyl disc
 * can show the current track. Display-only: nothing is stored or
 * uploaded, and no listening history is kept.
 *
 * Android only grants media sessions to apps the user enabled under
 * Settings > Notification access; until then this service never
 * connects and the disc stays decorative.
 */
class MediaNotificationListener : NotificationListenerService() {

    private val main = Handler(Looper.getMainLooper())
    private var sessions: MediaSessionManager? = null
    private var controller: MediaController? = null
    private var artCacheKey: String? = null
    private var artCache: ByteArray? = null

    private val sessionsListener =
        MediaSessionManager.OnActiveSessionsChangedListener { controllers ->
            main.post { bind(controllers) }
        }

    private val controllerCallback = object : MediaController.Callback() {
        override fun onMetadataChanged(metadata: MediaMetadata?) = push()
        override fun onPlaybackStateChanged(state: PlaybackState?) = push()
        override fun onSessionDestroyed() {
            main.post {
                controller = null
                push()
            }
        }
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        instance = this
        val manager =
            getSystemService(MEDIA_SESSION_SERVICE) as? MediaSessionManager
        sessions = manager
        val component = ComponentName(this, MediaNotificationListener::class.java)
        try {
            manager?.addOnActiveSessionsChangedListener(sessionsListener, component)
            bind(manager?.getActiveSessions(component))
        } catch (_: SecurityException) {
            // Access revoked between connect and query; stay quiet.
            push()
        }
    }

    override fun onListenerDisconnected() {
        try {
            sessions?.removeOnActiveSessionsChangedListener(sessionsListener)
        } catch (_: Exception) {
        }
        controller?.unregisterCallback(controllerCallback)
        controller = null
        if (instance === this) instance = null
        lastState = mapOf("accessGranted" to false, "playing" to false)
        emit(lastState)
        super.onListenerDisconnected()
    }

    /** Prefer a playing session, then any session with a title. */
    private fun bind(controllers: List<MediaController>?) {
        val next = controllers?.firstOrNull { isPlaying(it) }
            ?: controllers?.firstOrNull { titleOf(it.metadata) != null }
            ?: controllers?.firstOrNull()
        if (next?.sessionToken != controller?.sessionToken) {
            controller?.unregisterCallback(controllerCallback)
            controller = next
            controller?.registerCallback(controllerCallback, main)
            artCacheKey = null
            artCache = null
        }
        push()
    }

    private fun isPlaying(c: MediaController): Boolean {
        val state = c.playbackState?.state
        return state == PlaybackState.STATE_PLAYING ||
            state == PlaybackState.STATE_BUFFERING
    }

    private fun titleOf(metadata: MediaMetadata?): String? =
        metadata?.getString(MediaMetadata.METADATA_KEY_TITLE)
            ?: metadata?.getString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE)

    private fun artworkOf(metadata: MediaMetadata?): ByteArray? {
        if (metadata == null) return null
        val key = (titleOf(metadata) ?: "") + "|" +
            (metadata.getString(MediaMetadata.METADATA_KEY_ARTIST) ?: "")
        if (key == artCacheKey) return artCache
        val bitmap = metadata.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
            ?: metadata.getBitmap(MediaMetadata.METADATA_KEY_ART)
            ?: metadata.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON)
        artCacheKey = key
        artCache = bitmap?.let { source ->
            val scaled = if (source.width > 160 || source.height > 160) {
                Bitmap.createScaledBitmap(source, 160, 160, true)
            } else {
                source
            }
            ByteArrayOutputStream().use { out ->
                scaled.compress(Bitmap.CompressFormat.PNG, 100, out)
                out.toByteArray()
            }
        }
        return artCache
    }

    private fun push() {
        val c = controller
        val metadata = c?.metadata
        val state = mutableMapOf<String, Any?>(
            "accessGranted" to true,
            "playing" to (c != null && isPlaying(c)),
            "title" to titleOf(metadata),
            "artist" to (metadata?.getString(MediaMetadata.METADATA_KEY_ARTIST)
                ?: metadata?.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST)
                ?: metadata?.getString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE)),
            "artwork" to artworkOf(metadata)
        )
        lastState = state
        emit(state)
    }

    fun toggle(): Boolean {
        val c = controller ?: return false
        if (isPlaying(c)) c.transportControls.pause()
        else c.transportControls.play()
        return true
    }

    fun next(): Boolean {
        val c = controller ?: return false
        c.transportControls.skipToNext()
        return true
    }

    companion object {
        @Volatile
        var instance: MediaNotificationListener? = null

        @Volatile
        var eventSink: EventChannel.EventSink? = null

        @Volatile
        var lastState: Map<String, Any?> =
            mapOf("accessGranted" to false, "playing" to false)

        fun emit(state: Map<String, Any?>) {
            val sink = eventSink ?: return
            Handler(Looper.getMainLooper()).post { sink.success(state) }
        }
    }
}
