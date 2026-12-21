// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform

/// `ratecue-remote-helper`: the helper. In milestone M2 it listens on this Mac's loopback address
/// only, and `remotectl` on the same Mac is its one kind of client.
@main
enum HelperMain {
    static let usage = """
        ratecue-remote-helper: lets a remote control Apple Music on this Mac

        Usage: ratecue-remote-helper <command>

          run [--port <n>] [--country <cc>]   Run in the foreground until interrupted.
          --version                           Print the version.
          --help                              Print this.

        It listens on 127.0.0.1 only: nothing but this Mac can reach it. It writes the port and a
        token to a file only this account can read, which is how remotectl finds it. It needs
        Music running and macOS's consent to control it, which macOS asks for once.
        """

    /// Kept for as long as the helper runs.
    nonisolated(unsafe) static var runtime: HelperRuntime?
    nonisolated(unsafe) static var signals: [DispatchSourceSignal] = []

    static func main() {
        var arguments = Array(CommandLine.arguments.dropFirst())
        switch arguments.first {
        case "--version":
            print("ratecue-remote-helper \(RemoteServer.helperVersion)")
        case "run":
            arguments.removeFirst()
            do {
                try run(&arguments)
            } catch {
                log("Could not start: \(error)")
                exit(1)
            }
            dispatchMain()
        default:
            print(usage)
        }
    }

    static func run(_ arguments: inout [String]) throws {
        let country = value(of: "--country", in: &arguments) ?? "us"
        let port = value(of: "--port", in: &arguments).flatMap(UInt16.init) ?? 0
        if let running = try? HelperFile.read(), kill(running.processIdentifier, 0) == 0,
           running.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            throw Problem("A helper is already running, as process \(running.processIdentifier).")
        }

        let token = try HelperFile.newToken()
        let serverQueue = DispatchQueue(label: "org.ratecue.remote.server")
        let server = RemoteServer(token: token, queue: serverQueue)
        server.log = { log($0) }

        // Music is talked to on the main thread only, which is where AppleScript must run.
        let music = MusicApp()
        let reader = RateCueStatusReader()
        var parts = HelperRuntime.Parts(
            music: music, pacing: RealPacing(), rateCue: { reader.read() },
            catalog: try SearchService(country: country), artwork: { try music.currentArtwork() }
        )
        parts.country = country
        let runtime = HelperRuntime(parts: parts, server: server, serverQueue: serverQueue, musicQueue: .main)
        let listening = try server.start(port: port)
        try HelperFile(port: listening, token: token).write()
        runtime.start()
        Self.runtime = runtime
        log("ratecue-remote-helper \(RemoteServer.helperVersion) is listening on 127.0.0.1:\(listening), for this Mac only.")

        for number in [SIGINT, SIGTERM] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler {
                log("Stopping.")
                serverQueue.sync { server.stop() }
                HelperFile.remove()
                // Give the goodbye a moment to leave.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { exit(0) }
            }
            source.resume()
            signals.append(source)
        }
    }

    struct Problem: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    /// The helper's own log, on standard error. It holds what the helper did and no search text.
    static func log(_ line: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        FileHandle.standardError.write(Data("\(stamp)  \(line)\n".utf8))
    }

    static func value(of name: String, in arguments: inout [String]) -> String? {
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        let value = arguments[index + 1]
        arguments.removeSubrange(index...(index + 1))
        return value
    }
}
