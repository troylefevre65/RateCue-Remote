// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// What a finger was on its way to where something else is now. The places and the times are made up: a list has lines of 56 points, the first
/// from 200 down, and a bar lies over it from 700 to 770.
@Suite struct WhatStoodTests {
    private typealias Thing = WhatStood<String>.Thing

    private var stood = WhatStood<String>()

    private func lines(_ names: String..., from top: Double = 200) -> [Thing] {
        names.enumerated().map { Thing($1, across: 0...390, down: top + Double($0) * 56...top + Double($0 + 1) * 56 - 1) }
    }

    private let pause = Thing("Pause", across: 290...334, down: 713...757, isOver: true)
    private let words = Thing("What becomes of a choice", across: 10...380, down: 700...770, isOver: true)

    @Test mutating func aLineThatIsAnotherNowIsNotWhatTheFingerWasMeantFor() throws {
        stood.changes(lines("Autumn", "Blue"), at: 10_000)
        let gone = try #require(stood.gone(x: 100, y: 230, now: lines("Winter", "Blue"), at: 10_499))
        #expect(gone.at == 10_000)
        #expect(gone.thing.down == 200...255)
        #expect(stood.gone(x: 100, y: 230, now: lines("Winter", "Blue"), at: 10_500) == nil, "By then somebody can have seen it.")
    }

    @Test mutating func aLineThatStaysAtItsPlaceIsMeant() {
        stood.changes(lines("Autumn", "Blue"), at: 10_000)
        #expect(stood.gone(x: 100, y: 290, now: lines("Winter", "Blue"), at: 10_100) == nil)
    }

    /// "Searching" stands over the lines, and they move up as the answer comes. All of them are the same ones.
    @Test mutating func aLineThatHasMovedIsMeantWhereItWasAndIs() {
        stood.changes(lines("Autumn", "Blue", from: 230), at: 10_000)
        let now = lines("Autumn", "Blue")
        #expect(stood.gone(x: 100, y: 240, now: now, at: 10_100) == nil)
        #expect(stood.gone(x: 100, y: 270, now: now, at: 10_100)?.thing.down == 230...285, "It was the first line, and the second is there.")
        #expect(stood.gone(x: 100, y: 210, now: now, at: 10_100) == nil, "Nothing was there that a finger could be on its way to.")
    }

    @Test mutating func whatLaysOverTheListIsWhatWasThere() {
        let list = lines("1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11")
        stood.changes(list + [words], at: 10_000)
        #expect(stood.gone(x: 312, y: 735, now: list + [pause], at: 10_100)?.thing.across == 10...380, "Pause is where the words were.")
        #expect(stood.gone(x: 100, y: 735, now: list, at: 10_100)?.thing.across == 10...380, "The bar has gone, and a line is there.")
        #expect(stood.gone(x: 100, y: 230, now: list + [pause], at: 10_100) == nil)
    }

    @Test mutating func whatGoesWithNothingInItsPlaceIsGoneToo() {
        stood.changes(lines("Autumn"), at: 10_000)
        #expect(stood.gone(x: 100, y: 230, now: [], at: 10_100)?.at == 10_000)
    }

    /// The state comes once a second and more often, and each time something may change.
    @Test mutating func theLastThingThatStoodThereCounts() {
        stood.changes(lines("Autumn"), at: 10_000)
        stood.changes(lines("Winter"), at: 10_300)
        #expect(stood.gone(x: 100, y: 230, now: lines("Spring"), at: 10_400)?.at == 10_300)
        #expect(stood.gone(x: 100, y: 230, now: lines("Winter"), at: 10_400)?.at == 10_000, "It is there since then.")
        #expect(stood.gone(x: 100, y: 230, now: lines("Winter"), at: 10_600) == nil)
    }

    /// The library's search takes its lines away as a letter is typed, and the new ones come once it is answered.
    @Test mutating func whatComesAfterAGapIsNotWhatWasMeantEither() {
        stood.changes(lines("Autumn", "Blue"), at: 10_000)
        stood.changes([], at: 10_470)
        let now = lines("Winter", "Blue")
        #expect(stood.gone(x: 100, y: 230, now: now, at: 10_480)?.at == 10_470)
        #expect(stood.gone(x: 100, y: 230, now: now, at: 10_969)?.thing.down == 200...255)
        #expect(stood.gone(x: 100, y: 230, now: now, at: 10_970) == nil, "It is there for half a second.")
        #expect(stood.gone(x: 100, y: 290, now: now, at: 10_480) == nil, "The same line has come again.")
    }

    /// Whoever sees nothing there for so long waits for what comes.
    @Test mutating func whatComesToAPlaceThatWasLongEmptyIsMeant() {
        stood.changes(lines("Autumn"), at: 10_000)
        stood.changes([], at: 10_300)
        stood.changes([], at: 10_701)
        #expect(stood.gone(x: 100, y: 230, now: lines("Winter"), at: 10_710) == nil)
        var other = WhatStood<String>()
        other.changes([], at: 10_000)
        #expect(other.gone(x: 100, y: 230, now: lines("Winter"), at: 10_001) == nil)
    }

    /// The next track's name takes a line more, and what stands under the picture goes up by it.
    @Test mutating func aMarkThatMovesByItselfIsTappedWhereItWasBefore() {
        func all(_ up: Double) -> [Thing] {
            [Thing("position", across: 24...366, down: 452 - up...512 - up), Thing("shuffle", across: 24...68, down: 518 - up...562 - up)]
        }
        stood.changes(all(0), at: 10_000)
        #expect(stood.gone(x: 40, y: 500, now: all(30), at: 10_100)?.thing.down == 452...512, "The finger was on its way to the bar.")
        #expect(stood.gone(x: 40, y: 500, now: all(30), at: 10_500) == nil, "By then somebody can have seen it.")
        #expect(stood.gone(x: 40, y: 525, now: all(30), at: 10_100) == nil, "Shuffle was there before, and is there now.")
        #expect(stood.gone(x: 40, y: 550, now: all(30), at: 10_100)?.thing.down == 518...562, "Nothing is there now.")
        // The name after that has a line less, and all of it goes down again.
        stood.changes(all(30), at: 20_000)
        #expect(stood.gone(x: 40, y: 500, now: all(0), at: 20_100)?.thing.down == 488...532, "The finger was on its way to shuffle.")
    }

    @Test mutating func whoeverHasTappedSomethingHasSeenWhatThereWas() {
        stood.changes(lines("Autumn"), at: 10_000)
        stood.forget()
        #expect(stood.gone(x: 100, y: 230, now: lines("Winter"), at: 10_100) == nil)
    }
}
