// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ValueTests {
    @Test
    fun aStampIsReadAsMillisecondsSince1970() {
        assertEquals(0L, Stamp.millis("1970-01-01T00:00:00Z"))
        assertEquals(1_000L, Stamp.millis("1970-01-01T00:00:01.000Z"))
        assertEquals(951_782_400_000L, Stamp.millis("2000-02-29T00:00:00Z"))
        // The helper's own example: 1 797 871 325.12 seconds.
        assertEquals(1_797_871_325_120L, Stamp.millis("2026-12-21T16:42:05.120Z"))
        assertEquals(1_797_871_325_100L, Stamp.millis("2026-12-21T16:42:05.1Z"))
        assertEquals(1_797_871_325_123L, Stamp.millis("2026-12-21T16:42:05.123456Z"))
        for (text in listOf(null, "", "yesterday", "2026-12-21 16:42:05Z", "2026-13-01T00:00:00Z", "2026-12-21T16:42:05+01:00")) {
            assertNull(Stamp.millis(text), "$text")
        }
    }

    @Test
    fun aStampHoldsTheHoursOfADayAndTheDaysOfAMonth() {
        val day = 86_400_000L
        assertEquals(day - 1_000, Stamp.millis("1970-01-01T23:59:59Z"))
        // A minute has a sixtieth second now and then.
        assertEquals(day, Stamp.millis("1970-01-01T23:59:60Z"))
        assertEquals(30 * day + 123, Stamp.millis("1970-01-31T00:00:00.123456789Z"))
        for (text in listOf(
            "1970-01-01T24:00:00Z", "1970-01-01T00:60:00Z", "1970-01-01T00:00:61Z", "1970-00-01T00:00:00Z", "1970-01-00T00:00:00Z",
            "1970-01-32T00:00:00Z", "1970-01-01T00:00:00.Z", "1970-01-01T00:00:00.1234567890Z", "1970-01-01T00:00:00", "01970-01-01T00:00:00Z",
        )) {
            assertNull(Stamp.millis(text), text)
        }
    }

    private fun read(text: String) = Json.parseToJsonElement(text)

    @Test
    fun aStateThatSaysLittleIsReadAsFarAsItGoes() {
        val text = """{"type":"state","music":{},"track":{"duration":0,"position":-1},"format":{"text":"96 kHz"},"next":{},"device":{}}"""
        val state = assertIs<Incoming.State>(Messages.read(text)).state
        assertEquals(RemoteState.Music(running = false, allowed = true, player = Player.Other, volume = null), state.music)
        assertEquals("", state.track?.title)
        assertNull(state.track?.duration)
        assertNull(state.track?.position)
        assertEquals(RemoteState.Format(false, null, null, null, false, false, null, false, null), state.format)
        assertNull(state.next)
        assertNull(state.device)
    }

    @Test
    fun thatMusicDidNotPlayATrackIsReadInTheHelpersWords() {
        fun said(standstill: String?): RemoteState.Standstill? {
            val more = standstill?.let { ",\"standstill\":$it" }.orEmpty()
            return RemoteState.read(read("""{"music":{"running":true,"player":"paused"},"notices":[]$more}""") as JsonObject)!!.standstill
        }
        val words = "Music came to this track and did not play it. Play goes on to the next one."
        assertEquals(RemoteState.Standstill(words, over = false), said("""{"text":"$words","over":false}"""))
        assertEquals(RemoteState.Standstill("Music went on.", over = true), said("""{"text":"Music went on.","over":true}"""))
        // One that does not say that it is over is not.
        assertEquals(RemoteState.Standstill(words, over = false), said("""{"text":"$words"}"""))
        // Without words there is nothing to show, and a helper up to 0.3.16 has nothing of it.
        for (nothing in listOf("""{"over":false}""", """{"text":"","over":true}""", """{"text":" "}""", """{"text":7}""", "\"$words\"", "null", null)) {
            assertNull(said(nothing), "$nothing")
        }
    }

    @Test
    fun howATrackWasMasteredIsReadWhereTheLoudnessIsOneThatATrackCanHave() {
        fun said(master: String?, player: String = "playing"): RemoteState {
            val more = master?.let { ",\"master\":$it" }.orEmpty()
            return RemoteState.read(read("""{"music":{"running":true,"player":"$player"},"notices":[]$more}""") as JsonObject)!!
        }
        val whole = """{"loudness":-6,"loudestPassage":-2.5,"truePeak":0.84375}"""
        assertEquals(RemoteState.Master(-6.0, 0.84375, -2.5), said(whole).master)
        // The other two may be missing, or be no numbers, and the loudness counts all the same.
        assertEquals(RemoteState.Master(-23.0, null, null), said("""{"loudness":-23}""").master)
        assertEquals(RemoteState.Master(-23.0, null, null), said("""{"loudness":-23,"truePeak":"0","loudestPassage":null}""").master)
        // Without a loudness there is nothing to say, and silence and more than full scale are none.
        for (nothing in listOf("""{"truePeak":-0.5}""", """{"loudness":"-6"}""", """{"loudness":0}""", """{"loudness":3}""", """{"loudness":-70}""", "-6", "null", null)) {
            assertNull(said(nothing).master, "$nothing")
        }
        // It is the track's, and while Music does not play it there is no format beside it that it could be said of.
        assertNull(said(whole, player = "paused").mastered)
        assertEquals(said(whole).master, said(whole).mastered)
    }

    @Test
    fun aRefusalThatSaysNothingIsPutInWords() {
        for (more in listOf("", ""","message":" """", ""","message":7""")) {
            val reply = assertIs<Incoming.Reply>(Messages.read("""{"id":1,"ok":false,"error":"playFailed"$more}"""))
            assertEquals(RemoteError(Errors.PLAY_FAILED, "The helper refused the request."), reply.error, more)
        }
    }

    @Test
    fun aNumberTooLargeToBeMeantIsReadAsAbsentAndIsHandedBackAsItCame() {
        for (number in listOf("-9223372036854775808", "9223372036854775808", "18446744073709551615", "-2147483648", "2147483648", "1e300")) {
            assertNull(assertIs<Incoming.Reply>(Messages.read("""{"id":$number,"ok":true,"later":[$number]}""")).id, number)
        }
        assertEquals(2_147_483_647, read("2147483647").asWhole)
        for (number in listOf("9007199254740993", "9223372036854775807", "-9223372036854775808")) assertEquals(number, read(number).toString())
        assertEquals(1.8446744073709552e19, read("18446744073709551615").asNumber)
    }

    @Test
    fun aPlaceThatIsNoNumberIsWrittenAsNone() {
        for (place in listOf(Double.NaN, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY)) {
            assertEquals(JsonNull, (read(Request.Seek(place).text(9)) as JsonObject)["position"], "$place")
        }
        assertEquals(12.5, (read(Request.Seek(12.5).text(9)) as JsonObject)["position"].asNumber)
    }

    /** The note is one character and takes two places. */
    @Test
    fun lengthsAreCountedInPlaces() {
        fun notes(count: Int) = "\uD83C\uDFB5".repeat(count)
        fun fields(key: String, text: String) = JsonObject(mapOf(key to JsonPrimitive(text)))
        assertEquals(notes(100), Entry.coverName(fields("artwork", notes(100))))
        assertNull(Entry.coverName(fields("artwork", notes(101))))
        assertEquals(notes(20), Releases.Release.read(fields("version", notes(20)))?.version)
        assertNull(Releases.Release.read(fields("version", notes(21))))
        fun commit(text: String) = Releases.Release.read(JsonObject(fields("version", "0.3.4") + fields("commit", text)))
        assertEquals(notes(20), commit(notes(20))?.commit)
        assertNull(assertNotNull(commit(notes(21))).commit)
        fun link(count: Int) = PairingLink.parse("ratecue-remote://pair?host=${"%F0%9F%8E%B5".repeat(count)}&port=1&cert=$hex&secret=$secret")
        assertEquals(notes(127), link(127)?.host)
        assertNull(link(128))
    }

    private fun playing(position: Double, readAt: Long, player: Player = Player.Playing, duration: Double? = 300.0) = RemoteState(
        atMillis = readAt,
        music = RemoteState.Music(running = true, allowed = true, player = player, volume = 100),
        track = RemoteState.Track("t", "a", "b", duration, position, readAt, fromCatalog = true, artwork = null),
        format = RemoteState.Format(false, null, null, null, false, false, null, false, null),
        next = null, device = null, notices = emptyList(),
    )

    @Test
    fun thePositionMovesOnWhileMusicPlaysWhateverThePhonesClockSays() {
        val clock = HelperClock()
        // The helper's clock reads 5 000 000 when the phone's running clock reads 700. Nothing ties the two.
        val state = playing(position = 12.5, readAt = 5_000_000)
        assertEquals(12.5, state.positionAt(700, clock), "Before a state has been timed, the position is as it was read.")
        clock.saw(5_000_000, 700)
        assertEquals(12.5, state.positionAt(700, clock))
        assertEquals(14.5, state.positionAt(2_700, clock))
        assertEquals(300.0, state.positionAt(900_000, clock), "The position does not pass the end of the track.")
        assertEquals(12.5, playing(12.5, 5_000_000, Player.Paused).positionAt(2_700, clock))
        assertNull(playing(12.5, 5_000_000).copy(track = null).positionAt(2_700, clock))
    }

    @Test
    fun aStateThatWasAlreadyOldWhenItCameIsNotTakenForAFreshOne() {
        val clock = HelperClock()
        clock.saw(5_000_000, 700)
        // The reply to `state` may carry what the helper read a second ago: made at 5 009 000, here at 10 700.
        clock.saw(5_009_000, 10_700)
        val old = playing(position = 20.0, readAt = 5_009_000)
        assertEquals(21.0, old.positionAt(10_700, clock))
        clock.forget()
        assertEquals(20.0, old.positionAt(10_700, clock))
    }

    /** The device's clock gains on the Mac's, or loses, and a state comes every four minutes, now sooner and now later after it was made. */
    @Test
    fun aRemoteThatIsConnectedForDaysKeepsToTheHelpersClock() {
        for (gains in listOf(50, 5, 0, -5, -50)) {
            val clock = HelperClock()
            val onTheWay = listOf(60L, 12, 150, 35, 900, 20, 80)
            for (state in 0 until 3 * 24 * 15) {
                val made = 5_000_000L + state * 240_000L
                val now = made + onTheWay[state % onTheWay.size]
                val tick = now + now * gains / 1_000_000
                clock.saw(made, tick)
                val off = assertNotNull(clock.millis(tick)) - now
                assertTrue(off in -100..20, "By a clock that is $gains parts in a million faster: $off ms off after ${state / 360.0} days")
            }
        }
    }

    @Test
    fun aPositionReadAfterNowIsNotTakenBack() {
        val clock = HelperClock()
        clock.saw(5_000_000, 700)
        assertEquals(12.5, playing(position = 12.5, readAt = 5_000_900).positionAt(700, clock))
    }

    @Test
    fun formatsAreWrittenAsRateCueWritesThem() {
        assertEquals("96 kHz", FormatWords.rate(96_000))
        assertEquals("44.1 kHz", FormatWords.rate(44_100))
        assertEquals("176.4 kHz", FormatWords.rate(176_400))
        assertEquals("22.05 kHz", FormatWords.rate(22_050))
        assertEquals("11.025 kHz", FormatWords.rate(11_025))
        assertEquals("96 kHz / 24-bit", FormatWords.format(96_000, 24))
        assertEquals("96 kHz", FormatWords.format(96_000, null))
        assertEquals("44.1 kHz / 16-bit (buffered)", FormatWords.upNext(RemoteState.Upcoming("prebuffered", 44_100, 16, false)))
        assertEquals("≈192 kHz / 24-bit (queued)", FormatWords.upNext(RemoteState.Upcoming("queued", 192_000, 24, false)))
        assertEquals("Dolby Atmos (buffered)", FormatWords.upNext(RemoteState.Upcoming("prebuffered", null, null, true)))
        assertEquals("≈Dolby Atmos (queued)", FormatWords.upNext(RemoteState.Upcoming("queued", null, null, true)))
        assertEquals("48 kHz / 24-bit", FormatWords.upNext(RemoteState.Upcoming("a later stage", 48_000, 24, false)))
        assertNull(FormatWords.upNext(RemoteState.Upcoming("queued", null, null, false)))
        assertEquals("96 kHz / 24-bit", FormatWords.device(RemoteState.Device(96_000, 24, true)))
    }

    @Test
    fun aFormatIsNotBrokenOverTwoLines() {
        val gap = "\u00A0"
        val hyphen = "\u2011"
        assertEquals(
            "Device is at 44.1${gap}kHz$gap/${gap}24${hyphen}bit; track is 96${gap}kHz$gap/${gap}24${hyphen}bit",
            FormatWords.unbroken("Device is at 44.1 kHz / 24-bit; track is 96 kHz / 24-bit"),
        )
        assertEquals("Next: ≈192${gap}kHz$gap/${gap}24${hyphen}bit (queued)", FormatWords.unbroken("Next: ≈192 kHz / 24-bit (queued)"))
        assertEquals("Device is at 48${gap}kHz; track is 44.1${gap}kHz$gap/${gap}lossy", FormatWords.unbroken("Device is at 48 kHz; track is 44.1 kHz / lossy"))
        assertEquals("track is 48${gap}kHz$gap/${gap}Dolby${gap}Atmos", FormatWords.unbroken("track is 48 kHz / Dolby Atmos"))
        assertEquals("Device matches the track format", FormatWords.unbroken("Device matches the track format"))
        assertEquals("The hyphen of a well-known word", FormatWords.unbroken("The hyphen of a well-known word"))
    }

    @Test
    fun aFormatThatHasNoRoomGoesOnAfterItsStroke() {
        assertEquals("≈44.1\u00A0kHz\u00A0/ 16\u2011bit", FormatWords.parted("≈44.1 kHz / 16-bit"))
        assertEquals("48\u00A0kHz\u00A0/ Dolby\u00A0Atmos", FormatWords.parted("48 kHz / Dolby Atmos"))
        assertEquals("96\u00A0kHz", FormatWords.parted("96 kHz"))
        assertEquals("—", FormatWords.parted("—"))
        assertEquals(
            listOf("Next: 96\u00A0kHz\u00A0/\u00A024\u2011bit", "Next: 96\u00A0kHz\u00A0/ 24\u2011bit", "Next: 96 kHz / 24-bit"),
            FormatWords.ways("Next: 96 kHz / 24-bit"),
        )
    }

    @Test
    fun theFormatIsSpokenWithItsCertainty() {
        val format = RemoteState.Format(true, "≈44.1 kHz / 16-bit", 44_100, 16, false, false, "estimated", false, "Music-reported rate, unverified")
        assertEquals("≈44.1 kHz / 16-bit. Music-reported rate, unverified.", FormatWords.spoken(format))
        assertEquals("≈44.1 kHz / 16-bit.", FormatWords.spoken(format.copy(certainty = null)))
        assertNull(FormatWords.spoken(format.copy(text = null)))
    }

    @Test
    fun timesAreMinutesAndSeconds() {
        assertEquals("0:00", FormatWords.time(0.0))
        assertEquals("0:12", FormatWords.time(12.5))
        assertEquals("5:28", FormatWords.time(328.832))
        assertEquals("1:02:07", FormatWords.time(3_727.0))
        assertEquals("0:00", FormatWords.time(-3.0))
        assertEquals("0:00", FormatWords.time(Double.NaN))
    }

    @Test
    fun theTimeGoneAndTheTimeLeftAddUpToTheTracksLength() {
        assertEquals("−3:50", FormatWords.timeLeft(98.4, 328.832))
        assertEquals("1:38", FormatWords.time(98.4))
        assertEquals("5:28", FormatWords.time(328.832))
        assertEquals("−0:00", FormatWords.timeLeft(330.0, 328.832))
        // With no position it is the length, and nothing for a track with none.
        assertEquals("5:28", FormatWords.timeLeft(null, 328.832))
        assertEquals("", FormatWords.timeLeft(12.0, null))
        assertEquals("", FormatWords.timeLeft(12.0, 0.0))
    }

    @Test
    fun timesAreSaidInHoursMinutesAndSeconds() {
        assertEquals("0 seconds", FormatWords.timeSaid(0.0))
        assertEquals("1 second", FormatWords.timeSaid(1.9))
        assertEquals("12 seconds", FormatWords.timeSaid(12.5))
        assertEquals("5 minutes", FormatWords.timeSaid(300.0))
        assertEquals("5 minutes 28 seconds", FormatWords.timeSaid(328.832))
        assertEquals("1 hour 5 seconds", FormatWords.timeSaid(3_605.0))
        assertEquals("1 hour 2 minutes 7 seconds", FormatWords.timeSaid(3_727.0))
        assertEquals("0 seconds", FormatWords.timeSaid(-3.0))
        assertEquals("0 seconds", FormatWords.timeSaid(Double.NaN))
    }

    @Test
    fun aPositionIsSaidWithTheTracksLength() {
        assertEquals("1 minute 38 seconds of 5 minutes 28 seconds", Says.position(98.4, 328.832))
        // With no position the screen shows the length, and with no length the time gone.
        assertEquals("5 minutes 28 seconds long", Says.position(null, 328.832))
        assertEquals("1 minute 38 seconds", Says.position(98.4, null))
        assertEquals("1 minute 38 seconds", Says.position(98.4, 0.0))
        assertEquals("", Says.position(null, null))
    }

    @Test
    fun whatASearchFoundIsCounted() {
        val catalog = SearchWatch.Query("blue", SearchScope.Catalog, SearchKind.Songs)
        assertEquals("5 songs", Says.searchFound(catalog, 5, 0, 0))
        assertEquals("1 album", Says.searchFound(catalog.copy(kind = SearchKind.Albums), 1, 0, 0))
        assertEquals("50 artists", Says.searchFound(catalog.copy(kind = SearchKind.Artists), 50, 0, 0))
        // The library is searched for all three at once, and shown in this order. A group with nothing in it is not there.
        val library = SearchWatch.Query("blue", SearchScope.Library, SearchKind.Songs)
        assertEquals("1 artist, 2 albums, 1,206 songs", Says.searchFound(library, 1_206, 1, 2))
        assertEquals("1 album, 6 songs", Says.searchFound(library, 6, 0, 1))
        assertEquals("", Says.searchFound(library, 0, 0, 0))
    }

    private val der = byteArrayOf(0x30, 0x03, 0x02, 0x01, 0x05)
    private val hex = "8d44b8aaa0c1171bd9ea1ecb1fd0e7fe1b3f2a04a61a2ed3a3a8e5a8f3c2e0f1"

    private val secret = "0123456789abcdef0123456789abcdef"

    @Test
    fun aFingerprintIsReadFromItsSixtyFourDigits() {
        val print = Fingerprint.of(der)
        assertEquals(64, print.hex.length)
        assertEquals(print.hex, print.hex.lowercase())
        assertEquals(print.hex.substring(0, 16), print.id)
        assertTrue(print.matches(der))
        assertFalse(print.matches(byteArrayOf(0x30, 0x03, 0x02, 0x01, 0x06)))

        assertEquals(print, Fingerprint.parse(print.hex))
        assertEquals(print, Fingerprint.parse(print.hex.uppercase()))
        for (text in listOf("", "abc", hex.dropLast(1), hex + "0", "z".repeat(64), " $hex", hex.chunked(2).joinToString(":"))) {
            assertNull(Fingerprint.parse(text), text)
        }
    }

    @Test
    fun theCheckNumberIsMadeAsTheHelperMakesIt() {
        // The protocol's own example: a SHA-256 that begins 000000ff gives 000255.
        assertEquals("000255", Fingerprint.parse("000000ff" + "0".repeat(56))?.checkNumber)
        // ffffffff is 4 294 967 295.
        assertEquals("967295", Fingerprint.parse("ffffffff" + "a".repeat(56))?.checkNumber)
        assertEquals("000000", Fingerprint.parse("000f4240" + "1".repeat(56))?.checkNumber)
        // Only the first eight digits count.
        assertEquals(Fingerprint.parse(hex)?.checkNumber, Fingerprint.parse(hex.substring(0, 8) + "0".repeat(56))?.checkNumber)
    }

    @Test
    fun aSecretIsThirtyTwoDigitsAndACodeIsSix() {
        assertTrue(Proof.isSecret(secret))
        for (text in listOf("", secret.dropLast(1), secret + "0", secret.uppercase(), "g".repeat(32))) assertFalse(Proof.isSecret(text), text)
        assertTrue(Proof.isCode("000000"))
        assertTrue(Proof.isCode("123456"))
        // The last is six digits that are not the digits 0 to 9.
        for (text in listOf("", "12345", "1234567", "12345a", " 12345", "١٢٣٤٥٦")) assertFalse(Proof.isCode(text), text)
        // Nor is a digit with a mark on it one.
        assertFalse(Proof.isCode("12345\u03016"))
        assertFalse(Proof.isCode("123\u0301\u0301\u0301"))
        assertFalse(Proof.isSecret("0\u0301" + secret.drop(1)))
        assertFalse(Proof.isSecret("0\u0301" + secret.drop(2)))
    }

    @Test
    fun aHandsetsNameIsSentNoLongerThanTheHelperKeeps() {
        fun sent(name: String): String =
            (kotlinx.serialization.json.Json.parseToJsonElement(Request.Pair(Proof.Code("123456"), name).text(1)) as kotlinx.serialization.json.JsonObject)
                .text("name")!!
        assertEquals("Living room remote", sent("  Living room remote \n"))
        assertEquals("x".repeat(60), sent("x".repeat(80)))
        // A character that takes two places is not cut in half.
        assertEquals("x".repeat(59), sent("x".repeat(59) + "\uD83C\uDFB5" + "y"))
    }

    @Test
    fun aPairingLinkGivesTheHelperItsCertificateAndTheSecret() {
        val link = assertNotNull(PairingLink.parse("ratecue-remote://pair?host=192.168.1.20&port=47826&cert=$hex&secret=$secret"))
        assertEquals("192.168.1.20", link.host)
        assertEquals(47_826, link.port)
        assertEquals(hex, link.certificate.hex)
        assertEquals(secret, link.secret)

        // The parts may come in any order, a part of a later version is passed over, and a percent-escape is undone.
        assertEquals("Hi-Fi-Mac.local", PairingLink.parse("RateCue-Remote://PAIR?secret=$secret&cert=$hex&port=1&host=Hi-Fi-Mac.local&later=1")?.host)
        assertEquals("fe80::1", PairingLink.parse("ratecue-remote://pair?host=%5Bfe80::1%5D&port=1&cert=$hex&secret=$secret")?.host)
        assertEquals(link, PairingLink.parse("  ratecue-remote://pair?host=192.168.1.20&port=47826&cert=$hex&secret=$secret\n"))
    }

    @Test
    fun aLinkOfAnotherHelperTakesThePlaceOfThePairingThatIsThere() {
        val link = assertNotNull(PairingLink.parse("ratecue-remote://pair?host=192.168.1.20&port=47826&cert=$hex&secret=$secret"))
        assertTrue(link.replaces(Fingerprint.parse("0".repeat(64))))
        assertFalse(link.replaces(link.certificate), "The same helper, paired anew.")
        assertFalse(link.replaces(null), "Nothing is paired.")
    }

    @Test
    fun aLinkThatIsNotAPairingLinkIsRefused() {
        val good = "host=192.168.1.9&port=52110&cert=$hex&secret=$secret"
        for (text in listOf(
            "", "https://example.com/pair?$good", "ratecue-remote://other?$good", "ratecue-remote://pair",
            "ratecue-remote://pair?port=52110&cert=$hex&secret=$secret", "ratecue-remote://pair?host=h&port=0&cert=$hex&secret=$secret",
            "ratecue-remote://pair?host=h&port=70000&cert=$hex&secret=$secret", "ratecue-remote://pair?host=h&port=1&cert=abc&secret=$secret",
            "ratecue-remote://pair?host=h&port=1&cert=$hex", "ratecue-remote://pair?host=h&port=1&cert=$hex&secret=",
            "ratecue-remote://pair?host=h&port=1&cert=$hex&secret=tooshort", "ratecue-remote://pair?host=h&port=1&cert=$hex&secret=${secret.uppercase()}",
            "ratecue-remote://pair?host=h&host=i&port=1&cert=$hex&secret=$secret",
            "ratecue-remote://pair?host=evil.example/x&port=1&cert=$hex&secret=$secret",
            "ratecue-remote://pair?host=a%40b&port=1&cert=$hex&secret=$secret", "ratecue-remote://pair?host=h&port=1&cert=$hex&secret=%zz",
        )) {
            assertNull(PairingLink.parse(text), text)
        }
    }
}
