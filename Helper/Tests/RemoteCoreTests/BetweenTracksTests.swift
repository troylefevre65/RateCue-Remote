// SPDX-License-Identifier: GPL-3.0-only
import RemoteCore
import Testing

private func music(_ state: PlayerState, _ track: Int?, at position: Double? = 0, of length: Double? = 200) -> NowPlaying {
    NowPlaying(state: state, position: position, track: track.map {
        TrackInfo(title: "A track", artist: "", album: "", duration: length, databaseID: $0, persistentID: "", fromCatalog: true)
    })
}

@Suite struct BetweenTracksTests {
    /// The helper's looks at Music, one after another.
    private final class Looks {
        private var between = BetweenTracks()

        /// True when what the look found is told to the remotes.
        func tells(_ state: PlayerState, _ track: Int?, at position: Double? = 0, of length: Double? = 200, clock: Double) -> Bool {
            !between.take(music(state, track, at: position, of: length), at: clock)
        }

        func aRemotePauses() { between.standsStill() }
    }

    private let looks = Looks()

    @Test func theNextTrackFoundPausedAMomentAfterTheLastPlayedIsNotTold() {
        #expect(looks.tells(.playing, 1, at: 199, clock: 10))
        #expect(!looks.tells(.paused, 2, clock: 11))
        #expect(!looks.tells(.paused, 2, clock: 11.4))
        #expect(looks.tells(.playing, 2, at: 0.3, clock: 11.8))
        // And so it is at the next change.
        #expect(!looks.tells(.paused, 3, clock: 12.8))
    }

    @Test func oneThatStandsThereForTwoSecondsIsToldAndSoIsWhatFollows() {
        #expect(looks.tells(.playing, 1, clock: 10))
        #expect(!looks.tells(.paused, 2, clock: 11))
        #expect(!looks.tells(.paused, 2, clock: 12.9))
        #expect(looks.tells(.paused, 2, clock: 13))
        #expect(looks.tells(.paused, 2, clock: 13.4))
        #expect(looks.tells(.paused, 3, clock: 13.8))
    }

    /// RateCue pauses Music with a tenth of a second of the track left, and Music goes on from there.
    @Test func aPauseInATracksLastMomentIsNotToldAndNorIsTheNextTrackAfterIt() {
        #expect(looks.tells(.playing, 1, at: 199.2, clock: 10))
        #expect(!looks.tells(.paused, 1, at: 199.87, clock: 11))
        #expect(!looks.tells(.paused, 1, at: 200.04, clock: 11.4), "Music's position can run on past the end.")
        #expect(!looks.tells(.paused, 2, clock: 11.8))
        #expect(looks.tells(.playing, 2, at: 0.3, clock: 12.2))
    }

    @Test func oneThatStandsAtTheEndForTwoSecondsIsToldAndOneBeforeTheEndAtOnce() {
        #expect(looks.tells(.playing, 1, at: 197, clock: 10))
        #expect(looks.tells(.paused, 1, at: 198.9, clock: 11))
        #expect(looks.tells(.playing, 1, at: 198.9, clock: 12))
        #expect(!looks.tells(.paused, 1, at: 199.1, clock: 13))
        #expect(!looks.tells(.paused, 2, clock: 14.9))
        #expect(looks.tells(.paused, 2, clock: 15), "Two seconds in all, the end of the one and the start of the other.")
    }

    @Test(arguments: [(Double?.none, Double?.some(200)), (60, nil), (60, 0), (0.5, 0.9)])
    func whatHasNoPositionOrNoLengthToSpeakOfIsNotAtItsEnd(_ position: Double?, _ length: Double?) {
        #expect(looks.tells(.playing, 1, at: position, of: length, clock: 10))
        #expect(looks.tells(.paused, 1, at: position, of: length, clock: 11))
    }

    @Test func aPauseOnTheTrackThatPlayedIsToldAtOnceAndSoIsASkipFromThere() {
        #expect(looks.tells(.playing, 1, at: 60, clock: 10))
        #expect(looks.tells(.paused, 1, at: 60.5, clock: 11))
        #expect(looks.tells(.paused, 2, clock: 12), "It was paused before, and somebody went on to the next.")
    }

    @Test func aPauseThatARemoteAskedForIsToldAtOnceWhereverItFalls() {
        #expect(looks.tells(.playing, 1, clock: 10))
        looks.aRemotePauses()
        #expect(looks.tells(.paused, 1, at: 199.5, clock: 10.4))
        #expect(looks.tells(.paused, 2, clock: 11))
        #expect(looks.tells(.playing, 2, clock: 12))
        #expect(!looks.tells(.paused, 3, clock: 13))
        looks.aRemotePauses()
        #expect(looks.tells(.paused, 3, clock: 13.4))
    }

    /// With no remote connected Music is not looked at, and much may have happened since.
    @Test func aTrackFoundPausedLongAfterTheLastLookIsTold() {
        #expect(looks.tells(.playing, 1, clock: 10))
        #expect(looks.tells(.paused, 2, clock: 14.1))
        #expect(looks.tells(.playing, 3, clock: 20))
        #expect(!looks.tells(.paused, 4, clock: 24))
    }

    @Test(arguments: [(PlayerState.stopped, Int?.none), (.paused, nil), (.stopped, 2), (.other, 2)])
    func aMusicThatHasStoppedOrHasNothingLoadedIsToldAtOnce(_ state: PlayerState, _ track: Int?) {
        #expect(looks.tells(.playing, 1, clock: 10))
        #expect(looks.tells(state, track, clock: 11))
        #expect(looks.tells(.paused, 2, clock: 11.4))
    }

    @Test func aMusicThatPlaysWhatItDoesNotNameWasOnNoTrackThatAnotherCouldFollow() {
        #expect(looks.tells(.playing, nil, clock: 10))
        #expect(looks.tells(.paused, 2, clock: 11))
    }
}

@Suite struct TrackChangesTests {
    /// The looks of a trial, each with the line it has.
    private final class Trial {
        private(set) var changes = TrackChanges()

        func line(_ state: PlayerState, _ track: Int?, at position: Double? = nil, clock: Double) -> String? {
            changes.line(for: music(state, track, at: position), at: clock)
        }
    }

    private let trial = Trial()

    @Test func eachChangeHasALineThatNamesNoTrack() {
        #expect(trial.line(.playing, 7_001, at: 199.5, clock: 0) == "    0.00 s  playing track 1  at 199.50 of 200.0 s")
        #expect(trial.line(.playing, 7_001, at: 199.9, clock: 0.4) == nil)
        #expect(trial.line(.paused, 9_300, at: 0, clock: 0.5) == "    0.50 s  paused  track 2  at 0.00 of 200.0 s")
        #expect(trial.line(.playing, 9_300, at: 0, clock: 0.6) == "    0.60 s  playing track 2  at 0.00 of 200.0 s")
        #expect(trial.line(.playing, 9_300, at: 0.2, clock: 0.8) == "    0.80 s  playing track 2  at 0.20 of 200.0 s")
        #expect(trial.line(.stopped, nil, clock: 1) == "    1.00 s  stopped no track")
        #expect(trial.line(.playing, 7_001, clock: 2) == "    2.00 s  playing track 1  at no position of 200.0 s")
    }

    @Test func musicIsLookedAtCloselyWhereATrackIsAboutToChangeOrHasJustChanged() {
        _ = trial.line(.playing, 1, at: 100, clock: 0)
        #expect(trial.changes.wait(after: music(.playing, 1, at: 102.9), at: 2.9) == 0.05)
        #expect(trial.changes.wait(after: music(.playing, 1, at: 103), at: 3) == 1)
        #expect(abs(trial.changes.wait(after: music(.playing, 1, at: 196.6), at: 96.6) - 0.4) < 0.001)
        #expect(trial.changes.wait(after: music(.playing, 1, at: 198), at: 98) == 0.05)
        _ = trial.line(.playing, 2, at: 0.1, clock: 100)
        #expect(trial.changes.wait(after: music(.playing, 2, at: 3), at: 102.9) == 0.05)
        #expect(trial.changes.wait(after: music(.playing, 2, at: 3.1), at: 103) == 1)
        #expect(trial.changes.wait(after: music(.paused, 2, at: 3), at: 110) == 0.25)
        #expect(trial.changes.wait(after: nil, at: 111) == 0.25)
    }
}
