// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// What the helper's own commands print with `--json`, for a program at the Mac that manages it.
@Suite struct AtTheMacTests {
    func read(_ line: String) throws -> [String: Any] {
        #expect(!line.contains("\n"))
        return try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
    }

    @Test func statusSaysWhetherTheHelperRunsAndHowManyHandsetsItHas() throws {
        let running = try read(AtTheMac.status(version: "0.2.0", running: (processIdentifier: 4_242, port: 47_826), handsets: 2))
        #expect(running["interface"] as? Int == 1)
        #expect(running["running"] as? Bool == true)
        #expect(running["version"] as? String == "0.2.0")
        #expect(running["processIdentifier"] as? Int == 4_242)
        #expect(running["port"] as? Int == 47_826)
        #expect(running["handsets"] as? Int == 2)

        // A helper that is not running still says what it kept.
        let stopped = try read(AtTheMac.status(version: "0.2.0", running: nil, handsets: 2))
        #expect(stopped["running"] as? Bool == false)
        #expect(stopped["handsets"] as? Int == 2)
        #expect(stopped["port"] == nil)
        #expect(stopped["processIdentifier"] == nil)
        #expect(stopped["handsetsProblem"] == nil)

        // A list that cannot be read is not a list with nobody on it, so there is no count.
        let unread = try read(AtTheMac.status(version: "0.2.0", running: nil, handsets: nil))
        #expect(unread["handsets"] == nil)
        #expect(unread["handsetsProblem"] as? String == AtTheMac.handsetsUnread)
    }

    /// What the setup says at its end to somebody at a terminal. QA's review found on Dec 28, 2026 that it said "Something is left"
    /// whatever was left, so that a helper with which a remote works looked like one that was not installed.
    @Test func theSetupSaysApartWhatIsInstalledWhatCanBePairedAndWhatARemoteWorksWithout() throws {
        let installed = "Installed: the helper is running."
        let pair = "Ready to pair: macOS lets the helper control Music. Pair a remote from RateCue's menu, or with: ratecue-remote-helper pair"
        let again = "Run this again when one is done: ratecue-remote-helper setup"
        #expect(AtTheMac.setupEnding(music: "allowed", window: true, upNext: true, home: (true, "allowed", true, nil)) == [
            installed, pair, "Play Next, Up Next and Apple Music's Home are in order as well."
        ])
        // Apple gives no Home, as on every Mac that day: a remote can be paired all the same, and that is said first.
        #expect(AtTheMac.setupEnding(music: "allowed", window: true, upNext: true, home: (true, "allowed", false, "Apple does not know this helper yet.")) == [
            installed, pair, "A remote works without this, which is not set up:", "  Apple Music's Home: Apple does not know this helper yet.", again
        ])
        // All three are left, each by its name and with what is left for it.
        #expect(AtTheMac.setupEnding(
            music: "allowed", window: false, upNext: false, upNextSays: "Music does not know the helper yet.", home: (true, "denied", nil, nil)
        ) == [
            installed, pair, "A remote works without these, which are not set up:",
            "  Play Next: the helper does not have the access to Music's window.", "  Up Next: Music does not know the helper yet.",
            "  Apple Music's Home: macOS has not let the helper use Apple Music.", again
        ])
        #expect(AtTheMac.setupEnding(music: "allowed", window: true, upNext: false, home: nil)[3] == "  Up Next: Music does not tell the helper what it plays next.")
        #expect(AtTheMac.setupEnding(music: "allowed", window: true, home: (true, "allowed", nil, nil))[3] == "  Apple Music's Home: Apple gave no Home.")
        // What was left alone is not spoken of.
        #expect(AtTheMac.setupEnding(music: "allowed", window: true, home: nil) == [installed, pair, "Play Next is in order as well."])
        #expect(AtTheMac.setupEnding(music: "allowed", window: true, upNext: true, home: nil).last == "Play Next and Up Next are in order as well.")
        // Without Music no remote does anything, and nothing is said of what it would work without.
        for (music, why) in [
            ("refused", "macOS has not let the helper control Music"), ("notRunning", "Music is not open, so macOS has not been asked about it"),
            ("notAnswering", "Music has not answered")
        ] {
            #expect(AtTheMac.setupEnding(music: music, window: false, upNext: false, home: (true, "allowed", false, "x")) == [
                installed, "Not ready to pair yet: \(why). Run this again when that is done: ratecue-remote-helper setup"
            ])
        }
        // Where the helper cannot say which remotes are paired it opens no pairing, and nobody is invited to one.
        let unread = "The helper cannot read its list of remotes on the Mac."
        #expect(AtTheMac.setupEnding(music: "allowed", window: true, upNext: true, home: (true, "allowed", true, nil), handsetsProblem: unread) == [
            installed, "Not ready to pair yet: \(unread) Run this again when that is done: ratecue-remote-helper setup"
        ])
        #expect(AtTheMac.setupEnding(music: "refused", window: true, home: nil, handsetsProblem: unread) == [
            installed, "Not ready to pair yet: macOS has not let the helper control Music. \(unread) Run this again when that is done: ratecue-remote-helper setup"
        ])
        // For a program the same is one field: a remote can be paired where the helper may control Music, whatever else is left.
        let left = try read(AtTheMac.setup(music: "allowed", window: false, upNext: false, home: (true, "allowed", false, "x"), handsets: (0, 0), ready: false))
        #expect((left["setup"] as? [String: Any])?["canPair"] as? Bool == true && (left["setup"] as? [String: Any])?["ready"] as? Bool == false)
        let refused = try read(AtTheMac.setup(music: "refused", window: true, home: nil, handsets: (0, 0), ready: false))
        #expect((refused["setup"] as? [String: Any])?["canPair"] as? Bool == false)
    }

    @Test func aSetupThatIsNotToldWhichRemotesArePairedCountsNone() throws {
        let line = try read(AtTheMac.setup(music: "allowed", window: true, home: nil, handsets: nil, ready: true))
        let setup = try #require(line["setup"] as? [String: Any])
        #expect(setup["handsets"] == nil)
        #expect(setup["handsetsProblem"] as? String == "The list of remotes in the helper's folder cannot be read.")
        // No pairing can be opened then, so neither field says that all is in order.
        #expect(setup["canPair"] as? Bool == false && setup["ready"] as? Bool == false)
        let told = try read(AtTheMac.setup(music: "allowed", window: true, home: nil, handsets: nil, handsetsProblem: "The helper's words.", ready: true))
        #expect((told["setup"] as? [String: Any])?["handsetsProblem"] as? String == "The helper's words.")
    }

    @Test func handsetsAreListedWithWhatTheHelperSaysOfEach() throws {
        let line = AtTheMac.handsets([
            ["id": "5a1b2c3d", "name": "Living room remote", "pairedAt": "2026-12-22T16:13:19.000Z", "connected": true, "token": "not to be printed"]
        ])
        let list = try #require(try read(line)["handsets"] as? [[String: Any]])
        #expect(list.count == 1)
        #expect(list[0]["id"] as? String == "5a1b2c3d")
        #expect(list[0]["name"] as? String == "Living room remote")
        #expect(list[0]["pairedAt"] as? String == "2026-12-22T16:13:19.000Z")
        #expect(list[0]["connected"] as? Bool == true)
        // Only the four fields, whatever the helper's reply comes to hold.
        #expect(Set(list[0].keys) == ["id", "name", "pairedAt", "connected"])
        #expect(try read(AtTheMac.handsets([]))["handsets"] as? [[String: Any]] != nil)
    }

    @Test func aPairingIsPrintedWhenItOpensAndWhenItEnds() throws {
        let opened: [String: Any] = [
            "code": "123456", "check": "1234 5678", "seconds": 120, "link": "ratecue-remote://pair?h=192.0.2.7",
            "certificate": "AA:BB", "port": 47_826, "hosts": ["192.0.2.7"]
        ]
        let pairing = try #require(try read(AtTheMac.pairing(opened))["pairing"] as? [String: Any])
        #expect(pairing["code"] as? String == "123456")
        #expect(pairing["check"] as? String == "1234 5678")
        #expect(pairing["seconds"] as? Int == 120)
        #expect(pairing["link"] as? String == "ratecue-remote://pair?h=192.0.2.7")
        #expect(Set(pairing.keys) == ["code", "check", "seconds", "link"])
        // A Mac with no address on a home network has no link to show.
        let noLink = try #require(try read(AtTheMac.pairing(["code": "123456", "check": "1", "seconds": 120]))["pairing"] as? [String: Any])
        #expect(noLink["link"] == nil)

        let paired = try #require(try read(AtTheMac.paired(["id": "5a1b2c3d", "name": "Living room remote"]))["paired"] as? [String: Any])
        #expect(paired["id"] as? String == "5a1b2c3d")
        #expect(paired["name"] as? String == "Living room remote")
        let closed = try read(AtTheMac.closed())
        #expect(closed["closed"] as? Bool == true)
        #expect(closed["problem"] == nil)
        #expect(try read(AtTheMac.closed(problem: "No room."))["problem"] as? String == "No room.")
    }

    @Test func aRemovalAndAProblemAreEachOneLine() throws {
        #expect(try read(AtTheMac.removed("5a1b2c3d"))["removed"] as? String == "5a1b2c3d")
        let problem = try read(AtTheMac.problem("No helper is running on this Mac."))
        #expect(problem["error"] as? String == "No helper is running on this Mac.")
        #expect(problem["interface"] as? Int == AtTheMac.interface)
    }

    @Test func homeSaysWhetherItIsOnHowTheLeaveStandsAndWhetherMacOSIsAsking() throws {
        let asking = try read(AtTheMac.home(on: true, leave: "notAsked", asking: true))
        #expect(asking["interface"] as? Int == 1)
        let home = try #require(asking["home"] as? [String: Any])
        #expect(home["on"] as? Bool == true)
        #expect(home["leave"] as? String == "notAsked")
        #expect(home["asking"] as? Bool == true)
        let off = try #require(try read(AtTheMac.home(on: false, leave: HomeLeave.allowed.rawValue, asking: false))["home"] as? [String: Any])
        #expect(off["on"] as? Bool == false)
        #expect(off["leave"] as? String == "allowed")
        #expect(off["asking"] as? Bool == false)
    }

    @Test func setupSaysHowEachThingStandsAndWhetherAnythingIsLeft() throws {
        let ready = try #require(try read(AtTheMac.setup(
            music: "allowed", window: true, home: (on: true, leave: "allowed", apple: false, says: "Apple does not know this helper yet."),
            handsets: (paired: 2, connected: 1), ready: true
        ))["setup"] as? [String: Any])
        #expect(ready["music"] as? String == "allowed")
        #expect(ready["window"] as? Bool == true)
        #expect(ready["ready"] as? Bool == true)
        let home = try #require(ready["home"] as? [String: Any])
        #expect(home["on"] as? Bool == true)
        #expect(home["leave"] as? String == "allowed")
        // What Apple answered when Home was asked for is said, with the helper's words for a refusal.
        #expect(home["apple"] as? Bool == false)
        #expect(home["says"] as? String == "Apple does not know this helper yet.")
        let remotes = try #require(ready["handsets"] as? [String: Any])
        #expect(remotes["paired"] as? Int == 2)
        #expect(remotes["connected"] as? Int == 1)
        // The commit a helper was built from tells one build of a version from another.
        let built = try read(AtTheMac.status(version: "0.2.0", commit: "34870da", running: nil, handsets: 0))
        #expect(built["commit"] as? String == "34870da")
        #expect(try read(AtTheMac.status(version: "0.2.0", running: nil, handsets: 0))["commit"] == nil)
        // Since Dec 24, 2026 a released helper has a number of its own, and its build's number beside it.
        let numbered = try read(AtTheMac.status(version: "0.3.1", build: 181, commit: "498ee7b", running: nil, handsets: 0))
        #expect(numbered["version"] as? String == "0.3.1")
        #expect(numbered["build"] as? Int == 181)
        #expect(built["build"] == nil)
        let checked = try #require(try read(AtTheMac.home(on: true, leave: "allowed", asking: false, apple: (known: false, says: "Apple does not know this helper yet.")))["home"] as? [String: Any])
        #expect((checked["apple"] as? [String: Any])?["known"] as? Bool == false)
        #expect((checked["apple"] as? [String: Any])?["says"] as? String == "Apple does not know this helper yet.")
        // With Home left alone the line says nothing of it.
        let left = try #require(try read(AtTheMac.setup(
            music: "notRunning", window: false, home: nil, handsets: (paired: 0, connected: 0), ready: false
        ))["setup"] as? [String: Any])
        #expect(left["home"] == nil)
        #expect(left["upNext"] == nil)
        #expect(left["music"] as? String == "notRunning")
        #expect(left["window"] as? Bool == false)
        #expect(left["ready"] as? Bool == false)
    }

    @Test func whatMusicPlaysNextIsCountedHereAndNotNamed() throws {
        let known = try #require(try read(AtTheMac.upNext(tracks: 12))["upNext"] as? NSDictionary)
        #expect(known == ["available": true, "tracks": 12] as NSDictionary)
        let refused = try #require(try read(AtTheMac.upNext(tracks: nil, says: "Music did not say what plays next."))["upNext"] as? NSDictionary)
        #expect(refused == ["available": false, "says": "Music did not say what plays next."] as NSDictionary)
        // The pairing with Music has what somebody at the Mac needs, and nothing else of the reply.
        let pairing = try read(AtTheMac.musicPairing(["open": true, "added": false, "passcode": "4821", "name": "RateCue Remote", "seconds": 300]))
        #expect(pairing["musicPairing"] as? NSDictionary == ["passcode": "4821", "name": "RateCue Remote", "seconds": 300] as NSDictionary)
        let setup = try #require(try read(AtTheMac.setup(
            music: "allowed", window: true, upNext: false, home: nil, handsets: (paired: 0, connected: 0), ready: false
        ))["setup"] as? [String: Any])
        #expect(setup["upNext"] as? Bool == false)
    }
}
