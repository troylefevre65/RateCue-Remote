// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * A helper that Bonjour found on the network. `id` is what it advertises as its `id`, the first 16
 * hexadecimal digits of its certificate's SHA-256. It is null where that did not come with the rest.
 */
data class Sighting(val name: String, val host: String, val port: Int, val id: String?)

/**
 * Where to look for the paired helper. Its address may change from day to day and its certificate
 * does not, so the helper is found by its `id` each time, and the address kept from pairing is
 * only what is tried when Bonjour shows nothing.
 *
 * Nothing here decides whether what answers is the helper. The connection does, by the whole
 * certificate. A wrong place costs one failed try and no more.
 *
 * A Mac that has another address may go on being seen at the old one, for as long as the app is on
 * show, and on a tablet left on its stand that is for days. So [worthLookingAnew] says when enough
 * tries in a row have reached nobody that the network is worth asking again.
 */
class Whereabouts(private val helper: Fingerprint, keptHost: String, keptPort: Int) {
    data class Place(val host: String, val port: Int)

    /** The address that last answered as the helper: the one from pairing, until another has. */
    var kept = Place(keptHost, keptPort)
        private set

    /** The tries since the helper last answered. */
    private var tries = 0

    /** The places tried in this round. A round is over when every place there is has had its try. */
    private val tried = HashSet<Place>()
    private var last: Place? = null

    /**
     * True at every [LOOKS_ANEW]th try in a row that is made with nobody reached. What Bonjour
     * showed is then to be forgotten and looked for from the beginning.
     */
    val worthLookingAnew: Boolean get() = tries > 0 && tries % LOOKS_ANEW == 0

    /**
     * The places worth a try, the likeliest first: a helper advertising this helper's `id`, then
     * one whose `id` could not be read, then the address kept. A helper that advertises another
     * `id` is another helper and is left out, and so is any address outside the home network.
     */
    fun places(seen: Collection<Sighting>): List<Place> {
        val ours = seen.filter { it.id != null && it.id.equals(helper.id, ignoreCase = true) }
        val unread = seen.filter { it.id == null }
        return ((ours + unread).map { Place(it.host, it.port) } + kept)
            .filter { HomeNetwork.allows(it.host) && it.port in 1..65_535 }
            .distinct()
    }

    /**
     * The place to try now: the likeliest that has had no try in this round, and round again. So a
     * helper that Bonjour shows at a new address is tried there next, whatever was tried before.
     * Null when there is none.
     */
    fun next(seen: Collection<Sighting>): Place? {
        val all = places(seen)
        if (all.isEmpty()) return null
        val place = all.firstOrNull { it !in tried } ?: all.first().also { tried.clear() }
        tried.add(place)
        tries += 1
        last = place
        return place
    }

    /** The place last tried answered as the helper. It is kept, and the next search starts from the top. */
    fun reached(): Place? {
        tries = 0
        tried.clear()
        last?.let { kept = it }
        return last
    }

    companion object {
        /**
         * The helper a typed code goes to, among those Bonjour shows: the one of the name that was
         * `chosen`, or the only one there is when none was. A code is shown at one Mac, and another
         * would refuse it. So with several and none chosen there is none, whichever was found first,
         * and one that was chosen and has gone is not replaced by another.
         */
        fun picked(seen: List<Sighting>, chosen: String?): Sighting? =
            if (chosen == null) seen.singleOrNull() else seen.firstOrNull { it.name == chosen }

        /**
         * The helpers that typed digits are tried with, one after the other. The code alone goes to
         * the one that is [picked] and to no other. Digits that name the helper are tried with each
         * there is, the picked one first: whoever has another certificate is sent nothing, so nobody
         * needs to choose, and one chosen by mistake is no hindrance.
         */
        fun tried(seen: List<Sighting>, chosen: String?, digits: TypedCode): List<Sighting> {
            val first = listOfNotNull(picked(seen, chosen))
            return if (digits.namesTheHelper) (first + seen).distinct().take(MOST_TRIED) else first
        }

        /** Each helper tried is one more chance in a million for somebody who answers in the helper's place, so there is an end to it. */
        const val MOST_TRIED = 8

        /**
         * By the session's waits the eighth try comes after half a minute or so, and every eight
         * after it take about one. A helper that was only started again is back before that.
         */
        const val LOOKS_ANEW = 8
    }
}
