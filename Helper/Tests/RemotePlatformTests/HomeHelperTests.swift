// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// Apple Music, answered from fixed values and counting what it is asked. No test asks Apple.
final class FakeHome: HomeProviding, @unchecked Sendable {
    static let picked = [
        HomeRecommendation(title: "Picked for You", picks: [
            HomePick(kind: .album, id: "268443092", title: "Kind of Blue", artist: "Miles Davis", trackCount: 5),
            HomePick(kind: .playlist, id: "pl.0123456789abcdef", title: "Late Night Standards", artist: "The Stand-in's Editors"),
            HomePick(kind: .station, id: "ra.978194965", title: "Brubeck and Others")
        ]),
        HomeRecommendation(title: "More Like Kind of Blue", reason: "Because you played Kind of Blue", picks: [
            HomePick(kind: .album, id: "193085545", title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 3)
        ])
    ]

    private let lock = NSLock()
    private var standing: HomeLeave
    private var gives: Result<[HomeRecommendation], HomeFailure> = .success(FakeHome.picked)
    private var asked = 0
    private var questions = 0
    /// Why Apple does not know the helper, or nil when it does.
    private var unknown: HomeFailure?
    private var checks = 0
    /// What the person at the Mac answers when macOS asks, and how long they take over it.
    private var answers = HomeLeave.allowed
    private var answerTakes = 0.3

    init(leave: HomeLeave = .allowed) {
        standing = leave
    }

    private func locked<Value>(_ work: () -> Value) -> Value {
        lock.lock()
        defer { lock.unlock() }
        return work()
    }

    /// How many times Apple was asked for the recommendations.
    var timesAppleWasAsked: Int { locked { asked } }
    /// How many times macOS was set to ask the person at the Mac.
    var timesThePersonWasAsked: Int { locked { questions } }
    /// How many times Apple was asked afresh whether it knows the helper.
    var timesAppleWasAskedAboutTheHelper: Int { locked { checks } }

    func set(unknown: HomeFailure?) { locked { self.unknown = unknown } }

    func knownToApple() throws {
        let why = locked { () -> HomeFailure? in
            checks += 1
            return unknown
        }
        if let why { throw why }
    }

    func set(leave: HomeLeave) { locked { standing = leave } }
    func set(gives: Result<[HomeRecommendation], HomeFailure>) { locked { self.gives = gives } }
    func set(answers: HomeLeave, after seconds: Double) {
        locked {
            self.answers = answers
            answerTakes = seconds
        }
    }

    func leave() -> HomeLeave { locked { standing } }

    func askLeave() -> HomeLeave {
        let takes = locked { () -> Double in
            questions += 1
            return answerTakes
        }
        Thread.sleep(forTimeInterval: takes)
        return locked {
            standing = answers
            return standing
        }
    }

    func recommendations() throws -> [HomeRecommendation] {
        try locked { () -> Result<[HomeRecommendation], HomeFailure> in
            asked += 1
            return gives
        }.get()
    }
}

@Suite struct HomeHelperTests {
    /// The refusal a request got: its code and its words.
    private func refusal(_ body: () throws -> Void) -> (code: String, message: String)? {
        do {
            try body()
            return nil
        } catch let RemoteClient.Failure.refused(code, message, _) {
            return (code, message)
        } catch {
            return ("\(error)", "")
        }
    }

    private func sections(_ reply: [String: Any]) throws -> [[String: Any]] {
        try #require((reply["home"] as? [String: Any])?["sections"] as? [[String: Any]])
    }

    /// Has what the helper writes to its log kept, and gives a way to read it.
    private func log(_ rig: Rig) -> () -> [String] {
        var lines: [String] = []
        rig.serverQueue.sync { rig.server.log = { lines.append($0) } }
        return { rig.serverQueue.sync { lines } }
    }

    @Test func homeIsGivenInApplesOrderAndAppleIsAskedOnceForEveryHandset() throws {
        let home = FakeHome()
        let rig = try Rig(home: home)
        defer { rig.stop() }
        let written = log(rig)
        let client = try rig.client()
        defer { client.close() }

        let given = try sections(try client.request(["type": "home"]))
        #expect(given.map { $0["title"] as? String } == ["Picked for You", "More Like Kind of Blue"])
        #expect(given[0]["reason"] == nil)
        #expect(given[1]["reason"] as? String == "Because you played Kind of Blue")
        // The helper plays albums of the catalog and stations, and those are the lines it gives
        // unless set otherwise.
        let first = try #require(given[0]["items"] as? [[String: Any]])
        #expect(first.map { $0["title"] as? String } == ["Kind of Blue", "Brubeck and Others"])
        #expect(ItemReference(json: first[1]["item"]) == .station(id: "ra.978194965"))
        #expect(first[0]["kind"] as? String == "album")
        #expect(first[0]["artist"] as? String == "Miles Davis")
        #expect(first[0]["trackCount"] as? Int == 5)
        #expect(ItemReference(json: first[0]["item"]) == .catalog(albumID: 268443092, trackID: nil))

        // A second handset, and the first asking again, are answered from what Apple gave.
        let other = try rig.client()
        defer { other.close() }
        #expect(try sections(try other.request(["type": "home"])).count == 2)
        #expect(try sections(try client.request(["type": "home"])).count == 2)
        #expect(home.timesAppleWasAsked == 1)

        // Music was asked nothing for it, and nothing was sent to it.
        #expect(rig.sent.isEmpty)
        // The log has counts, once, and none of what Apple Music picked.
        let lines = written().filter { $0.contains("Home") }
        #expect(lines == ["Apple Music gave Home: 2 sections, 3 lines, 3 of them to choose."])
        #expect(!written().joined().contains("Kind of Blue"))
    }

    @Test func anAlbumOfHomeIsListedAndPlayedByTheReferenceItCameWith() throws {
        let rig = try Rig(home: FakeHome())
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let given = try sections(try client.request(["type": "home"]))
        let line = try #require((given[1]["items"] as? [[String: Any]])?.first)
        #expect(line["title"] as? String == "Time Out")
        // Handed back unchanged, it lists the album's tracks as a found album's are.
        let album = try #require(try client.request(["type": "album", "album": line["item"] as Any])["album"] as? [String: Any])
        #expect(album["title"] as? String == "Time Out")
        #expect((album["tracks"] as? [[String: Any]])?.count == 3)
    }

    @Test func aHelperSetToNameWhatItDoesNotPlayGivesThoseLinesWithNoReference() throws {
        let rig = try Rig(home: FakeHome(), homeGivesOnlyWhatPlays: false)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let first = try #require(try sections(try client.request(["type": "home"]))[0]["items"] as? [[String: Any]])
        #expect(first.map { $0["kind"] as? String } == ["album", "playlist", "station"])
        #expect(first.map { $0["item"] != nil } == [true, false, true])
    }

    /// Asks how Home stands, from this Mac, until `done` says the answer will do or five seconds are over.
    private func standing(_ client: RemoteClient, until done: ([String: Any]) -> Bool) throws -> [String: Any] {
        var now = try client.request(["type": "homeLeave"])
        let deadline = Date().addingTimeInterval(5)
        while !done(now), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
            now = try client.request(["type": "homeLeave"])
        }
        return now
    }

    @Test func nothingIsAskedOfAppleUntilHomeIsTurnedOnAtTheMac() throws {
        // macOS says the helper may use Apple Music, as it said on Dec 23, 2026 to a helper that
        // nobody had been asked about. The helper's own switch is off.
        let home = FakeHome(leave: .allowed)
        let rig = try Rig(home: home, homeOn: false)
        defer { rig.stop() }
        let written = log(rig)
        let client = try rig.client()
        defer { client.close() }

        let first = try #require(refusal { try client.request(["type": "home"]) })
        #expect(first.code == "homeNotAllowed")
        #expect(first.message.contains("off at the Mac"))
        #expect(home.timesAppleWasAsked == 0)

        // At the Mac: how it stands, with nothing changed and nobody asked.
        let off = try client.request(["type": "homeLeave"])
        #expect(off["on"] as? Bool == false)
        #expect(off["leave"] as? String == "allowed")
        #expect(off["asking"] as? Bool == false)
        #expect(!rig.homeSwitch.isOn)

        // Turned on there, it is kept, and Home is given from then on.
        let on = try client.request(["type": "homeLeave", "allow": true])
        #expect(on["on"] as? Bool == true)
        #expect(on["asking"] as? Bool == false)
        #expect(rig.homeSwitch.isOn)
        #expect(try sections(try client.request(["type": "home"])).count == 2)
        #expect(home.timesAppleWasAsked == 1)
        // macOS had its answer already, and was not set to ask.
        #expect(home.timesThePersonWasAsked == 0)

        // Turned off, nothing more is asked of Apple, and what it gave is let go.
        #expect(try client.request(["type": "homeLeave", "allow": false])["on"] as? Bool == false)
        #expect(!rig.homeSwitch.isOn)
        #expect(refusal { try client.request(["type": "home"]) }?.code == "homeNotAllowed")
        #expect(home.timesAppleWasAsked == 1)
        try client.request(["type": "homeLeave", "allow": true])
        #expect(try sections(try client.request(["type": "home"])).count == 2)
        #expect(home.timesAppleWasAsked == 2)

        let lines = written().filter { $0.contains("Home") }
        #expect(lines.first == "No Home was given: it is not turned on at the Mac.")
        #expect(lines.filter { $0 == "Apple Music's Home was turned on at the Mac." }.count == 2)
        #expect(lines.filter { $0 == "Apple Music's Home was turned off at the Mac." }.count == 1)
    }

    @Test func turnedOnWhereMacOSHasNotBeenAskedMacOSAsksAndAppleWaitsForTheAnswer() throws {
        let home = FakeHome(leave: .notAsked)
        let rig = try Rig(home: home, homeOn: false)
        defer { rig.stop() }
        let written = log(rig)
        let client = try rig.client()
        defer { client.close() }

        // The answer comes back at once, and says that macOS is asking.
        let asking = try client.request(["type": "homeLeave", "allow": true])
        #expect(asking["on"] as? Bool == true)
        #expect(asking["leave"] as? String == "notAsked")
        #expect(asking["asking"] as? Bool == true)
        // Turned on again while the question is up, it is not put a second time.
        #expect(try client.request(["type": "homeLeave", "allow": true])["asking"] as? Bool == true)
        // Home is on, and Apple is still asked nothing: macOS has not answered.
        let waiting = try #require(refusal { try client.request(["type": "home"]) })
        #expect(waiting.code == "homeNotAllowed")
        #expect(waiting.message.contains("waiting on the Mac's screen"))
        #expect(home.timesAppleWasAsked == 0)

        let now = try standing(client) { $0["leave"] as? String == "allowed" }
        #expect(now["leave"] as? String == "allowed")
        #expect(now["asking"] as? Bool == false)
        #expect(now["on"] as? Bool == true)
        #expect(home.timesThePersonWasAsked == 1)

        // Home is given from then on, with no wait for what was refused before.
        #expect(try sections(try client.request(["type": "home"])).count == 2)
        #expect(home.timesAppleWasAsked == 1)
        // Once macOS has its answer, turning Home on again has it ask nobody.
        #expect(try client.request(["type": "homeLeave", "allow": true])["asking"] as? Bool == false)
        #expect(home.timesThePersonWasAsked == 1)

        let lines = written().filter { $0.contains("Apple Music") }
        #expect(lines.contains("macOS was set to ask, at the Mac, whether the helper may use Apple Music."))
        #expect(lines.contains("macOS's leave for the helper to use Apple Music: allowed."))
        #expect(lines.contains("No Home was given: macOS has not said whether the helper may use Apple Music."))
    }

    @Test func aLeaveThatMacOSRefusesIsSaidAndAppleIsNotAsked() throws {
        let home = FakeHome(leave: .notAsked)
        home.set(answers: .refused, after: 0.1)
        let rig = try Rig(home: home, homeOn: false)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        try client.request(["type": "homeLeave", "allow": true])
        let now = try standing(client) { $0["leave"] as? String != "notAsked" }
        #expect(now["on"] as? Bool == true)
        #expect(now["leave"] as? String == "refused")
        #expect(now["asking"] as? Bool == false)
        let refused = try #require(refusal { try client.request(["type": "home"]) })
        #expect(refused.code == "homeNotAllowed")
        #expect(refused.message.contains("Privacy & Security"))
        // macOS asks once. Its refusal is changed in System Settings, and not by asking again.
        #expect(try client.request(["type": "homeLeave", "allow": true])["asking"] as? Bool == false)
        #expect(home.timesThePersonWasAsked == 1)
        #expect(home.timesAppleWasAsked == 0)
    }

    @Test func aHandsetCannotTurnHomeOnNorReadHowItStands() throws {
        var list = HandsetList()
        let token = String(repeating: "ab", count: 32)
        let added = list.add(name: "Phone", token: token, at: Date())
        _ = try #require(added)
        let home = FakeHome(leave: .notAsked)
        let rig = try Rig(handsets: list, home: home, homeOn: false)
        defer { rig.stop() }
        let phone = rig.connection()
        defer { phone.close() }
        try phone.hello(token: token)
        #expect(refusal { try phone.request(["type": "homeLeave", "allow": true]) }?.code == "unauthorized")
        #expect(refusal { try phone.request(["type": "homeLeave"]) }?.code == "unauthorized")
        #expect(!rig.homeSwitch.isOn)
        #expect(home.timesThePersonWasAsked == 0)
        // What a handset may ask for is Home, and it is told why there is none.
        #expect(refusal { try phone.request(["type": "home"]) }?.code == "homeNotAllowed")
        #expect(home.timesAppleWasAsked == 0)
    }

    @Test func aChoiceThatCannotBeKeptIsSaidAndHomeStaysOff() throws {
        let home = FakeHome()
        let rig = try Rig(home: home, homeOn: false)
        defer { rig.stop() }
        rig.homeSwitch.failFromNowOn()
        let client = try rig.client()
        defer { client.close() }
        let refused = try #require(refusal { try client.request(["type": "homeLeave", "allow": true]) })
        #expect(refused.code == "homeUnavailable")
        #expect(refused.message.contains("could not be kept"))
        #expect(try client.request(["type": "homeLeave"])["on"] as? Bool == false)
        #expect(refusal { try client.request(["type": "home"]) }?.code == "homeNotAllowed")
        #expect(home.timesAppleWasAsked == 0)
    }

    @Test func aLeaveTakenAwayEndsWhatWasKept() throws {
        let home = FakeHome()
        let rig = try Rig(home: home)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(try sections(try client.request(["type": "home"])).count == 2)
        home.set(leave: .refused)
        #expect(refusal { try client.request(["type": "home"]) }?.code == "homeNotAllowed")
        // Given again, Apple is asked again: what it gave before was not kept.
        home.set(leave: .allowed)
        #expect(try sections(try client.request(["type": "home"])).count == 2)
        #expect(home.timesAppleWasAsked == 2)
    }

    @Test func whenAppleGivesNoHomeTheHandsetIsToldWhyAndAppleIsNotAskedAgainAtOnce() throws {
        let home = FakeHome()
        home.set(gives: .failure(.developerNotKnown))
        let rig = try Rig(home: home)
        defer { rig.stop() }
        let written = log(rig)
        let client = try rig.client()
        defer { client.close() }

        let first = try #require(refusal { try client.request(["type": "home"]) })
        // No warning for the screen: the handset says it after its words for searching.
        #expect(first.code == "homeNotAllowed")
        #expect(first.message.contains("Apple does not know this helper yet"))
        // The words say where it is mended, and that nothing is wrong at the Mac.
        #expect(first.message.contains("nothing is wrong at the Mac"))
        // A tap on those words asks again. Apple is not asked again that soon.
        #expect(refusal { try client.request(["type": "home"]) }?.message == first.message)
        #expect(home.timesAppleWasAsked == 1)
        #expect(written().filter { $0.hasPrefix("No Home was given") } == ["No Home was given: Apple does not know the helper, and gave it nothing to say which developer asks."])
    }

    @Test func appleIsAskedAgainOnceTheWaitAfterAFailureIsOver() throws {
        let home = FakeHome()
        home.set(gives: .failure(.noAnswer("Apple answered with status 500, code 50000")))
        let rig = try Rig(home: home, homeNotAskedAgainFor: 0.2)
        defer { rig.stop() }
        let written = log(rig)
        let client = try rig.client()
        defer { client.close() }
        let first = try #require(refusal { try client.request(["type": "home"]) })
        #expect(first.code == "homeUnavailable")
        #expect(first.message == "Apple Music did not answer.")
        Thread.sleep(forTimeInterval: 0.3)
        home.set(gives: .success(FakeHome.picked))
        #expect(try sections(try client.request(["type": "home"])).count == 2)
        #expect(home.timesAppleWasAsked == 2)
        // The log has what the screen does not: the kind of failure.
        #expect(written().contains("No Home was given: Apple answered with status 500, code 50000."))
    }

    @Test func whatAppleGaveRunsOutAndIsAskedForAgain() throws {
        let home = FakeHome()
        let rig = try Rig(home: home, homeKeptFor: 0.2)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        try client.request(["type": "home"])
        try client.request(["type": "home"])
        #expect(home.timesAppleWasAsked == 1)
        Thread.sleep(forTimeInterval: 0.3)
        home.set(gives: .success([HomeRecommendation(title: "New Today", picks: [HomePick(kind: .album, id: "193085545", title: "Time Out")])]))
        #expect(try sections(try client.request(["type": "home"])).map { $0["title"] as? String } == ["New Today"])
        #expect(home.timesAppleWasAsked == 2)
    }

    @Test func aHomeWithNothingTheHelperPlaysIsGivenAsEmpty() throws {
        let home = FakeHome()
        home.set(gives: .success([HomeRecommendation(title: "Playlists for You", picks: [HomePick(kind: .playlist, id: "pl.1", title: "Late Night Standards")])]))
        let rig = try Rig(home: home)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // An answer with no sections, and not a failure: the app says that Home has nothing to show.
        #expect(try sections(try client.request(["type": "home"])).isEmpty)
    }

    @Test func aHelperWithNoWayToAppleMusicSaysSo() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let home = try #require(refusal { try client.request(["type": "home"]) })
        #expect(home.code == "homeUnavailable")
        #expect(home.message == "This helper was started with no way to Apple Music's Home.")
        #expect(refusal { try client.request(["type": "homeLeave", "allow": true]) }?.code == "homeUnavailable")
    }

    // MARK: The stations kept at the Mac

    private static func kept() throws -> [KeptStation] {
        [
            try #require(KeptStation(id: "ra.u-0123456789abcdef0123456789abcdef", title: "Somebody’s Station")),
            try #require(KeptStation(id: "ra.978194965", title: "Night Shift"))
        ]
    }

    @Test func theStationsKeptAtTheMacComeFirstAndApplesPartAfterThem() throws {
        let home = FakeHome()
        let rig = try Rig(stations: try Self.kept(), home: home)
        defer { rig.stop() }
        let written = log(rig)
        let client = try rig.client()
        defer { client.close() }
        let reply = try client.request(["type": "home"])
        let given = try sections(reply)
        #expect(given.map { $0["title"] as? String } == ["Your stations", "Picked for You", "More Like Kind of Blue"])
        #expect(given.map { $0["kept"] as? Bool } == [true, nil, nil])
        #expect((reply["home"] as? [String: Any])?["note"] == nil)
        let own = try #require(given[0]["items"] as? [[String: Any]])
        #expect(own.map { $0["title"] as? String } == ["Somebody’s Station", "Night Shift"])
        #expect(own.map { $0["kind"] as? String } == ["station", "station"])
        #expect(own.map { ItemReference(json: $0["item"]) } == [.station(id: "ra.u-0123456789abcdef0123456789abcdef"), .station(id: "ra.978194965")])

        // The list is read at each asking, so that a change is seen with no restart, and Apple is
        // not asked again for it.
        rig.stations.kept = []
        #expect(try sections(try client.request(["type": "home"])).map { $0["title"] as? String } == ["Picked for You", "More Like Kind of Blue"])
        #expect(home.timesAppleWasAsked == 1)
        // The log has Apple's part in counts, and nothing of what is kept.
        #expect(written().filter { $0.contains("Home") } == ["Apple Music gave Home: 2 sections, 3 lines, 3 of them to choose."])
        #expect(!written().joined().contains("Station"))
        #expect(!written().joined().contains("ra."))
    }

    /// As the Hi-Fi Mac stands on Dec 25, 2026: Home is on, and Apple does not know the helper.
    @Test func whileAppleGivesNoHomeTheStationsAreGivenWithWhyInANote() throws {
        let home = FakeHome()
        home.set(gives: .failure(.developerNotKnown))
        let rig = try Rig(stations: try Self.kept(), home: home)
        defer { rig.stop() }
        let written = log(rig)
        let client = try rig.client()
        defer { client.close() }
        for _ in 0..<2 {
            let reply = try client.request(["type": "home"])
            #expect(try sections(reply).map { $0["title"] as? String } == ["Your stations"])
            #expect((reply["home"] as? [String: Any])?["note"] as? String == HomeFailure.developerNotKnown.note)
        }
        // Apple is not asked again that soon, and the log says once how it stands, in a count.
        #expect(home.timesAppleWasAsked == 1)
        #expect(written().filter { $0.contains("Home") } == [
            "Home was given with what is kept at the Mac alone, 2 stations: Apple does not know the helper, and gave it nothing to say which developer asks."
        ])
        #expect(!written().joined().contains("Night Shift"))
        #expect(!written().joined().contains("ra."))

        // Once nothing is kept, the refusal is the answer again, and the log says that.
        rig.stations.kept = []
        #expect(refusal { try client.request(["type": "home"]) }?.code == "homeNotAllowed")
        #expect(written().last { $0.contains("Home") }?.hasPrefix("No Home was given: ") == true)
    }

    @Test func theStationsTakeNothingOfAppleAndNeitherItsLeaveNorTheSwitch() throws {
        // Home turned off at the Mac: Apple is asked nothing, and what is kept there is shown.
        let home = FakeHome()
        let rig = try Rig(stations: try Self.kept(), home: home, homeOn: false)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let reply = try client.request(["type": "home"])
        #expect(try sections(reply).count == 1)
        #expect(((reply["home"] as? [String: Any])?["note"] as? String)?.contains("off at the Mac") == true)
        #expect(home.timesAppleWasAsked == 0)

        // And a helper with no way to Apple Music at all.
        let bare = try Rig(stations: try Self.kept())
        defer { bare.stop() }
        let other = try bare.client()
        defer { other.close() }
        #expect(try sections(try other.request(["type": "home"])).count == 1)
        // Music was asked nothing for it, and nothing was sent to it.
        #expect(rig.sent.isEmpty && bare.sent.isEmpty)
    }

    @Test func homeDoesNotWaitForMusic() throws {
        let rig = try Rig(home: FakeHome())
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // The Music queue is held, as a play sequence holds it, or a Music that is slow to answer.
        let held = DispatchSemaphore(value: 0)
        rig.musicQueue.async { held.wait() }
        defer { held.signal() }
        let began = Date()
        #expect(try sections(try client.request(["type": "home"], timeout: 5)).count == 2)
        #expect(Date().timeIntervalSince(began) < 2)
    }

    @Test func appleIsAskedAfreshWhetherItKnowsTheHelperFromTheMacAlone() throws {
        var list = HandsetList()
        let token = String(repeating: "ab", count: 32)
        let added = list.add(name: "Phone", token: token, at: Date())
        _ = try #require(added)
        let home = FakeHome()
        home.set(unknown: .developerNotKnown)
        let rig = try Rig(handsets: list, home: home)
        defer { rig.stop() }
        let written = log(rig)
        let mac = try rig.client()
        defer { mac.close() }

        // As on the Hi-Fi Mac on Dec 23, 2026: Apple does not know the helper's identifier yet.
        let refused = try #require(refusal { try mac.request(["type": "homeCheck"]) })
        #expect(refused.code == "homeNotAllowed")
        #expect(refused.message.contains("Apple does not know this helper yet"))
        #expect(home.timesAppleWasAskedAboutTheHelper == 1)
        // Each asking reaches Apple: nothing of the refusal is kept in its place.
        #expect(refusal { try mac.request(["type": "homeCheck"]) }?.code == "homeNotAllowed")
        #expect(home.timesAppleWasAskedAboutTheHelper == 2)

        // Apple comes to know it, and the helper says so without being restarted.
        home.set(unknown: nil)
        #expect(try mac.request(["type": "homeCheck"])["known"] as? Bool == true)
        #expect(written().contains("Apple knows the helper."))

        // A handset does not ask it.
        let phone = rig.connection()
        defer { phone.close() }
        try phone.hello(token: token)
        #expect(refusal { try phone.request(["type": "homeCheck"]) }?.code == "unauthorized")
        #expect(home.timesAppleWasAskedAboutTheHelper == 3)
    }

    @Test func withHomeOffAppleIsNotAskedWhetherItKnowsTheHelper() throws {
        let home = FakeHome()
        let rig = try Rig(home: home, homeOn: false)
        defer { rig.stop() }
        let mac = try rig.client()
        defer { mac.close() }
        #expect(refusal { try mac.request(["type": "homeCheck"]) }?.code == "homeNotAllowed")
        #expect(home.timesAppleWasAskedAboutTheHelper == 0)
    }

    @Test func aHelperThatAppleRefusedGivesHomeOnceAppleKnowsItWithNoRestart() throws {
        let home = FakeHome()
        home.set(gives: .failure(.developerNotKnown))
        home.set(unknown: .developerNotKnown)
        let rig = try Rig(home: home)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(refusal { try client.request(["type": "home"]) }?.code == "homeNotAllowed")
        #expect(home.timesAppleWasAsked == 1)

        // The developer registers the helper at Apple. Asked whether Apple knows it now, the
        // helper finds that it does, and the next asking for Home goes to Apple at once, inside
        // the wait that follows a refusal.
        home.set(unknown: nil)
        home.set(gives: .success(FakeHome.picked))
        #expect(try client.request(["type": "homeCheck"])["known"] as? Bool == true)
        #expect(try sections(try client.request(["type": "home"])).count == 2)
        #expect(home.timesAppleWasAsked == 2)
    }
}
