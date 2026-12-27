// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemoteTestSupport
import Testing

@Suite struct LibraryNumbersTests {
    private static let tracks: [MusicsLibrary.Track] = [
        (101, "Say It Plain", "The Tin Lanterns", "Plain Spoken", 11), (102, "Murmur", "Some Others", "Elsewhere", 21),
        (103, "A Recording", "Somebody", "At Home", nil)
    ]

    private func numbers(_ tracks: [MusicsLibrary.Track] = Self.tracks, database: Int64 = 61) throws -> LibraryNumbers {
        try #require(LibraryNumbers(database: database, items: MusicsLibrary.items(tracks)))
    }

    private func line(_ title: String, _ artist: String, _ album: String, _ origin: UpNext.Origin?) -> UpNext.Line {
        UpNext.Line(title: title, artist: artist, album: album, origin: origin)
    }

    @Test func aTracksAlbumIsKnownByMusicsNumberForTheTrack() throws {
        let numbers = try numbers()
        #expect((numbers.tracks, numbers.numbered) == (3, 2))
        // Music can have a track's artist and album in other words in its queue than in the library.
        #expect(numbers.albumID(of: line("Say It Plain", "", "", .library(database: 61, item: 101))) == 11)
        #expect(numbers.albumID(of: line("SAY IT PLAIN", "", "", .library(database: 61, item: 101))) == 11)
        #expect(numbers.albumID(of: line("Murmur", "Some Others", "Elsewhere", .library(database: 61, item: 102))) == 21)
        // One that did not come from Apple is there and has no number.
        let own = line("A Recording", "Somebody", "At Home", .library(database: 61, item: 103))
        #expect(numbers.albumID(of: own) == nil)
        #expect(numbers.has(own))
        #expect(numbers.lists(own))
    }

    @Test func aTrackWithNoNumberOfTheLibrarysIsKnownByItsWords() throws {
        let numbers = try numbers()
        #expect(numbers.albumID(of: line("Say it plain", "THE TIN LANTERNS", "Plain Spoken", .catalog)) == 11)
        #expect(numbers.has(line("Say It Plain", "The Tin Lanterns", "Plain Spoken", .catalog)))
        #expect(numbers.has(line("A Recording", "Somebody", "At Home", .catalog)))
        // The same title on another album, or by another, is another track.
        for other in [line("Say It Plain", "The Tin Lanterns", "Elsewhere", .catalog), line("Say It Plain", "Some Others", "Plain Spoken", .catalog)] {
            #expect(numbers.albumID(of: other) == nil)
            #expect(!numbers.has(other))
            // It is of no database, so it is not one that Music has to be asked about.
            #expect(numbers.lists(other))
        }
    }

    /// Nothing says that Music counts its tracks the same way when it is opened again.
    @Test func aNumberHoldsOnlyWithTheTitleItWasListedWith() throws {
        let numbers = try numbers()
        let another = line("Murmur", "Some Others", "Under", .library(database: 61, item: 101))
        #expect(numbers.albumID(of: another) == nil)
        #expect(!numbers.lists(another))
        // It is a track of the library all the same.
        #expect(numbers.has(another))
        // Where its words are listed, those are what it goes by.
        let moved = line("Murmur", "Some Others", "Elsewhere", .library(database: 61, item: 101))
        #expect(numbers.albumID(of: moved) == 21)
        #expect(numbers.lists(moved))
    }

    @Test func aTrackThatIsNotListedIsOneToAskMusicAbout() throws {
        let numbers = try numbers()
        #expect(!numbers.lists(line("New Here", "Somebody", "Since", .library(database: 61, item: 104))))
        #expect(!numbers.lists(line("Say It Plain", "The Tin Lanterns", "", .library(database: 62, item: 101))))
        #expect(numbers.albumID(of: line("Say It Plain", "The Tin Lanterns", "", .library(database: 62, item: 101))) == nil)
        #expect(numbers.lists(line("New Here", "Somebody", "Since", nil)))
    }

    /// The store counts its albums up, and has got past two thousand million.
    @Test func anAlbumsNumberOfFourBytesHasNoSign() throws {
        let numbers = try numbers([(7, "Lamp Light", "The Tin Lanterns", "Wicks", 3_000_000_013)])
        #expect(numbers.albumID(of: line("Lamp Light", "", "", .library(database: 61, item: 7))) == 3_000_000_013)
        // In eight bytes it is what it is.
        let long = DMAP.item("adbs", DMAP.item("mlcl", DMAP.item("mlit", DMAP.item("miid", Int32(7)) + DMAP.item("minm", "Lamp Light") + DMAP.item("aePI", Int64(6_000_000_013)))))
        #expect(LibraryNumbers(database: 61, items: long)?.albumID(of: line("Lamp Light", "", "", .library(database: 61, item: 7))) == 6_000_000_013)
    }

    /// The same track can stand in a library twice, once from Apple and once from a disc.
    @Test func ofTwoTracksOfTheSameWordsTheOneWithANumberHasIt() throws {
        for tracks in [[(1, "Murmur", "Some Others", "Elsewhere", nil), (2, "Murmur", "Some Others", "Elsewhere", 21)],
                       [(2, "Murmur", "Some Others", "Elsewhere", 21), (1, "Murmur", "Some Others", "Elsewhere", nil)]] as [[MusicsLibrary.Track]] {
            #expect(try numbers(tracks).albumID(of: line("Murmur", "Some Others", "Elsewhere", .catalog)) == 21)
        }
    }

    @Test func theLibraryIsTheDatabaseOfItsKind() {
        #expect(LibraryNumbers.database(in: MusicsLibrary.databases()) == 61)
        #expect(LibraryNumbers.database(in: MusicsLibrary.databases([(17, 2), (61, 1), (90, 101)])) == 61)
        #expect(LibraryNumbers.database(in: MusicsLibrary.databases([(17, 2)])) == 17)
        #expect(LibraryNumbers.database(in: MusicsLibrary.databases([])) == nil)
        #expect(LibraryNumbers.database(in: MusicsLibrary.items(Self.tracks)) == nil)
        #expect(LibraryNumbers.database(in: Data("Not Found".utf8)) == nil)
    }

    @Test func anAnswerThatIsNoListOfTracksIsNone() throws {
        #expect(LibraryNumbers(database: 61, items: Data("Not Found".utf8)) == nil)
        #expect(LibraryNumbers(database: 61, items: MusicsLibrary.databases()) == nil)
        #expect(LibraryNumbers(database: 61, items: Data()) == nil)
        // A library with nothing in it is one.
        let empty = try numbers([])
        #expect((empty.tracks, empty.numbered) == (0, 0))
        #expect(!empty.has(line("Murmur", "Some Others", "Elsewhere", .catalog)))
    }
}
