// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// What is read out to whoever does not see the screen: the words for it, and what is said by itself.
@Suite struct NewsTests {
    private func state(_ title: String?, artist: String = "", album: String = "") -> RemoteState {
        RemoteState(music: .init(running: true, player: title == nil ? .stopped : .playing), track: title.map { .init(title: $0, artist: artist, album: album) }, format: .none)
    }

    // MARK: Words

    @Test func aTimeIsSaidInHoursMinutesAndSeconds() {
        #expect(FormatWords.timeSaid(0) == "0 seconds")
        #expect(FormatWords.timeSaid(1.9) == "1 second")
        #expect(FormatWords.timeSaid(12.5) == "12 seconds")
        #expect(FormatWords.timeSaid(300) == "5 minutes")
        #expect(FormatWords.timeSaid(328.832) == "5 minutes 28 seconds")
        #expect(FormatWords.timeSaid(3_605) == "1 hour 5 seconds")
        #expect(FormatWords.timeSaid(3_727) == "1 hour 2 minutes 7 seconds")
        #expect(FormatWords.timeSaid(-3) == "0 seconds")
        #expect(FormatWords.timeSaid(.nan) == "0 seconds")
    }

    @Test func aPositionIsSaidWithTheTracksLength() {
        #expect(Says.position(98.4, of: 328.832) == "1 minute 38 seconds of 5 minutes 28 seconds")
        // With no position the screen shows the length, and with no length the time gone.
        #expect(Says.position(nil, of: 328.832) == "5 minutes 28 seconds long")
        #expect(Says.position(98.4, of: nil) == "1 minute 38 seconds")
        #expect(Says.position(98.4, of: 0) == "1 minute 38 seconds")
        #expect(Says.position(nil, of: nil) == "")
    }

    @Test func whatASearchFoundIsCounted() {
        #expect(Says.searchFound(.init("blue", .catalog, .songs), lines: 5) == "5 songs")
        #expect(Says.searchFound(.init("blue", .catalog, .albums), lines: 1) == "1 album")
        #expect(Says.searchFound(.init("blue", .catalog, .artists), lines: 50) == "50 artists")
        // The library is searched for all three at once, and shown in this order. A group with nothing in it is not there.
        #expect(Says.searchFound(.init("blue", .library, .songs), lines: 1_206, artists: 1, albums: 2) == "1 artist, 2 albums, 1,206 songs")
        #expect(Says.searchFound(.init("blue", .library, .songs), lines: 6, albums: 1) == "1 album, 6 songs")
        #expect(Says.searchFound(.init("blue", .library, .songs), lines: 0) == "")
    }

    @Test func aSongsLengthIsSaidAndAnAlbumsTracksAreCounted() {
        let item = reference(["song": "1"])
        #expect(Says.besideSaid(Entry(kind: .song, title: "One", duration: 225, item: item)) == "3 minutes 45 seconds")
        #expect(Says.besideSaid(Entry(kind: .song, title: "One", item: item)) == "")
        #expect(Says.besideSaid(Entry(kind: .album, title: "One", trackCount: 9, item: item)) == "9 tracks")
    }

    // MARK: What plays

    @Test func anotherTrackIsNamedAndTheOneThatWasThereIsNot() {
        var news = News()
        #expect(news.plays(state("First", artist: "Somebody", album: "Somewhere")) == nil, "It was there as the app came on show.")
        #expect(news.plays(state("First", artist: "Somebody", album: "Somewhere")) == nil)
        #expect(news.plays(state("Second", artist: "Somebody", album: "Somewhere")) == "Second, Somebody \u{2014} Somewhere")
        #expect(news.plays(state("", artist: "Somebody")) == "No title, Somebody")
        #expect(news.plays(state("Fourth")) == "Fourth")
    }

    @Test func thatNothingPlaysAnyMoreIsSaidWithItsReason() {
        var news = News()
        _ = news.plays(state("First"))
        #expect(news.plays(state(nil)) == "Nothing is playing.")
        #expect(news.plays(RemoteState(music: .init(running: false, player: .stopped), format: .none)) == "Music is not open on the Mac.")
        #expect(news.plays(state("Second")) == "Second")
    }

    @Test func whatPlaysOnceTheConnectionIsBackIsNoNews() {
        var news = News()
        _ = news.plays(state("First"))
        #expect(news.plays(nil) == nil)
        #expect(news.plays(state("Second")) == nil)
        #expect(news.plays(state("Third")) == "Third")
    }

    @Test func aTrackTheListenerChoseIsNotNamedOnceMore() {
        var news = News()
        _ = news.plays(state("First"))
        #expect(news.plays(state("Chosen", artist: "Somebody"), chosen: "Chosen") == nil)
        #expect(news.plays(state("The one after it"), chosen: "Chosen") == "The one after it")
        // A playlist was chosen, and this is its first track.
        #expect(news.plays(state("Its first"), chosen: "Evening") == "Its first")
    }

    // MARK: The connection

    private func say(_ news: inout News, _ link: Link) -> String? { news.link(link, Says.link(link, helper: "Living Room")) }

    @Test func theFirstConnectionIsNoNews() {
        var news = News()
        #expect(say(&news, .looking(failures: 0, why: nil)) == nil)
        #expect(say(&news, .connected(helperVersion: "0.3.12")) == nil)
        // Out of sight and back.
        #expect(say(&news, .idle) == nil)
        #expect(say(&news, .looking(failures: 0, why: nil)) == nil)
        #expect(say(&news, .connected(helperVersion: "0.3.12")) == nil)
    }

    @Test func aConnectionThatIsLostIsSaidAndThatItIsBack() {
        var news = News()
        _ = say(&news, .connected(helperVersion: "0.3.12"))
        #expect(say(&news, .looking(failures: 0, why: nil)) == "Looking for the helper\u{2026}")
        #expect(say(&news, .looking(failures: 1, why: nil)) == "The helper cannot be reached. Looking for it\u{2026}")
        #expect(say(&news, .connected(helperVersion: "0.3.12")) == "Connected to Living Room.")
        #expect(say(&news, .looking(failures: 0, why: nil)) == "Looking for the helper\u{2026}")
    }

    @Test func aConnectionThatCannotBeMadeIsSaid() {
        var news = News()
        #expect(say(&news, .looking(failures: 0, why: nil)) == nil)
        #expect(say(&news, .looking(failures: 1, why: "No answer.")) == "No answer. Looking for it\u{2026}")
        #expect(say(&news, .looking(failures: 0, why: nil)) == "Looking for the helper\u{2026}", "The listener had it try again.")
        #expect(say(&news, .connected(helperVersion: "0.3.12")) == "Connected to Living Room.")
        #expect(say(&news, .removed)?.hasPrefix("This remote was removed") == true)
        #expect(news.link(.idle, "Not connected.") == nil)
        // The device does not let the app look at the home network. That is another sentence from the first try on.
        #expect(news.link(.looking(failures: 0, why: nil), "Allow it in Settings.") == "Allow it in Settings.")
    }
}
