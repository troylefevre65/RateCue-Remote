// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// The songs and albums here are made up. What Apple's service does with such ones was seen on Dec 26, 2026.
@Suite struct OriginalsTests {
    /// Songs in Apple's own words: number, title, artist's number and name, album, and the mark.
    static func song(
        _ number: Int, _ title: String, by artist: (Int, String) = (1, "The Loud Ones"), on album: String = "Loud", no trackNumber: Int = 1,
        _ edition: Edition? = nil, duration: Double? = 200, albumArtist: String? = nil, streamable: Bool = true
    ) -> CatalogTrack {
        CatalogTrack(
            trackID: number, albumID: number * 10, title: title, artist: artist.1, album: album, trackNumber: trackNumber, duration: duration,
            streamable: streamable, artistID: artist.0, albumArtist: albumArtist, edition: edition
        )
    }

    static func album(_ number: Int, _ title: String, by artist: (Int, String) = (1, "The Loud Ones"), tracks: Int = 10, _ edition: Edition? = nil) -> CatalogAlbumSummary {
        CatalogAlbumSummary(albumID: number, title: title, artist: artist.1, trackCount: tracks, artistID: artist.0, edition: edition)
    }

    static let quiet = (2, "Quiet Band"), other = (3, "Some Others")

    private func numbers(_ lines: [some CatalogLine]) -> [Int] { lines.map(\.number) }

    // MARK: Whose lists are asked for

    private func whose(_ text: String, _ found: [CatalogTrack]) -> [Int] {
        Originals.artists(whoseListsHave: found, named: Originals.named(in: text, of: Originals.artists(of: found)))
    }

    @Test func theArtistWhoWasNamedIsAskedForAlone() {
        let found = [Self.song(1, "Shout", by: Self.other), Self.song(2, "Shout", .clean), Self.song(3, "Hush", by: Self.quiet)]
        #expect(whose("loud ones shout", found) == [1])
        #expect(whose("shout by the loud ones", found) == [1])
        // With a clean edition by somebody else as well, that artist's list is wanted too.
        #expect(whose("loud ones shout", found + [Self.song(4, "Shout", by: Self.quiet, .clean)]) == [1, 2])
    }

    @Test func whereNobodyWasNamedTheCleanEditionsComeFirstAndThenTheFirstFound() {
        let found = [Self.song(1, "Shout", by: Self.other), Self.song(2, "Shout", by: Self.quiet), Self.song(3, "Shout", .clean), Self.song(4, "Shout", by: (4, "D"))]
        #expect(whose("shout", found) == [1, 3, 2])
        #expect(whose("shout", [CatalogTrack]()) == [])
        // Nobody's list is asked for by a name that is many people, or by a song with no number of an artist.
        let nobody = [Self.song(5, "Shout", by: (9, "Various Artists")), CatalogTrack(trackID: 6, albumID: 60, title: "Shout", artist: "X", album: "Y", trackNumber: 1)]
        #expect(whose("shout", nobody) == [])
    }

    @Test func anArtistWhoHasNothingInTheAnswerCanBeNamedAllTheSame() {
        let found = [Self.song(1, "Shout (Made Famous by The Loud Ones)", by: Self.other), Self.song(2, "Shout", by: Self.quiet)]
        let known = [CatalogArtistSummary(artistID: 1, name: "The Loud Ones"), CatalogArtistSummary(artistID: 7, name: "Loud")]
        #expect(Originals.named(in: "loud ones shout", of: known + known).map(\.artistID) == [1, 7])
        #expect(Originals.named(in: "shout", of: known).isEmpty)
        #expect(Originals.named(in: "various artists shout", of: [CatalogArtistSummary(artistID: 9, name: "Various Artists")]).isEmpty)
        #expect(Originals.artists(whoseListsHave: found, named: [known[0]]) == [1])
        // Nobody else is asked about where the text is the title of a song that was found.
        #expect(Originals.mayNameAnother("loud ones shout", than: found))
        #expect(!Originals.mayNameAnother("Shout ", than: found))
        #expect(Originals.mayNameAnother("shout", than: [CatalogTrack]()))
        // The artist's originals go first, though the answer has nothing of the artist's.
        let lists = [1: [Self.song(22, "Shout", .explicit), Self.song(23, "Yell", .explicit)]]
        #expect(numbers(Originals.placed(in: found, from: lists, for: "loud ones shout", limit: 50)) == [22, 1, 2])
        #expect(numbers(Originals.placed(in: found, from: lists, for: "shout", limit: 50)) == [1, 2, 22])
    }

    @Test func anArtistCalledAsASongIsMeantWhereTheFirstLineIsByThem() {
        let shout = [CatalogArtistSummary(artistID: 4, name: "Shout")], theirs = Self.song(1, "Rain", by: (4, "Shout")), song = Self.song(2, "Shout", by: Self.quiet)
        #expect(Originals.areMeant(shout, by: "shout", in: [theirs, song]))
        #expect(!Originals.areMeant(shout, by: "shout", in: [song, theirs]))
        #expect(Originals.areMeant(shout, by: "shout rain", in: [song, theirs]))
        #expect(!Originals.areMeant([], by: "shout rain", in: [song, theirs]))
    }

    @Test func coversNameTheArtistOfTheOriginal() {
        #expect(Originals.credit(in: "Shout (Made Famous by The Loud Ones) [Karaoke Version]") == "The Loud Ones")
        #expect(Originals.credit(in: "Shout [Originally Performed By The Loud Ones] (Instrumental)") == "The Loud Ones")
        #expect(Originals.credit(in: "Shout (Karaoke Version In the Style of The Loud Ones)") == "The Loud Ones")
        #expect(Originals.credit(in: "Shout (The Loud Ones Cover)") == "The Loud Ones")
        #expect(Originals.credit(in: "Shout (Tribute to The Loud Ones") == "The Loud Ones")
        // Nothing is read out of a title that says no such thing.
        for title in ["Shout", "Shout (Live)", "Under Cover", "Take Cover (Remix)", "Shout (Cover)", "Shout (Covered in Rain)", "Shout (Made Famous by )", "Made Famous by the Rain", ""] {
            #expect(Originals.credit(in: title) == nil, "\(title)")
        }
        // The one whom most of them name counts, and of two alike the first.
        func credited(_ titles: String...) -> String? { Originals.credited(in: titles.enumerated().map { Self.song($0.offset, $0.element, by: Self.other) }) }
        #expect(credited("Shout (Quiet Band Cover)", "Shout (The Loud Ones Cover)", "Shout", "Shout (in the style of the loud ones)") == "The Loud Ones")
        #expect(credited("Shout (Quiet Band Cover)", "Shout (The Loud Ones Cover)") == "Quiet Band")
        #expect(credited("Shout", "Shout (Live)") == nil)
        #expect(Originals.isNamed("The Loud Ones", "loud ones"))
        #expect(!Originals.isNamed("The Loud Ones", "loud"))
    }

    @Test func theOriginalByWhomTheCoversCreditGoesFirst() {
        let found = [Self.song(1, "Shout (Made Famous by The Loud Ones)", by: Self.other), Self.song(2, "Shout", by: Self.quiet)]
        let lists = [1: [Self.song(22, "Shout", .explicit), Self.song(23, "Yell", .explicit)]]
        #expect(numbers(Originals.placed(in: found, from: lists, for: "shout", credited: 1, limit: 50)) == [22, 1, 2])
        #expect(numbers(Originals.placed(in: found, from: lists, for: "shout", limit: 50)) == [1, 2, 22])
    }

    // MARK: Where they are put

    @Test func anOriginalStandsWhereItsCleanEditionWasAndThatGoesToTheEnd() {
        let found = [Self.song(1, "Shout", by: Self.other), Self.song(2, "Shout", .clean), Self.song(3, "Shout It", by: Self.quiet)]
        let lists = [1: [Self.song(20, "Another", .explicit), Self.song(22, "Shout", .explicit)]]
        #expect(numbers(Originals.placed(in: found, from: lists, for: "shout", limit: 50)) == [1, 22, 3, 2])
        // An answer as long as may be keeps a fifth of its lines for them. The last found makes room.
        #expect(numbers(Originals.placed(in: found, from: lists, for: "shout", limit: 3)) == [1, 22, 2])
        #expect(numbers(Originals.placed(in: found, from: lists, for: "shout", limit: 1)) == [2])
        #expect(numbers(Originals.placed(in: found, from: lists, for: "shout", limit: 0)) == [])
    }

    @Test func withTheArtistNamedTheOriginalIsFirstWhateverTheServiceRankedBeforeIt() {
        let found = [Self.song(1, "Shout (Loud Ones Cover)", by: Self.other), Self.song(5, "Murmur", on: "Low"), Self.song(2, "Shout", .clean)]
        let lists = [1: [Self.song(5, "Murmur", on: "Low"), Self.song(22, "Shout", .explicit), Self.song(23, "Yell", .explicit)]]
        #expect(numbers(Originals.placed(in: found, from: lists, for: "Loud Ones shout", limit: 50)) == [22, 1, 5, 2])
    }

    @Test func anOriginalWithNoCleanEditionIsPutInWhenItHasEveryWordTyped() {
        // Named: ahead of everybody else's.
        let found = [Self.song(1, "Shout", by: Self.other), Self.song(2, "Shout (Live)", on: "Live")]
        let lists = [1: [Self.song(22, "Shout", .explicit), Self.song(23, "Yell", .explicit), Self.song(24, "Shouting", .explicit)]]
        #expect(numbers(Originals.placed(in: found, from: lists, for: "the loud ones shout", limit: 50)) == [22, 24, 1, 2])
        // Not named: by the artist's others.
        #expect(numbers(Originals.placed(in: found, from: lists, for: "shout", limit: 50)) == [1, 22, 24, 2])
    }

    @Test func anOriginalFoundByItsAlbumIsPlacedLikeOneOfItsArtistsList() {
        let clean = Self.song(2, "Shout", .clean), more = [Self.song(21, "Yell", .explicit), Self.song(22, "Shout", .explicit)]
        let found = [Self.song(1, "Shout", by: Self.other), Self.song(3, "Shout (Live)", on: "Live"), clean]
        // Named: ahead of everybody else's, and after what its artist's list has.
        #expect(numbers(Originals.placed(in: found, from: [1: []], and: more, for: "loud ones shout", limit: 50)) == [22, 1, 3, 2])
        let listed = [1: [Self.song(24, "Shout Again", .explicit)]]
        #expect(numbers(Originals.placed(in: found, from: listed, and: more, for: "loud ones shout", limit: 50)) == [24, 22, 1, 3, 2])
        // Not named: in its clean edition's place.
        #expect(numbers(Originals.placed(in: found, from: [1: []], and: more, for: "shout", limit: 50)) == [1, 3, 22, 2])
    }

    @Test func aNameAloneGivesTheArtistsSongsByTheArtistsOwnList() {
        let mine = Self.song(4, "Whisper", on: "Low")
        let found = [Self.song(3, "Murmur", on: "Low"), mine, Self.song(2, "Shout", .clean)]
        let lists = [1: [
            Self.song(30, "Together (feat. The Loud Ones)", by: Self.other, .explicit), Self.song(22, "Shout", .explicit), Self.song(3, "Murmur", on: "Low"),
            Self.song(23, "Yell", .explicit), mine
        ]]
        // The song by others that the artist takes part in is left out, and the clean one goes last.
        #expect(numbers(Originals.placed(in: found, from: lists, for: "loud ones", limit: 50)) == [22, 3, 23, 4, 2])
        // It is not when a word of its title was typed too.
        #expect(numbers(Originals.placed(in: found, from: lists, for: "loud ones together", limit: 50)).first == 30)
    }

    @Test func whatMayNotBePlayedAndWhatIsNoOriginalIsNotPutIn() {
        let found = [Self.song(2, "Shout", .clean)]
        let lists = [1: [Self.song(22, "Shout", .explicit, streamable: false), Self.song(23, "Shout"), Self.song(24, "Shout", .clean)]]
        #expect(numbers(Originals.placed(in: found, from: lists, for: "shout", limit: 50)) == [2])
    }

    @Test func aCompilationsCopyIsLeftOutWhereTheArtistsOwnIsThere() {
        let copy = Self.song(40, "Shout", on: "Summer Hits", .explicit, albumArtist: "Various Artists")
        let found = [Self.song(1, "Shout (Live)", on: "Live")]
        #expect(numbers(Originals.placed(in: found, from: [1: [copy, Self.song(22, "Shout", .explicit)]], for: "loud ones shout", limit: 50)) == [22, 1])
        #expect(numbers(Originals.placed(in: found, from: [1: [copy]], for: "loud ones shout", limit: 50)) == [40, 1])
    }

    @Test func nothingIsChangedWhereTheListsHaveNoOriginal() {
        let found = [Self.song(1, "Shout"), Self.song(2, "Shout", by: Self.other), Self.song(3, "Shout", by: Self.quiet, .clean)]
        #expect(Originals.placed(in: found, from: [1: [Self.song(1, "Shout"), Self.song(7, "Hush")]], for: "shout", limit: 50) == found)
        #expect(Originals.placed(in: found, from: [:], for: "shout", limit: 50) == found)
    }

    // MARK: Which is whose original

    @Test func theOriginalIsTheOneOnTheSameAlbumAndOfTheSameLength() {
        let clean = Self.song(2, "Shout", .clean, duration: 200)
        let live = Self.song(20, "Shout", on: "Live", .explicit, duration: 280), single = Self.song(21, "Shout", on: "Shout - Single", .explicit, duration: 203)
        let same = Self.song(22, "Shout", .explicit, duration: 204), reprise = Self.song(23, "Shout", .explicit, duration: 90)
        func first(_ list: [CatalogTrack]) -> Int? { numbers(Originals.placed(in: [clean], from: [1: list], for: "nothing of it", limit: 50)).first }
        #expect(first([live, single, reprise, same]) == 22)
        // On another album it is the same song when it is about as long, and a concert's is not.
        #expect(first([live, single]) == 21)
        #expect(first([live]) == 2)
        // By somebody else it is another song.
        #expect(first([Self.song(24, "Shout", by: Self.other, .explicit)]) == 2)
    }

    @Test func aTitleWrittenWithStarsIsTheSameTitle() {
        #expect(Originals.isTheTitle("D**n Shout", of: "Damn Shout"))
        #expect(Originals.isTheTitle("D**n, It\u{2019}s a S***t!", of: "damn, it's a shout!"))
        #expect(Originals.isTheTitle("****", of: "Shout"))
        #expect(!Originals.isTheTitle("D**n Shout", of: "Damn Shouting"))
        #expect(!Originals.isTheTitle("D**n Shout", of: "Dawn of the Shout"))
        #expect(!Originals.isTheTitle("Damn Shout", of: "D**n Shout"))
        #expect(!Originals.isTheTitle("Darn Shout", of: "Damn Shout"))
        // Stars in plenty are held against a title as quickly as any.
        #expect(!Originals.isTheTitle(String(repeating: "*", count: 40) + " Down", of: "Abcdefghijklmnopqrstuvwxyz Up"))
        #expect(!Originals.isTheTitle("S*t", of: "St"))
        let clean = Self.song(2, "D**n Shout", .clean), original = Self.song(22, "Damn Shout", .explicit)
        #expect(numbers(Originals.placed(in: [clean], from: [1: [original]], for: "damn shout", limit: 50)) == [22, 2])
    }

    // MARK: A song far down in its artist's list

    @Test func aCleanEditionNearTheTopWithNothingLikeItInTheListsIsLookedForByItsAlbum() {
        let clean = Self.song(2, "Deep Cut", on: "Loud", .clean)
        let list = [1: [Self.song(22, "Shout", .explicit)]]
        #expect(numbers(Originals.lackingTheirs(in: [clean], from: list, for: "deep cut")) == [2])
        // Not one that was not looked for, one whose original is there, or one far down.
        #expect(Originals.lackingTheirs(in: [clean], from: list, for: "shallow").isEmpty)
        #expect(Originals.lackingTheirs(in: [clean], from: [1: [Self.song(23, "Deep Cut", .explicit)]], for: "deep cut").isEmpty)
        let many = (100..<110).map { Self.song($0, "Deep Cut", by: Self.other) }
        #expect(Originals.lackingTheirs(in: many + [clean], from: list, for: "deep cut").isEmpty)
        // Its album's original is the explicit one of the same name by the same artist.
        let albums = [Self.album(5, "Loud", .clean), Self.album(6, "Loud", .explicit), Self.album(7, "Loud", by: Self.other, .explicit), Self.album(8, "Louder", .explicit)]
        #expect(Originals.albums(ofTheOriginalsOf: [clean, clean], among: albums) == [6])
        // What is found that way goes where the clean edition was.
        let more = [Self.song(33, "Deep Cut", .explicit), Self.song(34, "Its Neighbour", .explicit)]
        #expect(numbers(Originals.placed(in: [Self.song(9, "Deep Cut", by: Self.other), clean], from: list, and: more, for: "deep cut", limit: 50)) == [9, 33, 2])
    }

    @Test func moreOfANamedArtistIsAskedForWhereNothingHasWhatWasTyped() {
        let found = [Self.song(1, "Murmur", on: "Low"), Self.song(2, "Deep Cut", by: Self.other)]
        let list = [1: [Self.song(22, "Shout", .explicit)]]
        #expect(Originals.wantsMore(for: "loud ones deep cut", than: found, and: list))
        #expect(!Originals.wantsMore(for: "loud ones murmur", than: found, and: list))
        #expect(!Originals.wantsMore(for: "loud ones shout", than: found, and: list))
    }

    // MARK: Albums

    @Test func albumsArePutInAsSongsAre() {
        let found = [Self.album(1, "Loud", .clean), Self.album(2, "Louder", .clean), Self.album(3, "Loud", by: Self.other)]
        let lists = [1: [Self.album(12, "Louder", .explicit), Self.album(13, "Loud", tracks: 25, .explicit), Self.album(11, "Loud", tracks: 11, .explicit), Self.album(14, "Quietly", .explicit)]]
        // The one with nearly as many tracks stands for the clean one. The artist's name has what was
        // typed too, so the others are put in by them, in the order of the artist's list.
        #expect(numbers(Originals.placed(in: found, from: lists, for: "loud", limit: 50)) == [13, 11, 12, 14, 3, 1, 2])
        // The artist was named: what has every word goes first, and the others stay where the service had them.
        let louder = [Self.album(2, "Quietly", .clean), Self.album(1, "Loud", .clean), Self.album(3, "Loud", by: Self.other)]
        #expect(numbers(Originals.placed(in: louder, from: lists, for: "loud ones louder", limit: 50)) == [12, 14, 11, 3, 2, 1])
    }

    // MARK: What was typed

    @Test func aWordTypedIsHeldWhenItBeginsAWordOfTheNames() {
        func held(_ text: String, _ names: String...) -> Bool { TypedText(text).isHeld(by: names) }
        #expect(held("where its kept", "Where It\u{2019}s Kept", "Somebody"))
        #expect(held("Where it\u{2019}s ke", "Where It's Kept"))
        #expect(held("dont acdc", "Don't", "AC/DC"))
        #expect(held("senorita", "Señorita"))
        #expect(held("one feat. two", "One", "Two"))
        #expect(held("one by two", "One", "Two"))
        #expect(held("by", "Stand By Me"))
        #expect(!held("ept", "Where It's Kept"))
        #expect(!held("one three", "One", "Two"))
        #expect(!held("", "One"))
    }

    @Test func anArtistIsNamedWhenTheWholeNameWasTyped() {
        func named(_ text: String, _ artist: String) -> Bool { TypedText(text).names(artist) }
        #expect(named("the loud ones shout", "The Loud Ones"))
        #expect(named("shout loud ones", "The Loud Ones"))
        #expect(named("ac dc thunder", "AC/DC"))
        #expect(named("acdc", "AC/DC"))
        #expect(named("n.w.a express", "N.W.A"))
        #expect(named("one and two", "One & Two"))
        #expect(named("and and", "And And"))
        #expect(!named("loud shout", "The Loud Ones"))
        #expect(!named("thunder", "Under"))
        #expect(!named("anything", "!!!"))
        #expect(!named("", "The Loud Ones"))
        #expect(TypedText("The Loud Ones").isJustTheName(of: "Loud Ones"))
        #expect(!TypedText("the loud ones shout").isJustTheName(of: "The Loud Ones"))
        #expect(!TypedText("").isJustTheName(of: ""))
    }
}
