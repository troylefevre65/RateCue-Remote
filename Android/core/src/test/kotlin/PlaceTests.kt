// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PlaceTests {
    @Test
    fun anAddressIsPlacedAsTheHelperPlacesIt() {
        // The same cases as the helper's own test of `PeerScope`.
        for (address in listOf("127.0.0.1", "127.9.9.9", "::1", "[::1]", "::ffff:127.0.0.1")) {
            assertEquals(HomeNetwork.Scope.ThisDevice, HomeNetwork.scope(address), address)
        }
        for (address in listOf(
            "10.0.0.7", "172.16.0.1", "172.31.255.255", "192.168.1.20", "169.254.3.4", "fe80::1", "fe80::1%wlan0", "FE80::AB:1",
            "febf::1", "fc00::1", "fd12:3456::9", "::ffff:192.168.1.20",
        )) {
            assertEquals(HomeNetwork.Scope.Home, HomeNetwork.scope(address), address)
        }
        for (address in listOf(
            "8.8.8.8", "172.15.0.1", "172.32.0.1", "192.169.1.1", "11.0.0.1", "169.253.1.1", "2001:db8::1", "fec0::1", "::ffff:8.8.8.8", "::",
        )) {
            assertEquals(HomeNetwork.Scope.Outside, HomeNetwork.scope(address), address)
        }
    }

    @Test
    fun aNameIsNotAnAddressAndIsNotLookedUp() {
        for (text in listOf(
            "", "Hi-Fi-Mac.local", "example.com", "192.168.1", "192.168.1.256", "192.168.1.1.1", "192.168.-1.1", "1.2.3.4a", "0x7f.0.0.1",
            "1234", "fe80::1::zz", "localhost", "192.168.1.20:47826", "12345::1",
        )) {
            assertNull(HomeNetwork.scope(text), text)
            assertFalse(HomeNetwork.allows(text), text)
        }
        assertTrue(HomeNetwork.allows("192.168.1.20"))
        assertTrue(HomeNetwork.allows("127.0.0.1"))
        assertFalse(HomeNetwork.allows("8.8.8.8"))
    }

    @Test
    fun anAddressWithMoreAfterItIsAName() {
        assertEquals(HomeNetwork.Scope.Home, HomeNetwork.scope("fe80::1%en0"))
        // Only an address of IPv6 has a zone, and a zone is one word. Undone as a link's escapes are,
        // the first of these is a name of the internet's.
        for (text in listOf(
            "192.168.1.5%2eevil.example", "192.168.1.5%x.evil.example", "192.168.1.5%en0", "fe80::1%x.evil.example", "fe80::1%2eevil.example",
            "fe80::1%", "fe80::1%en0/x", "%en0",
        )) {
            assertNull(HomeNetwork.scope(text), text)
            assertFalse(HomeNetwork.allows(text), text)
        }
        // Some read a number with a zero before it by eights, and it is then another address.
        for (text in listOf("010.0.0.7", "192.168.01.5", "192.168.1.00", "::ffff:010.0.0.7")) assertNull(HomeNetwork.scope(text), text)
        assertEquals(HomeNetwork.Scope.Home, HomeNetwork.scope("10.0.0.0"))
        // An address of IPv6 has three to eight parts.
        assertNull(HomeNetwork.scope("fe80:1"))
        assertEquals(HomeNetwork.Scope.Home, HomeNetwork.scope("fe80:1:2:3:4:5:6:7"))
        assertNull(HomeNetwork.scope("fe80:1:2:3:4:5:6:7:8"))
        // A digit with a mark on it is no digit.
        assertNull(HomeNetwork.scope("fe80::b\u0301"))
        assertNull(HomeNetwork.scope("192.168.1.2\u0301"))
    }

    private val helper = Fingerprint.parse("0123456789abcdef" + "0".repeat(48))!!

    private fun place(host: String, port: Int = 47_826) = Whereabouts.Place(host, port)

    @Test
    fun theHelperIsLookedForByItsIdBeforeTheAddressFromPairing() {
        val where = Whereabouts(helper, "192.168.1.20", 47_826)
        assertEquals(listOf(place("192.168.1.20")), where.places(emptyList()), "With nothing found, the address from pairing is tried.")

        val seen = listOf(
            Sighting("Someone else's Mac", "192.168.1.30", 47_826, "ffffffffffffffff"),
            Sighting("A Mac whose id was not passed on", "192.168.1.40", 47_826, null),
            Sighting("Hi-Fi Mac", "192.168.1.77", 50_001, "0123456789ABCDEF"),
        )
        assertEquals(
            listOf(place("192.168.1.77", 50_001), place("192.168.1.40"), place("192.168.1.20")),
            where.places(seen),
            "The helper's own id first, one that could not be read next, the kept address last, and never another helper.",
        )
    }

    @Test
    fun eachTryMovesOnAndAPlaceThatAnsweredIsKept() {
        val where = Whereabouts(helper, "192.168.1.20", 47_826)
        val seen = listOf(Sighting("Hi-Fi Mac", "192.168.1.77", 47_826, helper.id))
        assertEquals(place("192.168.1.77"), where.next(seen))
        assertEquals(place("192.168.1.20"), where.next(seen))
        assertEquals(place("192.168.1.77"), where.next(seen), "Round again.")
        assertEquals(place("192.168.1.77"), where.reached())
        assertEquals(place("192.168.1.77"), where.kept, "The address that answered replaces the one from pairing.")
        assertEquals(listOf(place("192.168.1.77")), where.places(emptyList()))
        assertEquals(place("192.168.1.77"), where.next(emptyList()))
    }

    @Test
    fun eachPlaceIsTriedOnceARoundAndTheNextSearchStartsFromTheTop() {
        val where = Whereabouts(helper, "192.168.1.77", 47_826)
        val seen = listOf(
            Sighting("Hi-Fi Mac", "192.168.1.77", 47_826, helper.id),
            Sighting("A Mac whose id was not passed on", "192.168.1.40", 47_826, null),
        )
        assertEquals(listOf(place("192.168.1.77"), place("192.168.1.40")), where.places(seen), "Found where it was kept, it is one place.")
        assertEquals(place("192.168.1.77"), where.next(seen))
        where.reached()
        assertEquals(place("192.168.1.77"), where.next(seen))
    }

    @Test
    fun aHelperSeenAtANewAddressIsTriedThereNext() {
        val where = Whereabouts(helper, "192.168.1.20", 47_826)
        assertEquals(place("192.168.1.20"), where.next(emptyList()))
        // Bonjour shows it, elsewhere than it was at pairing. The old address has had its try.
        val found = listOf(Sighting("Hi-Fi Mac", "192.168.1.77", 47_826, helper.id))
        assertEquals(place("192.168.1.77"), where.next(found))
        // And elsewhere again, in the middle of a round.
        val moved = listOf(Sighting("Hi-Fi Mac", "192.168.1.78", 47_826, helper.id))
        assertEquals(place("192.168.1.78"), where.next(moved))
        assertEquals(place("192.168.1.78"), where.next(moved), "Every place has had its try, and the round begins anew.")
        assertEquals(place("192.168.1.20"), where.next(moved))
    }

    @Test
    fun aHelperThatCannotBeReachedIsLookedForAnewAtEveryEighthTry() {
        val where = Whereabouts(helper, "192.168.1.20", 47_826)
        // The Mac has another address since it was seen, and Bonjour does not say so.
        val seen = listOf(Sighting("Hi-Fi Mac", "192.168.1.77", 47_826, helper.id))
        assertFalse(where.worthLookingAnew, "Nothing was tried yet.")
        val anew = (1..24).filter {
            where.next(seen)
            where.worthLookingAnew
        }
        assertEquals(listOf(8, 16, 24), anew)

        // One answer, and the tries are counted from there.
        where.next(seen)
        where.reached()
        assertFalse(where.worthLookingAnew)
        assertEquals(listOf(8), (1..15).filter { where.next(seen); where.worthLookingAnew })
    }

    @Test
    fun theFirstHelperFoundIsNotTakenForAChoiceOnceThereIsAnother() {
        val upstairs = Sighting("Mac upstairs", "192.168.1.20", 47_826, "aaaaaaaaaaaaaaaa")
        val downstairs = Sighting("Mac downstairs", "192.168.1.30", 47_826, "bbbbbbbbbbbbbbbb")
        assertNull(Whereabouts.picked(emptyList(), null))
        assertEquals(upstairs, Whereabouts.picked(listOf(upstairs), null), "The only one there is needs no choosing.")
        assertNull(Whereabouts.picked(listOf(downstairs, upstairs), null))
        assertEquals(downstairs, Whereabouts.picked(listOf(downstairs, upstairs), "Mac downstairs"))
        // The one that was chosen is gone, and the code is not that of the one that is left.
        assertNull(Whereabouts.picked(listOf(upstairs), "Mac downstairs"))
    }

    @Test
    fun digitsThatNameTheHelperAreTriedWithEachThereIsAndTheCodeAloneWithOne() {
        val attic = Sighting("Attic", "192.168.7.21", 47_826, null)
        val study = Sighting("Study", "192.168.7.20", 47_826, null)
        val both = listOf(attic, study)
        val twelve = checkNotNull(TypedCode.read("123 456 399 055"))
        val six = checkNotNull(TypedCode.read("123 456"))

        assertEquals(listOf(study), Whereabouts.tried(listOf(study), null, six))
        assertEquals(listOf(study), Whereabouts.tried(both, "Study", six))
        assertEquals(emptyList(), Whereabouts.tried(both, null, six), "The code would go to each of them, so one has to be chosen.")
        assertEquals(emptyList(), Whereabouts.tried(listOf(attic), "Study", six), "The one that was chosen has gone.")

        assertEquals(both, Whereabouts.tried(both, null, twelve), "Nobody has to choose.")
        assertEquals(listOf(study, attic), Whereabouts.tried(both, "Study", twelve), "The chosen one comes first, and one chosen by mistake is no hindrance.")
        assertEquals(listOf(attic), Whereabouts.tried(listOf(attic), "Study", twelve))
        assertEquals(emptyList(), Whereabouts.tried(emptyList(), null, twelve))

        val many = List(20) { Sighting("Mac $it", "192.168.7.${it + 30}", 47_826, null) }
        assertEquals(listOf(many[12]) + many.take(7), Whereabouts.tried(many, "Mac 12", twelve), "There is an end to it, and the chosen one is among them.")
    }

    @Test
    fun theDigitsAreShownInGroupsOfThree() {
        assertEquals("123 456 399 055", TypedCode.read("123456399055")?.spaced)
        assertEquals("123 456", TypedCode.read("123456")?.spaced)
    }

    @Test
    fun anAddressOutsideTheHomeNetworkIsNeverTried() {
        val abroad = Whereabouts(helper, "203.0.113.9", 47_826)
        assertEquals(emptyList(), abroad.places(emptyList()))
        assertNull(abroad.next(emptyList()))
        assertNull(abroad.reached())
        val seen = listOf(Sighting("Hi-Fi Mac", "8.8.8.8", 47_826, helper.id), Sighting("Hi-Fi Mac", "Hi-Fi-Mac.local", 47_826, helper.id))
        assertEquals(emptyList(), abroad.places(seen), "Neither a public address nor a name is tried, whoever advertises it.")
        assertEquals(emptyList(), Whereabouts(helper, "192.168.1.20", 0).places(emptyList()))
    }

    private fun state(
        running: Boolean = true, allowed: Boolean = true, player: Player = Player.Playing, volume: Int? = 100,
        track: Boolean = true, format: Boolean = true, notices: List<String> = emptyList(),
    ) = RemoteState(
        atMillis = 0,
        music = RemoteState.Music(running, allowed, player, volume),
        track = if (track) RemoteState.Track("Take Five", "The Dave Brubeck Quartet", "Time Out", 328.8, 12.5, 0, true, "track-1") else null,
        format = RemoteState.Format(format, null, null, null, false, false, null, false, null),
        next = null, device = null, notices = notices,
    )

    @Test
    fun theAppSaysWhatStateItsConnectionIsIn() {
        assertEquals("Looking for the helper…", Says.link(Link.Looking(0, null), "Hi-Fi Mac"))
        assertEquals("The helper cannot be reached. Looking for it…", Says.link(Link.Looking(3, null), "Hi-Fi Mac"))
        assertEquals("The helper has stopped. Looking for it…", Says.link(Link.Looking(1, "The helper has stopped."), "Hi-Fi Mac"))
        assertEquals("Connected to Hi-Fi Mac.", Says.link(Link.Connected("0.2.0"), "Hi-Fi Mac"))
        assertEquals("Connected.", Says.link(Link.Connected("0.2.0"), null))
        assertTrue(Says.link(Link.Removed, "Hi-Fi Mac").startsWith("This remote was removed at the Mac."))
        assertEquals(
            "The helper speaks protocol 1, 2 and this app speaks 0. One of the two has to be updated.",
            Says.link(Link.Unsupported(listOf(1, 2)), "Hi-Fi Mac"),
        )
    }

    @Test
    fun theAppSaysWhyThereIsNoTrackAndWhyThereIsNoFormat() {
        assertNull(Says.noTrack(state()))
        assertEquals("Music is not open on the Mac.", Says.noTrack(state(running = false, track = false)))
        assertTrue(Says.noTrack(state(allowed = false, track = false))!!.startsWith("macOS has not let the helper control Music."))
        assertEquals("Nothing is playing.", Says.noTrack(state(player = Player.Stopped, track = false)))
        assertEquals("Music is not answering the helper.", Says.noTrack(state(track = false, notices = listOf(Notices.MUSIC_NOT_ANSWERING))))
        assertEquals("Music is paused with nothing loaded.", Says.noTrack(state(player = Player.Paused, track = false, notices = listOf(Notices.MUSIC_NOT_RESPONDING))))

        assertNull(Says.noFormat(state()))
        assertTrue(Says.noFormat(state(format = false))!!.startsWith("RateCue is not running on the Mac, or its status is more than five seconds old."))
    }

    @Test
    fun aFormatThatIsAbsentBecauseMusicIsNotPlayingIsSaidToBeThat() {
        // RateCue runs and gives no format: while Music plays, RateCue's own words say why.
        assertNull(Says.idleFormat(state()))
        assertEquals("RateCue gives a format while a track plays.", Says.idleFormat(state(player = Player.Paused)))
        assertEquals("RateCue gives a format while a track plays.", Says.idleFormat(state(player = Player.Stopped, track = false)))
        // RateCue not running is said in another place, and a format that is there needs no reason.
        assertNull(Says.idleFormat(state(player = Player.Paused, format = false)))
        val given = state(player = Player.Paused).let { it.copy(format = it.format.copy(text = "96 kHz / 24-bit")) }
        assertNull(Says.idleFormat(given))
    }

    @Test
    fun everyNoticeOfTheProtocolIsPutInWords() {
        val low = state(volume = 70, notices = listOf(Notices.MUSIC_VOLUME_BELOW_FULL))
        assertEquals("Music's digital volume is at 70%.", Says.notice(Notices.MUSIC_VOLUME_BELOW_FULL, low))
        assertTrue(Says.notice(Notices.MUSIC_VOLUME_ZERO, state(volume = 0))!!.contains("will not start playing"))
        assertTrue(Says.isAboutVolume(Notices.MUSIC_VOLUME_BELOW_FULL))
        assertTrue(Says.isAboutVolume(Notices.MUSIC_VOLUME_ZERO))
        assertFalse(Says.isAboutVolume(Notices.LOG_HELPER_NOT_RUNNING))
        assertEquals(
            "RateCue's log helper is not running. No records arrive, so formats stay estimates.",
            Says.notice(Notices.LOG_HELPER_NOT_RUNNING, state()),
        )
        assertTrue(Says.notice(Notices.OTHER_RATE_SWITCHER, state())!!.startsWith("Another program that switches the sample rate"))
        assertTrue(Says.notice(Notices.MUSIC_NOT_RESPONDING, state())!!.startsWith("Music is paused with nothing loaded"))
        // Said where the format would be, and where the track would be, and so not twice.
        assertNull(Says.notice(Notices.RATECUE_NOT_RUNNING, state(format = false)))
        assertNull(Says.notice(Notices.MUSIC_NOT_ANSWERING, state(track = false)))
        assertEquals("Music is not answering the helper.", Says.notice(Notices.MUSIC_NOT_ANSWERING, state()))
        // An alert in Music is said in the helper's words for it, with a track on show or with none.
        assertEquals(
            "Music is showing a message on the Mac's screen, and plays nothing until it is answered there.",
            Says.notice(Notices.MUSIC_SHOWS_ALERT, state()),
        )
        assertEquals(Says.notice(Notices.MUSIC_SHOWS_ALERT, state()), Says.notice(Notices.MUSIC_SHOWS_ALERT, state(track = false)))
        assertFalse(Says.isAboutVolume(Notices.MUSIC_SHOWS_ALERT))
        // One of a later version of the protocol is not passed over in silence.
        assertEquals("The helper gives a notice this version of the app does not know: somethingNew.", Says.notice("somethingNew", state()))
        // Every notice the protocol lists is known here.
        for (notice in listOf(
            Notices.MUSIC_VOLUME_BELOW_FULL, Notices.MUSIC_VOLUME_ZERO, Notices.MUSIC_NOT_RESPONDING, Notices.OTHER_RATE_SWITCHER,
            Notices.LOG_HELPER_NOT_RUNNING, Notices.MUSIC_SHOWS_ALERT,
        )) {
            assertFalse(Says.notice(notice, state())!!.contains("does not know"), notice)
        }
    }

    @Test
    fun musicsStateIsNamed() {
        assertEquals("Playing", Says.player(state()))
        assertEquals("Paused", Says.player(state(player = Player.Paused)))
        assertEquals("Stopped", Says.player(state(player = Player.Stopped)))
        assertEquals("Not open", Says.player(state(running = false)))
        assertEquals("Not allowed to be controlled", Says.player(state(allowed = false)))
        assertEquals("Not answering the helper", Says.player(state(player = Player.Stopped, notices = listOf(Notices.MUSIC_NOT_ANSWERING))))
    }
}
