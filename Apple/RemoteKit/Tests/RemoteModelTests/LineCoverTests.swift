// SPDX-License-Identifier: GPL-3.0-only
import Combine
import Foundation
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// The covers of a list's lines: from memory, from the device, and from the helper.
///
/// A cover is looked for on the device, on a queue of its own, before the helper is asked. So a test waits until it was.
@MainActor @Suite struct LineCoverTests {
    private let remote = HandRemote()
    private var covers: Covers { remote.controller.covers }

    /// The names of the covers that were asked for and have no answer.
    private var asked: [String] { remote.asked("artwork").compactMap { $0.text("ref") } }

    private func slots(_ count: Int) -> [Covers.Slot] { (0..<count).map { _ in Covers.Slot() } }

    /// The folder that has one for the covers of each helper.
    private var kept: URL { remote.device.caches.appendingPathComponent("covers") }
    private var helpers: [String]? { try? FileManager.default.contentsOfDirectory(atPath: kept.path) }

    /// The helper gives a cover, and it has been taken.
    private func give(_ name: String, _ color: Int = 0xCC2222, side: Int = 4) async {
        remote.answer("artwork", Drawn.sent(color, side: side), to: ["ref": .text(name)])
        await remote.written()
    }

    /// Waits until every cover shown until now was looked for, and every one given until now is kept. That is done in its order,
    /// so one that is on the device already is shown after all of them.
    private func lookedFor() async throws {
        let folder = kept.appendingPathComponent(try #require(remote.controller.pairing).mark)
        let name = "kept-\(UUID().uuidString)"
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Drawn.bytes(0x22CC22).write(to: folder.appendingPathComponent("\(name)-200"))
        let place = Covers.Slot()
        covers.show(name, in: place)
        #expect(await soon { place.image != nil })
    }

    @Test func aCoverIsAskedForByItsLinesNameAndShownInItsPlace() async {
        remote.connect(.nothing)
        let place = Covers.Slot()
        covers.show("cover-1", in: place)
        #expect(await soon { asked == ["cover-1"] })
        #expect(remote.asked("artwork").first?["size"] == 200)
        #expect(place.image == nil)
        await give("cover-1")
        #expect(await soon { place.image != nil })
        // The next place that shows it has it at once, and in the first nothing changes.
        let next = Covers.Slot()
        covers.show("cover-1", in: next)
        #expect(next.image != nil)
        var changes = 0
        let telling = place.objectWillChange.sink { changes += 1 }
        covers.show("cover-1", in: place)
        withExtendedLifetime(telling) { #expect(changes == 0) }
        #expect(asked.isEmpty)
    }

    /// The system empties the memory when it runs short, whatever the app does.
    @Test func aCoverTheMemoryLetGoOfIsReadFromTheDeviceAndNobodyIsAsked() async {
        remote.connect(.nothing)
        let (place, next, last) = (Covers.Slot(), Covers.Slot(), Covers.Slot())
        covers.show("cover-1", in: place)
        #expect(await soon { !asked.isEmpty })
        await give("cover-1")
        #expect(await soon { place.image != nil })
        remote.device.memory.empty()
        #expect(place.image != nil, "What is on the screen stays there.")
        covers.show("cover-1", in: next)
        #expect(next.image == nil)
        #expect(await soon { next.image != nil })
        #expect(asked.isEmpty)
        // It is in the memory again.
        covers.show("cover-1", in: last)
        #expect(last.image != nil)
    }

    /// The device's own memory may let go of a cover at any moment, so it is given them until it has both.
    @Test func theDevicesMemoryHoldsACoverUnderItsNameUntilItIsEmptied() throws {
        let memory = SystemMemory()
        let one = try #require(Picture(Drawn.bytes(0xCC2222))).image
        let other = try #require(Picture(Drawn.bytes(0x2222CC))).image
        let holds = (0..<100).contains { _ in
            memory.hold(one, "200 cover-1")
            memory.hold(other, "200 cover-2")
            return memory.cover("200 cover-1") === one && memory.cover("200 cover-2") === other
        }
        #expect(holds)
        #expect(memory.cover("900 cover-1") == nil)
        memory.empty()
        #expect(memory.cover("200 cover-1") == nil && memory.cover("200 cover-2") == nil)
    }

    @Test func twoPlacesThatWaitForOneCoverAskOnceAndBothHaveIt() async {
        remote.connect(.nothing)
        let places = slots(2)
        for place in places { covers.show("cover-1", in: place) }
        #expect(await soon { !asked.isEmpty })
        #expect(asked == ["cover-1"])
        await give("cover-1")
        #expect(await soon { places.allSatisfy { $0.image != nil } })
    }

    @Test func aCoverIsOnTheDeviceAtTheNextStart() async {
        remote.connect(.nothing)
        let place = Covers.Slot()
        covers.show("cover-1", in: place)
        #expect(await soon { !asked.isEmpty })
        await give("cover-1")
        #expect(await soon { place.image != nil })
        await remote.startAgain()
        remote.connect(.nothing)
        let again = Covers.Slot()
        covers.show("cover-1", in: again)
        #expect(await soon { again.image != nil })
        #expect(asked.isEmpty)
    }

    @Test func aPlaceThatShowsAnotherLineByThenHasThatLinesCover() async {
        remote.connect(.nothing)
        let place = Covers.Slot()
        covers.show("cover-1", in: place)
        #expect(await soon { asked == ["cover-1"] })
        covers.show("cover-2", in: place)
        #expect(await soon { asked == ["cover-1", "cover-2"] })
        await give("cover-1", 0xCC2222, side: 4)
        await give("cover-2", 0x2222CC, side: 8)
        #expect(await soon { place.image != nil })
        #expect(place.image?.width == 8)
        covers.show(nil, in: place)
        #expect(place.image == nil, "A line that names no cover has none.")
    }

    @Test func threeAreAskedForAtOnceAndTheLineThatCameLastIsNext() async throws {
        remote.connect(.nothing)
        let places = slots(5)
        for (number, place) in places.enumerated() { covers.show("cover-\(number + 1)", in: place) }
        try await lookedFor()
        #expect(asked == ["cover-1", "cover-2", "cover-3"])
        await give("cover-1")
        #expect(asked == ["cover-2", "cover-3", "cover-5"])
        try await lookedFor()
        withExtendedLifetime(places) {}
    }

    @Test func aLineThatHasLeftTheScreenIsNotAskedFor() async throws {
        remote.connect(.nothing)
        let places = slots(5)
        for (number, place) in places.enumerated() { covers.show("cover-\(number + 1)", in: place) }
        try await lookedFor()
        covers.leave(places[4])
        await give("cover-1")
        #expect(asked == ["cover-2", "cover-3", "cover-4"])
        await give("cover-2")
        #expect(asked == ["cover-3", "cover-4"])
        try await lookedFor()
    }

    @Test func aPlaceThatShowsAnotherLineByThenAsksForThatOneAlone() async throws {
        remote.connect(.nothing)
        let places = slots(5)
        for (number, place) in places.enumerated() { covers.show("cover-\(number + 1)", in: place) }
        try await lookedFor()
        covers.show("cover-6", in: places[4])
        try await lookedFor()
        await give("cover-1")
        await give("cover-2")
        #expect(asked == ["cover-3", "cover-6", "cover-4"])
        await give("cover-3")
        #expect(asked == ["cover-6", "cover-4"], "The line with the fifth cover has gone.")
        try await lookedFor()
        withExtendedLifetime(places) {}
    }

    @Test func aPlaceThatWentWithoutAWordIsNotAskedFor() async throws {
        remote.connect(.nothing)
        do { covers.show("cover-1", in: Covers.Slot()) }
        let place = Covers.Slot()
        covers.show("cover-2", in: place)
        try await lookedFor()
        #expect(asked == ["cover-2"])
        #expect(place.image == nil)
    }

    @Test func aCoverTheHelperDoesNotHaveIsAskedForAgainOnTheNextConnection() async throws {
        remote.connect(.nothing)
        let (place, next) = (Covers.Slot(), Covers.Slot())
        covers.show("cover-1", in: place)
        #expect(await soon { !asked.isEmpty })
        remote.refuse("artwork", "artworkUnavailable", "There is no picture by that name.")
        #expect(remote.controller.said == nil)
        #expect(place.isWithout, "Nobody is to wait for it.")
        covers.show("cover-1", in: next)
        #expect(next.isWithout)
        try await lookedFor()
        #expect(asked.isEmpty)
        remote.reconnect(.nothing)
        #expect(await soon { asked == ["cover-1"] })
        await give("cover-1")
        #expect(await soon { place.image != nil && next.image != nil })
        covers.show("cover-2", in: place)
        #expect(!place.isWithout, "Another line's cover is still to come.")
    }

    @Test func whatIsNoPictureIsNotAskedForTwice() async throws {
        remote.connect(.nothing)
        let place = Covers.Slot()
        covers.show("cover-1", in: place)
        #expect(await soon { !asked.isEmpty })
        remote.answer("artwork", Drawn.sent(Data("no picture".utf8)))
        await remote.written()
        try await lookedFor()
        covers.show("cover-1", in: place)
        try await lookedFor()
        #expect(asked.isEmpty)
        #expect(place.image == nil && place.isWithout)
    }

    @Test func aCoverThatGotNoAnswerIsAskedForWhenItIsShownAgainAndNotByTheClock() async {
        remote.connect(.nothing)
        let place = Covers.Slot()
        covers.show("cover-1", in: place)
        #expect(await soon { asked == ["cover-1"] })
        remote.pass(60_000)
        #expect(asked == ["cover-1"], "A helper that does not answer is not asked over and over.")
        #expect(!place.isWithout, "No answer is not a no.")
        remote.passOver()
        covers.show("cover-1", in: place)
        #expect(await soon { asked == ["cover-1"] })
        await give("cover-1")
        #expect(await soon { place.image != nil })
    }

    @Test func aCoverTheHelperPutsOffComesByItselfAndItsPlaceIsPlainUntilThen() async {
        remote.connect(.nothing)
        let place = Covers.Slot()
        covers.show("cover-1", in: place)
        #expect(await soon { asked == ["cover-1"] })
        remote.refuse("artwork", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 20)
        #expect(!place.isWithout, "It is no word that there is none.")
        remote.pass(19_999)
        #expect(asked.isEmpty)
        remote.pass(1)
        #expect(asked == ["cover-1"])
        await give("cover-1")
        #expect(await soon { place.image != nil })

        // One whose line has gone by then is not asked for.
        let next = Covers.Slot()
        covers.show("cover-2", in: next)
        #expect(await soon { asked == ["cover-2"] })
        remote.refuse("artwork", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 20)
        covers.leave(next)
        remote.pass(60_000)
        #expect(asked.isEmpty)
    }

    @Test func withNoConnectionNothingIsAskedAndOnTheNextItIs() async {
        let place = Covers.Slot()
        covers.show("cover-1", in: place)
        remote.connect(.nothing)
        #expect(await soon { asked == ["cover-1"] })
        remote.lose()
        remote.pass(500)
        remote.greet(.nothing)
        #expect(await soon { asked == ["cover-1"] })
        await give("cover-1")
        #expect(await soon { place.image != nil })
    }

    @Test func theCoverOfALineStandsInUntilTheLargerOneComes() async {
        remote.connect(.nothing)
        let (line, album) = (Covers.Slot(), Covers.Slot())
        covers.show("cover-1", in: line)
        #expect(await soon { !asked.isEmpty })
        await give("cover-1", side: 4)
        #expect(await soon { line.image != nil })
        covers.show("cover-1", size: 900, in: album)
        #expect(album.image?.width == 4)
        #expect(await soon { remote.asked("artwork", ["ref": "cover-1", "size": 900]).count == 1 })
        await give("cover-1", side: 16)
        #expect(await soon { album.image?.width == 16 })
        #expect(line.image?.width == 4)
    }

    @Test func theCoversOfTheLastHelperArePutAway() async {
        remote.connect(.nothing)
        let place = Covers.Slot()
        covers.show("cover-1", in: place)
        #expect(await soon { !asked.isEmpty })
        await give("cover-1")
        #expect(await soon { place.image != nil })
        #expect(helpers == [HandDevice.pairing.mark])
        var another = HandDevice.pairing
        another.certificate = Fingerprint(parsing: String(repeating: "cd", count: 32))!
        #expect(remote.controller.keep(another))
        remote.greet(.nothing)
        let next = Covers.Slot()
        covers.show("cover-1", in: next)
        #expect(next.image == nil, "A name is one helper's.")
        #expect(await soon { asked == ["cover-1"] })
        #expect(helpers == [])
    }

    @Test func aPlaceThatWaitedForACoverOfTheLastHelperAsksTheNextForNone() async throws {
        remote.connect(.nothing)
        let place = Covers.Slot()
        covers.show("cover-1", in: place)
        #expect(await soon { !asked.isEmpty })
        var another = HandDevice.pairing
        another.certificate = Fingerprint(parsing: String(repeating: "cd", count: 32))!
        #expect(remote.controller.keep(another))
        remote.greet(.nothing)
        try await lookedFor()
        #expect(asked.isEmpty)
        #expect(place.image == nil)
    }

    /// A name is the helper's, and becomes part of a file's name only where it is plain.
    @Test func aCoverWhoseNameIsNotPlainIsShownAndNotKept() async {
        remote.connect(.nothing)
        let place = Covers.Slot()
        covers.show("../cover-1", in: place)
        #expect(await soon { asked == ["../cover-1"] })
        await give("../cover-1")
        #expect(await soon { place.image != nil })
        #expect(helpers ?? [] == [])
    }

    @Test func theCoversNotLookedAtForLongestAreDeletedFirst() async throws {
        let folder = kept.appendingPathComponent(HandDevice.pairing.mark)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for number in 0..<Covers.most {
            let file = folder.appendingPathComponent("old-\(number)-200")
            try Data().write(to: file)
            let looked = Date(timeIntervalSinceNow: Double(number - Covers.most) * 60)
            try FileManager.default.setAttributes([.modificationDate: looked], ofItemAtPath: file.path)
        }
        remote.connect(.nothing)
        let place = Covers.Slot()
        covers.show("cover-1", in: place)
        #expect(await soon { !asked.isEmpty })
        await give("cover-1")
        #expect(await soon { place.image != nil })
        let names = Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
        #expect(names.count == Covers.most)
        #expect(names.contains("cover-1-200"))
        #expect(!names.contains("old-0-200"))
        #expect(names.contains("old-1-200"))
    }

    /// A tablet and a television show more lines at once than wait to be asked for.
    @Test func everyCoverOfALargeScreenComes() async {
        remote.connect(.nothing)
        let places = slots(40)
        for (number, place) in places.enumerated() { covers.show("cover-\(number + 1)", in: place) }
        var order: [String] = []
        for _ in 0..<40 {
            guard await soon({ !asked.isEmpty }) else { break }
            order.append(asked[0])
            await give(asked[0])
            remote.pass(1_000)
        }
        #expect(await soon { places.allSatisfy { $0.image != nil } })
        #expect(asked.isEmpty)
        // The lines that came last are where the listener is. Those let go meanwhile come after them.
        #expect(order.prefix(27) == (["cover-1", "cover-2", "cover-3"] + (17...40).reversed().map { "cover-\($0)" }).prefix(27))
    }
}
