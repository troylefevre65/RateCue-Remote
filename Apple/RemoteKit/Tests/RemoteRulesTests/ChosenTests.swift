// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct ChosenTests {
    private let item = reference([:])

    private func song(_ title: String, album: String? = "Kind of Blue", artist: String = "Miles Davis", cover: String? = "cover-7") -> Entry {
        Entry(kind: .song, title: title, artist: artist, album: album, artwork: cover, item: item)
    }

    @Test func aSongThatWasChosenIsFoundByTheWordsOfTheTrackThatPlays() {
        let chosen = ChosenCovers()
        #expect(chosen.chose([song("So What")]))

        #expect(chosen.of("So What", by: "Miles Davis", on: "Kind of Blue") == "cover-7")
        // Capitals and spaces do not tell one track from another. Other words do.
        #expect(chosen.of(" so  what ", by: "MILES DAVIS", on: "Kind Of Blue\u{A0}") == "cover-7")
        #expect(chosen.of("So What (Live)", by: "Miles Davis", on: "Kind of Blue") == nil)
        #expect(chosen.of("So What", by: "Miles Davis", on: "Kind of Blue (Legacy Edition)") == nil)
        #expect(chosen.of("So What", by: "Bill Evans", on: "Kind of Blue") == nil)
        #expect(chosen.of("So What", by: "Miles Davis", on: "") == nil)
        // Nor does an accent that came as a character of its own.
        chosen.chose([song("Caf\u{E9}", cover: "cover-9")])
        #expect(chosen.of("Cafe\u{301}", by: "Miles Davis", on: "Kind of Blue") == "cover-9")
        #expect(chosen.of("Cafe", by: "Miles Davis", on: "Kind of Blue") == nil)

        // The same song chosen from another line has that line's cover.
        chosen.chose([song("So What", cover: "cover-8")])
        #expect(chosen.of("So What", by: "Miles Davis", on: "Kind of Blue") == "cover-8")

        chosen.forget()
        #expect(chosen.of("So What", by: "Miles Davis", on: "Kind of Blue") == nil)
    }

    @Test func aLineWithNoCoverOrNoAlbumAndALineThatIsNoSongAreNotKept() {
        let chosen = ChosenCovers()
        let lines = [
            song("From the library", cover: nil),
            song("No cover's name", cover: ""),
            song("A name that is not one", cover: "cover\t7"),
            song("No album", album: nil),
            song("An album with no name", album: " "),
            song(" "),
            Entry(kind: .album, title: "Kind of Blue", artist: "Miles Davis", album: "Kind of Blue", artwork: "cover-7", item: item),
            Entry(kind: .playlist, title: "A playlist", album: "Kind of Blue", artwork: "cover-7", item: item)
        ]
        #expect(!chosen.chose(lines))
        #expect(chosen.written() == "")
        for line in lines { #expect(chosen.of(line.title, by: line.artist, on: line.album ?? "") == nil, "\(line.title)") }

        // An album played from its top has each of its tracks kept, with the album's cover.
        #expect(chosen.chose(lines + [song("So What"), song("Blue in Green")]))
        #expect(["So What", "Blue in Green"].map { chosen.of($0, by: "Miles Davis", on: "Kind of Blue") } == ["cover-7", "cover-7"])
    }

    @Test func theSongChosenLongestAgoGivesWayAndOneThatPlayedIsNotThatOne() {
        let chosen = ChosenCovers(most: 3)
        chosen.chose([song("One"), song("Two"), song("Three")])
        // The first plays, which makes the second the one longest unused.
        #expect(chosen.of("One", by: "Miles Davis", on: "Kind of Blue") == "cover-7")
        chosen.chose([song("Four")])

        #expect(chosen.of("Two", by: "Miles Davis", on: "Kind of Blue") == nil)
        #expect(["One", "Three", "Four"].map { chosen.of($0, by: "Miles Davis", on: "Kind of Blue") } == ["cover-7", "cover-7", "cover-7"])
    }

    @Test func whatIsKeptIsWrittenAsTextAndTakenBackFromIt() {
        let chosen = ChosenCovers()
        chosen.chose([song("So What"), song("Take Five", album: "Time Out", artist: "The Dave Brubeck Quartet", cover: "cover-193085545")])
        let text = chosen.written()
        #expect(text == "cover-7\tso what\tmiles davis\tkind of blue\ncover-193085545\ttake five\tthe dave brubeck quartet\ttime out\n")

        let back = ChosenCovers()
        // What is not a line of it is passed over: a file is the device's, and may be cut short or be another's.
        back.read("not a line\n\tno cover\tartist\talbum\ncover-1\t\tartist\talbum\ncover-2\ttitle\tartist\t\n" + text + "cover-3\tcut sh")
        #expect(back.written() == text)
        #expect(back.of("So What", by: "Miles Davis", on: "Kind of Blue") == "cover-7")
        #expect(back.of("Take Five", by: "The Dave Brubeck Quartet", on: "Time Out") == "cover-193085545")

        // A song with no artist is kept and taken back like any other.
        let bare = ChosenCovers()
        bare.chose([song("Untitled", artist: "")])
        let again = ChosenCovers()
        again.read(bare.written())
        #expect(again.of("Untitled", by: "", on: "Kind of Blue") == "cover-7")

        // And no more is taken back than is kept.
        let few = ChosenCovers(most: 1)
        few.read(text)
        #expect(few.of("So What", by: "Miles Davis", on: "Kind of Blue") == nil)
        #expect(few.of("Take Five", by: "The Dave Brubeck Quartet", on: "Time Out") == "cover-193085545")
    }
}
