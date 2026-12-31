// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * The connection itself, which the platform supplies. The session calls it on one thread, and every
 * call back must come on that same thread.
 */
interface Line {
    /** Begins a new connection. Whatever an earlier one still has to say is no longer wanted. */
    fun open(events: Events)

    /** False when the text could not be handed to the connection. */
    fun send(text: String): Boolean

    fun close()

    interface Events {
        fun opened()

        /**
         * Something the helper said. `at` is when it came, on the session's clock. The session may
         * hear of it later, where its thread had its hands full. Null where the platform does not
         * say, and then it came now.
         */
        fun text(message: String, at: Long? = null)

        /** The connection ended or could not be made. `why` is for the screen, when there is something to say. */
        fun closed(why: String?)
    }
}

/** The handset's running clock, and a way to be called later. The platform supplies it. */
interface Timer {
    /** Milliseconds on a clock that never jumps. */
    fun tick(): Long

    fun after(millis: Long, action: () -> Unit): Pending

    fun interface Pending {
        fun cancel()
    }
}

/** What the app says about its connection to the helper. */
sealed class Link {
    /** Not trying: the app is not on show, or no helper is paired. */
    data object Idle : Link()

    /**
     * Looking for the helper: a connection is being made, for the first time or again. `failures`
     * counts the tries that have failed in a row, and `why` is what the last one said.
     */
    data class Looking(val failures: Int, val why: String?) : Link()

    /**
     * Connected. `helperCommit` is the commit the helper was built from, and null for a helper
     * whose build does not say: every build of a version says that version, so the commit is what
     * tells one build of it from the next.
     */
    data class Connected(val helperVersion: String, val helperCommit: String? = null) : Link()

    /** The helper no longer knows this handset. It has to be paired again at the Mac. */
    data object Removed : Link()

    /** The helper speaks no version of the protocol that this app does. */
    data class Unsupported(val helperSpeaks: List<Int>) : Link()
}

/** How a request ended. */
sealed class Outcome {
    data class Done(val reply: Incoming.Reply) : Outcome()

    /** The helper answered that it would not, or could not. */
    data class Refused(val error: RemoteError) : Outcome()

    /**
     * No answer came: there is no connection, or the helper did not reply in time. `sent` is true
     * for a request that went out. The Mac may have done what that one asked for all the same.
     * `letGo` is true where the app ended the connection itself, or the helper ended the pairing.
     */
    data class Lost(val connected: Boolean, val sent: Boolean = connected, val letGo: Boolean = false) : Outcome()
}

/**
 * One handset's conversation with the helper: it says hello with the token, keeps the state the
 * helper sends, matches each reply to its request, and when the connection is lost it looks for
 * the helper again until it is told to stop.
 *
 * It has no input or output of its own. The [Line] and the [Timer] are handed in, so the tests run
 * it with neither a network nor a clock.
 */
class Session(
    private val line: Line,
    private val timer: Timer,
    /** The app's version, which `hello` carries. */
    private val app: String,
    private val listener: Listener,
) {
    interface Listener {
        fun linkChanged(link: Link)

        /** The state the helper last sent. Null once the connection is lost: an old state is not shown as the present one. */
        fun stateChanged(state: RemoteState?)

        fun played(event: PlayEvent) {}
    }

    private class Waiting(val done: (Outcome) -> Unit, val timeout: Timer.Pending)

    val clock = HelperClock()

    var link: Link = Link.Idle
        private set

    var state: RemoteState? = null
        private set

    private var token: String? = null

    /** Which connection is the present one. What an earlier one says is dropped. */
    private var generation = 0
    private var open = false
    private var nextId = 1
    private var helloId = 0
    private var failures = 0
    private val waiting = LinkedHashMap<Int, Waiting>()
    private var retry: Timer.Pending? = null
    private var helloTimeout: Timer.Pending? = null

    /** Connects with `token`, and stays connected until [stop]. */
    fun start(token: String) {
        stop()
        this.token = token
        failures = 0
        connect(null)
    }

    /** Closes the connection and stops looking for the helper. */
    fun stop() {
        token = null
        if (end()) show(Link.Idle)
    }

    /** Something has changed since the try under way was begun, which may have been made at the wrong place. */
    private var changed = false

    /**
     * Tries again now, when the session is waiting to. A try that is under way goes on, since it may
     * be at the right place, and when it fails the next comes at once. The app calls it when the
     * network comes back, and when a helper has appeared or has another address.
     */
    fun tryNow() {
        val looking = link as? Link.Looking ?: return
        if (retry == null) {
            changed = true
            return
        }
        retry?.cancel()
        retry = null
        connect(looking.why)
    }

    /**
     * Sends a request. `done` is called once, on the session's thread, however it ends. What is
     * given back is the request's `id`, by which a `play` event names the request it follows, or
     * null when the request could not be sent, and `done` has then been called already.
     */
    fun request(request: Request, done: (Outcome) -> Unit = {}): Int? {
        if (link !is Link.Connected) {
            done(Outcome.Lost(connected = false))
            return null
        }
        val id = nextId++
        if (!line.send(request.text(id))) {
            done(Outcome.Lost(connected = false))
            return null
        }
        // Home is asked of Apple by the helper, which waits longer for Apple than it waits for Music.
        val within = when (request) {
            is Request.Home -> HOME_WITHIN
            // The releases are asked of the place they are published at, which the helper also waits longer for.
            is Request.Updates -> UPDATES_WITHIN
            // A track from outside the library goes into the library first, and the helper waits for Music to have it there.
            is Request.AddToPlaylist -> ADD_WITHIN
            // A cover may have to be looked for first, behind others.
            is Request.Artwork -> ARTWORK_WITHIN
            // The helper may put four questions to the service that has the words, one after the other.
            is Request.Lyrics -> LYRICS_WITHIN
            else -> ANSWER_WITHIN
        }
        val timeout = timer.after(within) { waiting.remove(id)?.done?.invoke(Outcome.Lost(connected = true)) }
        waiting[id] = Waiting(done, timeout)
        return id
    }

    private fun connect(why: String?) {
        val mine = ++generation
        open = false
        changed = false
        show(Link.Looking(failures, why))
        if (mine != generation) return
        helloTimeout = timer.after(HELLO_WITHIN) {
            if (mine == generation) lost("The helper did not answer.")
        }
        line.open(object : Line.Events {
            override fun opened() {
                if (mine == generation) greet()
            }

            override fun text(message: String, at: Long?) {
                // Noted before anything is done with it: what the app does as it hears of a connection takes time of its own.
                if (mine == generation) read(message, at ?: timer.tick())
            }

            override fun closed(why: String?) {
                if (mine == generation) lost(why)
            }
        })
    }

    /** The connection is open. The first thing said on it is hello. */
    private fun greet() {
        val token = token ?: return
        open = true
        helloId = nextId++
        if (!line.send(Request.Hello(token, app).text(helloId))) lost(null)
    }

    private fun read(message: String, at: Long) {
        when (val incoming = Messages.read(message)) {
            is Incoming.Reply -> {
                if (incoming.id == helloId && link !is Link.Connected) greeted(incoming, at) else answered(incoming, at)
            }
            is Incoming.State -> if (link is Link.Connected) keep(incoming.state, at)
            is Incoming.Play -> if (link is Link.Connected) listener.played(incoming.event)
            is Incoming.Bye -> when (incoming.reason) {
                "removed" -> finish(Link.Removed)
                "stopping" -> lost("The helper has stopped.")
                else -> lost(null)
            }
            is Incoming.Unread -> Unit
        }
    }

    private fun greeted(reply: Incoming.Reply, at: Long) {
        helloTimeout?.cancel()
        helloTimeout = null
        val error = reply.error
        when {
            error == null -> {
                failures = 0
                show(Link.Connected(reply.helper.orEmpty(), reply.commit))
                if (link is Link.Connected) reply.state?.let { keep(it, at) }
            }
            error.code == Errors.UNAUTHORIZED -> finish(Link.Removed)
            error.code == Errors.UNSUPPORTED_PROTOCOL -> finish(Link.Unsupported(error.protocols))
            else -> lost(error.message)
        }
    }

    private fun answered(reply: Incoming.Reply, at: Long) {
        val id = reply.id ?: return
        val asked = waiting.remove(id) ?: return
        asked.timeout.cancel()
        val error = reply.error
        if (error == null) {
            reply.state?.let { keep(it, at) }
            asked.done(Outcome.Done(reply))
        } else {
            asked.done(Outcome.Refused(error))
        }
    }

    /** `at` is when it came. The position is worked out from there, so a moment later is a moment behind the music. */
    private fun keep(next: RemoteState, at: Long) {
        next.atMillis?.let { clock.saw(it, at) }
        if (next == state) return
        state = next
        listener.stateChanged(next)
    }

    /** The connection is gone, or was never made. Look for the helper again, a little later each time. */
    private fun lost(why: String?) {
        val atOnce = changed && link is Link.Looking
        if (token == null || !end()) return
        failures += 1
        // The next try is there before anybody is told, so that one who then stops the session has stopped it.
        retry = timer.after(if (atOnce) 0 else RETRY_AFTER[minOf(failures, RETRY_AFTER.size) - 1]) {
            retry = null
            connect(why)
        }
        show(Link.Looking(failures, why))
    }

    /** The helper has said something that trying again will not change. */
    private fun finish(link: Link) {
        token = null
        if (end()) show(link)
    }

    /**
     * Lets go of the present connection and of everything that was waiting on it. False when one
     * who was told of that has stopped the session, or has started it anew: that then stands.
     */
    private fun end(): Boolean {
        val mine = ++generation
        retry?.cancel()
        retry = null
        helloTimeout?.cancel()
        helloTimeout = null
        if (open || link is Link.Looking) line.close()
        open = false
        clock.forget()
        val asked = waiting.values.toList()
        waiting.clear()
        // Whoever ends it for good has taken the token away before.
        val letGo = token == null
        for (one in asked) {
            one.timeout.cancel()
            one.done(Outcome.Lost(connected = false, sent = true, letGo = letGo))
        }
        if (state != null) {
            state = null
            listener.stateChanged(null)
        }
        return mine == generation
    }

    private fun show(next: Link) {
        if (next == link) return
        link = next
        listener.linkChanged(next)
    }

    companion object {
        /** A connection that has not been greeted within this is given up, as the helper gives up one that has not said hello. */
        const val HELLO_WITHIN = 5_000L

        /**
         * A request with no reply within this is told so. It is longer than the ten seconds the
         * helper waits for Music, so that the helper's own answer is the one that is shown.
         */
        const val ANSWER_WITHIN = 13_000L

        /**
         * The same for `home`. The helper waits twenty seconds for Apple before it answers that
         * Apple Music did not, and that answer is the one to show. With the wait for other
         * requests the handset gave up first, said that the helper did not answer, and passed over
         * a Home that came a moment later.
         */
        const val HOME_WITHIN = 23_000L

        /**
         * The same for `updates`. The helper gives the place the releases are published at
         * fifteen seconds, and its answer that the place did not answer is the one to show.
         */
        const val UPDATES_WITHIN = 18_000L

        /**
         * The same for `addToPlaylist`. A track of Apple Music that is not in the library is put
         * there first, and the helper waits twelve seconds for Music to have it before it answers
         * that it was not there: some fourteen seconds in all, by the helper's developer. That
         * answer is the one to show.
         */
        const val ADD_WITHIN = 17_000L

        /**
         * The same for `artwork`. The cover of a line of Up Next may take the helper four
         * questions to Apple's search service, some two or three seconds, and it looks for one
         * after the other: for those of this handset, three at a time, and for those of another.
         */
        const val ARTWORK_WITHIN = 30_000L

        /**
         * The same for `lyrics`. The helper puts no further question to the service that has them
         * once a track has taken twenty seconds, and the last one may take nine.
         */
        const val LYRICS_WITHIN = 30_000L

        /**
         * How long to wait before each new try, in milliseconds. The last is repeated, so that a
         * helper that comes back is found within the ten seconds the specification allows.
         */
        val RETRY_AFTER = longArrayOf(500, 1_000, 2_000, 4_000, 5_000)
    }
}

/**
 * Pairing, from the handset's side: it sends what the person at the Mac was shown, and is given a
 * token. `pair` is the first and only request on its connection. The session that follows opens a
 * connection of its own and says hello there.
 *
 * With the secret from the QR code, the line accepts only the certificate the code named, and with
 * twelve typed digits only the one that these name. With six the line takes whatever certificate it
 * is shown, and the pairing is not to be kept until a person has compared that certificate's check
 * number with the one on the Mac.
 */
class PairingAttempt(
    private val line: Line,
    private val timer: Timer,
    private val proof: Proof,
    /** What the Mac's list of handsets calls this one. */
    private val name: String,
    /** Called once the connection is made, before anything is sent over it. */
    private val connected: () -> Unit = {},
    private val done: (Result) -> Unit,
) {
    sealed class Result {
        /** `helper` is the helper's name, and `handset` what the Mac's list calls this handset by. */
        data class Paired(val token: String, val helper: String, val handset: String) : Result()

        /** The helper answered, and would not pair. `code` is one of [Errors], and `message` is in words for the screen. */
        data class Refused(val code: String, val message: String) : Result()

        /** The helper could not be reached, or did not answer. */
        data class Failed(val why: String?) : Result()
    }

    private var finished = false
    private var timeout: Timer.Pending? = null

    fun start() {
        if (finished) return
        timeout = timer.after(Session.ANSWER_WITHIN) { end(Result.Failed("The helper did not answer.")) }
        line.open(object : Line.Events {
            override fun opened() {
                if (finished) return
                connected()
                if (!line.send(Request.Pair(proof, name).text(1))) end(Result.Failed(null))
            }

            override fun text(message: String, at: Long?) {
                val reply = Messages.read(message) as? Incoming.Reply ?: return
                if (reply.id != 1) return
                val error = reply.error
                val token = reply.token
                when {
                    error != null -> end(Result.Refused(error.code, error.message))
                    token.isNullOrEmpty() -> end(Result.Refused(Errors.BAD_REQUEST, "The helper gave no token."))
                    else -> end(Result.Paired(token, reply.helper.orEmpty(), reply.handset.orEmpty()))
                }
            }

            override fun closed(why: String?) = end(Result.Failed(why))
        })
    }

    fun cancel() {
        if (finished) return
        finished = true
        timeout?.cancel()
        line.close()
    }

    private fun end(result: Result) {
        if (finished) return
        finished = true
        timeout?.cancel()
        line.close()
        done(result)
    }
}
