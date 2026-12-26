// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// How the library and Now Playing share a tablet's window. The sizes are the ones the rule was made
/// with, and each is one that some device gives.
@Suite struct ArrangementTests {
    @Test func aPhoneIsNoTablet() {
        // The last three are of phones with everything on the screen shown at its smallest.
        for side in [320, 360, 393, 411, 432, 448, 480, 485, 502] { #expect(!Arrangement.isTablet(shorterSide: side), "\(side)") }
        for side in [600, 673, 753, 768, 800, 924] { #expect(Arrangement.isTablet(shorterSide: side), "\(side)") }
    }

    @Test func aSmallTabletIsOneWithEverythingAStepLarger() {
        // One of 8.7 inches: as it comes, and with everything on the screen shown larger.
        for (shorter, longer) in [(601, 1007), (533, 893), (516, 865)] {
            #expect(Arrangement.isTablet(shorterSide: shorter), "\(shorter)")
            let onItsSide = Arrangement(wide: longer, high: shorter)
            #expect(onItsSide.kind == .sideBySide, "\(longer) by \(shorter)")
            // The picture is beside the words, and is as large as the width lets it be: the library leaves it
            // more.
            #expect(onItsSide.playing.sideways)
            #expect(Double(onItsSide.library.wide) <= Double(longer) * 0.42, "\(longer) by \(shorter)")
            #expect(Arrangement(wide: shorter, high: longer).kind == .oneAtATime, "\(shorter) by \(longer)")
        }
        #expect(Arrangement(wide: 1007, high: 601).library.wide == 383)
        #expect(Arrangement(wide: 865, high: 516).library.wide == 360)
        // Two steps larger there is no room for both, and it has a phone's screens.
        #expect(!Arrangement.isTablet(shorterSide: 451))
        #expect(Arrangement(wide: 755, high: 451).kind == .oneAtATime)
    }

    @Test func theSmallerTabletsHaveThePictureBesideTheWordsAndTheLargerOverThem() {
        // Of 7, 8.7 and 8.8 inches, the last at two scales, and without the room of the system's bars.
        for (wide, high) in [(960, 600), (1007, 601), (1024, 640), (1094, 684), (1138, 711), (1138, 639)] {
            let shared = Arrangement(wide: wide, high: high)
            #expect(shared.playing.sideways, "\(wide) by \(high)")
            #expect(!shared.library.sideways, "\(wide) by \(high)")
            // The words and the margins take 324 of the width. The picture has the rest.
            #expect(shared.playing.wide - 324 >= 270, "\(wide) by \(high)")
        }
        // Of 10 inches, one that is four by three, and a phone opened out: a room nearly as high as it is
        // wide, or higher.
        for (wide, high) in [(1280, 800), (1280, 728), (1024, 768), (1024, 696), (841, 701)] {
            #expect(!Arrangement(wide: wide, high: high).playing.sideways, "\(wide) by \(high)")
        }
    }

    @Test func aTabletOnItsSideHasTheTwoSideBySide() {
        // One of 10 inches, without the room of the system's bars and with it.
        for high in [728, 800] {
            let shared = Arrangement(wide: 1280, high: high)
            #expect(shared.kind == .sideBySide)
            #expect(shared.library.wide == 520)
            #expect(shared.playing.wide == 760)
            #expect(!shared.library.sideways)
            // Its Now Playing is nearly square, and has the height for the picture over the words.
            #expect(!shared.playing.sideways)
        }
        // One of 9 inches that is four by three, and one of 7 inches.
        #expect(Arrangement(wide: 1024, high: 696).kind == .sideBySide)
        #expect(Arrangement(wide: 960, high: 528).kind == .sideBySide)
        #expect(Arrangement(wide: 1024, high: 696).library.wide == 430)
        #expect(Arrangement(wide: 960, high: 528).library.wide == 365)
        // The smaller one has too little height for that, and has the picture beside the words.
        #expect(!Arrangement(wide: 1024, high: 696).playing.sideways)
        #expect(Arrangement(wide: 960, high: 528).playing.sideways)
        // A phone that folds, opened out and on its side.
        #expect(Arrangement(wide: 841, high: 701).kind == .sideBySide)
    }

    @Test func aLargeTabletHeldUprightHasTheLibraryOverNowPlaying() {
        for (wide, high) in [(800, 1280), (800, 1208), (768, 952), (753, 1205), (924, 1480)] {
            let shared = Arrangement(wide: wide, high: high)
            #expect(shared.kind == .oneOverTheOther, "\(wide) by \(high)")
            #expect(shared.library.wide == wide)
            #expect(shared.playing.wide == wide)
            // The picture is beside the words there, as with a phone on its side, and the library has the
            // larger part.
            #expect(shared.playing.sideways)
            #expect(!shared.library.sideways)
            #expect(shared.library.high > shared.playing.high, "\(wide) by \(high)")
        }
    }

    @Test func aWindowTooSmallForBothHasOneAtATime() {
        // A tablet of 7 inches held upright, half of the screen of one of 10, a phone that folds held
        // upright, and folded.
        for (wide, high) in [(600, 888), (640, 800), (701, 841), (373, 841)] {
            let shared = Arrangement(wide: wide, high: high)
            #expect(shared.kind == .oneAtATime, "\(wide) by \(high)")
            #expect(shared.library == Arrangement.Room(wide: wide, high: high))
            #expect(shared.playing == Arrangement.Room(wide: wide, high: high))
        }
        // A phone on its side is wide enough for both and too low.
        #expect(Arrangement(wide: 915, high: 412).kind == .oneAtATime)
    }

    @Test func wherePlaceIsSharedEachOfTheTwoHasAPhonesWidthAtLeast() {
        for wide in stride(from: 320, through: 1_600, by: 8) {
            for high in stride(from: 320, through: 1_600, by: 8) {
                let shared = Arrangement(wide: wide, high: high)
                if shared.kind == .oneAtATime { continue }
                #expect(shared.library.wide >= 360 && shared.playing.wide >= 360, "\(wide) by \(high)")
                #expect(shared.library.high >= 480 && shared.playing.high >= 320, "\(wide) by \(high)")
                // Nothing is given out twice.
                if shared.kind == .sideBySide {
                    #expect(shared.library.wide + shared.playing.wide == wide)
                } else {
                    #expect(shared.library.high + shared.playing.high + Arrangement.top == high)
                }
            }
        }
    }
}
