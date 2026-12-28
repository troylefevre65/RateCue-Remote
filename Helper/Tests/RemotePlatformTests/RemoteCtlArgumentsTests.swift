// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore
@testable import RemotePlatform
import RemoteTestSupport

/// `remotectl` as somebody at a terminal runs it: the command the package builds, in a home folder of its own, asking a helper that has a
/// stand-in for Music. What is mistyped, a word too many, and an option that a command does not have end with a refusal, and Music is told
/// nothing. QA's review found on Dec 28, 2026 that such words were passed over: `choose` with a track that is no number played the album.
@Suite struct RemoteCtlArgumentsTests {
    /// A helper with a track playing, and a home in which it stands as the one that runs.
    private static func standing() throws -> (rig: Rig, music: FakeMusic, home: AtTheMacCommandTests.Home) {
        let music = FakeMusic()
        music.begin(FakeMusic.Album(title: "Time Out", tracks: ["Take Five", "Three to Get Ready"], artist: "The Dave Brubeck Quartet"), at: 30, length: 324)
        let rig = try Rig(music: music)
        let home = AtTheMacCommandTests.Home()
        try home.stand(rig)
        return (rig, music, home)
    }

    /// Runs `remotectl` to its end in that home: how it ended, what it printed, and what it said beside that, which is where a refusal goes.
    private static func ran(_ words: [String], in home: AtTheMacCommandTests.Home) throws -> (status: Int32, printed: String, said: String) {
        let program = try #require(AtTheMacCommandTests.built("remotectl"), "the package has not built remotectl")
        let process = Process()
        process.executableURL = program
        process.arguments = words
        process.environment = ["CFFIXED_USER_HOME": home.folder.path]
        // Whatever it writes by a name alone lands in the home that goes with the test, and not in the package's folder.
        process.currentDirectoryURL = home.folder
        let printed = Pipe(), said = Pipe()
        process.standardOutput = printed
        process.standardError = said
        try process.run()
        let out = String(decoding: printed.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let beside = String(decoding: said.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, out, beside)
    }

    @Test func whatIsMistypedOrOneTooManyAsksNothingOfMusic() throws {
        let (rig, music, home) = try Self.standing()
        defer { rig.stop() }
        let before = rig.musicQueue.sync { music.commands }
        let refused: [[String]] = [
            // A track that is no number, where the whole album played.
            ["choose", "193085545", "12x"], ["choose", "193085545", "193085790", "more"], ["choose", "193085545", "--shufle"],
            ["pause", "now"], ["play", "please"], ["next", "2"], ["back", "--twice"], ["seek", "10", "20"], ["volume", "100", "now"],
            ["shuffle", "on", "off"], ["repeat", "one", "all"], ["favorite", "on", "please"], ["add-to-playlist", "00000000000000AB", "too"],
            ["choose-library", "D1713CFD2CF13A31", "x"], ["choose-playlist", "00000000000000AB", "--shuffle", "--shuffle"],
            ["choose-playlist", "00000000000000AB", "D1713CFD2CF13A31", "2", "3"], ["choose-next", "193085545", "193085790", "x"],
            ["choose-next-library", "D1713CFD2CF13A31", "x"], ["choose-next-playlist", "00000000000000AB", "D1713CFD2CF13A31", "2", "x"],
            ["choose-station", "ra.978194965", "x"], ["open-music", "now"], ["lyrics", "all"], ["raw", #"{"type":"transport","action":"pause"}"#, "x"],
            // What only reads is held to its words as well.
            ["state", "--word"], ["search", "blue", "--limit", "ten"], ["search", "blue", "--songs"], ["playlist", "00000000000000AB", "--offset", "x"],
            ["playlists", "all"], ["up-next", "now"], ["home", "--fresh"], ["updates", "now"], ["album", "193085545", "x"], ["watch", "soon"],
            ["artwork", "--size", "big", "picture.jpg"], ["helpers", "all"], ["unpair", "now"], ["pair", "123456789012", "--port", "x"]
        ]
        for words in refused {
            let ran = try Self.ran(words, in: home)
            #expect(ran.status == 1, "\(words)")
            #expect(ran.printed.isEmpty, "\(words) printed \(ran.printed)")
            // It says which word it did not take, and not that no helper answered or that something was missing.
            #expect(ran.said.contains("is one too many") || ran.said.contains("has no option") || ran.said.contains("is not one"), "\(words) said \(ran.said)")
        }
        #expect(rig.musicQueue.sync { music.commands } == before, "Music was told nothing.")
        #expect(!FileManager.default.fileExists(atPath: home.folder.appendingPathComponent("picture.jpg").path))
    }

    @Test func askedForHelpAnywhereItSaysWhatThereIsAndDoesNothing() throws {
        let (rig, music, home) = try Self.standing()
        defer { rig.stop() }
        let before = rig.musicQueue.sync { music.commands }
        for words in [["--help"], ["-h"], ["help"], ["pause", "--help"], ["choose", "193085545", "-h"], ["--json", "next", "--help"]] {
            let ran = try Self.ran(words, in: home)
            #expect(ran.status == 0, "\(words)")
            #expect(ran.printed.contains("choose <album id> [<track id>]"), "\(words)")
        }
        #expect(rig.musicQueue.sync { music.commands } == before)
    }

    /// `trial run` is the command that plays the most, with the Music of the Mac it is run on. So this names a plan that is not there:
    /// should the words not be refused, the command ends at the missing file, and plays nothing either way.
    @Test func aTrialReadsItsWordsBeforeItPlaysAnything() throws {
        let home = AtTheMacCommandTests.Home()
        try FileManager.default.createDirectory(at: home.folder, withIntermediateDirectories: true)
        for words in [
            ["trial", "run", "no-such-plan.json", "--dry-run"], ["trial", "run", "no-such-plan.json", "record.json", "more"],
            ["trial", "run", "no-such-plan.json", "record.json", "--settle", "soon"], ["trial", "run", "no-such-plan.json", "record.json", "--listen", "x"],
            ["trial", "run", "no-such-plan.json", "record.json", "--listen", "-3"], ["trial", "prepare", "no-such-queries.json", "--plan"]
        ] {
            let ran = try Self.ran(words, in: home)
            #expect(ran.status == 1, "\(words)")
            #expect(ran.said.contains("has no option") || ran.said.contains("is one too many") || ran.said.contains("is not one"), "\(words) said \(ran.said)")
            #expect(ran.printed.isEmpty, "\(words) printed \(ran.printed)")
        }
        let left = (try? FileManager.default.contentsOfDirectory(atPath: home.folder.path)) ?? []
        #expect(!left.contains("--dry-run") && !left.contains("record.json") && !left.contains("--plan"), "\(left)")
    }

    /// With --json a program reads what is printed line by line. Until Dec 28, 2026 the reply was spread over many lines, and the events of a
    /// choice were printed between them in words.
    @Test func forAProgramEveryLineThatIsPrintedIsOneObject() throws {
        let (rig, _, home) = try Self.standing()
        defer { rig.stop() }
        func objects(_ words: [String]) throws -> [[String: Any]] {
            let ran = try Self.ran(words, in: home)
            #expect(ran.status == 0, "\(words) said \(ran.said)")
            let lines = ran.printed.split(separator: "\n")
            let read = lines.compactMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }
            #expect(read.count == lines.count, "\(words) printed a line that is no object: \(ran.printed)")
            return read
        }
        let state = try objects(["--json", "state"])
        #expect(state.count == 1 && state.first?["state"] != nil)
        // A choice: the helper's reply, and then each stage of it as an event, the last of them that it plays.
        let chosen = try objects(["--json", "choose", "193085545", "3"])
        #expect(chosen.first?["ok"] as? Bool == true)
        let stages = chosen.filter { $0["type"] as? String == "play" }.compactMap { $0["stage"] as? String }
        #expect(stages.last == "playing" && stages.count >= 2, "\(stages)")
        // A picture that is written is said as an object too.
        let file = home.folder.appendingPathComponent("playing.jpg").path
        let saved = try objects(["--json", "artwork", file])
        #expect(saved.last?["type"] as? String == "saved" && saved.last?["file"] as? String == file && (saved.last?["bytes"] as? Int ?? 0) > 0)
        // What is watched for a second begins with the helper's reply, and all that follows are objects as well.
        let watched = try objects(["--json", "watch", "1"])
        #expect(watched.first?["state"] != nil)
        // In words it is as it was.
        #expect(try Self.ran(["choose", "193085545", "3"], in: home).printed.contains("play: playing"))
    }

    /// A Music that is open and that macOS does not let the helper control was said to be open and to answer.
    @Test func aMusicThatTheHelperMayNotControlIsNotSaidToBeReady() throws {
        let music = FakeMusic()
        music.fails = .notRunning
        let rig = try Rig(music: music, door: Door(musicComesAfter: nil))
        defer { rig.stop() }
        let home = AtTheMacCommandTests.Home()
        try home.stand(rig)
        // macOS opens Music, and then does not let the helper control it.
        rig.musicQueue.asyncAfter(deadline: .now() + 0.4) { music.fails = .notAllowed }
        let ran = try Self.ran(["open-music"], in: home)
        #expect(ran.status == 1)
        #expect(ran.said.contains("macOS has not let the helper control it"), "\(ran.said)")
        #expect(!ran.printed.contains("Music is open and answers"), "\(ran.printed)")
    }

    @Test func whatIsTypedRightIsDoneAsBefore() throws {
        let (rig, music, home) = try Self.standing()
        defer { rig.stop() }
        #expect(try home.remotectl(["state"]).status == 0)
        #expect(try home.remotectl(["search", "take", "five", "--limit", "3"]).status == 0)
        let before = rig.musicQueue.sync { music.commands.count }
        #expect(try home.remotectl(["pause"]).status == 0)
        #expect(try home.remotectl(["seek", "12.5"]).status == 0)
        #expect(try home.remotectl(["repeat", "all"]).status == 0)
        #expect(rig.musicQueue.sync { music.commands.count } >= before + 3)
        // An album with one of its tracks, both as numbers: the track is what Music is told to open, and not the album.
        #expect(try home.remotectl(["choose", "193085545", "3"]).status == 0)
        #expect(rig.musicQueue.sync { music.commands }.contains { $0.contains("i=3") })
    }
}
