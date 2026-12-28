// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// The words of a track read out of a text, and what LRCLIB is asked and answers. Every line and
/// every track in these tests is made up.
@Suite struct LyricsTextTests {
    static func line(_ at: Double?, _ text: String) -> Lyrics.Line { Lyrics.Line(at: at, text: text) }

    /// The shape that every line had at LRCLIB on Dec 28, 2026.
    @Test func linesWithTimesAreReadAsLRCLIBGivesThem() {
        let text = "[00:12.40] This line is made up\n[00:17.00] \n[00:26.50] And so is this one\n[03:25.72] "
        #expect(LyricsText.timed(text) == [
            Self.line(12.4, "This line is made up"), Self.line(17, ""), Self.line(26.5, "And so is this one"), Self.line(205.72, "")
        ])
    }

    @Test func aTimeIsMinutesSecondsAndUpToThreeDigitsMore() {
        #expect(LyricsText.seconds("00:17.12") == 17.12)
        #expect(LyricsText.seconds("3:05") == 185)
        #expect(LyricsText.seconds("59:59.999") == 3_599.999)
        #expect(LyricsText.seconds("120:00.5") == 7_200.5)
        for none in ["ar:somebody", "00:60.00", "00:5.10", "00:05.", "00:05.1234", "1234:00.00", ":05.00", "00:05:10", "length:03:20", "0x:05.00", "٠٠:٠٥.٠٠", ""] {
            #expect(LyricsText.seconds(Substring(none)) == nil, "\(none)")
        }
    }

    @Test func linesComeInTheOrderOfTheirTimes() {
        // Out of order, two at once, and one line that is sung twice.
        let text = "[00:30.00] third\n[00:10.00] first\n[00:20.00] second\n[00:20.00] also second\n[00:40.00][00:50.00] again"
        #expect(LyricsText.timed(text) == [
            Self.line(10, "first"), Self.line(20, "second"), Self.line(20, "also second"), Self.line(30, "third"), Self.line(40, "again"), Self.line(50, "again")
        ])
    }

    @Test func whatIsNoLineOfTheSongIsLeftOut() {
        let text = """
        \u{FEFF}[ar:Somebody]
        [offset:+250]
        Written down by somebody
        [00:10.00]  first   line\t here
        goes on
        [Chorus]

        [00:20.00] <00:20.00>each <00:20.80>word <00:21.40>timed
        [00:30.00] 2 < 3 and <b> stay
        """
        #expect(LyricsText.timed(text) == [
            Self.line(10, "first line here"), Self.line(10, "goes on"), Self.line(20, "each word timed"), Self.line(30, "2 < 3 and <b> stay")
        ])
    }

    @Test func stretchesWithNoSingingThatFollowOneAnotherAreOne() {
        let text = "[00:05.00]\n[00:10.00] sung\n[00:20.00]\n[00:25.00]  \n[00:30.00] sung again\n[00:40.00]\n[00:45.00]"
        #expect(LyricsText.timed(text) == [
            Self.line(5, ""), Self.line(10, "sung"), Self.line(20, ""), Self.line(30, "sung again"), Self.line(40, "")
        ])
    }

    @Test func aTextWithNoTimedWordsGivesNoLines() {
        #expect(LyricsText.timed("").isEmpty)
        #expect(LyricsText.timed("[00:05.00]\n[00:10.00] \n").isEmpty)
        #expect(LyricsText.timed("no time here\nnor here").isEmpty)
        #expect(LyricsText.timed("[ti:Nothing]\n[length:03:20]").isEmpty)
    }

    @Test func theEndsOfLinesMayBeOfAnyKind() {
        #expect(LyricsText.timed("[00:01.00] one\r\n[00:02.00] two\r[00:03.00] three\u{2028}[00:04.00] four").map(\.text) == ["one", "two", "three", "four"])
        #expect(LyricsText.plain("one\r\ntwo\rthree").map(\.text) == ["one", "two", "three"])
        // The mark that some programs put at the beginning of a text does not hide the first time.
        #expect(LyricsText.timed("\u{FEFF}[00:01.00] one\n[00:02.00] two") == [Self.line(1, "one"), Self.line(2, "two")])
    }

    @Test func noMoreIsReadThanALineAndASongMayHave() {
        let long = String(repeating: "la ", count: 500)
        #expect(LyricsText.timed("[00:01.00] \(long)").first?.text.count == LyricsText.longestLine)
        let many = (0..<5_000).map { "[\(String(format: "%02d:%02d", $0 / 60, $0 % 60)).00] line \($0)" }.joined(separator: "\n")
        let read = LyricsText.timed(many)
        #expect(read.count == LyricsText.mostLines)
        #expect(read.first == Self.line(0, "line 0"))
        #expect(LyricsText.plain((0..<5_000).map { "line \($0)" }.joined(separator: "\n")).count == LyricsText.mostLines)
        // What is no letter is room, and a line of nothing else is an empty one.
        #expect(LyricsText.timed("[00:01.00] a\u{0}b\u{7}\u{1B}[0m c") == [Self.line(1, "a b [0m c")])
    }

    @Test func wordsWithoutTimesKeepTheRoomBetweenTheirVerses() {
        let text = "\n\n  first verse  \nits second line\n\n\n \nsecond verse\n[Chorus]\n\n"
        #expect(LyricsText.plain(text) == [
            Self.line(nil, "first verse"), Self.line(nil, "its second line"), Self.line(nil, ""), Self.line(nil, "second verse"), Self.line(nil, "[Chorus]")
        ])
        #expect(LyricsText.plain("").isEmpty)
        #expect(LyricsText.plain(" \n\t\n").isEmpty)
    }
}

@Suite struct LRCLIBRecordsTests {
    static let track = SungTrack(title: "First Light", artist: "The Harbor Trio", album: "Tidewater", duration: 331.4)

    /// A record as LRCLIB gave them on Dec 28, 2026, by its fields. What is in them is made up.
    static func record(synced: String? = nil, plain: String? = nil, instrumental: Bool = false) -> Data {
        var fields: [String: Any] = [
            "id": 4_102, "name": "First Light", "trackName": "First Light", "artistName": "The Harbor Trio", "albumName": "Tidewater",
            "duration": 331.0, "instrumental": instrumental, "hasWordSync": false, "lyricsfile": "version: 1\nlines: []\n"
        ]
        fields["syncedLyrics"] = synced ?? NSNull()
        fields["plainLyrics"] = plain ?? NSNull()
        return (try? JSONSerialization.data(withJSONObject: fields)) ?? Data()
    }

    @Test func aTrackIsAskedForAsMusicNamesItThenWithLess() {
        #expect(LRCLIBRecords.questions(for: Self.track) == [
            .init(title: "First Light", artist: "The Harbor Trio", album: "Tidewater", seconds: 331),
            .init(title: "First Light", artist: "The Harbor Trio", album: nil, seconds: 331)
        ])
        let remastered = SungTrack(title: " First Light (Remastered) [Live]  ", artist: "The Harbor Trio", album: "Tidewater (Deluxe)", duration: 331.5)
        #expect(LRCLIBRecords.questions(for: remastered) == [
            .init(title: "First Light (Remastered) [Live]", artist: "The Harbor Trio", album: "Tidewater (Deluxe)", seconds: 332),
            .init(title: "First Light (Remastered) [Live]", artist: "The Harbor Trio", album: nil, seconds: 332),
            .init(title: "First Light", artist: "The Harbor Trio", album: nil, seconds: 332)
        ])
        // With no album there is nothing to leave out.
        #expect(LRCLIBRecords.questions(for: SungTrack(title: "First Light", artist: "The Harbor Trio", album: " ", duration: 331)) == [
            .init(title: "First Light", artist: "The Harbor Trio", album: nil, seconds: 331)
        ])
        // A title that is nothing but brackets is asked for as it is.
        #expect(LRCLIBRecords.questions(for: SungTrack(title: "(Untitled)", artist: "The Harbor Trio", album: "", duration: 60)).map(\.title) == ["(Untitled)"])
    }

    @Test func aTrackByTwoIsAskedForUnderTheFirstNameLast() {
        let two = SungTrack(title: "First Light (Live)", artist: "The Harbor Trio & Ada Quill", album: "Tidewater", duration: 331)
        #expect(LRCLIBRecords.questions(for: two) == [
            .init(title: "First Light (Live)", artist: "The Harbor Trio & Ada Quill", album: "Tidewater", seconds: 331),
            .init(title: "First Light (Live)", artist: "The Harbor Trio & Ada Quill", album: nil, seconds: 331),
            .init(title: "First Light", artist: "The Harbor Trio & Ada Quill", album: nil, seconds: 331),
            .init(title: "First Light", artist: "The Harbor Trio", album: nil, seconds: 331)
        ])
        // With nothing in brackets the title is as it is, and with no album there is one question less.
        #expect(LRCLIBRecords.questions(for: SungTrack(title: "First Light", artist: "Ada Quill, Elin Marsh & Orrin Vale", album: "", duration: 331)) == [
            .init(title: "First Light", artist: "Ada Quill, Elin Marsh & Orrin Vale", album: nil, seconds: 331),
            .init(title: "First Light", artist: "Ada Quill", album: nil, seconds: 331)
        ])
        // A title that is nothing but brackets stays as it is there too.
        #expect(LRCLIBRecords.questions(for: SungTrack(title: "(Untitled)", artist: "Ada Quill & Elin Marsh", album: "", duration: 60)).map(\.title) == ["(Untitled)", "(Untitled)"])
        for (artist, first) in [
            ("Ada Quill feat. Elin Marsh", "Ada Quill"), ("Ada Quill Feat Elin Marsh", "Ada Quill"), ("Ada Quill featuring Elin Marsh", "Ada Quill"),
            ("Ada Quill with Elin Marsh", "Ada Quill"), ("Ada Quill and Elin Marsh", "Ada Quill"), ("Ada Quill x Elin Marsh", "Ada Quill"),
            ("Ada Quill, Elin Marsh, Orrin Vale & The Tin Lanterns", "Ada Quill"), ("AC, DC", "AC"),
            // One name, and what would leave nothing of a name.
            ("Ada Quill", "Ada Quill"), ("Quill&Marsh", "Quill&Marsh"), ("& Sons", "& Sons"), (" & Sons", " & Sons"), ("Andrew", "Andrew")
        ] {
            #expect(LRCLIBRecords.firstArtist(of: artist) == first, "\(artist)")
        }
    }

    @Test func aTrackThatCannotBeHeldToARecordIsNotAskedFor() {
        func asked(_ title: String, _ artist: String, _ duration: Double?) -> Int {
            LRCLIBRecords.questions(for: SungTrack(title: title, artist: artist, album: "Tidewater", duration: duration)).count
        }
        #expect(asked("", "The Harbor Trio", 331) == 0)
        #expect(asked("First Light", "  ", 331) == 0)
        #expect(asked("First Light", "The Harbor Trio", nil) == 0)
        #expect(asked("First Light", "The Harbor Trio", 0.4) == 0)
        #expect(asked("First Light", "The Harbor Trio", 3_600.6) == 0)
        #expect(asked("First Light", "The Harbor Trio", .infinity) == 0)
        #expect(asked("First Light", "The Harbor Trio", .nan) == 0)
        #expect(asked("First Light", "The Harbor Trio", 0.5) == 2)
        #expect(asked("First Light", "The Harbor Trio", 3_600.4) == 2)
        // No more of a name is sent than of a search.
        let long = LRCLIBRecords.questions(for: SungTrack(title: String(repeating: "a", count: 500), artist: "b", album: "", duration: 60))
        #expect(long.first?.title.count == LRCLIBRecords.longestText)
    }

    @Test func theAddressHasTheFourThingsAndNothingElse() throws {
        let questions = LRCLIBRecords.questions(for: Self.track)
        #expect(LRCLIBRecords.url(for: questions[0])?.absoluteString == "https://lrclib.net/api/get?track_name=First%20Light&artist_name=The%20Harbor%20Trio&album_name=Tidewater&duration=331")
        #expect(LRCLIBRecords.url(for: questions[1])?.absoluteString == "https://lrclib.net/api/get?track_name=First%20Light&artist_name=The%20Harbor%20Trio&duration=331")
        // Signs that would be read as something else, and letters beyond ASCII.
        let signs = LRCLIBRecords.Question(title: "A+B & C=D? #1 100%", artist: "Élan Vítal/北", album: "x y", seconds: 7)
        let url = try #require(LRCLIBRecords.url(for: signs))
        #expect(url.absoluteString == "https://lrclib.net/api/get?track_name=A%2BB%20%26%20C%3DD%3F%20%231%20100%25&artist_name=%C3%89lan%20V%C3%ADtal%2F%E5%8C%97&album_name=x%20y&duration=7")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(items.map(\.name) == ["track_name", "artist_name", "album_name", "duration"])
        #expect(items.map(\.value) == ["A+B & C=D? #1 100%", "Élan Vítal/北", "x y", "7"])
    }

    @Test func ofARecordTheTimedWordsAreTakenFirst() {
        let both = Self.record(synced: "[00:12.40] This line is made up\n[00:17.00] ", plain: "This line is made up\n")
        #expect(LRCLIBRecords.read(status: 200, body: both) == .found(Lyrics(
            from: "lrclib", credit: "Lyrics from LRCLIB", lines: [.init(at: 12.4, text: "This line is made up"), .init(at: 17, text: "")]
        )))
        let plain = Self.record(plain: "This line is made up\n\nAnd so is this one")
        #expect(LRCLIBRecords.read(status: 200, body: plain) == .found(Lyrics(
            from: "lrclib", credit: "Lyrics from LRCLIB", lines: [.init(text: "This line is made up"), .init(text: ""), .init(text: "And so is this one")]
        )))
        // Times with no words to them are none, and the words without times are taken.
        let empty = Self.record(synced: "[00:12.40] \n", plain: "This line is made up")
        #expect(LRCLIBRecords.read(status: 200, body: empty) == .found(Lyrics(from: "lrclib", credit: "Lyrics from LRCLIB", lines: [.init(text: "This line is made up")])))
    }

    @Test func aTrackInWhichNothingIsSungIsSaidToBeOne() {
        #expect(LRCLIBRecords.read(status: 200, body: Self.record(instrumental: true)) == .found(Lyrics(
            from: "lrclib", credit: "Lyrics from LRCLIB", lines: [], isInstrumental: true
        )))
        // A record with nothing in it is no answer on the track.
        #expect(LRCLIBRecords.read(status: 200, body: Self.record()) == .unknown)
        #expect(LRCLIBRecords.read(status: 200, body: Self.record(synced: "", plain: " \n")) == .unknown)
    }

    @Test func whatIsNoRecordIsToldApart() {
        let none = Data(#"{"message":"Failed to find specified track","name":"TrackNotFound","statusCode":404}"#.utf8)
        #expect(LRCLIBRecords.read(status: 404, body: none) == .unknown)
        // A 404 that is not its own means that the address is wrong, and says nothing of the track.
        #expect(LRCLIBRecords.read(status: 404, body: Data("<html>Not Found</html>".utf8)) == .failed("status 404"))
        #expect(LRCLIBRecords.read(status: 404, body: Data()) == .failed("status 404"))
        #expect(LRCLIBRecords.read(status: 429, body: Data(), retryAfter: " 17 ") == .limited(seconds: 17))
        #expect(LRCLIBRecords.read(status: 429, body: Data(#"{"name":"RateLimitExceeded"}"#.utf8)) == .limited(seconds: nil))
        #expect(LRCLIBRecords.read(status: 429, body: Data(), retryAfter: "Mon, 28 Dec 2026 18:00:00 GMT") == .limited(seconds: nil))
        #expect(LRCLIBRecords.read(status: 429, body: Data(), retryAfter: "-5") == .limited(seconds: nil))
        #expect(LRCLIBRecords.read(status: 400, body: Data(#"{"name":"ValidationError"}"#.utf8)) == .failed("status 400"))
        #expect(LRCLIBRecords.read(status: 503, body: Data()) == .failed("status 503"))
        #expect(LRCLIBRecords.read(status: 301, body: Data()) == .failed("status 301"))
        #expect(LRCLIBRecords.read(status: 200, body: Data("<html>".utf8)) == .failed("an answer that is no record"))
        #expect(LRCLIBRecords.read(status: 200, body: Data("[]".utf8)) == .failed("an answer that is no record"))
        #expect(LRCLIBRecords.read(status: 200, body: Data(#"{"message":"hello"}"#.utf8)) == .failed("an answer that is no record"))
    }

    @Test func after429ItIsLeftAloneForAsLongAsItSaysAndALittleMore() {
        #expect(LRCLIBRecords.leftAlone(for: 20, chance: 0) == 20)
        #expect(LRCLIBRecords.leftAlone(for: 20, chance: 0.5) == 23)
        #expect(LRCLIBRecords.leftAlone(for: 20, chance: 1) == 26)
        #expect(LRCLIBRecords.leftAlone(for: 20, chance: 7) == 26)
        #expect(LRCLIBRecords.leftAlone(for: nil, chance: 0) == 60)
        #expect(LRCLIBRecords.leftAlone(for: 0, chance: 0) == 1)
        #expect(LRCLIBRecords.leftAlone(for: 86_400, chance: 0) == 3_600)
        #expect(LRCLIBRecords.leftAlone(for: 0.2, chance: 1) == 2)
    }

    @Test func whatStandsInBracketsCanBeTakenOutOfATitle() {
        #expect(LRCLIBRecords.withoutBrackets("First Light (Remastered 2026)") == "First Light")
        #expect(LRCLIBRecords.withoutBrackets("First (Live) Light [Take 2]") == "First Light")
        #expect(LRCLIBRecords.withoutBrackets("First (Light (again))") == "First")
        #expect(LRCLIBRecords.withoutBrackets("First Light) on") == "First Light on")
        #expect(LRCLIBRecords.withoutBrackets("(Untitled)") == "")
        #expect(LRCLIBRecords.withoutBrackets("First Light") == "First Light")
    }
}
