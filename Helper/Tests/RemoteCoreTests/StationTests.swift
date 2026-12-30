// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteTestSupport
import Testing
@testable import RemoteCore

/// A station of Apple Music: its name, the list of them kept at the Mac, and how one is started.
/// The stations here are made up.
@Suite struct StationTests {
    static let id = "ra.978194965"
    /// In the form of the name Apple Music gives a listener's own station.
    static let own = "ra.u-0123456789abcdef0123456789abcdef"
    static let link = MusicLink.station(id)!
    static let tracks = FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])
    static let kindOfBlue = FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader"])

    static func station(_ id: String, _ title: String? = nil) -> KeptStation { KeptStation(id: id, title: title)! }

    // MARK: Its name and its link

    @Test func aStationsNameIsLettersDigitsHyphensAndUnderscoresAfterItsBeginning() {
        for name in [Self.id, Self.own, "ra.1", "ra.q-MIjb_BQ"] { #expect(StationID.isOne(name), "\(name)") }
        for name in [
            "", "ra.", "ra", "ra.-1", "ra._1", "RA.1", "pl.0123456789abcdef", "978194965", "ra.1 ", " ra.1", "ra.1/2", "ra.1?i=2", "ra.1#x",
            "ra.1\"", "ra.1\n", "ra.é", "ra.١٢٣", "ra.1%20", "ra." + String(repeating: "1", count: StationID.longest + 1)
        ] {
            #expect(!StationID.isOne(name), "\(name)")
        }
        #expect(StationID.isOne("ra." + String(repeating: "1", count: StationID.longest)))
    }

    @Test func theNameIsReadFromALinkAsAppleMusicSharesOne() {
        for text in [
            "https://music.apple.com/us/station/night-shift/ra.978194965", "https://music.apple.com/us/station/ra.978194965",
            "https://music.apple.com/station/ra.978194965", "music://music.apple.com/gb/station/night-shift/ra.978194965",
            "https://music.apple.com/us/station/night-shift/ra.978194965?l=en-GB", " https://Music.Apple.com/us/station/x/ra.978194965\n",
            "https://music.apple.com/us/station/n%C3%A4chte/ra.978194965", Self.id
        ] {
            #expect(StationID.read(text) == Self.id, "\(text)")
        }
        #expect(StationID.read("https://music.apple.com/us/station/a-station/\(Self.own)") == Self.own)
        // Another host, another kind of thing, another scheme, and a link with no name in it.
        for text in [
            "https://example.com/us/station/night-shift/ra.978194965", "https://music.apple.com.example.com/us/station/ra.978194965",
            "https://music.apple.com/us/album/time-out/193085545", "https://music.apple.com/us/playlist/x/pl.0123456789abcdef",
            "https://music.apple.com/us/station/night-shift", "https://music.apple.com/us/ra.978194965", "file:///station/ra.978194965",
            "ftp://music.apple.com/us/station/ra.978194965", "my station", ""
        ] {
            #expect(StationID.read(text) == nil, "\(text)")
        }
    }

    @Test func theLinkIsAMusicLinkWithNothingInItButTheCountryAndTheName() {
        #expect(MusicLink.station(Self.id)?.text == "music://music.apple.com/us/station/ra.978194965")
        #expect(MusicLink.station(Self.own, country: "gb")?.text == "music://music.apple.com/gb/station/\(Self.own)")
        #expect(MusicLink.station("ra.1\" to beep") == nil)
        #expect(MusicLink.station("978194965") == nil)
        #expect(MusicLink.station(Self.id, country: "USA") == nil)
        #expect(MusicLink.station(Self.id, country: "u\"") == nil)
    }

    // MARK: The ones kept at the Mac

    @Test func aStationIsKeptUnderTheNameItWasGivenOrUnderThePlainOne() throws {
        #expect(KeptStation(id: Self.id, title: "  Night Shift \n")?.title == "Night Shift")
        #expect(KeptStation(id: Self.id)?.title == KeptStation.unnamed)
        #expect(KeptStation(id: Self.id, title: "   ")?.title == KeptStation.unnamed)
        #expect(KeptStation(id: Self.id, title: String(repeating: "a", count: 300))?.title.count == HomeBuilder.longestText)
        #expect(KeptStation(id: "pl.0123456789abcdef", title: "No station") == nil)
    }

    @Test func theListKeepsEachOnceInItsPlaceAndNoMoreThanTheMost() throws {
        var kept = KeptStations()
        func keep(_ id: String, _ title: String? = nil) -> Bool { kept.keep(Self.station(id, title)) }
        func takeOff(_ number: Int) -> String? { kept.remove(number: number)?.id }
        #expect(keep("ra.1", "One"))
        #expect(keep("ra.2", "Two"))
        // Kept again, it has the new name and stays where it was.
        #expect(keep("ra.1", "First"))
        #expect(kept.stations.map(\.title) == ["First", "Two"])
        // They are numbered from 1, as the command at the Mac lists them.
        #expect(takeOff(0) == nil)
        #expect(takeOff(3) == nil)
        #expect(takeOff(1) == "ra.1")
        #expect(kept.stations.map(\.id) == ["ra.2"])
        for number in 3..<(KeptStations.most + 2) { #expect(keep("ra.\(number)")) }
        #expect(kept.stations.count == KeptStations.most)
        #expect(!keep("ra.999"))
        #expect(kept.stations.count == KeptStations.most)
        // One that is kept is renamed in a full list as well.
        #expect(keep("ra.2", "Second"))
        #expect(kept.stations.first?.title == "Second")
    }

    @Test func theListComesBackAsItWasWrittenAndOneWithSomethingElseInItIsNotRead() throws {
        var kept = KeptStations()
        kept.keep(Self.station(Self.own, "Somebody’s Station"))
        kept.keep(Self.station(Self.id))
        #expect(try JSONDecoder().decode(KeptStations.self, from: JSONEncoder().encode(kept)) == kept)
        // With no name written, it has the plain one.
        let unnamed = try JSONDecoder().decode(KeptStations.self, from: Data(#"{"stations":[{"id":"ra.1"}]}"#.utf8))
        #expect(unnamed.stations.map(\.title) == [KeptStation.unnamed])
        for text in [#"{"stations":[{"id":"ra.1\" to beep","title":"x"}]}"#, #"{"stations":[{"title":"x"}]}"#, #"{"stations":"ra.1"}"#, "[]", ""] {
            #expect(throws: (any Error).self, "\(text)") { try JSONDecoder().decode(KeptStations.self, from: Data(text.utf8)) }
        }
    }

    // MARK: In Home

    @Test func whatIsKeptMakesAPartOfHomeOfItsOwnAndNothingKeptMakesNone() throws {
        #expect(HomeBuilder.own([]) == nil)
        let own = try #require(HomeBuilder.own([
            Self.station(Self.own, "Somebody’s Station"), Self.station(Self.id, "Night Shift")
        ]))
        #expect(own.title == "Your stations")
        #expect(own.reason == nil)
        #expect(own.json["kept"] as? Bool == true)
        #expect(own.lines.map(\.title) == ["Somebody’s Station", "Night Shift"])
        #expect(own.lines.map(\.kind) == [.station, .station])
        // Each is chosen as it stands.
        #expect(own.lines.map { ItemReference(json: $0.json["item"]) } == [.station(id: Self.own), .station(id: Self.id)])
        // Apple Music's own parts do not say that they are kept, and a Home that has them has no note.
        let apples = HomeBuilder.listing(from: FixtureTests.picked, onlyWhatPlays: true)
        #expect(apples.sections.allSatisfy { $0.json["kept"] == nil })
        #expect(apples.json["note"] == nil)
    }

    @Test func theNoteSaysWhyApplesPartIsMissingAndNotThatThereIsNoHome() {
        #expect(HomeListing(sections: [], note: "Because.").json["note"] as? String == "Because.")
        let all: [HomeFailure] = [
            .turnedOff, .leave(.notAsked), .leave(.refused), .leave(.restricted), .notSignedIn, .privacyNoticeNotAgreed,
            .developerNotKnown, .accountRefused, .notInThisHelper, .noAnswer("status 500")
        ]
        for failure in all {
            // It is shown in the place of the refusal's words, and has their length and none of a command.
            #expect(failure.note.count > 20 && failure.note.count <= 135, "\(failure)")
            #expect(!failure.note.contains("--"), "\(failure)")
            #expect(!failure.note.contains("500"), "\(failure)")
            #expect(!failure.note.contains("so there is no Home"), "\(failure)")
        }
        #expect(HomeFailure.developerNotKnown.note.contains("Nothing is wrong at the Mac"))
    }

    // MARK: In a request

    @Test func playTakesAStationAndPlayNextDoesNot() throws {
        let item = #"{"source":"station","stationId":"ra.978194965"}"#
        #expect(try Messages.decode(#"{"type":"play","id":7,"item":\#(item)}"#).get().request == .play(.station(id: Self.id), shuffled: false))
        #expect(ItemReference(json: ItemReference.station(id: Self.own).json) == .station(id: Self.own))
        #expect(!ItemReference.station(id: Self.id).isOneTrack)
        for text in [
            #"{"type":"playNext","id":7,"item":\#(item)}"#, #"{"type":"playShuffled","id":7,"item":\#(item)}"#, #"{"type":"album","id":7,"album":\#(item)}"#,
            #"{"type":"play","id":7,"item":{"source":"station","stationId":"978194965"}}"#, #"{"type":"play","id":7,"item":{"source":"station","stationId":7}}"#,
            #"{"type":"play","id":7,"item":{"source":"station"}}"#, #"{"type":"play","id":7,"item":{"source":"station","stationId":"ra.1/../album/2"}}"#
        ] {
            guard case let .failure(refused) = Messages.decode(text) else {
                Issue.record("read as a request: \(text)")
                continue
            }
            #expect(refused.error.code == .badRequest)
        }
    }

    // MARK: Starting one

    private func music() -> FakeMusic {
        let music = FakeMusic()
        music.stations = [Self.link.text: Self.tracks]
        return music
    }

    private func start(_ music: FakeMusic, isCancelled: () -> Bool = { false }) throws -> (outcome: PlayOutcome, stages: [PlayStage]) {
        var stages: [PlayStage] = []
        let outcome = try PlaySequence().runStation(
            Self.link, music: music, pacing: music, endsRepeatOfOne: music.repeats == .one, isCancelled: isCancelled, report: { stages.append($0) }
        )
        return (outcome, stages)
    }

    /// As on the Hi-Fi Mac on Dec 25, 2026, with a playlist on: the link, and nothing after it.
    @Test func aStationIsStartedByItsLinkAloneAndWhatPlayedNeedNotBeStopped() throws {
        let music = music()
        music.startPlaying(Self.kindOfBlue)
        let (outcome, stages) = try start(music)
        #expect(outcome.played)
        #expect(outcome.failure == nil)
        #expect(outcome.leftOn?.title == "Naima")
        #expect(outcome.titlesPassed == ["Naima"])
        #expect(outcome.linkRetried == false)
        #expect((outcome.secondsToSound ?? 0) >= music.stationTakes)
        #expect(stages == [.starting, .playing])
        #expect(music.sent == ["open \(Self.link.text)"])
    }

    @Test func aStationIsStartedFromAStoppedMusicAndFromAPausedOne() throws {
        let stopped = music()
        #expect(try start(stopped).outcome.played)
        #expect(stopped.sent == ["open \(Self.link.text)"])

        let paused = music()
        paused.startPlaying(Self.kindOfBlue)
        try paused.pause()
        let (outcome, _) = try start(paused)
        #expect(outcome.played)
        #expect(outcome.leftOn?.title == "Naima")
        #expect(paused.sent == ["pause", "open \(Self.link.text)"])
    }

    @Test func theLinkOfTheStationThatIsOnLeavesMusicWithWhatItPlays() throws {
        let music = music()
        _ = try start(music)
        let (outcome, stages) = try start(music)
        #expect(!outcome.played)
        #expect(outcome.failure == .musicWentOnAsItWas)
        #expect(outcome.leftOn?.title == "Naima")
        #expect(stages == [.starting, .failed(.musicWentOnAsItWas)])
        // The link each time, once. Nothing was stopped for it, and it plays on.
        #expect(music.sent == ["open \(Self.link.text)", "open \(Self.link.text)"])
        #expect(music.state == .playing)
    }

    @Test func aStationThatBeginsWithTheTrackThatPlayedIsHeardToHaveBegun() throws {
        let music = music()
        // The station's first track, playing from somewhere else, and well into it.
        music.begin(FakeMusic.Album(title: "Night Shift", tracks: ["Naima"]), at: 100, moving: false)
        let (outcome, _) = try start(music)
        #expect(outcome.played)
        #expect(outcome.leftOn?.title == "Naima")
        #expect(music.sent == ["open \(Self.link.text)"])
    }

    /// What Music does with the link of the station it stands paused on was not tried. When it does
    /// nothing with it, the station is begun again, which is what was chosen.
    @Test func theStationMusicStandsPausedOnIsBegunAgainWhenItsLinkDoesNothing() throws {
        let music = music()
        _ = try start(music)
        try music.pause()
        let before = music.sent.count
        let (outcome, _) = try start(music)
        #expect(outcome.played)
        #expect(outcome.linkRetried)
        #expect(Array(music.sent.dropFirst(before)) == ["open \(Self.link.text)", "stop", "open \(Self.link.text)"])
    }

    @Test func aLinkASilentMusicTookNoNoticeOfIsHandedOverOnceMore() throws {
        let music = music()
        music.linksNotActedOn = 1
        let (outcome, _) = try start(music)
        #expect(outcome.played)
        #expect(outcome.linkRetried)
        // With no track loaded there is nothing to stop.
        #expect(music.sent == ["open \(Self.link.text)", "open \(Self.link.text)"])
    }

    @Test func aStationThatDoesNotBeginIsSaidAndMusicIsNeverSentAPlay() throws {
        let silent = music()
        silent.linksNotActedOn = 9
        let (outcome, stages) = try start(silent)
        #expect(outcome.failure == .musicDidNotStart)
        #expect(stages == [.starting, .failed(.musicDidNotStart)])
        #expect(silent.sent == ["open \(Self.link.text)", "open \(Self.link.text)"])

        // A Music that plays goes on with it, and is not stopped for a link it took no notice of.
        let playing = music()
        playing.linksNotActedOn = 9
        playing.startPlaying(Self.kindOfBlue)
        #expect(try start(playing).outcome.failure == .musicWentOnAsItWas)
        #expect(playing.sent == ["open \(Self.link.text)"])
        #expect(playing.state == .playing)

        // Its position never moves: it says it is playing, and nothing is heard.
        let still = music()
        still.buffering = 1_000
        let (none, _) = try start(still)
        #expect(none.failure == .noSound)
        #expect(none.leftOn?.title == "Naima")
        #expect(still.sent == ["open \(Self.link.text)"])
    }

    @Test func aMusicThatPutsUpAnAlertAtTheLinkIsSentNothingMore() throws {
        let music = music()
        music.asksBeforeAStation = true
        music.startPlaying(Self.kindOfBlue)
        let (outcome, _) = try start(music)
        #expect(outcome.failure == .musicShowsAnAlert)
        #expect(music.sent == ["open \(Self.link.text)"])
        // And with an alert up before it, not even the link, nor an end to the repeat of one track.
        music.repeats = .one
        let (again, stages) = try start(music)
        #expect(again.failure == .musicShowsAnAlert)
        #expect(stages == [.failed(.musicShowsAnAlert)])
        #expect(music.sent.count == 1)
    }

    @Test func aNewChoiceEndsTheWaitForAStation() throws {
        let music = music()
        music.linksNotActedOn = 9
        var asked = 0
        let (outcome, _) = try start(music, isCancelled: { asked += 1; return asked > 4 })
        #expect(outcome.failure == .replaced)
        #expect(music.sent == ["open \(Self.link.text)"])
        // Replaced before it began, nothing is sent.
        let untouched = self.music()
        untouched.repeats = .one
        #expect(try start(untouched, isCancelled: { true }).outcome.failure == .replaced)
        #expect(untouched.sent.isEmpty)
    }

    @Test func musicsShuffleIsLeftAloneAndARepeatOfOneTrackIsEndedFirst() throws {
        for shuffle in [nil, true, false] as [Bool?] {
            let music = music()
            music.shuffle = true
            music.repeats = .one
            music.startPlaying(Self.kindOfBlue)
            let service = MusicService(music: music, pacing: music)
            let result = try service.play(.station(id: Self.id), album: nil, country: "us", shuffle: shuffle)
            #expect(result.error == nil)
            #expect(result.outcome.played)
            #expect(music.sent == ["repeat off", "open \(Self.link.text)"])
            #expect(music.shuffle)
        }
    }

    @Test func theServiceSaysThatTheStationIsOnAndPutsNoStationNext() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        #expect(try service.play(.station(id: Self.id), album: nil, country: "us").error == nil)
        // Well after it began. A tap as it begins is another matter, and has its tests below.
        music.sleep(60)
        let again = try #require(try service.play(.station(id: Self.id), album: nil, country: "us").error)
        // It has a code of its own: nothing need be wrong, and a handset says it plainly.
        #expect(again.code == .musicWentOn)
        #expect(again.message == "Music goes on with what it was playing. It does that when the station chosen is on already.")
        let sent = music.sent.count
        do {
            try service.playNext(.station(id: Self.id), album: nil, country: "us")
            Issue.record("A station was put next.")
        } catch let error as RemoteError {
            #expect(error.code == .badRequest)
        }
        #expect(music.sent.count == sent)
    }

    // MARK: Tapped again as it begins

    private func choose(_ id: String = StationTests.id, with service: MusicService, isCancelled: () -> Bool = { false }) throws -> PlayOutcome {
        try service.play(.station(id: id), album: nil, country: "us", isCancelled: isCancelled).outcome
    }

    /// As at the Hi-Fi Mac on Dec 30, 2026, which had just been started: Music took the link, said that
    /// it was playing, and was heard after nine seconds. Whoever hears nothing taps once more, and that
    /// choice takes the place of the first.
    @Test func aStationTappedAgainBeforeItIsHeardIsTheSameChoice() throws {
        for before in [nil, Self.kindOfBlue] {
            let music = music()
            music.buffering = 9
            if let before { music.startPlaying(before) }
            let service = MusicService(music: music, pacing: music)
            let tapped = music.now()
            #expect(try choose(with: service, isCancelled: { music.now() > tapped + 7 }).failure == .replaced)
            let again = try choose(with: service)
            #expect(again.played)
            #expect(again.leftOn?.title == "Naima")
            // It is said as soon as it is heard, and Music was handed the link once.
            #expect(music.now() - tapped < music.stationTakes + music.buffering + 0.5)
            #expect(music.sent == ["open \(Self.link.text)"])
        }
    }

    /// A third tap can come while the second still asks Music how it is, and that takes long where Music
    /// was just opened. The second has sent Music nothing then, and Music has the link of the first.
    @Test func aTapThatIsReplacedBeforeItSentAnythingIsAsIfItHadNotBeen() throws {
        let music = music()
        music.buffering = 9
        let service = MusicService(music: music, pacing: music)
        let tapped = music.now()
        #expect(try choose(with: service, isCancelled: { music.now() > tapped + 7 }).failure == .replaced)
        #expect(try choose(with: service, isCancelled: { true }).failure == .replaced)
        #expect(try choose(with: service).played)
        #expect(music.now() - tapped < music.stationTakes + music.buffering + 0.5)
        #expect(music.sent == ["open \(Self.link.text)"])
    }

    /// A Music that stands silent is handed the link once more after five seconds, and the quarter of a
    /// minute is from then.
    @Test func aStationThatWasHandedOverOnceMoreIsTheSameChoiceForAsLongAfterThat() throws {
        let music = music()
        music.linksNotActedOn = 1
        music.buffering = 8
        let service = MusicService(music: music, pacing: music)
        let tapped = music.now()
        #expect(try choose(with: service).played)
        music.sleep(3)
        #expect(music.now() - tapped > 15)
        #expect(try choose(with: service).played)
        #expect(music.sent == ["open \(Self.link.text)", "open \(Self.link.text)"])
    }

    /// A Music that was just opened can act on the link and leave it unanswered. The choice ends there, with
    /// that error, and the station begins all the same.
    @Test func aStationWhoseLinkWentUnansweredIsTheSameChoiceAtTheNextTap() throws {
        let music = music()
        music.linksUnanswered = 1
        let service = MusicService(music: music, pacing: music)
        #expect(throws: RemoteError.self) { try choose(with: service) }
        #expect(try choose(with: service).played)
        #expect(music.sent == ["open \(Self.link.text)"])
    }

    @Test func aStationTappedAgainAsItIsHeardIsNotWaitedForAnew() throws {
        let music = music()
        music.startPlaying(Self.kindOfBlue)
        let service = MusicService(music: music, pacing: music)
        #expect(try choose(with: service).played)
        // Five more taps, the last of them 14 seconds after the link, and none is waited for.
        for _ in 1...5 {
            let tapped = music.now()
            let again = try choose(with: service)
            #expect(again.played)
            #expect(again.leftOn?.title == "Naima")
            #expect(music.now() - tapped < 0.5)
            music.sleep(3)
        }
        #expect(music.sent == ["open \(Self.link.text)"])
    }

    /// Music may have taken no notice of the link while it goes on with what it played, and so it is
    /// handed it anew, as it is when it stands paused.
    @Test func aStationThatMusicIsNotOnIsHandedToItAnewAtTheSecondTap() throws {
        let music = music()
        music.linksNotActedOn = 1
        music.startPlaying(Self.kindOfBlue)
        let service = MusicService(music: music, pacing: music)
        let tapped = music.now()
        #expect(try choose(with: service, isCancelled: { music.now() > tapped + 3 }).failure == .replaced)
        #expect(try choose(with: service).played)
        #expect(music.now() - tapped < 6)
        #expect(music.sent == ["open \(Self.link.text)", "open \(Self.link.text)"])

        try music.pause()
        #expect(try choose(with: service).played)
        #expect(music.sent.suffix(4) == ["pause", "open \(Self.link.text)", "stop", "open \(Self.link.text)"])
    }

    @Test func aStationIsChosenAnewAfterAWhileAndAfterAnotherChoice() throws {
        let other = "ra.978484891"
        let links = try [Self.id, other].map { "open \(try #require(MusicLink.station($0)?.text))" }
        let music = music()
        music.stations[try #require(MusicLink.station(other)?.text)] = FakeMusic.Album(title: "Day Shift", tracks: ["Four"])
        music.library = [LibraryEntry(persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue")]
        let service = MusicService(music: music, pacing: music)

        // A quarter of a minute after its link: Music goes on, and the helper has waited to say so.
        #expect(try choose(with: service).played)
        music.sleep(15)
        #expect(try choose(with: service).failure == .musicWentOnAsItWas)
        #expect(music.sent == [links[0], links[0]])

        // Another station a moment ago, and a track of the library.
        #expect(try choose(other, with: service).leftOn?.title == "Four")
        #expect(try choose(with: service).leftOn?.title == "Naima")
        #expect(music.sent.suffix(2) == [links[1], links[0]])
        #expect(try service.play(.library(persistentID: "D1713CFD2CF13A31"), album: nil, country: "us").outcome.played)
        #expect(try choose(with: service).leftOn?.title == "Naima")
        #expect(music.sent.last == links[0])
    }

    /// Nobody else looks at Music while a station is waited for, and that can be 15 seconds.
    @Test func itIsSaidEverySecondThatMusicPlaysOnWhileAStationIsWaitedFor() throws {
        let music = music()
        var said: [Double] = []
        func begin() throws -> PlayOutcome {
            let at = music.now()
            said = []
            return try PlaySequence().runStation(Self.link, music: music, pacing: music, playsOn: { said.append(music.now() - at) })
        }
        // A station that begins as usual has nothing done to it, neither while the track from before plays
        // nor before its own first track is heard.
        music.startPlaying(Self.kindOfBlue)
        #expect(try begin().played)
        #expect(said.isEmpty)
        // It is on now, and Music goes on with it.
        #expect(try begin().failure == .musicWentOnAsItWas)
        #expect((13...15).contains(said.count), "\(said)")
        #expect(zip(said, said.dropFirst()).allSatisfy { (0.95...1.25).contains($1 - $0) }, "\(said)")
        // A Music that is silent plays on with nothing.
        try music.stop()
        music.linksNotActedOn = 9
        #expect(try begin().failure == .musicDidNotStart)
        #expect(said.isEmpty)
    }

    @Test func theCommandAtTheMacListsThemWithTheNumberThatTakesOneOff() throws {
        var kept = KeptStations()
        kept.keep(Self.station(Self.own, "Somebody’s Station"))
        kept.keep(Self.station(Self.id, "Night Shift"))
        let line = AtTheMac.stations(kept)
        #expect(!line.contains("\n"))
        let fields = try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
        #expect(fields["interface"] as? Int == AtTheMac.interface)
        let list = try #require(fields["stations"] as? [[String: Any]])
        #expect(list.map { $0["number"] as? Int } == [1, 2])
        #expect(list.map { $0["title"] as? String } == ["Somebody’s Station", "Night Shift"])
        #expect(list.map { $0["id"] as? String } == [Self.own, Self.id])
        let none = try #require(try JSONSerialization.jsonObject(with: Data(AtTheMac.stations(KeptStations()).utf8)) as? [String: Any])
        #expect((none["stations"] as? [Any])?.isEmpty == true)
    }
}
