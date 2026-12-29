package com.example.radiopoc

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory

/**
 * Minimal live-stream player for the AzuraCast POC.
 *
 * Requires `androidx.media3:media3-exoplayer` and the INTERNET permission.
 * Pass the tunnel URL from the UI, e.g.
 * `https://ranjith-radio-poc.serveousercontent.com/listen/demo_broadcast_room/radio.aac`.
 *
 * `serveo-skip-browser-warning` skips Serveo's free-tier browser warning page for
 * this non-browser HTTP client. The longer read timeout avoids ExoPlayer dropping
 * the stream during normal tunnel/network jitter.
 */
class RadioPlayer(context: Context) {
    private val handler = Handler(Looper.getMainLooper())

    private val httpDataSourceFactory = DefaultHttpDataSource.Factory()
        .setConnectTimeoutMs(15_000)
        .setReadTimeoutMs(30_000)
        .setAllowCrossProtocolRedirects(true)
        .setDefaultRequestProperties(
            mapOf("serveo-skip-browser-warning" to "true")
        )

    private val player: ExoPlayer = ExoPlayer.Builder(context.applicationContext)
        .setMediaSourceFactory(
            DefaultMediaSourceFactory(context)
                .setDataSourceFactory(httpDataSourceFactory)
        )
        .build()

    private var released = false
    private var currentUrl: String? = null

    private val listener = object : Player.Listener {
        override fun onPlayerError(error: PlaybackException) {
            val url = currentUrl ?: return
            if (released) return
            // Tunnel reconnects and stream drops are expected in the POC; retry forever.
            handler.removeCallbacksAndMessages(null)
            handler.postDelayed({
                if (!released) startPlayback(url)
            }, RETRY_DELAY_MS)
        }
    }

    init {
        player.addListener(listener)
    }

    /** Start (or switch to) a stream URL. Call from the main thread. */
    fun play(url: String) {
        if (released) return
        val trimmed = url.trim()
        currentUrl = trimmed
        handler.removeCallbacksAndMessages(null)
        startPlayback(trimmed)
    }

    private fun startPlayback(url: String) {
        player.setMediaItem(MediaItem.fromUri(url))
        player.prepare()
        player.play()
    }

    /** Call from Activity.onDestroy() / ViewModel.onCleared(). Main thread. */
    fun release() {
        released = true
        currentUrl = null
        handler.removeCallbacksAndMessages(null)
        player.removeListener(listener)
        player.release()
    }

    private companion object {
        const val RETRY_DELAY_MS = 3_000L
    }
}
