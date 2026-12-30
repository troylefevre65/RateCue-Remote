// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// A page of which 300 are seen, with 20 at each end where it fades out.
@Suite struct InSightTests {
    private func at(now: Double, top: Double, bottom: Double, long: Double = 500) -> Double {
        InSight.at(now: now, long: long, room: 300, edge: 20, top: top, bottom: bottom)
    }

    @Test func aPageDoesNotMoveForWhatIsInSight() {
        #expect(at(now: 0, top: 100, bottom: 200) == 0)
        #expect(at(now: 50, top: 100, bottom: 200) == 50)
        // A page that has room for all of itself has no other place.
        #expect(at(now: 0, top: 180, bottom: 280, long: 280) == 0)
    }

    @Test func itMovesAsLittleAsWillDoAndClearOfWhereItFadesOut() {
        #expect(at(now: 0, top: 300, bottom: 400) == 120)
        #expect(at(now: 200, top: 100, bottom: 200) == 80)
    }

    @Test func atThePagesOwnEndsNothingFadesOut() {
        #expect(at(now: 0, top: 400, bottom: 500) == 200)
        #expect(at(now: 0, top: 390, bottom: 490) == 200)
        #expect(at(now: 200, top: 0, bottom: 100) == 0)
        #expect(at(now: 200, top: 10, bottom: 100) == 0)
    }

    @Test func ofWhatIsHigherThanTheRoomTheBeginningIsShown() {
        #expect(at(now: 0, top: 100, bottom: 480) == 80)
        #expect(at(now: 200, top: 100, bottom: 480) == 80)
    }
}

/// The same page, and what is told of it as it moves.
@Suite struct PageWatchTests {
    /// It has stood at `place` for ten seconds, and is 500 long.
    private func page(at place: Double = 0) -> PageWatch {
        var page = PageWatch()
        page.stands(at: place, long: 500, room: 300, time: 0)
        return page
    }

    @Test func itGoesToAPartAndBackToWhereItStood() {
        var page = page(at: 10)
        #expect(page.goes(to: 300, 400, edge: 20, time: 10_000) == 120)
        for (time, place) in [(10_100, 40.0), (10_200, 90), (10_300, 120)] { page.stands(at: place, long: 500, room: 300, time: time) }
        #expect(page.goesBack(time: 18_000) == 10)
        // It has gone back, and has nowhere else to go back to.
        #expect(page.goesBack(time: 19_000) == nil)
    }

    @Test func itStaysForWhatIsInSight() {
        var page = page(at: 10)
        #expect(page.goes(to: 100, 200, edge: 20, time: 10_000) == nil)
        #expect(page.goesBack(time: 18_000) == nil)
    }

    @Test func whereAFingerHasMovedItItStays() {
        var page = page()
        #expect(page.goes(to: 300, 400, edge: 20, time: 10_000) == 120)
        page.stands(at: 120, long: 500, room: 300, time: 10_300)
        page.stands(at: 90, long: 500, room: 300, time: 14_000)
        #expect(page.goesBack(time: 18_000) == nil)
        // A next part is gone to from there, and there it goes back.
        #expect(page.goes(to: 300, 400, edge: 20, time: 20_000) == 120)
        page.stands(at: 120, long: 500, room: 300, time: 20_300)
        #expect(page.goesBack(time: 28_000) == 90)
    }

    @Test func whatTheSystemMovesAsThePageBecomesShorterIsNoFinger() {
        var page = page()
        #expect(page.goes(to: 400, 500, edge: 20, time: 10_000) == 200)
        page.stands(at: 200, long: 500, room: 300, time: 10_300)
        for (time, place) in [(18_000, 200.0), (18_100, 150), (18_300, 100)] { page.stands(at: place, long: 400, room: 300, time: time) }
        #expect(page.goesBack(time: 18_350) == 0)
    }

    @Test func aSlowFingerIsOneToo() {
        var page = page()
        #expect(page.goes(to: 300, 400, edge: 20, time: 10_000) == 120)
        page.stands(at: 120, long: 500, room: 300, time: 10_300)
        for frame in 1...10 { page.stands(at: 120 - 0.4 * Double(frame), long: 500, room: 300, time: 14_000 + 8 * frame) }
        #expect(page.goesBack(time: 18_000) == nil)
    }

    @Test func aTrembleIsNoMove() {
        var page = page()
        #expect(page.goes(to: 300, 400, edge: 20, time: 10_000) == 120)
        page.stands(at: 120, long: 500, room: 300, time: 10_300)
        page.stands(at: 120.5, long: 500, room: 300, time: 14_000)
        #expect(page.goesBack(time: 18_000) == 0)
    }

    @Test func fromOnePartToTheNextItGoesBackToTheFirstPlace() {
        var page = page(at: 10)
        #expect(page.goes(to: 300, 400, edge: 20, time: 10_000) == 120)
        page.stands(at: 120, long: 500, room: 300, time: 10_300)
        #expect(page.goes(to: 50, 90, edge: 20, time: 14_000) == 30)
        page.stands(at: 30, long: 500, room: 300, time: 14_300)
        #expect(page.goesBack(time: 18_000) == 10)
    }

    @Test func aPageThatHasBecomeTooShortGoesAsFarAsItCan() {
        var page = page(at: 150)
        #expect(page.goes(to: 400, 500, edge: 20, time: 10_000) == 200)
        page.stands(at: 60, long: 360, room: 300, time: 18_000)
        #expect(page.goesBack(time: 18_350) == 60)
        #expect(page.share(60) == 1)
        #expect(page.share(15) == 0.25)
        page.stands(at: 0, long: 280, room: 300, time: 30_000)
        #expect(page.share(0) == 0)
    }
}
