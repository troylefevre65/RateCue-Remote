// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// The helper's log goes with a report that everybody can read. So it has no name of the listener's: not the Mac's, not a
/// remote's, and not the account's, which is in the path of the home folder.
@Suite struct NamesInTheLogTests {
    @Test func aRemoteIsThereByItsIDAlone() throws {
        let rig = try Rig()
        defer { rig.stop() }
        var lines: [String] = []
        rig.serverQueue.sync { rig.server.log = { lines.append($0) } }
        let logged = { rig.serverQueue.sync { lines } }

        let code = try #require(try rig.openPairing()["code"] as? String)
        let remote = rig.connection()
        let paired = try remote.request(["type": "pair", "code": code, "name": "Robin's old phone"])
        remote.close()
        let id = try #require(paired["handset"] as? String), token = try #require(paired["token"] as? String)
        // The name is kept, for the list at the Mac.
        #expect(rig.handsets.handsets.map(\.name) == ["Robin's old phone"])

        let later = rig.connection()
        try later.hello(token: token, app: "test")
        later.close()
        let until = Date().addingTimeInterval(5)
        while !logged().contains(where: { $0.hasPrefix("The remote \(id) left: ") }), Date() < until { Thread.sleep(forTimeInterval: 0.05) }

        #expect(logged().contains("Paired the remote \(id)."))
        #expect(logged().contains { $0.hasPrefix("The remote \(id) said hello (test). ") })
        #expect(logged().contains { $0.hasPrefix("The remote \(id) left: it closed the connection. ") })
        #expect(logged().filter { $0.contains("Robin") } == [])
    }

    @Test func aStartDoesNotNameTheMac() {
        let line = RemoteServer.startLine(port: 47826, thisMacOnly: false, paired: 2)
        #expect(line.hasPrefix("ratecue-remote-helper \(RemoteServer.helperVersion)"))
        #expect(line.hasSuffix(" is listening on port 47826, on the home network. 2 remotes paired."))
        #expect(RemoteServer.startLine(port: 1, thisMacOnly: true, paired: 1).hasSuffix(" on port 1, for this Mac only. 1 remote paired."))
        #expect(RemoteServer.startLine(port: 1, thisMacOnly: true, paired: nil).hasSuffix(" Which remotes are paired is not known."))
    }

    /// macOS names a file in an error by its whole path, and once more as an address.
    @Test func theHomeFolderIsThereAsATilde() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-log-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let file = home.appendingPathComponent("Library/Application Support/RateCueRemote/handsets.json")
        let error = CocoaError(.fileReadNoPermission, userInfo: [NSFilePathErrorKey: file.path, NSURLErrorKey: file])
        #expect("\(error)".contains(home.path))

        HelperLog(folder: folder).write("The list of remotes cannot be read: \(error).")
        let text = try String(contentsOf: folder.appendingPathComponent("helper.log"), encoding: .utf8)
        #expect(text.contains("~/Library/Application Support/RateCueRemote/handsets.json"))
        #expect(!text.contains(home.path))
        #expect(!text.contains("/\(home.lastPathComponent)/"))
    }
}
