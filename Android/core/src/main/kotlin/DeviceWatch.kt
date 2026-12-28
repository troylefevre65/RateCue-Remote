// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/** What is seen of a device that does not have the track's format, without a tap on the format. The listener chooses it in Settings. */
enum class DeviceWay(val wire: String) {
    /** A notice that stays until the two match, or until the listener puts it away. */
    Stays("stays"),

    /** A notice that goes by itself after a few seconds. */
    Passes("passes"),

    /** No notice, and a mark at the format alone. The two before it have the mark as well. */
    Mark("mark"),

    /** Neither. */
    Nothing("nothing");

    companion object {
        /** Null for no name, and for one this build does not know. */
        fun read(name: String?): DeviceWay? = entries.firstOrNull { it.wire == name }
    }
}

/** What the listener chose: for a device that differs, and for one that RateCue has at another format on purpose. */
data class DeviceWays(val differs: DeviceWay = DeviceWay.Passes, val onPurpose: DeviceWay = DeviceWay.Mark) {
    fun of(word: DeviceMatch): DeviceWay = when (word) {
        DeviceMatch.Differs -> differs
        DeviceMatch.OnPurpose -> onPurpose
        DeviceMatch.Matches -> DeviceWay.Nothing
    }

    /** The same, with another way for this one of the two. */
    fun with(word: DeviceMatch, way: DeviceWay): DeviceWays = when (word) {
        DeviceMatch.Differs -> copy(differs = way)
        DeviceMatch.OnPurpose -> copy(onPurpose = way)
        DeviceMatch.Matches -> this
    }

    companion object {
        /** From the two names as they are kept. One that is not there, or not known, has the way an app begins with. */
        fun read(differs: String?, onPurpose: String?): DeviceWays =
            DeviceWays().let { DeviceWays(DeviceWay.read(differs) ?: it.differs, DeviceWay.read(onPurpose) ?: it.onPurpose) }
    }
}

/**
 * Whether the device has the playing track's format, and what is seen without a tap where it has
 * not: a mark at the format, and a notice in RateCue's words.
 *
 * Both the answer and the words are RateCue's, and the words always stand behind the tap on the
 * format. RateCue has two answers for a device at another format: that it differs, and that it
 * does so on purpose. The listener chooses for each what is to be seen of it: see [DeviceWay].
 *
 * Nothing is seen until RateCue has given the one answer for [WAITS] without a break. At a change
 * of track the device may be at the other track's format for a moment, before the change or after
 * it. When the one answer comes after the other, it has to stand anew.
 *
 * Nor is anything seen while Music does not play, or where RateCue is not set to switch the
 * device: whoever has that off has chosen the device's format.
 *
 * The helper sends a state when something is another than it was, so none comes because a time is
 * up. `changed` is called then.
 */
class DeviceWatch(
    private val timer: Timer,
    private val ways: () -> DeviceWays,
    private val lasts: () -> Long = { LASTS },
    private val changed: () -> Unit,
) {
    /** What is seen without a tap: the mark for this word of RateCue's, a notice in its words, and whether that goes by itself. */
    data class Shown(val mark: DeviceMatch, val notice: String?, val passes: Boolean)

    private var state: RemoteState? = null

    /** RateCue's word on a device at another format, and since when it has given it. */
    private var word: DeviceMatch? = null
    private var wordAt = 0L

    /** RateCue's words with that, and since when it has given these. */
    private var words: String? = null
    private var wordsAt = 0L

    /** Since when a notice has been on show with these words. Null while none is. */
    private var upAt: Long? = null

    /** The words of the notice that went last, by itself or by the listener's hand, and what they were of. */
    private var away: String? = null
    private var awayOf: DeviceMatch? = null

    /** True while Now Playing is on show, which has the notice. */
    private var onShow = false

    /** True while what stands behind the tap on the format is open there. */
    private var open = false
    private var pending: Timer.Pending? = null

    /** What is seen now without a tap. Null while there is nothing. */
    var shown: Shown? = null
        private set

    /** A state is on show. With null there is no connection, and so none. */
    fun state(state: RemoteState?) {
        val now = timer.tick()
        this.state = state
        val word = word(state)
        if (word != this.word) {
            this.word = word
            wordAt = now
            words = null
            upAt = null
        }
        val said = if (word == null) null else state?.device?.matchText
        if (said != words) {
            words = said
            wordsAt = now
            // A notice on show takes RateCue's new words at once, and has its time anew for them.
            if (upAt != null) upAt = now
        }
        if (awayOf?.let { staysAway(state, it) } == false) forget()
        look()
    }

    /** Now Playing is on show or not, with what stands behind the tap open or not. The time of a notice runs only while it can be seen. */
    fun seen(onShow: Boolean, open: Boolean) {
        if (onShow == this.onShow && open == this.open) return
        this.onShow = onShow
        this.open = open
        look()
    }

    /** The listener put the notice away. */
    fun putAway() {
        if (upAt == null) return
        went()
        look()
    }

    /** The listener chose anew, and is shown what is so now. */
    fun chosen() {
        forget()
        look()
    }

    /** The app was left. What is so when it is come back to is news. */
    fun left() = forget()

    /** Has the words that went be said again. */
    private fun forget() {
        away = null
        awayOf = null
    }

    /** The words on show are not to be said again by a notice for now. */
    private fun went() {
        away = words
        awayOf = word
        upAt = null
    }

    /** Works out what is seen now, and when to look again with no state that says so. */
    private fun look() {
        pending?.cancel()
        pending = null
        val now = timer.tick()
        val lasts = lasts()
        var next = shown(state, ways(), now - wordAt, now - wordsAt, upAt?.let { now - it }, away, open, lasts)
        if (!onShow) next = next?.copy(notice = null)
        when {
            next?.notice != null -> if (upAt == null) {
                upAt = now
                forget()
            }
            // Its time is over, or whoever has the rest of the format open has the words in front of them.
            next?.passes == true && onShow && (upAt != null || open && now - wordsAt >= WAITS) -> went()
            else -> upAt = null
        }
        shown = next
        if (word == null) return
        val goes = upAt?.takeIf { next?.passes == true }?.plus(lasts)
        val due = listOfNotNull(wordAt + WAITS, wordsAt + WAITS, goes).filter { it > now }.minOrNull() ?: return
        pending = timer.after(due - now) {
            pending = null
            val before = shown
            look()
            if (shown != before) changed()
        }
    }

    /** What stands of the device behind the tap: its format on a line of its own, RateCue's words, or both. */
    data class Said(val format: String?, val match: String?)

    companion object {
        /** How long RateCue has to give one answer before anything is seen of it, in milliseconds. */
        const val WAITS = 5_000L

        /** How long a notice that goes by itself is on show, in milliseconds. */
        const val LASTS = 8_000L

        /** RateCue's word on a device at another format than the track's. Null where nothing is to be seen of one. */
        private fun word(state: RemoteState?): DeviceMatch? {
            val device = state?.device ?: return null
            if (device.matchText == null || !device.switching || state.music.player != Player.Playing) return null
            return device.match?.takeIf { it != DeviceMatch.Matches }
        }

        /**
         * What is seen without a tap where RateCue has given its word on the device for `since`
         * milliseconds, and its words with it for `stood`. `up` is how long a notice has been on
         * show with these words, and null where none is. `away` are the words of the one that
         * went last. While what stands behind the tap is `open`, no notice passes by: the words
         * are there. Null where nothing is seen.
         */
        fun shown(state: RemoteState?, ways: DeviceWays, since: Long, stood: Long, up: Long?, away: String?, open: Boolean, lasts: Long = LASTS): Shown? {
            val word = word(state) ?: return null
            val way = ways.of(word)
            if (since < WAITS || way == DeviceWay.Nothing) return null
            val words = state?.device?.matchText
            val said = words != away && when (way) {
                DeviceWay.Stays -> up != null || stood >= WAITS
                DeviceWay.Passes -> !open && if (up == null) stood >= WAITS else up < lasts
                else -> false
            }
            return Shown(word, words.takeIf { said }, passes = way == DeviceWay.Passes)
        }

        /**
         * Whether the words of a notice that went stay away now that this state has come. `of` is
         * RateCue's answer they were given with. While Music is paused RateCue gives none, and
         * with no connection there is none. That is no news, and another answer is.
         */
        fun staysAway(state: RemoteState?, of: DeviceMatch): Boolean = state?.device?.match.let { it == null || it == of }

        /**
         * What is said of the device behind the tap on the format. RateCue's words for a
         * difference have the device's format in them, and stand alone then. While they are
         * `noticed`, by a notice on show, they are not said here a second time.
         */
        fun behindTheTap(state: RemoteState, noticed: Boolean): Said? {
            val device = state.device ?: return null
            val format = FormatWords.device(device)
            val match = device.matchText?.takeUnless { noticed } ?: return Said(format, null)
            return Said(format.takeUnless { it in match }, match)
        }

        /**
         * The same where what plays is shown alone, with nothing to tap. RateCue's words for a
         * device at another format stand there from when it is `seen` without a tap: at a change of
         * track it may be at one for a moment, and long words would come and go. Until then its
         * format stands by itself.
         */
        fun standingAlone(state: RemoteState, seen: Shown?): Said? =
            behindTheTap(state, noticed = seen == null && state.device?.match != DeviceMatch.Matches)
    }
}
