// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore
@testable import RemotePlatform
import RemoteTestSupport

/// The helper's setup as somebody at a terminal reads it, with the command the package builds and a helper that has a stand-in for
/// Music. `AtTheMacTests` has the words for every case. This is that the command prints them.
@Suite struct SetupEndingTests {
    private func printed(_ arguments: [String], in home: AtTheMacCommandTests.Home) throws -> (status: Int32, lines: [String]) {
        let process = try #require(home.command(arguments), "the package has not built ratecue-remote-helper")
        try process.run()
        let output = (process.standardOutput as? Pipe)?.fileHandleForReading.readDataToEndOfFile() ?? Data()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: output, as: UTF8.self).split(separator: "\n").map(String.init))
    }

    @Test func whatARemoteWorksWithoutIsNotSaidAsIfTheInstallHadFailed() throws {
        let rig = try Rig(home: FakeHome(leave: .notAsked), homeOn: false)
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.windowAllowed = false }
        let home = AtTheMacCommandTests.Home()
        try home.stand(rig)

        // The access to Music's window is not given, which Play Next alone needs.
        let left = try printed(["setup", "--no-open", "--no-home", "--no-up-next", "--wait", "1"], in: home)
        #expect(left.lines.suffix(5) == [
            "Installed: the helper is running.",
            "Ready to pair: macOS lets the helper control Music. Pair a remote from RateCue's menu, or with: ratecue-remote-helper pair",
            "A remote works without this, which is not set up:",
            "  Play Next: the helper does not have the access to Music's window.",
            "Run this again when one is done: ratecue-remote-helper setup"
        ])
        #expect(!left.lines.contains { $0.contains("Something is left") })
        // How it ends is as it was: with 2 while anything is left.
        #expect(left.status == 2)

        rig.musicQueue.sync { rig.music.windowAllowed = true }
        let done = try printed(["setup", "--no-open", "--no-home", "--no-up-next", "--wait", "1"], in: home)
        #expect(done.lines.suffix(3) == [
            "Installed: the helper is running.",
            "Ready to pair: macOS lets the helper control Music. Pair a remote from RateCue's menu, or with: ratecue-remote-helper pair",
            "Play Next is in order as well."
        ])
        #expect(done.status == 0)

        // Somebody who installs the helper is asked nothing about Apple Music, and is not told to run it again for a Home that Apple does
        // not give it yet.
        let usual = try printed(["setup", "--no-open", "--no-up-next", "--wait", "1"], in: home)
        #expect(usual.lines.contains("Apple Music's Home is left off: Apple does not know this helper yet, and gives it none. Searching Apple Music works without it."))
        #expect(usual.lines.suffix(3) == done.lines.suffix(3))
        #expect(usual.status == 0 && !rig.homeSwitch.isOn)
        #expect(rig.sent.isEmpty, "Music was sent no command.")
    }
}
