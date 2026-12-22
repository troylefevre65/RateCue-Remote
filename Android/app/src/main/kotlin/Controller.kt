// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkRequest
import android.util.Base64
import android.util.Log
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.Outcome
import org.ratecue.remote.core.PictureWatch
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Request
import org.ratecue.remote.core.Session
import org.ratecue.remote.core.Sighting
import org.ratecue.remote.core.Timer
import org.ratecue.remote.core.TransportAction
import org.ratecue.remote.core.Whereabouts
import org.ratecue.remote.core.Wire
import org.ratecue.remote.core.positionAt
import org.ratecue.remote.link.Endpoint
import org.ratecue.remote.link.HelperLine

/**
 * What every screen shows: the pairing, the connection to the helper, the state it last sent, and
 * the picture of the playing track. The screens watch it and ask it to do things. None of them
 * talks to the helper itself.
 *
 * It is connected only while a screen of the app is on show. A remote that is not being looked at
 * holds no connection, and the helper then asks Music nothing.
 *
 * Everything here happens on the main thread.
 */
class Controller(private val context: Context) : Session.Listener {
    fun interface Watcher {
        /** Something a screen shows has changed. */
        fun changed()
    }

    val timer = MainTimer()
    val options = Options(context)
    private val vault = Vault(context)
    private val finder = Finder(context, ::helpersChanged)
    private val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager

    /** The helper this handset is paired with. Null when it is paired with none. */
    var pairing: Vault.Pairing? = vault.read()
        private set

    /** True when a pairing was kept and the phone's key store no longer opens its token. */
    val pairingUnreadable: Boolean get() = vault.unreadable

    private var whereabouts: Whereabouts? = pairing?.let { Whereabouts(it.certificate, it.host, it.port) }
    private val line = HelperLine(::endpoint, timer::post)
    private val session = Session(line, timer, "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", this)

    var link: Link = Link.Idle
        private set

    /** What the helper last sent. Null whenever there is no connection: an old state is never shown as the present one. */
    var state: RemoteState? = null
        private set

    /** The picture of the track in [state]. Null while there is none, and while it is being fetched. */
    var artwork: Bitmap? = null
        private set

    /** What the helper last would not do, in its own words, for a few seconds. */
    var said: String? = null
        private set

    /** Where the helper was last looked for. */
    var address: String? = null
        private set

    /** The helpers Bonjour shows on this network now. */
    val helpers: Collection<Sighting> get() = finder.seen.values

    private val watchers = ArrayList<Watcher>()
    private var onShow = 0
    private var running = false
    private var leaving: Timer.Pending? = null
    private var unsaying: Timer.Pending? = null
    private val pictures = PictureWatch(timer, ::askForPicture)

    /**
     * The picture last shown. [PictureWatch] says when its track is back, or another track of its
     * album has come, and it is shown again without a wait.
     */
    private var lastPicture: Bitmap? = null

    /** True in a build made for trying the app out. Such a build says in the phone's own log what it did about pictures. */
    private val chatty = context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0

    private val network = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            // The Wi-Fi is back: look for the helper now, and not when the next try comes due.
            timer.post { session.tryNow() }
        }
    }

    fun watch(watcher: Watcher) {
        watchers.add(watcher)
    }

    fun unwatch(watcher: Watcher) {
        watchers.remove(watcher)
    }

    /** A screen of the app has come on show. */
    fun shown() {
        onShow += 1
        leaving?.cancel()
        leaving = null
        if (running) return
        running = true
        finder.start()
        try {
            connectivity?.registerNetworkCallback(NetworkRequest.Builder().build(), network)
        } catch (_: Exception) {
            // Without it the session still tries again by itself, every few seconds.
        }
        pairing?.let { session.start(it.token) }
    }

    /** A screen has gone. When none is left, the connection is let go, after a moment in which another may come. */
    fun hidden() {
        onShow -= 1
        if (onShow > 0) return
        leaving = timer.after(LEAVE_AFTER) {
            leaving = null
            if (!running) return@after
            running = false
            session.stop()
            finder.stop()
            try {
                connectivity?.unregisterNetworkCallback(network)
            } catch (_: Exception) {
                // It was never registered.
            }
        }
    }

    /** Keeps a pairing that was just made, in place of any other, and connects. False when the phone could not keep it. */
    fun keep(made: Vault.Pairing): Boolean {
        if (!vault.keep(made)) return false
        pairing = made
        whereabouts = Whereabouts(made.certificate, made.host, made.port)
        if (running) session.start(made.token)
        tell()
        return true
    }

    /** Forgets the helper. The Mac still lists this handset until it is removed there. */
    fun forget() {
        session.stop()
        vault.forget()
        pairing = null
        whereabouts = null
        address = null
        tell()
    }

    fun transport(action: TransportAction) = ask(Request.Transport(action))

    fun seek(position: Double) = ask(Request.Seek(position))

    /** Sets Music's own volume to 100%, the one volume the app sets. */
    fun fullVolume() = ask(Request.MusicVolume(100))

    /** Where the playing track is now, worked out from when the helper read it. */
    fun position(): Double? = state?.positionAt(timer.tick(), session.clock)

    /** A connection of its own for a pairing, which never shares the session's. */
    fun pairingLine(to: Endpoint): HelperLine = HelperLine({ to }, timer::post)

    private fun ask(request: Request) {
        session.request(request) { outcome ->
            when (outcome) {
                is Outcome.Done -> Unit
                is Outcome.Refused -> say(outcome.error.message)
                // With no connection, the line at the top of the screen already says so.
                is Outcome.Lost -> if (outcome.connected) say("The helper did not answer.")
            }
        }
    }

    private fun say(words: String) {
        said = words
        unsaying?.cancel()
        unsaying = timer.after(SAID_FOR) {
            said = null
            tell()
        }
        tell()
    }

    private fun endpoint(): Endpoint? {
        val paired = pairing ?: return null
        val place = whereabouts?.next(finder.seen.values)
        address = place?.let { "${it.host}:${it.port}" }
        return place?.let { Endpoint(it.host, it.port, paired.certificate) }
    }

    private fun helpersChanged() {
        // A helper has appeared or gone. If the session is waiting to try again, it need not wait.
        session.tryNow()
        tell()
    }

    override fun linkChanged(link: Link) {
        this.link = link
        note { "link: ${link::class.simpleName}" }
        if (link is Link.Connected) {
            pictures.anew()
            // The address that answered as the helper is the one to start from next time.
            val reached = whereabouts?.reached()
            val paired = pairing
            if (reached != null && paired != null && (reached.host != paired.host || reached.port != paired.port)) {
                vault.moved(reached.host, reached.port)
                pairing = paired.copy(host = reached.host, port = reached.port)
            }
        }
        tell()
    }

    override fun stateChanged(state: RemoteState?) {
        this.state = state
        picture()
        tell()
    }

    /** Has the playing track's picture asked for when the track has changed. The old one is not shown for the new track. */
    private fun picture() {
        val track = state?.track
        val of = track?.artwork?.let { PictureWatch.Of(it, track.title, track.artist, track.album) }
        val then = pictures.track(of)
        when (then) {
            PictureWatch.Then.STAYS -> return
            PictureWatch.Then.GOES -> artwork = null
            PictureWatch.Then.RETURNS -> artwork = lastPicture
        }
        note {
            val now = state
            when {
                of != null && then == PictureWatch.Then.RETURNS ->
                    "picture: the track is ${of.ref}, words ${of.copy(ref = "").hashCode()}, and the picture last shown is its own or its album's"
                of != null -> "picture: the track is now ${of.ref}, words ${of.copy(ref = "").hashCode()}"
                now == null -> "picture: no state, and so no track"
                now.track != null -> "picture: the track has no name for its picture"
                else -> "picture: the state has no track. Music running ${now.music.running}, allowed ${now.music.allowed}, ${now.music.player}"
            }
        }
    }

    /** Asks the helper for a picture. [PictureWatch] says when to, and whether what comes is shown. */
    private fun askForPicture(asking: PictureWatch.Asking) {
        val of = asking.of
        val size = minOf(Wire.LARGEST_ARTWORK, context.resources.displayMetrics.widthPixels)
        session.request(Request.Artwork(of.ref, size)) { outcome ->
            val bytes = try {
                (outcome as? Outcome.Done)?.reply?.artworkData?.let { Base64.decode(it, Base64.DEFAULT) }
            } catch (_: Exception) {
                null
            }
            val picture = bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
            val mark = if (picture == null) null else bytes.contentHashCode()
            val show = pictures.answered(asking, mark)
            note {
                val came = when (outcome) {
                    is Outcome.Done -> if (picture == null) "nothing that is a picture" else "${bytes.size} bytes, mark $mark"
                    is Outcome.Refused -> "refused, \"${outcome.error.message}\""
                    is Outcome.Lost -> "no answer"
                }
                "picture: ${of.ref}, asking ${asking.attempt + 1}: $came. ${if (show) "Shown." else "Not shown."}"
            }
            if (show) {
                artwork = picture
                lastPicture = picture
                tell()
            }
        }
    }

    /** Words for the phone's own log, from a build made for trying the app out, and from no other. */
    private inline fun note(words: () -> String) {
        if (chatty) Log.d(TAG, words())
    }

    private fun tell() {
        for (watcher in watchers.toList()) watcher.changed()
    }

    private companion object {
        /** The name its lines have in the phone's log. */
        const val TAG = "RateCueRemote"

        /** Long enough for one screen to give way to another, or for the phone to be turned. */
        const val LEAVE_AFTER = 1_500L
        const val SAID_FOR = 7_000L
    }
}
