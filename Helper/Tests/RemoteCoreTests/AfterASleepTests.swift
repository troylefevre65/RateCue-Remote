// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

@Suite struct AfterASleepTests {
    private static func music(_ position: Double?, track: Int = 1, _ state: PlayerState = .playing) -> NowPlaying {
        NowPlaying(state: state, position: position, track: TrackInfo(title: "A track", artist: "", album: "", duration: 233, databaseID: track))
    }

    /// Looks a second apart, each at one of these places in the track.
    private static func look(_ after: inout AfterASleep, _ places: [Double?], from clock: Double, wake: Double, state: PlayerState = .playing) {
        for (index, place) in places.enumerated() { after.take(music(place, state), at: clock + Double(index), wake: wake) }
    }

    @Test func aMacThatHasNotSleptSinceTheHelperBeganIsHeard() {
        #expect(!AfterASleep(wake: 0).mayBeSilent(wake: 0))
        #expect(!AfterASleep(wake: 1_000).mayBeSilent(wake: 1_000))
        #expect(!AfterASleep(wake: 1_000).mayBeSilent(wake: 1_000.2), "The same wake, with the clock set in between.")
    }

    /// As on Dec 31, 2026 from 11:56:52 AM: "playing", with the place at 86.53 through pauses and plays, and
    /// then at the beginning of one track after another.
    @Test func aPlaceThatStandsStillIsNotHeard() {
        var after = AfterASleep(wake: 1_000)
        #expect(after.mayBeSilent(wake: 5_000))
        Self.look(&after, [86.53, 86.53, 86.53], from: 10, wake: 5_000)
        Self.look(&after, [86.53], from: 13, wake: 5_000, state: .paused)
        Self.look(&after, [86.53, 86.53], from: 14, wake: 5_000)
        for track in 2...4 { after.take(Self.music(0, track: track), at: 14 + Double(track), wake: 5_000) }
        #expect(after.mayBeSilent(wake: 5_000))
    }

    @Test func musicWhosePlaceMovesAlongIsHeardUntilTheNextSleep() {
        var after = AfterASleep(wake: 1_000)
        Self.look(&after, [6.69, 6.69, 7.6, 8.6], from: 10, wake: 5_000)
        #expect(!after.mayBeSilent(wake: 5_000))
        #expect(after.mayBeSilent(wake: 5_060))
    }

    /// Looks that follow each other closely, as they do after a command, do not hide that it plays.
    @Test func looksCloseTogetherAreTakenTogether() {
        var after = AfterASleep(wake: 0)
        for tenths in 0...6 { after.take(Self.music(20 + Double(tenths) / 10), at: 10 + Double(tenths) / 10, wake: 5_000) }
        #expect(!after.mayBeSilent(wake: 5_000))
    }

    @Test func aMoveAlongTheTrackIsNotHeardByThat() {
        var after = AfterASleep(wake: 0)
        Self.look(&after, [86.5, 150, 30], from: 10, wake: 5_000)
        #expect(after.mayBeSilent(wake: 5_000))
    }

    /// Two looks with a sleep between them, a track that gave way to another, and one with no place.
    @Test func looksThatDoNotBelongTogetherSayNothing() {
        var after = AfterASleep(wake: 0)
        after.take(Self.music(20), at: 10, wake: 0)
        after.take(Self.music(21), at: 11, wake: 5_000)
        #expect(after.mayBeSilent(wake: 5_000))
        after.take(Self.music(22, track: 2), at: 12, wake: 5_000)
        after.take(Self.music(nil, track: 2), at: 13, wake: 5_000)
        after.take(Self.music(24, track: 2), at: 14, wake: 5_000)
        #expect(after.mayBeSilent(wake: 5_000))
        after.take(Self.music(35.5, track: 2), at: 25.5, wake: 5_000)
        #expect(after.mayBeSilent(wake: 5_000), "Too long ago to say that it played in between.")
    }
}
