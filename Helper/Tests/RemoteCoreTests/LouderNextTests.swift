// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import Testing

/// What a remote asks before it has a song put next, and how the helper knows that a station plays.
@Suite struct LouderNextTests {
    private func written(_ question: LouderNext.Question?) -> [String: String]? { question.map { ["title": $0.title, "words": $0.words] } }

    /// The apps' tests read the same examples: `Protocol/rules/louder-next.json`.
    @Test func itIsAskedAsTheAppsAskIt() throws {
        let file = FixtureTests.folder.deletingLastPathComponent().appendingPathComponent("rules/louder-next.json")
        let whole = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var seen: Set<String> = []
        for one in try #require(whole["cases"] as? [[String: Any]]) {
            let of = try #require(one["of"] as? String), given = try #require(one["given"] as? [String: Any])
            let state = given["state"] as? [String: Any] ?? [:], before = given["said"] as? [String: Any] ?? [:]
            seen.insert(of)
            switch of {
            case "asks": #expect(written(LouderNext.asks(state)) == one["gives"] as? [String: String], "\(given)")
            case "asksAgain":
                let said = try #require(LouderNext.asks(before))
                #expect(written(LouderNext.asksAgain(state, said: said)) == one["gives"] as? [String: String], "\(given)")
            case "answers": #expect(LouderNext.answers == one["gives"] as? [String])
            default: Issue.record("No rule is known for \(of).")
            }
        }
        #expect(seen == ["asks", "asksAgain", "answers"])
    }

    private func state(_ level: Int?) -> [String: Any] {
        var music: [String: Any] = ["running": true, "player": "playing"]
        if let level { music["soundCheckLevel"] = level }
        return ["music": music]
    }

    /// Goes through it with a state for each look, the last of which stays.
    private func goThrough(_ levels: [Int?], _ answers: [Bool]) -> (mayGo: Bool, asked: [Int?], looks: Int) {
        var looks = 0, asked: [Int?] = []
        let mayGo = LouderNext.mayGo({
            defer { looks += 1 }
            return state(levels[min(looks, levels.count - 1)])
        }, answer: { question in
            asked.append(question.rise)
            return answers[asked.count - 1]
        })
        return (mayGo, asked, looks)
    }

    @Test func aSongThatMakesNothingLouderIsNotAskedAbout() {
        let gone = goThrough([100], [])
        #expect(gone.mayGo && gone.asked.isEmpty && gone.looks == 1)
    }

    @Test func aNoSendsNothing() {
        let left = goThrough([32], [false])
        #expect(!left.mayGo && left.asked == [10])
        // There is nothing more to look at then.
        #expect(left.looks == 1)
    }

    @Test func aYesIsHeldAgainstWhatPlaysByThen() {
        let gone = goThrough([32], [true])
        #expect(gone.mayGo && gone.asked == [10] && gone.looks == 2)
        // Another track plays by then, and another after it.
        let twice = goThrough([58, 45, 32], [true, true, true])
        #expect(twice.mayGo && twice.asked == [5, 7, 10] && twice.looks == 4)
        let thenNot = goThrough([58, 32], [true, false])
        #expect(!thenNot.mayGo && thenNot.asked == [5, 10])
    }

    // MARK: Whether a station plays

    private static let track = TrackInfo(title: "Naima", artist: "John Coltrane", album: "Giant Steps", duration: 261, databaseID: 7)
    private func plays(_ state: PlayerState = .playing, shuffle: Bool? = false) -> NowPlaying {
        NowPlaying(state: state, position: 12, track: Self.track, volume: 100, shuffle: shuffle)
    }
    private let nothing = NowPlaying(state: .stopped, volume: 100)
    private let station = ItemReference.station(id: "ra.978194965")
    private let album = ItemReference.catalog(albumID: 193085545, trackID: nil)

    @Test func aStationPlaysFromTheChoiceOfOneToTheNextChoice() {
        var watch = StationWatch()
        func found(_ now: NowPlaying, _ at: Double) -> Bool { watch.take(now, at: at); return watch.plays(now) }
        #expect(!found(plays(), 0), "Nobody told the helper what it is.")
        watch.goesToMusic(station)
        #expect(found(plays(), 1))
        #expect(found(plays(.paused), 5000), "It is one while it is paused too, however long it plays.")
        // The station that is on is chosen again: Music goes on as it was.
        watch.goesToMusic(station)
        #expect(found(plays(), 5001))
        watch.goesToMusic(album)
        #expect(!found(plays(), 5002))
        // It was on already, begun at the Mac, and the helper learns of it so.
        watch.goesToMusic(station)
        #expect(found(plays(), 5003))
        watch.goesToMusic(.playlist(persistentID: "D1713CFD2CF13A31"))
        #expect(!found(plays(), 5004))
    }

    /// Music can take long to begin one. On Dec 30, 2026 it was 9.2 seconds, after a restart of the Hi-Fi Mac.
    @Test func aStationThatHasNotBegunYetIsGivenLongerThanOneThatPlayed() {
        var watch = StationWatch()
        func found(_ now: NowPlaying, _ at: Double) -> Bool { watch.take(now, at: at); return watch.plays(now) }
        // Music had nothing for long before the choice.
        #expect(!found(nothing, 0))
        #expect(!found(nothing, 60))
        watch.goesToMusic(station)
        #expect(!found(nothing, 61))
        #expect(!found(nothing, 120))
        #expect(found(plays(), 120.5))
        // It has played by now, and ends as any.
        #expect(!found(nothing, 200))
        #expect(!found(nothing, 210))
        #expect(!found(plays(), 211))
        // One that never comes is given up as well.
        watch.goesToMusic(station)
        #expect(!found(nothing, 300))
        #expect(!found(nothing, 360))
        #expect(!found(plays(), 361))
    }

    /// RateCue can give 100% as a station's track begins, and the level that Music turns it down to 2.3 seconds later. A
    /// remote would not have asked in that time.
    @Test func theLevelOfAStationsTrackIsUnsettledAsItBegins() {
        var watch = StationWatch()
        func found(_ track: TrackInfo?, _ at: Double) -> Bool {
            watch.take(track.map { NowPlaying(state: .playing, position: 1, track: $0, volume: 100, shuffle: false) } ?? nothing, at: at)
            return watch.levelIsUnsettled(at: at)
        }
        let next = TrackInfo(title: "Spain", artist: "The Tin Lanterns", album: "Night Shift", databaseID: 4711)
        #expect(!found(Self.track, 0), "No station, and an album's tracks stand at 100.")
        #expect(!found(next, 1))
        #expect(!found(Self.track, 2))
        watch.goesToMusic(station)
        #expect(!found(Self.track, 100), "What played before still plays, and has for long.")
        #expect(found(next, 101))
        #expect(found(next, 103.3), "The latest that the right level came, by the record.")
        #expect(!found(next, 104))
        #expect(!found(next, 500))
        // The station's next track, straight after and after a moment with none.
        #expect(found(Self.track, 501))
        #expect(!found(Self.track, 504))
        #expect(!found(nil, 600), "With no track there is no level.")
        #expect(found(Self.track, 601), "The same track once more begins as any.")
        #expect(!found(Self.track, 604))
        watch.goesToMusic(album)
        #expect(!found(next, 605))
    }

    @Test func whatIsShuffledIsNoStation() {
        var watch = StationWatch()
        func found(_ now: NowPlaying, _ at: Double) -> Bool { watch.take(now, at: at); return watch.plays(now) }
        watch.goesToMusic(station)
        #expect(!found(plays(shuffle: true), 1))
        // Music says how its shuffle stands a moment late. The station is not forgotten for it.
        #expect(found(plays(), 2))
        #expect(found(plays(shuffle: nil), 3))
    }

    @Test func aStationEndsWithMusicAndNotBetweenTwoTracks() {
        var watch = StationWatch()
        func found(_ now: NowPlaying, _ at: Double) -> Bool { watch.take(now, at: at); return watch.plays(now) }
        watch.goesToMusic(station)
        #expect(!found(nothing, 0), "With no track there is nothing to say it of.")
        #expect(!found(nothing, 9.9))
        #expect(found(plays(), 10.5), "It was between two tracks.")
        #expect(!found(nothing, 20))
        #expect(!found(nothing, 30))
        #expect(!found(plays(), 31), "Music had stopped, and somebody began something at the Mac.")
        watch.goesToMusic(station)
        watch.forget()
        #expect(!found(plays(), 40))
    }
}
