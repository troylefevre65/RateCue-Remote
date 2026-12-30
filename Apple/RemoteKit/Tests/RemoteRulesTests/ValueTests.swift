// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteRules

@Suite struct ValueTests {
    @Test func aStampIsReadAsMillisecondsSince1970() {
        #expect(Stamp.millis("1970-01-01T00:00:00Z") == 0)
        #expect(Stamp.millis("1970-01-01T00:00:01.000Z") == 1_000)
        #expect(Stamp.millis("2000-02-29T00:00:00Z") == 951_782_400_000)
        // The helper's own example: 1 797 871 325.12 seconds.
        #expect(Stamp.millis("2026-12-21T16:42:05.120Z") == 1_797_871_325_120)
        #expect(Stamp.millis("2026-12-21T16:42:05.1Z") == 1_797_871_325_100)
        #expect(Stamp.millis("2026-12-21T16:42:05.123456Z") == 1_797_871_325_123)
        for text in [nil, "", "yesterday", "2026-12-21 16:42:05Z", "2026-13-01T00:00:00Z", "2026-12-21T16:42:05+01:00"] {
            #expect(Stamp.millis(text) == nil, "\(text ?? "nil")")
        }
    }

    private func playing(_ position: Double, readAt: Int, _ player: Player = .playing) -> RemoteState {
        RemoteState(
            atMillis: readAt,
            music: .init(running: true, player: player, volume: 100),
            track: .init(title: "t", artist: "a", album: "b", duration: 300, position: position, positionAtMillis: readAt, fromCatalog: true)
        )
    }

    @Test func thePositionMovesOnWhileMusicPlaysWhateverThePhonesClockSays() {
        var clock = HelperClock()
        // The helper's clock reads 5 000 000 when the device's running clock reads 700. Nothing ties the
        // two.
        let state = playing(12.5, readAt: 5_000_000)
        #expect(state.position(at: 700, clock: clock) == 12.5, "Before a state has been timed, the position is as it was read.")
        clock.saw(helperMillis: 5_000_000, tick: 700)
        #expect(state.position(at: 700, clock: clock) == 12.5)
        #expect(state.position(at: 2_700, clock: clock) == 14.5)
        #expect(state.position(at: 900_000, clock: clock) == 300, "The position does not pass the end of the track.")
        #expect(playing(12.5, readAt: 5_000_000, .paused).position(at: 2_700, clock: clock) == 12.5)
        var without = state
        without.track = nil
        #expect(without.position(at: 2_700, clock: clock) == nil)
    }

    @Test func aStateThatWasAlreadyOldWhenItCameIsNotTakenForAFreshOne() {
        var clock = HelperClock()
        clock.saw(helperMillis: 5_000_000, tick: 700)
        // The reply to `state` may carry what the helper read a second ago: made at 5 009 000, here at
        // 10 700.
        clock.saw(helperMillis: 5_009_000, tick: 10_700)
        let old = playing(20, readAt: 5_009_000)
        #expect(old.position(at: 10_700, clock: clock) == 21)
        clock.forget()
        #expect(old.position(at: 10_700, clock: clock) == 20)
    }

    /// The device's clock gains on the Mac's, or loses, and a state comes every four minutes, now sooner and now later after
    /// it was made.
    @Test(arguments: [50, 5, 0, -5, -50])
    func aRemoteThatIsConnectedForDaysKeepsToTheHelpersClock(gains: Int) throws {
        var clock = HelperClock()
        let onTheWay = [60, 12, 150, 35, 900, 20, 80]
        for state in 0..<(3 * 24 * 15) {
            let made = 5_000_000 + state * 240_000
            let now = made + onTheWay[state % onTheWay.count]
            let tick = now + now * gains / 1_000_000
            clock.saw(helperMillis: made, tick: tick)
            let off = try #require(clock.millis(at: tick)) - now
            #expect((-100...20).contains(off), "By a clock that is \(gains) millionths faster: \(off) ms off after \(Double(state) / 360) days")
        }
    }

    @Test func formatsAreWrittenAsRateCueWritesThem() {
        #expect(FormatWords.rate(96_000) == "96 kHz")
        #expect(FormatWords.rate(44_100) == "44.1 kHz")
        #expect(FormatWords.rate(176_400) == "176.4 kHz")
        #expect(FormatWords.rate(22_050) == "22.05 kHz")
        #expect(FormatWords.rate(11_025) == "11.025 kHz")
        #expect(FormatWords.format(96_000, 24) == "96 kHz / 24-bit")
        #expect(FormatWords.format(96_000, nil) == "96 kHz")
        #expect(FormatWords.upNext(.init(stage: "prebuffered", rateHz: 44_100, bitDepth: 16)) == "44.1 kHz / 16-bit (buffered)")
        #expect(FormatWords.upNext(.init(stage: "queued", rateHz: 192_000, bitDepth: 24)) == "≈192 kHz / 24-bit (queued)")
        #expect(FormatWords.upNext(.init(stage: "prebuffered", dolbyAtmos: true)) == "Dolby Atmos (buffered)")
        #expect(FormatWords.upNext(.init(stage: "queued", dolbyAtmos: true)) == "≈Dolby Atmos (queued)")
        #expect(FormatWords.upNext(.init(stage: "a later stage", rateHz: 48_000, bitDepth: 24)) == "48 kHz / 24-bit")
        #expect(FormatWords.upNext(.init(stage: "queued")) == nil)
        #expect(FormatWords.device(.init(rateHz: 96_000, bitDepth: 24, switching: true)) == "96 kHz / 24-bit")
    }

    @Test func aFormatIsNotBrokenOverTwoLines() {
        #expect(FormatWords.unbroken("Device is at 44.1 kHz / 24-bit; track is 96 kHz / 24-bit")
            == "Device is at 44.1\u{A0}kHz\u{A0}/\u{A0}24\u{2011}bit; track is 96\u{A0}kHz\u{A0}/\u{A0}24\u{2011}bit")
        #expect(FormatWords.unbroken("Next: ≈192 kHz / 24-bit (queued)") == "Next: ≈192\u{A0}kHz\u{A0}/\u{A0}24\u{2011}bit (queued)")
        #expect(FormatWords.unbroken("The hyphen of a well-known word") == "The hyphen of a well-known word")
    }

    @Test func inANarrowPlaceAFormatGoesOnAfterItsStroke() {
        #expect(FormatWords.parted("≈44.1 kHz / 16-bit") == "≈44.1\u{A0}kHz\u{A0}/ 16\u{2011}bit")
        #expect(FormatWords.parted("48 kHz / Dolby Atmos") == "48\u{A0}kHz\u{A0}/ Dolby\u{A0}Atmos")
        #expect(FormatWords.parted("96 kHz") == "96\u{A0}kHz")
        #expect(FormatWords.parted("\u{2014}") == "\u{2014}")
    }

    @Test func theFormatIsSpokenWithItsCertainty() {
        var format = RemoteState.Format(
            available: true, text: "≈44.1 kHz / 16-bit", rateHz: 44_100, bitDepth: 16, level: "estimated", certainty: "Music-reported rate, unverified"
        )
        #expect(FormatWords.spoken(format) == "≈44.1 kHz / 16-bit. Music-reported rate, unverified.")
        format.certainty = nil
        #expect(FormatWords.spoken(format) == "≈44.1 kHz / 16-bit.")
        format.certainty = "Music-reported rate, unverified"
        format.text = nil
        #expect(FormatWords.spoken(format) == nil)
    }

    @Test func timesAreMinutesAndSeconds() {
        #expect(FormatWords.time(0) == "0:00")
        #expect(FormatWords.time(12.5) == "0:12")
        #expect(FormatWords.time(328.832) == "5:28")
        #expect(FormatWords.time(3_727) == "1:02:07")
        #expect(FormatWords.time(-3) == "0:00")
        #expect(FormatWords.time(.nan) == "0:00")
        // The time gone and the time left add up to the length on show.
        #expect(FormatWords.left(12.9, of: 328.832) == "\u{2212}5:16")
        #expect(FormatWords.left(0, of: 328.832) == "\u{2212}5:28")
        #expect(FormatWords.left(400, of: 328.832) == "\u{2212}0:00")
        #expect(FormatWords.left(-3, of: 60) == "\u{2212}1:00")
        #expect(FormatWords.left(nil, of: 328.832) == "5:28")
        #expect(FormatWords.left(12, of: nil) == "" && FormatWords.left(12, of: 0) == "")
    }

    private let der = Data([0x30, 0x03, 0x02, 0x01, 0x05])
    private let hex = "8d44b8aaa0c1171bd9ea1ecb1fd0e7fe1b3f2a04a61a2ed3a3a8e5a8f3c2e0f1"
    private let secret = "0123456789abcdef0123456789abcdef"

    @Test func aTrackIsNamedByWhatItHas() {
        #expect(Says.named(.init(title: "Take Five")) == "Take Five" && Says.named(.init(title: " ")) == "No title")
        #expect(Says.under(.init(title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out")) == "The Dave Brubeck Quartet \u{2014} Time Out")
        #expect(Says.under(.init(title: "Take Five", album: "Time Out")) == "Time Out" && Says.under(.init(title: "Take Five")) == "")
    }

    @Test func aFingerprintIsReadFromItsSixtyFourDigits() {
        let print = Fingerprint(of: der)
        #expect(print.hex.count == 64)
        #expect(print.hex == print.hex.lowercased())
        #expect(print.id == String(print.hex.prefix(16)))
        #expect(print.matches(der))
        #expect(!print.matches(Data([0x30, 0x03, 0x02, 0x01, 0x06])))

        #expect(Fingerprint(parsing: print.hex) == print)
        #expect(Fingerprint(parsing: print.hex.uppercased()) == print)
        let digits = Array(hex)
        let withColons = stride(from: 0, to: 64, by: 2).map { String(digits[$0..<$0 + 2]) }.joined(separator: ":")
        for text in ["", "abc", String(hex.dropLast()), hex + "0", String(repeating: "z", count: 64), " \(hex)", withColons] {
            #expect(Fingerprint(parsing: text) == nil, "\(text)")
        }
    }

    @Test func theCheckNumberIsMadeAsTheHelperMakesIt() throws {
        func number(_ start: String, _ rest: Character) throws -> String {
            try #require(Fingerprint(parsing: start + String(repeating: rest, count: 56))).checkNumber
        }
        // The protocol's own example: a SHA-256 that begins 000000ff gives 000255.
        #expect(try number("000000ff", "0") == "000255")
        // ffffffff is 4 294 967 295.
        #expect(try number("ffffffff", "a") == "967295")
        #expect(try number("000f4240", "1") == "000000")
        // Only the first eight digits count.
        #expect(try number(String(hex.prefix(8)), "0") == Fingerprint(parsing: hex)?.checkNumber)
    }

    @Test func aSecretIsThirtyTwoDigitsAndACodeIsSix() {
        #expect(Proof.isSecret(secret))
        for text in ["", String(secret.dropLast()), secret + "0", secret.uppercased(), String(repeating: "g", count: 32)] {
            #expect(!Proof.isSecret(text), "\(text)")
        }
        #expect(Proof.isCode("000000"))
        #expect(Proof.isCode("123456"))
        // The last is six digits that are not the digits 0 to 9.
        for text in ["", "12345", "1234567", "12345a", " 12345", "١٢٣٤٥٦"] { #expect(!Proof.isCode(text), "\(text)") }
        // As they are typed, one after another, pasted, or with more than there are.
        for (text, spaced) in [("", ""), ("12", "12"), ("123", "123"), ("1234", "123 4"), ("123 ", "123"), ("123 4567", "123 456 7"), ("123-456-399-055", "123 456 399 055"),
                               ("1234563990551", "123 456 399 055"), ("١٢3", "3"), ("12345\u{301}6", "123 456")] {
            #expect(TypedCode.spaced(text) == spaced, "\(text)")
        }
    }

    @Test func aHandsetsNameIsSentNoLongerThanTheHelperKeeps() {
        func sent(_ name: String) -> String? { JSON(parsing: Request.pair(.code("123456"), name: name).text(id: 1))?.asObject?.text("name") }
        #expect(sent("  Living room remote \n") == "Living room remote")
        #expect(sent(String(repeating: "x", count: 80)) == String(repeating: "x", count: 60))
        // A character that takes two places is not cut in half.
        #expect(sent(String(repeating: "x", count: 59) + "\u{1F3B5}y") == String(repeating: "x", count: 59))
    }

    @Test func aPairingLinkGivesTheHelperItsCertificateAndTheSecret() throws {
        let link = try #require(PairingLink(parsing: "ratecue-remote://pair?host=192.168.1.20&port=47826&cert=\(hex)&secret=\(secret)"))
        #expect(link.host == "192.168.1.20")
        #expect(link.port == 47_826)
        #expect(link.certificate.hex == hex)
        #expect(link.secret == secret)

        // The parts may come in any order, a part of a later version is passed over, and a percent-escape
        // is undone.
        let turned = PairingLink(parsing: "RateCue-Remote://PAIR?secret=\(secret)&cert=\(hex)&port=1&host=Hi-Fi-Mac.local&later=1")
        #expect(turned?.host == "Hi-Fi-Mac.local")
        #expect(PairingLink(parsing: "ratecue-remote://pair?host=%5Bfe80::1%5D&port=1&cert=\(hex)&secret=\(secret)")?.host == "fe80::1")
        #expect(PairingLink(parsing: "  ratecue-remote://pair?host=192.168.1.20&port=47826&cert=\(hex)&secret=\(secret)\n") == link)
    }

    @Test func aLinkOfAnotherHelperTakesThePlaceOfThePairingThatIsThere() throws {
        let link = try #require(PairingLink(parsing: "ratecue-remote://pair?host=192.168.1.20&port=47826&cert=\(hex)&secret=\(secret)"))
        #expect(link.replaces(Fingerprint(parsing: String(repeating: "0", count: 64))))
        #expect(!link.replaces(link.certificate), "The same helper, paired anew.")
        #expect(!link.replaces(nil), "Nothing is paired.")
    }

    @Test func aLinkThatIsNotAPairingLinkIsRefused() {
        let good = "host=192.168.1.9&port=52110&cert=\(hex)&secret=\(secret)"
        let pair = "ratecue-remote://pair"
        for text in [
            "", "https://example.com/pair?\(good)", "ratecue-remote://other?\(good)", pair,
            "\(pair)?port=52110&cert=\(hex)&secret=\(secret)", "\(pair)?host=h&port=0&cert=\(hex)&secret=\(secret)",
            "\(pair)?host=h&port=70000&cert=\(hex)&secret=\(secret)", "\(pair)?host=h&port=1&cert=abc&secret=\(secret)",
            "\(pair)?host=h&port=1&cert=\(hex)", "\(pair)?host=h&port=1&cert=\(hex)&secret=",
            "\(pair)?host=h&port=1&cert=\(hex)&secret=tooshort", "\(pair)?host=h&port=1&cert=\(hex)&secret=\(secret.uppercased())",
            "\(pair)?host=h&host=i&port=1&cert=\(hex)&secret=\(secret)",
            "\(pair)?host=evil.example/x&port=1&cert=\(hex)&secret=\(secret)",
            "\(pair)?host=a%40b&port=1&cert=\(hex)&secret=\(secret)", "\(pair)?host=h&port=1&cert=\(hex)&secret=%zz"
        ] {
            #expect(PairingLink(parsing: text) == nil, "\(text)")
        }
    }

    // MARK: From the Kotlin's FixtureTests

    @Test func theHelpersCommitIsReadFromItsHelloWhenItIsOneWordOfFortyCharactersAtTheMost() throws {
        func read(_ commit: String) throws -> String? {
            let text = #"{"id":1,"ok":true,"helper":"0.2.0"\#(commit),"protocols":[0]}"#
            guard case let .reply(reply) = Incoming(reading: text) else { throw Fixtures.NotThere(name: text) }
            return reply.commit
        }
        let forty = String(repeating: "a", count: 40)
        #expect(try read(#","commit":"77c95fa""#) == "77c95fa")
        #expect(try read(#","commit":"77c95fa-dirty""#) == "77c95fa-dirty")
        // One word is kept as it came, also one with a tag before the commit.
        #expect(try read(#","commit":"v0.2.0-3-g77c95fa""#) == "v0.2.0-3-g77c95fa")
        #expect(try read(#","commit":"\#(forty)""#) == forty)
        // A helper whose build does not say leaves it out. Nothing else is shown as a commit.
        for commit in ["", #""""#, #""\#(forty)a""#, #""77c95fa and more""#, #""77c95fa\n""#, "7", "true"] {
            #expect(try read(commit.isEmpty ? "" : #","commit":\#(commit)"#) == nil, "\(commit)")
        }
    }

    @Test func musicsRepeatIsReadInItsThreeWordsAndWrittenInThem() throws {
        func read(_ more: String) throws -> MusicRepeat? {
            let text = #"{"type":"state","music":{"running":true,"allowed":true,"player":"playing"\#(more)}}"#
            guard case let .state(state) = Incoming(reading: text) else { throw Fixtures.NotThere(name: text) }
            return state.music.repeats
        }
        for (mode, word) in [(MusicRepeat.off, "off"), (.one, "one"), (.all, "all")] {
            #expect(try read(#","repeat":"\#(word)""#) == mode)
            #expect(JSON(parsing: Request.repeats(mode).text(id: 9)) == .object(["id": 9, "type": "repeat", "mode": .text(word)]))
        }
        // A helper built before the state said it leaves it out, and a word this build does not know says
        // nothing. Neither is taken for off.
        for more in ["", #","repeat":"sometimes""#, #","repeat":true"#] { #expect(try read(more) == nil, "\(more)") }
    }

    /// A remote offers to open Music only where the helper says that it does.
    @Test func thatTheHelperOpensMusicIsReadAndHowItIsAsked() throws {
        func read(_ more: String) throws -> Bool {
            let text = #"{"type":"state","music":{"running":false,"allowed":true,"player":"stopped"\#(more)}}"#
            guard case let .state(state) = Incoming(reading: text) else { throw Fixtures.NotThere(name: text) }
            return state.music.canOpen
        }
        #expect(try read(#","canOpen":true"#))
        for more in ["", #","canOpen":false"#, #","canOpen":"yes""#, #","canOpen":1"#] { #expect(try !read(more), "\(more)") }
        #expect(JSON(parsing: Request.openMusic.text(id: 44)) == .object(["id": 44, "type": "openMusic"]))
    }

    /// What Music turns a track to by itself. A helper or a RateCue that does not say leaves it out, and nothing is shown then.
    @Test func whatMusicTurnsATrackToIsReadAndShownWhileItPlays() throws {
        func read(_ more: String, _ player: String = "playing") throws -> RemoteState {
            let text = #"{"type":"state","music":{"running":true,"allowed":true,"player":"\#(player)"\#(more)}}"#
            guard case let .state(state) = Incoming(reading: text) else { throw Fixtures.NotThere(name: text) }
            return state
        }
        for level in [36, 99, 101, 129] {
            let state = try read(#","soundCheckLevel":\#(level)"#)
            #expect(state.music.soundCheckLevel == level)
            #expect(state.turnedTo == level)
        }
        // Left alone, it is known and there is nothing to show.
        #expect(try read(#","soundCheckLevel":100"#).music.soundCheckLevel == 100)
        #expect(try read(#","soundCheckLevel":100"#).turnedTo == nil)
        // That a station plays is said where it does, and by no helper up to 0.3.17.
        #expect(try read(#","station":true"#).music.station && !read(#","station":false"#).music.station && !read("").music.station)
        // RateCue has no format of a track that does not play, and this stands beside the format.
        for player in ["paused", "stopped", "rewinding"] { #expect(try read(#","soundCheckLevel":58"#, player).turnedTo == nil, "\(player)") }
        for more in ["", #","soundCheckLevel":"58""#, #","soundCheckLevel":true"#] {
            #expect(try read(more).music.soundCheckLevel == nil, "\(more)")
            #expect(try read(more).turnedTo == nil, "\(more)")
        }
    }

    /// A RateCue up to 0.11.3 does not say it, and a helper up to 0.3.17 does not pass it on.
    @Test func howATrackWasMasteredIsReadAndSaidWhileItPlays() throws {
        func read(_ fields: String, _ player: String = "playing") throws -> RemoteState {
            let text = #"{"type":"state","music":{"player":"\#(player)"}\#(fields)}"#
            guard case let .state(state) = Incoming(reading: text) else { throw Fixtures.NotThere(name: text) }
            return state
        }
        let all = #","master":{"loudness":-6,"truePeak":0.84375,"loudestPassage":-2.5}"#
        #expect(try read(all).master == .init(loudness: -6, truePeak: 0.84375, loudestPassage: -2.5))
        #expect(try read(all).mastered == read(all).master)
        // It stands beside the format, and there is none of a track that does not play.
        for player in ["paused", "stopped", "rewinding"] {
            #expect(try read(all, player).master != nil, "\(player)")
            #expect(try read(all, player).mastered == nil, "\(player)")
        }
        #expect(try read(#","master":{"loudness":-16.25}"#).master == .init(loudness: -16.25))
        #expect(try read(#","master":{"loudness":-16.25,"truePeak":"high","loudestPassage":null}"#).master == .init(loudness: -16.25))
        #expect(try read("").master == nil)
        // Without a loudness that a track can have nothing is known of its master.
        for none in ["{}", #"{"truePeak":0.5}"#, #"{"loudness":"-6"}"#, #"{"loudness":0}"#, #"{"loudness":3.5}"#, #"{"loudness":-70}"#, "-6", "null"] {
            #expect(try read(#","master":\#(none)"#).master == nil, "\(none)")
        }
    }

    @Test func aMessageOfALaterVersionIsReadAsFarAsItIsUnderstood() throws {
        func state(_ text: String) throws -> RemoteState {
            guard case let .state(state) = Incoming(reading: text) else { throw Fixtures.NotThere(name: text) }
            return state
        }
        var later = try #require(try Fixtures.read("events.json")["state"])
        var format = try #require(later.part("format"))
        format["alsoNew"] = "x"
        later["format"] = .object(format)
        later["notKnownYet"] = .flag(true)
        let at = 1_797_871_325_120
        #expect(try state(JSON.object(later).written) == RemoteState(
            atMillis: at,
            music: .init(running: true, player: .playing, volume: 100, soundCheckLevel: 58, shuffle: false, repeats: .off),
            master: .init(loudness: -11.25, truePeak: 0.25, loudestPassage: -8.5),
            track: .init(
                title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 328.832, position: 12.5, positionAtMillis: at,
                fromCatalog: true, artwork: "track-13976", favorite: false
            ),
            format: .init(
                available: true, text: "96 kHz / 24-bit", rateHz: 96_000, bitDepth: 24, level: "decoderConfirmed", confirmed: true,
                certainty: "Confirmed by Music's decoder"
            ),
            next: .init(stage: "prebuffered", rateHz: 44_100, bitDepth: 16),
            device: .init(rateHz: 96_000, bitDepth: 24, switching: true, match: .matches, matchText: "Device matches the track format")
        ))
        for text in [#"{"type":"dance"}"#, "not JSON", "[1, 2]"] {
            guard case .unread = Incoming(reading: text) else { Issue.record("\(text) was read"); continue }
        }
        // A player state this build does not know is not taken for playing or for stopped, and what a helper
        // leaves out is not taken for off.
        let other = try state(#"{"type":"state","music":{"running":true,"allowed":true,"player":"rewinding"}}"#)
        #expect(other.music == .init(running: true, player: .other))

        // The star of the track that plays, as Music has it. A helper built before the star leaves it out, and
        // so does one whose Music did not say. A word where true or false belongs is not read as either.
        func track(_ more: String) throws -> RemoteState.Track? {
            try state(#"{"type":"state","music":{"player":"playing"},"track":{"title":"t","artist":"a","album":"b","artwork":"track-4102"\#(more)}}"#).track
        }
        #expect(try track(#","favorite":true"#)?.favorite == true)
        #expect(try track(#","favorite":false"#)?.favorite == false)
        for more in ["", #","favorite":"true""#] {
            #expect(try track(more) == .init(title: "t", artist: "a", album: "b", artwork: "track-4102", favorite: nil), "\(more)")
        }
    }

    // MARK: What is odd

    @Test func aStampHoldsTheHoursOfADayAndTheDaysOfAMonth() {
        let day = 86_400_000
        #expect(Stamp.millis("1970-01-01T23:59:59Z") == day - 1_000)
        // A minute has a sixtieth second now and then.
        #expect(Stamp.millis("1970-01-01T23:59:60Z") == day)
        #expect(Stamp.millis("1970-01-31T00:00:00.123456789Z") == 30 * day + 123)
        for text in [
            "1970-01-01T24:00:00Z", "1970-01-01T00:60:00Z", "1970-01-01T00:00:61Z", "1970-00-01T00:00:00Z", "1970-01-00T00:00:00Z",
            "1970-01-32T00:00:00Z", "1970-01-01T00:00:00.Z", "1970-01-01T00:00:00.1234567890Z", "1970-01-01T00:00:00", "01970-01-01T00:00:00Z"
        ] {
            #expect(Stamp.millis(text) == nil, "\(text)")
        }
    }

    @Test func aPositionReadAfterNowIsNotTakenBack() {
        var clock = HelperClock()
        clock.saw(helperMillis: 5_000_000, tick: 700)
        #expect(playing(12.5, readAt: 5_000_900).position(at: 700, clock: clock) == 12.5)
    }

    @Test func aStateThatSaysLittleIsReadAsFarAsItGoes() {
        let text = #"{"type":"state","music":{},"track":{"duration":0,"position":-1},"format":{"text":"96 kHz"},"next":{},"device":{}}"#
        let music = RemoteState.Music(running: false, allowed: true, player: .other)
        #expect(Incoming(reading: text) == .state(RemoteState(music: music, track: .init(title: ""), format: .none)))
    }

    /// A helper up to 0.3.16 says nothing of it. Without words there is nothing to show.
    @Test func aMusicThatDoesNotPlayATrackIsToldInTheHelpersWords() {
        func standstill(_ fields: String) -> RemoteState.Standstill? {
            guard case let .state(state) = Incoming(reading: #"{"type":"state","music":{}\#(fields)}"#) else { return nil }
            return state.standstill
        }
        #expect(standstill("") == nil)
        #expect(standstill(#","standstill":{"text":"It stands.","over":false}"#) == .init(text: "It stands."))
        #expect(standstill(#","standstill":{"text":"It went on.","over":true}"#) == .init(text: "It went on.", over: true))
        #expect(standstill(#","standstill":{"text":"It stands."}"#) == .init(text: "It stands."), "It is a warning until the helper says that it is over.")
        for none in [#"{"over":false}"#, #"{"text":""}"#, #"{"text":" "}"#, #"{"text":7}"#, "true", "null"] {
            #expect(standstill(#","standstill":\#(none)"#) == nil, "\(none)")
        }
    }

    /// A helper up to 0.3.14 and a RateCue up to 0.11.0 say nothing of whether the device matches. That is not a match, and no difference
    /// either.
    @Test func whetherTheDeviceMatchesIsReadAsRateCueSaysIt() {
        func device(_ more: String) -> RemoteState.Device? {
            let text = #"{"type":"state","music":{},"device":{"rateHz":44100,"bitDepth":16,"switching":true\#(more)}}"#
            guard case let .state(state) = Incoming(reading: text) else { return nil }
            return state.device
        }
        func said(_ match: DeviceMatch?, _ words: String?) -> RemoteState.Device {
            .init(rateHz: 44_100, bitDepth: 16, switching: true, match: match, matchText: words)
        }
        #expect(device("") == said(nil, nil))
        #expect(device(#","match":"matches","matchText":"It does.""#) == said(.matches, "It does."))
        #expect(device(#","match":"differs","matchText":"It does not.""#) == said(.differs, "It does not."))
        #expect(device(#","match":"onPurpose","matchText":"It is held.""#) == said(.onPurpose, "It is held."))
        // A word that comes later is not known here. What RateCue says with it can be read all the same.
        #expect(device(#","match":"almost","matchText":"Almost.""#) == said(nil, "Almost."))
        for blank in ["\"\"", "\" \"", "7", "null"] { #expect(device(#","match":"differs","matchText":\#(blank)"#) == said(.differs, nil), "\(blank)") }
    }

    @Test func aRefusalThatSaysNothingIsPutInWords() {
        for more in ["", #","message":" ""#, #","message":7"#] {
            let text = #"{"id":1,"ok":false,"error":"playFailed"\#(more)}"#
            guard case let .reply(reply) = Incoming(reading: text) else { Issue.record("\(text) was not read"); continue }
            #expect(reply.error == RemoteError(code: Errors.playFailed, message: "The helper refused the request."), "\(text)")
        }
    }

    @Test func aNumberTooLargeToBeMeantIsReadAsAbsentAndIsHandedBackAsItCame() throws {
        for number in ["-9223372036854775808", "9223372036854775808", "18446744073709551615", "-2147483648", "2147483648", "1e300"] {
            let text = #"{"id":\#(number),"ok":true,"later":[\#(number)]}"#
            guard case let .reply(reply) = Incoming(reading: text) else { Issue.record("\(number) was not read"); continue }
            #expect(reply.id == nil, "\(number)")
        }
        #expect(JSON(parsing: "2147483647")?.asWhole == 2_147_483_647)
        for number in ["9007199254740993", "9223372036854775807", "-9223372036854775808"] { #expect(JSON(parsing: number)?.written == number) }
        #expect(JSON(parsing: "18446744073709551615")?.asNumber == 1.8446744073709552e19)
    }

    @Test func aPlaceThatIsNoNumberIsWrittenAsNone() {
        for place in [Double.nan, .infinity] { #expect(JSON(parsing: Request.seek(place).text(id: 9))?.asObject?["position"] == .null) }
    }

    /// As characters, such digits stand between the digits.
    @Test func aDigitWithAMarkOnItIsNoDigit() {
        #expect(!Proof.isCode("123456".map { "\($0)\u{FE0F}\u{20E3}" }.joined()))
        #expect(!Proof.isCode("12345\u{301}6"))
        #expect(!Proof.isSecret("0\u{301}" + secret.dropFirst()))
        #expect(Releases.day("202\u{301}6-12-25") == nil)
        #expect(PairingLink(parsing: "ratecue-remote://pair?host=h%2F%CC%81x&port=1&cert=\(hex)&secret=\(secret)") == nil)
    }

    /// The note is one character and takes two places.
    @Test func lengthsAreCountedInUTF16() {
        func notes(_ count: Int) -> String { String(repeating: "\u{1F3B5}", count: count) }
        #expect(Entry.coverName(["artwork": .text(notes(100))]) == notes(100))
        #expect(Entry.coverName(["artwork": .text(notes(101))]) == nil)
        #expect(Releases.word(notes(20)) == notes(20))
        #expect(Releases.word(notes(21)) == nil)
        #expect(Releases.Release(["version": .text(notes(20))])?.version == notes(20))
        #expect(Releases.Release(["version": .text(notes(21))]) == nil)
        func link(_ count: Int) -> PairingLink? {
            let host = String(repeating: "%F0%9F%8E%B5", count: count)
            return PairingLink(parsing: "ratecue-remote://pair?host=\(host)&port=1&cert=\(hex)&secret=\(secret)")
        }
        #expect(link(127)?.host == notes(127))
        #expect(link(128) == nil)
    }
}
