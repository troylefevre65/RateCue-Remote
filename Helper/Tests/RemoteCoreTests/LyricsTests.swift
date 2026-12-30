// SPDX-License-Identifier: GPL-3.0-only
import Foundation
@testable import RemoteCore
import Testing

/// The words of a track as a remote is given them, whatever a service made of them. All of them here are made up.
@Suite struct LyricsTests {
    private func line(_ at: Double?, _ text: String) -> Lyrics.Line { .init(at: at, text: text) }
    private func tidied(_ lines: [Lyrics.Line]) -> [Lyrics.Line] { Lyrics(from: "lrclib", lines: lines).tidied.lines }

    @Test func linesComeInTheOrderOfTheirTimes() {
        #expect(tidied([line(17, "second"), line(12.4, "first"), line(17, "with the second"), line(3, "")])
            == [line(3, ""), line(12.4, "first"), line(17, "second"), line(17, "with the second")])
    }

    @Test func everyLineHasATimeOrNoneHas() {
        // One line with words and no time: where the others stand would then say nothing of it.
        #expect(tidied([line(1, "one"), line(nil, "two"), line(3, "three")]) == [line(nil, "one"), line(nil, "two"), line(nil, "three")])
        // An empty one without a time is what stands between two lines, and says nothing among times.
        #expect(tidied([line(1, "one"), line(nil, ""), line(3, "three")]) == [line(1, "one"), line(3, "three")])
    }

    @Test(arguments: [-1, .nan, .infinity]) func aTimeWithNoSenseIsNone(_ time: Double) {
        #expect(tidied([line(time, "one"), line(3, "three")]) == [line(nil, "one"), line(nil, "three")])
        #expect(tidied([line(time, ""), line(3, "three")]) == [line(3, "three")])
    }

    @Test func severalEmptyLinesAreOne() {
        // With times the first says since when nobody sings, and one at either end says something too.
        #expect(tidied([line(0, ""), line(4, ""), line(9, "one"), line(12, ""), line(13, "")]) == [line(0, ""), line(9, "one"), line(12, "")])
        // Without times it is room between two verses, and there is none before the first or after the last.
        #expect(tidied([line(nil, ""), line(nil, "one"), line(nil, ""), line(nil, " "), line(nil, "two"), line(nil, "")])
            == [line(nil, "one"), line(nil, ""), line(nil, "two")])
    }

    @Test func aLineIsOneLineOfText() {
        #expect(tidied([line(nil, "  one\r\nline\tof\u{0}text\n")]) == [line(nil, "one line of text")])
        #expect(tidied([line(nil, "one\u{2028}line")]) == [line(nil, "one line")])
        #expect(tidied([line(nil, "caf\u{E9} \u{1F3B7} \u{65E5}\u{672C}")]) == [line(nil, "caf\u{E9} \u{1F3B7} \u{65E5}\u{672C}")])
        #expect(Lyrics(from: "lrclib", credit: " made\nup ", lines: []).tidied.credit == "made up")
        #expect(Lyrics(from: "lrclib", credit: "\n", lines: []).tidied.credit == nil)
    }

    @Test func linesWithNothingInThemAreNoWords() {
        #expect(tidied([line(0, ""), line(8, " "), line(12, "\n")]).isEmpty)
        #expect(tidied([]).isEmpty)
    }

    @Test func aTrackInWhichNothingIsSungHasNoLines() {
        let tidy = Lyrics(from: "lrclib", lines: [line(0, "a note about it")], isInstrumental: true).tidied
        #expect(tidy.lines.isEmpty)
        #expect(tidy.isInstrumental)
    }

    @Test func aRemoteIsGivenNoMoreThanItCanTake() {
        #expect(tidied((0..<3_000).map { line(Double($0), "one") }).count == Lyrics.mostLines)
        #expect(tidied([line(1, String(repeating: "a", count: 5_000))]) == [line(1, String(repeating: "a", count: Lyrics.longestLine))])
        let long = tidied((0..<900).map { line(Double($0), String(repeating: "a", count: 100)) })
        #expect(long.count == Lyrics.mostCharacters / 100)
        #expect(long.last?.at == 399, "What is left out is what comes last.")
    }

    @Test func theReplyHasWhatTheProtocolSays() throws {
        let words = Lyrics(from: "lrclib", credit: "Made up", lines: [line(12.404, "one"), line(17, "")])
        #expect(NSDictionary(dictionary: words.json).isEqual(to: [
            "from": "lrclib", "credit": "Made up", "lines": [["at": 12.4, "text": "one"], ["at": 17, "text": ""]] as [[String: Any]]
        ]))
        #expect(NSDictionary(dictionary: Lyrics(from: "lrclib", lines: [line(nil, "one")]).json).isEqual(to: ["from": "lrclib", "lines": [["text": "one"]]]))
        #expect(NSDictionary(dictionary: Lyrics(from: "lrclib", lines: [], isInstrumental: true).json).isEqual(to: [
            "from": "lrclib", "lines": [[String: Any]](), "instrumental": true
        ]))
    }

    @Test func whatIsKeptOfATrackIsKeptUnderAllThatTheServiceWasTold() {
        let track = SungTrack(title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 324.5)
        let others = [
            SungTrack(title: "Take Six", artist: track.artist, album: track.album, duration: track.duration),
            SungTrack(title: track.title, artist: "Somebody", album: track.album, duration: track.duration),
            SungTrack(title: track.title, artist: track.artist, album: "Live", duration: track.duration),
            SungTrack(title: track.title, artist: track.artist, album: track.album, duration: 402),
            SungTrack(title: track.title, artist: track.artist, album: track.album, duration: nil),
            SungTrack(title: "Take ", artist: "Five" + track.artist, album: track.album, duration: track.duration)
        ]
        #expect(Set((others + [track]).map(\.key)).count == others.count + 1)
    }
}
