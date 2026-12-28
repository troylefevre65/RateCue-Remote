// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// What keeps the helper going on a Mac with nobody at it.
@Suite struct HardeningTests {
    static func folder(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-\(name)-\(UUID().uuidString)")
    }

    @Test func theLogIsKeptSmall() throws {
        let folder = Self.folder("log")
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = HelperLog(folder: folder, largest: 2_000)
        for number in 1...200 { log.write("Line \(number) of the helper's log, which says what it did.") }
        let current = try Data(contentsOf: folder.appendingPathComponent("helper.log"))
        let previous = try Data(contentsOf: folder.appendingPathComponent("helper.previous.log"))
        // Neither file passes the limit, and the two hold the newest lines.
        #expect(current.count <= 2_000)
        #expect(previous.count <= 2_000)
        #expect(String(decoding: current, as: UTF8.self).contains("Line 200 "))
        #expect(!String(decoding: current, as: UTF8.self).contains("Line 1 "))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["helper.log", "helper.previous.log"])
        #expect(try FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent("helper.log").path)[.posixPermissions] as? Int == 0o600)
    }

    @Test func aLogLineStaysOneLine() throws {
        let folder = Self.folder("lines")
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = HelperLog(folder: folder)
        log.write("first\nsecond")
        let text = try String(contentsOf: folder.appendingPathComponent("helper.log"), encoding: .utf8)
        #expect(text.split(separator: "\n").count == 1)
        #expect(text.contains("first second"))
    }

    @Test func oneHelperAtATimeAndTheLockDoesNotOutliveItsHolder() throws {
        let folder = Self.folder("lock")
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(!HelperFile.isRunning(in: folder))
        #expect(try HelperFile.takeLock(in: folder))
        // While it is held, a second helper is told so, and a client sees that one is running.
        #expect(HelperFile.isRunning(in: folder))
        #expect(try !HelperFile.takeLock(in: folder))

        // A file left behind by a helper that died says nothing by itself: no lock, no helper.
        let other = Self.folder("stale")
        defer { try? FileManager.default.removeItem(at: other) }
        try HelperFile(port: 47826, token: "t", certificate: "c", processIdentifier: 1).write(to: other.appendingPathComponent("helper.json"))
        #expect(!HelperFile.isRunning(in: other))
    }

    @Test func aListOfHandsetsThatCannotBeReadIsKeptAndNotWrittenOver() throws {
        let folder = Self.folder("handsets")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("handsets.json")
        #expect(HandsetFile.load(from: url).problem == nil)
        #expect(HandsetFile.look(at: url) == HandsetList())

        try Data("{ this is not the list".utf8).write(to: url)
        // To look at it changes nothing, and it is not taken for an empty one.
        #expect(HandsetFile.look(at: url) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["handsets.json"])
        // In a folder that cannot be written it stays where it is, and is not said to be elsewhere.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        let stuck = HandsetFile.load(from: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        #expect(stuck.list == nil)
        #expect(stuck.problem?.contains("could not be moved aside") == true)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["handsets.json"])
        // One that may not be read at all may be whole. It is no empty list either, and it is left where it is.
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        #expect(HandsetFile.look(at: url) == nil)
        let closed = HandsetFile.load(from: url)
        #expect(closed.list == nil)
        #expect(closed.problem?.hasPrefix("The list of remotes cannot be read: ") == true)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["handsets.json"])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)

        let loaded = HandsetFile.load(from: url)
        #expect(loaded.list == HandsetList())
        #expect(loaded.problem?.hasPrefix("The list of remotes is damaged. It was kept as handsets.unreadable-") == true)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(names.count == 1)
        #expect(names[0].hasPrefix("handsets.unreadable-"))
        #expect(try String(contentsOf: folder.appendingPathComponent(names[0]), encoding: .utf8) == "{ this is not the list")
    }

    @Test func aClientThatSendsWithoutEndIsLetGo() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        var refused = false
        for _ in 1...60 {
            do {
                try client.request(["type": "state"], timeout: 5)
            } catch {
                refused = true
                break
            }
        }
        #expect(refused)
        // It was dropped, not served more slowly: another client is answered at once.
        let other = try rig.client()
        defer { other.close() }
        #expect(try other.request(["type": "state"])["state"] != nil)
    }

    @Test func aClientThatConnectsLaterIsToldWhatIsPlayingNowAndNotWhatWasPlayingThen() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let first = try rig.client()
        first.close()
        // Nobody is connected, so the helper is not looking at Music. Music moves on meanwhile.
        rig.musicQueue.sync { rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"])) }
        Thread.sleep(forTimeInterval: HelperRuntime.freshFor + 0.3)

        let later = rig.connection()
        defer { later.close() }
        let state = try #require(try later.hello(token: Rig.token)["state"] as? [String: Any])
        #expect((state["music"] as? [String: Any])?["player"] as? String == "playing")
        #expect((state["track"] as? [String: Any])?["title"] as? String == "So What")
    }

    /// A handset takes a state's stamp for the helper's time as it arrives, and works the position out
    /// from there. While another is connected, the last state told is the one of the last change, which
    /// can be minutes old. Under the stamp of then, the track would be where it was then.
    @Test func aClientThatJoinsAnotherIsToldWhereTheTrackIsNowAndNotWhereItWasAtTheLastChange() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.begin(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"]), at: 60, length: 545) }
        let began = Date()
        let watching = try rig.client()
        defer { watching.close() }
        Thread.sleep(forTimeInterval: 1.2)

        let newcomer = rig.connection()
        defer { newcomer.close() }
        for ask in [{ try newcomer.hello(token: Rig.token) }, { try newcomer.request(["type": "state"]) }] {
            let asked = Date().timeIntervalSince(began)
            let state = try #require(try ask()["state"] as? [String: Any])
            let answered = Date().timeIntervalSince(began)
            let track = try #require(state["track"] as? [String: Any])
            let stamps = ISO8601DateFormatter()
            stamps.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let at = try #require((state["at"] as? String).flatMap(stamps.date))
            let readAt = try #require((track["positionAt"] as? String).flatMap(stamps.date))
            let position = try #require(track["position"] as? Double) + at.timeIntervalSince(readAt)
            #expect(position > 60 + asked - 0.1 && position < 60 + answered + 0.1)
        }
    }

    @Test func aClientIsAnsweredWhileMusicDoesNotAnswer() throws {
        let rig = try Rig(helloWithin: 0.4)
        defer { rig.stop() }
        // A Music that answers nothing, as one just opened has done for a minute: each question
        // about what is playing waits two seconds and goes unanswered.
        rig.musicQueue.sync { rig.music.holdsEachReadFor = 2 }
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }

        let client = rig.connection()
        defer { client.close() }
        let asked = Clocks.continuous()
        let state = try #require(try client.hello(token: Rig.token)["state"] as? [String: Any])
        // It is answered when its own wait is over, not when Music's is, and told how things stand.
        #expect(Clocks.continuous() - asked < 1.5)
        #expect((state["notices"] as? [String])?.contains("musicNotAnswering") == true)
        #expect(state["track"] == nil)
        // Asked again, the helper says the same, and not what it last saw before Music fell silent.
        let again = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect((again["notices"] as? [String])?.contains("musicNotAnswering") == true)

        // Music comes to life, once the question it holds has gone unanswered. The client is then
        // told what is playing without asking again.
        rig.musicQueue.async {
            rig.music.holdsEachReadFor = 0
            rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"]))
        }
        var told: [String: Any]?
        while let event = client.nextEvent(timeout: 12) {
            if event["type"] as? String == "state", (event["track"] as? [String: Any])?["title"] as? String == "So What" {
                told = event
                break
            }
        }
        #expect((told?["music"] as? [String: Any])?["player"] as? String == "playing")
        #expect((told?["notices"] as? [String])?.contains("musicNotAnswering") == false)
        // The helper's log has the three moments: the client told, Music silent, Music back.
        let lines = rig.serverQueue.sync { log }
        #expect(lines.contains { $0.hasPrefix("Music had not answered in 0.4 seconds.") })
        #expect(lines.contains("Music did not answer when asked what is playing."))
        #expect(lines.contains { $0.hasPrefix("Music answers again, ") })
    }

    @Test func aLookThatMusicAnswersWithAnErrorIsFollowedAtTheNextTick() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"])) }
        let client = try rig.client()
        defer { client.close() }
        rig.musicQueue.sync { rig.music.fails = .failed(number: -609, message: "Connection is invalid.") }
        #expect(Self.state(client) { $0["track"] == nil && ($0["notices"] as? [String])?.contains("musicNotAnswering") == true })
        // Three looks more take three seconds. At the pace for a Music that does not play they take
        // fifteen, so a Mac that is busy has six seconds to spare here.
        let looks = rig.music.questionsAsked, began = Clocks.continuous()
        while rig.music.questionsAsked < looks + 3, Clocks.continuous() - began < 9 { Thread.sleep(forTimeInterval: 0.05) }
        #expect(rig.music.questionsAsked >= looks + 3)
        // The first look that Music answers has the track again.
        rig.musicQueue.sync { rig.music.fails = nil }
        #expect(Self.state(client) { ($0["track"] as? [String: Any])?["title"] as? String == "So What" })
    }

    @Test(arguments: [MusicError.notRunning, .notAllowed])
    func aMusicThatIsClosedOrMayNotBeAskedIsLookedAtSeldom(_ why: MusicError) throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"])) }
        let client = try rig.client()
        defer { client.close() }
        rig.musicQueue.sync { rig.music.fails = why }
        #expect(Self.state(client) { $0["track"] == nil && ($0["notices"] as? [String])?.contains("musicNotAnswering") == false })
        // The next look is the fifth tick's. A look at every tick would make three or four by now.
        let looks = rig.music.questionsAsked
        Thread.sleep(forTimeInterval: 3.5)
        #expect(rig.music.questionsAsked <= looks + 1)
    }

    private static let album = FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader"])

    /// What a state says of Music and of its track, as in "playing So What".
    private static func said(_ state: [String: Any]) -> String {
        "\((state["music"] as? [String: Any])?["player"] ?? "?") \((state["track"] as? [String: Any])?["title"] ?? "nothing")"
    }

    /// What the client is told until it is told `last`, for eight seconds at most.
    private static func told(_ client: RemoteClient, until last: String) -> [String] {
        var all: [String] = []
        while all.last != last, let event = client.nextEvent(timeout: 8) { if event["type"] as? String == "state" { all.append(said(event)) } }
        return all
    }

    /// RateCue pauses Music between two tracks for as long as the device takes to change its format. A
    /// look can find it paused at the end of the one or at the start of the other, and nobody has
    /// stopped the music.
    @Test(arguments: [(0, 544.9), (1, 0.0)])
    func aLookThatFallsBetweenTwoTracksIsToldToNobodyAndTheNextOneComesSoon(_ track: Int, _ position: Double) throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 0, at: 540, length: 545) }
        let client = try rig.client()
        defer { client.close() }
        let looks = rig.music.questionsAsked
        rig.musicQueue.sync { rig.music.begin(Self.album, track: track, at: position, length: 545, state: .paused) }
        while rig.music.questionsAsked == looks { Thread.sleep(forTimeInterval: 0.01) }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0.2, length: 589) }
        let began = Clocks.continuous()
        let told = Self.told(client, until: "playing Freddie Freeloader")
        #expect(told.last == "playing Freddie Freeloader")
        #expect(!told.contains { $0.hasPrefix("paused") })
        #expect(Clocks.continuous() - began < 2)
    }

    @Test func aMusicThatStaysPausedOnTheNextTrackIsSaidToBe() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 0, at: 540, length: 545) }
        let client = try rig.client()
        defer { client.close() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0, length: 589, state: .paused) }
        let looks = rig.music.questionsAsked, began = Clocks.continuous()
        #expect(Self.told(client, until: "paused Freddie Freeloader").last == "paused Freddie Freeloader")
        #expect(Clocks.continuous() - began >= BetweenTracks.lasts - 0.1)
        // Three looks a second apart would do for that. Meanwhile there is one every 0.4 seconds as
        // well, so that a track that does play is not told a second late.
        #expect(rig.music.questionsAsked >= looks + 5)
    }

    @Test func aRemotesPauseIsSaidAtOnceThoughItFallsBetweenTwoTracks() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 0, at: 540, length: 545) }
        let client = try rig.client()
        defer { client.close() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0, length: 589) }
        #expect(try client.request(["type": "transport", "action": "pause"])["ok"] as? Bool == true)
        let began = Clocks.continuous()
        #expect(Self.told(client, until: "paused Freddie Freeloader").last == "paused Freddie Freeloader")
        #expect(Clocks.continuous() - began < BetweenTracks.lasts - 0.4)
    }

    /// The last look before this hello found the track before playing, so the newcomer has that.
    @Test func aHelloThatFallsBetweenTwoTracksIsAnsweredWithWhatPlayedAMomentBefore() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 0, at: 540, length: 545) }
        try rig.client().close()
        Thread.sleep(forTimeInterval: HelperRuntime.freshFor + 0.2)
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0, length: 589, state: .paused) }
        let newcomer = rig.connection()
        defer { newcomer.close() }
        let state = try #require(try newcomer.hello(token: Rig.token)["state"] as? [String: Any])
        #expect(Self.said(state) == "playing So What")
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0.2, length: 589) }
        #expect(Self.told(newcomer, until: "playing Freddie Freeloader") == ["playing Freddie Freeloader"])
    }

    /// Whatever Music says in passing, and a track taken up again at the Mac, is not five seconds late.
    @Test func aMusicThatHasJustPlayedIsLookedAtEverySecondForAWhile() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 0, at: 60, length: 545) }
        let client = try rig.client()
        defer { client.close() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 0, at: 61, length: 545, state: .paused) }
        #expect(Self.told(client, until: "paused So What").last == "paused So What")
        // Three looks more take three seconds. At the pace for a Music that does not play they take
        // fifteen, so a Mac that is busy has six seconds to spare here.
        let looks = rig.music.questionsAsked, began = Clocks.continuous()
        while rig.music.questionsAsked < looks + 3, Clocks.continuous() - began < 9 { Thread.sleep(forTimeInterval: 0.05) }
        #expect(rig.music.questionsAsked >= looks + 3)
    }

    @Test func oneThatHasNotPlayedForAWhileIsLookedAtSeldom() throws {
        let rig = try Rig(looksOnFor: 0.5)
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 0, at: 60, length: 545) }
        let client = try rig.client()
        defer { client.close() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 0, at: 61, length: 545, state: .paused) }
        #expect(Self.told(client, until: "paused So What").last == "paused So What")
        // The next look is the fifth tick's. A look at every tick would make three or four by now.
        let looks = rig.music.questionsAsked
        Thread.sleep(forTimeInterval: 3.5)
        #expect(rig.music.questionsAsked <= looks + 1)
    }

    /// True once the client is told of such a state.
    private static func state(_ client: RemoteClient, _ isIt: ([String: Any]) -> Bool) -> Bool {
        while let event = client.nextEvent(timeout: 12) { if event["type"] as? String == "state", isIt(event) { return true } }
        return false
    }

    @Test func clientsThatSayHelloTogetherShareOneLookAtMusic() throws {
        let rig = try Rig(helloWithin: 0.4)
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.holdsEachReadFor = 1.5 }
        let first = rig.connection()
        defer { first.close() }
        let second = rig.connection()
        defer { second.close() }
        _ = try first.hello(token: Rig.token)
        _ = try second.hello(token: Rig.token)
        // Both were answered while the one question to Music was still waiting. A second question
        // would only have queued behind it and kept the Music queue for as long again.
        #expect(rig.music.questionsAsked == 1)
    }

    @Test func whatALookForANewClientFindsIsToldToTheOthers() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let watching = try rig.client()
        defer { watching.close() }
        // Past the time a state stays fresh, so that Music is looked at again for the next hello.
        Thread.sleep(forTimeInterval: HelperRuntime.freshFor + 0.3)
        rig.musicQueue.sync { rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"])) }
        let newcomer = rig.connection()
        defer { newcomer.close() }
        let state = try #require(try newcomer.hello(token: Rig.token)["state"] as? [String: Any])
        #expect((state["track"] as? [String: Any])?["title"] as? String == "So What")
        // The look that answered the newcomer found Music playing. The client already watching is
        // told too, and at once: left to the next look, it would hear only when something else
        // changed. The stand-in's position stands still, which a later look takes for a change, so
        // only an event within the second counts here.
        var told = false
        while let event = watching.nextEvent(timeout: 1) {
            if event["type"] as? String == "state", (event["track"] as? [String: Any])?["title"] as? String == "So What" {
                told = true
                break
            }
        }
        #expect(told)
    }

    @Test func aMusicThatDoesNotAnswerIsSentNothingButTheQuestionAboutWhatIsPlaying() throws {
        let rig = try Rig(helloWithin: 0.3)
        defer { rig.stop() }
        // A Music that plays and answers nothing, as on Dec 22, 2026, when it was silent for 67
        // seconds and then acted within one second on everything sent to it meanwhile.
        rig.musicQueue.sync {
            rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader"]))
            rig.music.holdsEachReadFor = 0.8
        }
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        let client = rig.connection()
        defer { client.close() }
        _ = try client.hello(token: Rig.token)

        // The first tap comes while the question the hello put still waits on Music. It waits its
        // turn, and by then the question has gone unanswered: the tap is not sent.
        #expect(code { try client.request(["type": "transport", "action": "next"]) } == "musicTimeout")
        // From here the helper knows, and says so at once. A turn in the queue would take as long
        // as the question that is waiting on Music now.
        let asked = Clocks.continuous()
        #expect(code { try client.request(["type": "transport", "action": "pause"]) } == "musicTimeout")
        #expect(code { try client.request(["type": "musicVolume", "percent": 100]) } == "musicTimeout")
        #expect(code { try client.request(["type": "playlists"]) } == "musicTimeout")
        #expect(code { try client.request(["type": "artwork", "ref": "track-1000"]) } == "musicTimeout")
        #expect(Clocks.continuous() - asked < 0.5)
        // A choice is told the same, as the event that ends it.
        var events: [[String: Any]] = []
        let keep: ([String: Any]) -> Void = { if $0["type"] as? String == "play" { events.append($0) } }
        try client.request(["type": "play", "item": ["source": "playlist", "playlistId": "00000000000000AB"]], onEvent: keep)
        while !events.contains(where: { $0["stage"] as? String == "failed" }) {
            guard let event = client.nextEvent(timeout: 10) else { break }
            keep(event)
        }
        #expect(events.last?["reason"] as? String == "musicTimeout")
        // Music was sent none of it.
        #expect(rig.sent == [])

        // Music answers again. The client is told, and the next tap goes through.
        rig.musicQueue.async { rig.music.holdsEachReadFor = 0 }
        var back = false
        while let event = client.nextEvent(timeout: 12) {
            if event["type"] as? String == "state", (event["notices"] as? [String])?.contains("musicNotAnswering") == false {
                back = true
                break
            }
        }
        #expect(back)
        try client.request(["type": "transport", "action": "next"])
        #expect(rig.sent == ["next"])
        // The log names what was not sent, and which question Music left.
        let lines = rig.serverQueue.sync { log }
        #expect(lines.contains("Music is not answering. Not sent: next track."))
        #expect(lines.contains("Music is not answering. Not sent: pause."))
        #expect(lines.contains("Music is not answering. Not sent: a choice."))
        // The time in the line is as the clock had it: at background priority a wait of 0.8 seconds
        // has taken 1.0. So the words around it are what is compared.
        #expect(lines.contains { $0.hasPrefix("Music gave no answer in ") && $0.hasSuffix(" seconds: what is playing.") })
    }

    @Test func theLibraryIsListedFromMemoryWhileMusicDoesNotAnswer() throws {
        // Kept for no time at all: every list would have Music asked, were Music answering.
        let rig = try Rig(libraryKeptFor: 0)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let artists = try #require(try client.request(["type": "library", "list": "artists"])["library"] as? [String: Any])
        #expect(artists["total"] as? Int == 2)
        #expect(rig.sent == ["library"])

        // Music stops answering. The helper finds out at its next look, which a request brings on.
        rig.musicQueue.sync {
            rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader"]))
            rig.music.holdsEachReadFor = 0.8
        }
        let until = Clocks.continuous() + 15
        var silent = false
        while !silent, Clocks.continuous() < until {
            silent = code { try client.request(["type": "playlists"]) } == "musicTimeout"
            if !silent { Thread.sleep(forTimeInterval: 0.2) }
        }
        #expect(silent)
        let before = rig.sent

        // The lists are answered as they last were, at once, and Music is asked nothing for them.
        let asked = Clocks.continuous()
        let again = try #require(try client.request(["type": "library", "list": "artists"])["library"] as? [String: Any])
        let albums = try #require(try client.request(["type": "library", "list": "albums", "fresh": true])["library"] as? [String: Any])
        #expect(Clocks.continuous() - asked < 0.5)
        #expect(again["revision"] as? String == artists["revision"] as? String)
        #expect(albums["total"] as? Int == 2)
        #expect(rig.sent == before)
        // A playlist that was never read is not in memory, and the client is told why there is none.
        #expect(code { try client.request(["type": "playlist", "playlist": ["source": "playlist", "playlistId": "00000000000000AB"]]) } == "musicTimeout")
        #expect(rig.sent == before)
    }

    @Test func aCommandThatHasWaitedTooLongForItsTurnIsNotSent() throws {
        let rig = try Rig(commandWithin: 0.3)
        defer { rig.stop() }
        // A Music that answers, and takes its time over the list of playlists.
        rig.musicQueue.sync { rig.music.playlistsHoldFor = 1.5 }
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        let listing = try rig.client()
        defer { listing.close() }
        let tapping = try rig.client()
        defer { tapping.close() }

        // On a thread of its own: the pool's threads may all be held by other tests.
        let listed = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            _ = try? listing.request(["type": "playlists"])
            listed.signal()
        }
        Thread.sleep(forTimeInterval: 0.5)
        // The tap's turn comes when the list has been given, well past the time a tap may wait.
        // Whoever tapped has seen nothing happen, and has tapped again or put the remote down.
        #expect(code { try tapping.request(["type": "transport", "action": "next"]) } == "musicTimeout")
        listed.wait()
        #expect(rig.sent == ["playlists"])

        // With nothing before it, the same tap is sent.
        rig.musicQueue.sync { rig.music.playlistsHoldFor = 0 }
        try tapping.request(["type": "transport", "action": "next"])
        #expect(rig.sent == ["playlists", "next"])
        let lines = rig.serverQueue.sync { log }
        #expect(lines.contains { $0.hasPrefix("Music was busy for ") && $0.hasSuffix(" seconds. Not sent: next track.") })
    }

    @Test func aTapDoesNotWaitBehindTheLooksThatTheTapsBeforeItAskedFor() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let clients = try (0..<5).map { _ in try rig.client() }
        defer { clients.forEach { $0.close() } }
        Thread.sleep(forTimeInterval: 0.3)
        // A Music that takes 0.4 seconds over each question about what is playing, and answers it.
        rig.musicQueue.sync { rig.music.eachReadTakes = 0.4 }
        let before = rig.music.questionsAsked

        // Five taps at once, each from a thread of its own. Every request asks for Music to be
        // looked at afterwards, now and twice more shortly.
        let began = Clocks.continuous()
        let answered = DispatchGroup()
        let lock = NSLock()
        var slowest = 0.0
        for client in clients {
            answered.enter()
            Thread.detachNewThread {
                _ = try? client.request(["type": "musicVolume", "percent": 100])
                lock.lock()
                slowest = max(slowest, Clocks.continuous() - began)
                lock.unlock()
                answered.leave()
            }
        }
        answered.wait()
        // One look serves the taps that are waiting. Until Dec 22, 2026 each tap was followed by a
        // look of its own before the next tap had its turn, and the fifth waited for four of them.
        #expect(slowest < 1.0)
        #expect(rig.sent == Array(repeating: "volume 100", count: 5))
        // And the looks asked for do not add up: fifteen were, and at most one waits at a time.
        Thread.sleep(forTimeInterval: 4)
        #expect(rig.music.questionsAsked - before <= 9)
    }

    @Test func theClockForPairingCountsOn() {
        let first = Clocks.continuous()
        Thread.sleep(forTimeInterval: 0.05)
        #expect(Clocks.continuous() - first >= 0.04)
    }
}
