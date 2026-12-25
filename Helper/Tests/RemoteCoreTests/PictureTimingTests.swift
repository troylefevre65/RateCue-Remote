// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteCore

@Suite struct PictureTimingTests {
    @Test func aTrackJustBegunIsWaitedFor() {
        // Half a second in is where Music was asked on Dec 23, 2026, and stopped answering.
        #expect(PictureTiming.verdict(position: 0.5, duration: 357) == .wait(4.5))
        #expect(PictureTiming.verdict(position: 0, duration: 357) == .wait(5))
        // A track with no position has not begun.
        #expect(PictureTiming.verdict(position: nil, duration: 357) == .wait(5))
        #expect(PictureTiming.verdict(position: 1, duration: nil, after: 3) == .wait(2))
    }

    @Test func aTrackFarEnoughInIsAskedAbout() {
        #expect(PictureTiming.verdict(position: 5, duration: 357) == .ask)
        #expect(PictureTiming.verdict(position: 120, duration: 357) == .ask)
        // A track that gives no length has no end to keep clear of.
        #expect(PictureTiming.verdict(position: 120, duration: nil) == .ask)
        #expect(PictureTiming.verdict(position: 120, duration: 0) == .ask)
        #expect(PictureTiming.verdict(position: 0, duration: 357, after: 0) == .ask)
    }

    @Test func aTrackAboutToEndIsLeftAlone() {
        #expect(PictureTiming.verdict(position: 355.5, duration: 357) == .ending)
        #expect(PictureTiming.verdict(position: 357, duration: 357) == .ending)
        #expect(PictureTiming.verdict(position: 355, duration: 357) == .ask)
    }

    @Test func aTrackTooShortToBeClearOfBothEndsIsNeverAskedAbout() {
        for position in stride(from: 0.0, through: 6.0, by: 0.5) {
            #expect(PictureTiming.verdict(position: position, duration: 6) != .ask)
        }
    }

    @Test func howLongATrackHasPlayedCountsWhereItStandsFurtherIn() {
        // Moved along to its second minute a second ago, or taken up again there.
        #expect(PictureTiming.verdict(position: 100, duration: 357, after: 15, playedFor: 1) == .wait(14))
        #expect(PictureTiming.verdict(position: 100, duration: 357, after: 15, playedFor: 15) == .ask)
        // Playing for an hour, as the track it is on now has not been.
        #expect(PictureTiming.verdict(position: 4, duration: 357, after: 15, playedFor: 3_600) == .wait(11))
        #expect(PictureTiming.verdict(position: 100, duration: 357, after: 15) == .ask)
    }

    @Test func musicIsLeftAloneForTheListenersSakeAsLongAsItIsSaid() {
        #expect(PictureTiming.verdict(position: 100, duration: 357, quietFor: 3) == .wait(3))
        // The longer of the two waits holds, and one that is over says nothing.
        #expect(PictureTiming.verdict(position: 1, duration: 357, quietFor: 3) == .wait(4))
        #expect(PictureTiming.verdict(position: 4, duration: 357, quietFor: 3) == .wait(3))
        #expect(PictureTiming.verdict(position: 100, duration: 357, quietFor: -20) == .ask)
        #expect(PictureTiming.verdict(position: 356, duration: 357, quietFor: -20) == .ending)
    }

    @Test func aTrackOfTheCloudLibraryIsGivenLongerThanAnother() {
        // Some five seconds in is where Music was asked on Dec 23 and 24, 2026, and stopped answering.
        #expect(PictureTiming.afterFromTheCloud > 2 * PictureTiming.after)
    }

    @Test func theIdentifierIsReadFromThePicturesName() {
        #expect(PictureTiming.databaseID(inRef: "track-13976") == 13976)
        #expect(PictureTiming.databaseID(inRef: "track-") == nil)
        #expect(PictureTiming.databaseID(inRef: "track-x") == nil)
        #expect(PictureTiming.databaseID(inRef: "album-13976") == nil)
        #expect(PictureTiming.databaseID(inRef: "") == nil)
    }
}
