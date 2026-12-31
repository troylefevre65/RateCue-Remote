// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform

/// `ratecue-remote-helper`: the helper, and the commands of the person at its Mac.
@main
enum HelperMain {
    static let defaultPort: UInt16 = 47826

    static let usage = """
        ratecue-remote-helper: lets a remote control Apple Music on this Mac

        Usage: ratecue-remote-helper <command>

          run [--this-mac-only] [--port <n>] [--name <name>] [--country <cc>]
                              Run until interrupted. It listens on the home network, encrypted, on
                              port \(defaultPort) unless told otherwise, and is found there by its name.
                              With --this-mac-only it listens on 127.0.0.1 alone.
          pair                Open a pairing for two minutes and show its QR code and its code.
                              A remote pairs with either. Only this command starts a pairing.
          handsets            List the paired remotes: phones, tablets and Apple TVs with the app.
          forget <id>         Remove a remote. Its token stops working at once.
          status              Say whether the helper is running, how it is reached, and which
                              commit it was built from.
          setup [--no-home] [--no-up-next] [--no-open] [--wait <seconds>]
                              After an install: bring up what macOS has to be asked for, and say what
                              is left. It has the helper look at Music, so that macOS asks about that.
                              It opens System Settings where the access to Music's window is given,
                              which Play Next takes, and looks for it to come. It adds the helper to
                              Music's remotes, which Up Next takes, unless --no-up-next is given.
                              Where Apple Music's Home was turned on here, it says how that
                              stands, unless --no-home is given. It waits five minutes for each
                              answer, or as long as --wait says. With --no-open it opens nothing.
          up-next [--pair [--no-open] [--wait <seconds>]]
                              Say whether Music tells the helper what it plays next. Music tells it
                              to the remotes it knows, as it does Apple's Remote app, and has to be
                              told of each once. With --pair the helper is made one of them: Music
                              lists it below Devices in its sidebar, and somebody types the passcode
                              there that is printed here and shown on the screen, and then clicks
                              Music's OK with the mouse. Music 1.7.3 quits when that OK is pressed
                              with Return. With --no-open it is printed only, and Music is not
                              brought to the front.
          home [--allow | --off | --check]
                              Say whether Apple Music's Home is turned on for the remotes. With
                              --allow, turn it on: macOS may then ask on this Mac's screen, and the
                              answer is waited for. With --off, turn it off. It is off until it is
                              turned on here, and while it is off nothing is asked of Apple for it.
                              With --check, ask Apple now whether it knows the helper, which Home
                              takes, and say what it answers.
          stations [--add <link> [--name <name>] | --remove <number>]
                              List the stations of Apple Music kept here for the remotes. A remote
                              shows them first on its Home, and plays one at a tap. With --add, keep
                              one by the link Apple Music gives for it, under the name given with
                              --name, or as "\(KeptStation.unnamed)". With --remove, take one off the list by
                              its number. Apple is asked nothing for it, and they are shown with
                              Home turned off as well. Only this command changes the list.
          updates [--now | --off | --on]
                              Say whether a newer helper is released, and which app is the newest.
                              The helper asks GitHub for this project's releases when it is asked,
                              and once a day at most, and it installs nothing. With --now it asks
                              now. With --off the check is turned off, and nothing is asked of
                              GitHub. With --on it is turned on again. It is on until it is turned
                              off here.
          --version           Print the version.

        `pair`, `handsets`, `forget`, `status`, `setup`, `up-next`, `home` and `updates` talk to the
        running helper from this Mac. `stations` reads and writes a file of the helper's, which it needs
        no running helper for.
        A word too many, a number that is none, and an option that a command does not have are refused, and
        nothing is done. With --help among its words it prints this and does nothing.
        With --json each prints what it has to say as JSON, one object on a line, for a program that
        shows the helper and manages it, as RateCue does: `pair --json` prints the pairing when it
        opens and how it ended when it ends. The helper
        keeps its certificate, its list of remotes and its port in a folder only this account can
        read. It needs Music running and macOS's consent to control it, which macOS asks for once.

        Home is the one thing the helper asks of Apple in the name of the account Music is signed in
        to: what Apple Music has picked for that listener. It is asked when a paired remote shows its
        Apple Music list, and only while it is turned on here.
        """

    /// Kept for as long as the helper runs.
    nonisolated(unsafe) static var runtime: HelperRuntime?
    nonisolated(unsafe) static var signals: [DispatchSourceSignal] = []
    /// True when a command of the person at the Mac was asked to answer as JSON.
    nonisolated(unsafe) static var json = false

    static func main() {
        // Each line is written as it is printed, also when the output goes to a file or a pipe.
        setvbuf(stdout, nil, _IOLBF, 0)
        var arguments = Array(CommandLine.arguments.dropFirst())
        // Asked for help anywhere among its words, it says what there is and does nothing else. Until Dec 29, 2026
        // `setup --help` set the helper up, and `pair --help` opened a pairing.
        guard let command = arguments.first, command != "help", !arguments.contains("--help"), !arguments.contains("-h") else {
            print(usage)
            return
        }
        arguments.removeFirst()
        if ["pair", "handsets", "forget", "status", "home", "stations", "setup", "up-next", "updates"].contains(command) {
            json = flag("--json", in: &arguments)
        }
        do {
            switch command {
            case "--version":
                try only(0, arguments, for: command)
                print("ratecue-remote-helper \(RemoteServer.helperVersion)")
            case "run":
                try run(&arguments)
                // The main thread serves the main queue from here on, and Music is talked to on that
                // queue. `dispatchMain()`, which stood here until Dec 22, 2026, parks the main thread
                // and hands the queue to whichever thread of the pool is free, so that AppleScript ran
                // on a thread that changed from one call to the next.
                RunLoop.main.run()
                // The loop ends only when it has nothing to serve, and it always has the main queue.
                log("The main thread's loop ended. The helper is ending, to be started again.")
                HelperFile.remove()
                exit(1)
            case "pair":
                try only(0, arguments, for: command)
                try pair()
            case "handsets":
                try only(0, arguments, for: command)
                try handsets()
            case "forget":
                try only(1, arguments, for: command)
                try forget(arguments)
            case "status":
                try only(0, arguments, for: command)
                status()
            case "home": try home(&arguments)
            case "stations": try stations(&arguments)
            case "setup": try setup(&arguments)
            case "up-next": try upNext(&arguments)
            case "updates": try updates(&arguments)
            default: throw Problem("There is no command \"\(command)\". Nothing was done. Run ratecue-remote-helper --help.")
            }
        } catch {
            if json {
                print(AtTheMac.problem("\(error)"))
                exit(1)
            }
            log("\(error)")
            // The log is a file once the helper runs. Whoever started it by hand is told here as well.
            if logFile != nil, isatty(STDERR_FILENO) == 0 { FileHandle.standardError.write(Data("\(error)\n".utf8)) }
            exit(1)
        }
    }

    // MARK: Running

    static func run(_ arguments: inout [String]) throws {
        logFile = HelperLog()
        let country = try option("--country", in: &arguments) ?? "us"
        let thisMacOnly = flag("--this-mac-only", in: &arguments)
        let given = try option("--name", in: &arguments)
        let port = try number("--port", in: &arguments, UInt16.init) ?? (thisMacOnly ? 0 : defaultPort)
        try only(0, arguments, for: "run")
        let name = given ?? Host.current().localizedName ?? "RateCue Remote helper"
        guard try HelperFile.takeLock() else {
            throw Problem("A helper is already running for this account.")
        }

        let identity = try HelperIdentity.loadOrMake(log: { log($0) })
        let token = try HelperFile.newToken()
        let serverQueue = DispatchQueue(label: "org.ratecue.remote.server")
        let server = RemoteServer(identity: identity, gatekeeper: Gatekeeper(localToken: token), queue: serverQueue)
        server.log = { log($0) }
        server.goByTheHandsets()
        server.listenerFailed = { reason in
            // Nothing can reach a helper with no listener. It ends, and what started it starts it again.
            log("The listener failed (\(reason)). The helper is ending, to be started again.")
            HelperFile.remove()
            exit(1)
        }

        // Music is talked to on the main thread only, which is where AppleScript must run.
        let music = MusicApp()
        music.log = { log($0) }
        let reader = RateCueStatusReader()
        var parts = HelperRuntime.Parts(
            music: music, pacing: RealPacing(), rateCue: { reader.read() },
            catalog: try SearchService(country: country), artwork: { try music.artwork(ofTrack: $0) }
        )
        parts.country = country
        // Nothing is asked of Apple through this until Home has been turned on at the Mac, which
        // is kept in a file of the helper's own. macOS's leave is looked at after that.
        var appleMusic = AppleMusicHome()
        // What MusicKit says of a refusal goes to the helper's log, where Apple's reason was not before.
        appleMusic.log = { line in log(line) }
        parts.home = appleMusic
        // The cover of a track of Apple Music's catalog comes from Apple's image host, which the owner
        // allowed on Dec 24, 2026: Music's own picture for such a track cannot be relied on.
        parts.covers = AppleCoverFetcher()
        // The stations the person at the Mac has kept for the remotes, which take nothing of Apple.
        parts.stations = { StationsFile.read().kept.stations }
        parts.homeIsOn = { HomeSwitchFile.read() }
        parts.keepHomeOn = { try HomeSwitchFile.write($0) }
        // What Music has lined up, which the owner asked for on Dec 25, 2026. Music's scripting has no
        // queue, so Music's own Remote service is asked for it, on this Mac's loopback. Until the
        // helper is paired with Music there is no key for that, and nothing is asked.
        var musics = MusicProcessFollower()
        let musicsRemoteService = MusicsRemoteService(ways: .init(process: { MusicApp.process(&musics) }))
        parts.upNext = musicsRemoteService
        // The same service has the picture of the track that plays. It is asked where Apple's search
        // service has no cover for a track of the catalog, for which Music's scripting can give the
        // picture of the track before.
        parts.playingPicture = musicsRemoteService
        // And it goes straight to a track further on, which the scripting only skips to one by one.
        parts.straight = musicsRemoteService
        // And it has the numbers of the library's albums in Apple's store, for their covers.
        parts.libraryNumbers = musicsRemoteService
        parts.musicPairing = { try MusicRemotePairing() }
        // A remote can have Music opened when it is not, which the owner asked for on Dec 26, 2026.
        // Nothing else a remote asks for opens it. Whether Music is open is looked at apart from what
        // the main thread knows of it, since this is asked on a queue of its own.
        var sought = MusicProcessFollower()
        parts.openMusic = { done in MusicOpener.open(isOpen: MusicApp.process(&sought) != nil, done: done) }
        // A Mac that the network woke is silent until it is woken fully, as when a remote starts music.
        parts.lastWake = MacAwake.lastWake
        parts.saySomebodyIsThere = MacAwake.saySomebodyIsThere
        // The words of the track that plays, which the owner allowed on Dec 28, 2026. LRCLIB is told of a
        // track by its title, its artist, its album and its length, and of none before the listener at a
        // remote has said that it may be. `LyricsLookup` has when it is asked.
        parts.lyrics = LRCLIB(client: LRCLIB.client(version: RemoteServer.helperVersion))
        // The check for updates, which the owner asked for on Dec 24, 2026. GitHub is asked for the
        // list of releases when a remote or this Mac asks, and never by a clock.
        parts.releases = GitHubReleases()
        parts.updatesAreOn = { UpdatesSwitchFile.read() }
        parts.keepUpdatesOn = { try UpdatesSwitchFile.write($0) }
        let runtime = HelperRuntime(parts: parts, server: server, serverQueue: serverQueue, musicQueue: .main)
        let listening: UInt16
        do {
            listening = try server.start(port: port, reach: thisMacOnly ? .thisMacOnly : .homeNetwork(name: name))
        } catch {
            throw Problem("Could not listen on port \(port): \(error). Is another program using it? Try --port.")
        }
        try HelperFile(port: listening, token: token, certificate: identity.fingerprint).write()
        runtime.start()
        Self.runtime = runtime
        log(RemoteServer.startLine(port: listening, thisMacOnly: thisMacOnly, paired: serverQueue.sync { server.remotesPaired }))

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

    // MARK: At the Mac

    /// A connection to the helper running on this Mac, as this Mac's own client.
    static func local() throws -> RemoteClient {
        guard HelperFile.isRunning(), let file = try? HelperFile.read() else {
            throw Problem("No helper is running on this Mac. Start one with: ratecue-remote-helper run")
        }
        let client = RemoteClient(port: file.port, trust: .pinned(file.certificate))
        do {
            try client.hello(token: file.token, app: "ratecue-remote-helper \(RemoteServer.helperVersion)")
        } catch {
            client.close()
            throw Problem("The helper at port \(file.port) did not accept this command: \(error)")
        }
        return client
    }

    static func pair() throws {
        let client = try local()
        defer { client.close() }
        let opened = try client.request(["type": "pairingOpen"])
        if json {
            print(AtTheMac.pairing(opened))
            try awaitPairing(client)
            return
        }
        guard let typed = (opened["digits"] as? String ?? opened["code"] as? String).flatMap(TypedCode.init(typed:)) else {
            throw Problem("The helper gave no code for the pairing.")
        }
        let check = opened["check"] as? String ?? "?"
        let link = opened["link"] as? String
        let picture = link.flatMap(QRCode.terminal)
        for line in PairingWords.before(seconds: opened["seconds"] as? Int ?? 120, hasPicture: picture != nil) { print(line + "\n") }
        if let link, let picture {
            print(picture)
            print("\nThe same as text, for remotectl pair on another Mac:\n\(link)\n")
        }
        for line in PairingWords.after(typed: typed, check: check) { print(line) }
        print()
        try awaitPairing(client)
    }

    /// Asks once a second how the pairing stands, until a handset has paired or it has run out, and
    /// says which. It ends the program with 2 when no handset paired.
    static func awaitPairing(_ client: RemoteClient) throws {
        while true {
            Thread.sleep(forTimeInterval: 1)
            let state = try client.request(["type": "pairingState"])
            if let paired = state["paired"] as? [String: Any] {
                print(json ? AtTheMac.paired(paired) : "Paired: \(paired["name"] ?? "a remote") (\(paired["id"] ?? "?")).")
                return
            }
            if state["open"] as? Bool != true {
                let problem = state["problem"] as? String
                print(json ? AtTheMac.closed(problem: problem) : "The pairing closed with no remote paired.\(problem.map { " \($0)" } ?? "")")
                client.close()
                exit(2)
            }
        }
    }

    static func handsets() throws {
        let client = try local()
        defer { client.close() }
        let list = try client.request(["type": "handsets"])["handsets"] as? [[String: Any]] ?? []
        if json {
            print(AtTheMac.handsets(list))
            return
        }
        if list.isEmpty { print("No remote is paired.") }
        for handset in list {
            let connected = handset["connected"] as? Bool == true ? ", connected now" : ""
            print("\(handset["id"] ?? "?")  \(handset["name"] ?? "")  (paired \(handset["pairedAt"] ?? "?")\(connected))")
        }
    }

    static func forget(_ arguments: [String]) throws {
        guard let id = arguments.first else { throw Problem("forget needs a remote's identifier, from: ratecue-remote-helper handsets") }
        let client = try local()
        defer { client.close() }
        try client.request(["type": "forget", "handset": id])
        print(json ? AtTheMac.removed(id) : "Removed \(id). Its token no longer works.")
    }

    static func status() {
        let running = HelperFile.isRunning() ? try? HelperFile.read() : nil
        if json {
            print(AtTheMac.status(
                version: RemoteServer.helperVersion, build: RemoteServer.helperBuild, commit: RemoteServer.helperCommit,
                running: running.map { ($0.processIdentifier, $0.port) }, handsets: HandsetFile.look()?.handsets.count
            ))
            return
        }
        guard let file = running else {
            print("No helper is running on this Mac.")
            return
        }
        print("The helper is running as process \(file.processIdentifier), on port \(file.port).")
        print(
            "Version \(RemoteServer.helperVersion)" + (RemoteServer.helperBuild.map { " (build \($0))" } ?? "")
                + (RemoteServer.helperCommit.map { ", built from \($0)." } ?? ".")
        )
        print("Its certificate's SHA-256: \(file.certificate)")
        print("Check number that an older app shows after a typed code: \(Fingerprint.checkNumber(forCertificate: file.certificate))")
        print(HandsetFile.look().map { "Remotes paired: \($0.handsets.count)" } ?? AtTheMac.handsetsUnread)
    }

    /// How long `home --allow` waits for the person at the Mac to answer macOS, in seconds. The
    /// question stays on the screen after that, and `home` says how it stands.
    static let leaveAwaitedFor = 300

    /// `home`: whether Home is turned on at this Mac, and macOS's leave for Apple Music. With
    /// `--allow` it is turned on, and macOS's answer is waited for when macOS asks. With `--off` it
    /// is turned off. It ends the program with 2 when it was to be turned on and cannot be given.
    static func home(_ arguments: inout [String]) throws {
        let allow = flag("--allow", in: &arguments)
        let off = flag("--off", in: &arguments)
        let check = flag("--check", in: &arguments)
        guard [allow, off, check].filter({ $0 }).count <= 1 else { throw Problem("home takes one of --allow, --off and --check.") }
        try only(0, arguments, for: "home")
        let client = try local()
        defer { client.close() }
        if check {
            let state = try client.request(["type": "homeLeave"])
            let on = state["on"] as? Bool == true
            let leave = state["leave"] as? String ?? ""
            let asking = state["asking"] as? Bool == true
            let apple = knownToApple(client)
            if json {
                print(AtTheMac.home(on: on, leave: leave, asking: asking, apple: apple))
            } else {
                print(apple.known ? "Apple knows the helper, and gives it what Home takes." : (apple.says ?? "Apple did not answer."))
            }
            if !apple.known {
                client.close()
                exit(2)
            }
            return
        }
        var request: [String: Any] = ["type": "homeLeave"]
        if allow { request["allow"] = true }
        if off { request["allow"] = false }
        var state = try client.request(request)
        if allow, state["asking"] as? Bool == true {
            if !json {
                print("macOS is asking, on this Mac's screen, whether RateCue Remote Helper may use Apple Music. Answer it there.")
            }
            var waited = 0
            while state["asking"] as? Bool == true, waited < leaveAwaitedFor {
                Thread.sleep(forTimeInterval: 1)
                waited += 1
                state = try client.request(["type": "homeLeave"])
            }
        }
        let on = state["on"] as? Bool == true
        let leave = state["leave"] as? String ?? ""
        let asking = state["asking"] as? Bool == true
        if json {
            print(AtTheMac.home(on: on, leave: leave, asking: asking))
        } else if !on {
            print("Apple Music's Home is turned off. Nothing is asked of Apple for it.")
            if !off { print("To turn it on: ratecue-remote-helper home --allow") }
        } else {
            switch (leave, asking) {
            case ("allowed", _):
                print("Apple Music's Home is turned on, and macOS lets the helper use Apple Music.")
                print("A remote's Apple Music list shows Home. To turn it off: ratecue-remote-helper home --off")
            case ("notAsked", true):
                print("Apple Music's Home is turned on. macOS is still asking on this Mac's screen, and nothing is asked of Apple until it is answered.")
            case ("notAsked", false):
                print("Apple Music's Home is turned on, and macOS has not said whether the helper may use Apple Music.")
                print("To have macOS ask: ratecue-remote-helper home --allow")
            case ("refused", _):
                print("Apple Music's Home is turned on, and macOS has not let the helper use Apple Music. Nothing is asked of Apple.")
                print("It is allowed in System Settings, Privacy & Security, under Media & Apple Music.")
            case ("restricted", _):
                print("Apple Music's Home is turned on, and this Mac is set to let no program use Apple Music.")
            default:
                print("The helper did not say how it stands.")
            }
        }
        if allow, !(on && leave == "allowed") {
            client.close()
            exit(2)
        }
    }

    /// Asks the running helper to ask Apple, afresh, whether it knows the helper. `says` has the
    /// helper's words when it does not, or when Apple was not asked.
    static func knownToApple(_ client: RemoteClient) -> (known: Bool, says: String?) {
        do {
            return (try client.request(["type": "homeCheck"], timeout: 45)["known"] as? Bool == true, nil)
        } catch let RemoteClient.Failure.refused(_, message, _) {
            return (false, message)
        } catch {
            return (false, "The helper did not answer: \(error)")
        }
    }

    /// `stations`: the stations of Apple Music kept at this Mac for the remotes. With `--add` one is
    /// kept, by its link, and with `--remove` one is taken off the list. The helper reads the file
    /// at each asking, so nothing is said to it.
    static func stations(_ arguments: inout [String]) throws {
        let name = value(of: "--name", in: &arguments)
        let link = value(of: "--add", in: &arguments)
        let number = value(of: "--remove", in: &arguments)
        guard arguments.isEmpty, link == nil || number == nil, name == nil || link != nil else {
            throw Problem("stations takes --add with a link, and --name with it, or --remove with a number.")
        }
        var (kept, problem) = StationsFile.read()
        // A file that cannot be read may hold what somebody would miss, so it is not written over.
        if let problem { throw Problem("\(problem) Move that file away, from \(StationsFile.url.deletingLastPathComponent().path), to begin a new list.") }
        if let link {
            guard let id = StationID.read(link), let station = KeptStation(id: id, title: name) else {
                throw Problem("That is no link to a station of Apple Music. One looks like https://music.apple.com/us/station/a-name/ra.123456789")
            }
            guard kept.keep(station) else { throw Problem("\(KeptStations.most) stations are kept already. Take one off the list first.") }
            try StationsFile.write(kept)
        } else if let number {
            guard let place = Int(number), kept.remove(number: place) != nil else { throw Problem("No station is kept at number \(number).") }
            try StationsFile.write(kept)
        }
        if json {
            print(AtTheMac.stations(kept))
            return
        }
        if kept.stations.isEmpty {
            print("No station is kept for the remotes. To keep one: ratecue-remote-helper stations --add <link>")
            return
        }
        for (place, station) in kept.stations.enumerated() { print("\(place + 1)  \(station.title)") }
        print("A remote shows \(kept.stations.count == 1 ? "it" : "them") first on its Home the next time it asks.")
    }

    /// `updates`: whether a newer helper is released and which app is the newest, as the running
    /// helper finds it. With `--off` and `--on` the check is turned off and on first. It ends the
    /// program with 2 when the check is on and the releases could not be looked at.
    static func updates(_ arguments: inout [String]) throws {
        let now = flag("--now", in: &arguments)
        let off = flag("--off", in: &arguments)
        let on = flag("--on", in: &arguments)
        guard [now, off, on].filter({ $0 }).count <= 1 else { throw Problem("updates takes one of --now, --off and --on.") }
        try only(0, arguments, for: "updates")
        let client = try local()
        defer { client.close() }
        var request: [String: Any] = ["type": "updatesSwitch"]
        if off { request["on"] = false }
        if on { request["on"] = true }
        guard try client.request(request)["on"] as? Bool == true else {
            if json {
                print(AtTheMac.updates(on: false, found: nil))
            } else {
                print("The check for updates is turned off. Nothing is asked of GitHub.")
                print("To turn it on: ratecue-remote-helper updates --on")
            }
            return
        }
        var found: [String: Any]?
        var says: String?
        do {
            found = try client.request(["type": "updates", "fresh": now], timeout: 30)["updates"] as? [String: Any]
        } catch let RemoteClient.Failure.refused(_, message, _) {
            says = message
        }
        if json {
            print(AtTheMac.updates(on: true, found: found, says: says))
        } else if let found {
            for line in UpdatesWords.lines(found) { print(line) }
            if (found["helper"] as? [String: Any])?["newer"] as? Bool == true {
                print("To install it, in a clone of the repository: sh Packaging/install-release.sh")
            }
            print("The helper asks GitHub for this project's releases when it is asked, and once a day at most. To turn that off: ratecue-remote-helper updates --off")
        } else {
            print(says ?? "The helper did not say what it found.")
        }
        if found == nil {
            client.close()
            exit(2)
        }
    }

    // MARK: What Music plays next

    /// `up-next`: whether Music tells the helper what it plays next. With `--pair` the helper is
    /// made one of Music's remotes first, where it is none yet. It ends the program with 2 when
    /// Music does not tell it.
    static func upNext(_ arguments: inout [String]) throws {
        let pairs = flag("--pair", in: &arguments)
        let opens = !flag("--no-open", in: &arguments)
        let wait = try number("--wait", in: &arguments, Double.init).map { max(0, $0) } ?? 300
        guard arguments.isEmpty else { throw Problem("up-next takes --pair, and with it --no-open and --wait <seconds>.") }
        let client = try local()
        defer { client.close() }
        var told = whatIsNext(client)
        if pairs, told.notPaired {
            let added = try pairWithMusic(client, opens: opens, wait: wait)
            told = whatIsNext(client, after: added, opens: opens)
        }
        if json {
            print(AtTheMac.upNext(tracks: told.tracks, says: told.says))
        } else if let tracks = told.tracks {
            print("Music tells the helper what it plays next: \(tracks == 0 ? "nothing now" : tracks == 1 ? "one track" : "\(tracks) tracks").")
        } else {
            print(told.says ?? "")
            if told.notPaired { print("To add it: ratecue-remote-helper up-next --pair") }
        }
        if told.tracks == nil {
            client.close()
            exit(2)
        }
    }

    /// What the running helper said when it was asked for Music's list.
    private typealias Told = (tracks: Int?, says: String?, notPaired: Bool, notOpen: Bool)

    /// Asks the running helper, as a remote does, what Music plays next, and counts it.
    private static func whatIsNext(_ client: RemoteClient) -> Told {
        do {
            let list = try client.request(["type": "upNext"], timeout: 15)["upNext"] as? [String: Any]
            return ((list?["tracks"] as? [Any])?.count ?? 0, nil, false, false)
        } catch let RemoteClient.Failure.refused(code, message, _) {
            return (nil, message, code == ErrorCode.musicNotPaired.rawValue, code == ErrorCode.musicNotRunning.rawValue)
        } catch {
            return (nil, "The helper did not answer about what Music plays next.", false, false)
        }
    }

    /// The same, asked when a pairing with Music is over, and said how it went. Music was open when
    /// the passcode was shown. Where it is not open any more it has quit, which Music 1.7.3 does
    /// when its OK is pressed with a key: that is said, and Music is opened again where this command
    /// may open things, since it knows the helper by then if the passcode was typed.
    private static func whatIsNext(_ client: RemoteClient, after added: Bool, opens: Bool) -> Told {
        func say(_ line: String) { if !json { print(line) } }
        var told = whatIsNext(client)
        // A Music that is going down gives no answer at first, and is not open a moment later.
        let downBy = Date().addingTimeInterval(added ? 5 : 0)
        while told.tracks == nil, !told.notOpen, Date() < downBy {
            Thread.sleep(forTimeInterval: 0.5)
            told = whatIsNext(client)
        }
        guard told.notOpen else {
            if !added { say("The passcode was not typed in Music, and nothing was changed.") }
            return told
        }
        guard opens else {
            told.says = MusicPairingWords.musicQuit + " Open Music, and ask again."
            return told
        }
        say(MusicPairingWords.musicQuit)
        say("Opening Music again, behind what is in front.")
        open(["-g", "-a", "Music"])
        let openBy = Date().addingTimeInterval(30)
        while told.notOpen || (told.tracks == nil && !told.notPaired), Date() < openBy {
            Thread.sleep(forTimeInterval: 1)
            told = whatIsNext(client)
        }
        return told
    }

    /// Has the helper make itself known to Music, shows its passcode with what to do, and waits for
    /// the person at the Mac to type it there. False when Music did not take the helper.
    private static func pairWithMusic(_ client: RemoteClient, opens: Bool, wait: Double) throws -> Bool {
        func pairing(_ fields: [String: Any] = [:]) throws -> [String: Any] {
            try client.request(fields.merging(["type": "musicPairing"]) { $1 })["musicPairing"] as? [String: Any] ?? [:]
        }
        var standing = try pairing(["open": true])
        let (name, passcode) = (standing["name"] as? String ?? "", standing["passcode"] as? String ?? "")
        let how = standing["how"] as? String ?? MusicPairingWords.how(name: name, passcode: passcode)
        if json {
            print(AtTheMac.musicPairing(standing.merging(["how": how]) { $1 }))
        } else {
            print("Music tells what it plays next to the remotes it knows, and has to be told of this one once.")
            print(how)
        }
        // Whoever is at the Mac need not have this command in front of them, so Music comes to the
        // front and the passcode is shown over it, with what to do.
        var note: ScreenNote?
        if opens {
            open(["-a", "Music"])
            note = ScreenNote(title: MusicPairingWords.inShort(passcode: passcode), text: how + " This is done once.")
        }
        defer { note?.close() }
        let until = Date().addingTimeInterval(wait)
        while standing["open"] as? Bool == true, Date() < until {
            Thread.sleep(forTimeInterval: 0.5)
            standing = try pairing()
        }
        if standing["open"] as? Bool == true { standing = try pairing(["open": false]) }
        let added = standing["added"] as? Bool == true
        if added, !json { print("Music has taken the helper for one of its remotes. Click its OK with the mouse, and do not press Return.") }
        // Music shows its OK now, and the note is what says to click it. It stays that long.
        if added, note != nil { Thread.sleep(forTimeInterval: noteStaysAfterThePasscode) }
        return added
    }

    /// How long the note stays on the screen once Music has taken the helper, in seconds.
    static let noteStaysAfterThePasscode = 10.0

    // MARK: Setting up

    /// Runs a program of the system and waits for it. Used to open System Settings and Music.
    static func open(_ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }

    /// `setup`: after an install, everything the helper needs from macOS is brought up in turn, as
    /// far as a program can bring it, and what is left for the person at the Mac is said. It ends
    /// the program with 2 when something is left.
    static func setup(_ arguments: inout [String]) throws {
        let opens = !flag("--no-open", in: &arguments)
        let wantsHome = !flag("--no-home", in: &arguments)
        let wantsUpNext = !flag("--no-up-next", in: &arguments)
        let wait = try number("--wait", in: &arguments, Double.init).map { max(0, $0) } ?? 300
        try only(0, arguments, for: "setup")
        func say(_ line: String) { if !json { print(line) } }

        // The helper itself. After an install the launch agent has just been told to start it.
        var connected: RemoteClient?
        let startedBy = Date().addingTimeInterval(20)
        while connected == nil {
            do {
                connected = try local()
            } catch {
                guard Date() < startedBy else { throw error }
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        guard let client = connected else { return }
        defer { client.close() }
        say("The helper is running.")

        // Music. A client that has said hello has the helper look at Music, and that look is what
        // has macOS ask whether the helper may control it.
        var music = "notAnswering"
        var openedMusic = false
        var saidToAllow = false
        let musicBy = Date().addingTimeInterval(wait)
        while true {
            let state = try client.request(["type": "state"])["state"] as? [String: Any] ?? [:]
            let fields = state["music"] as? [String: Any] ?? [:]
            let notices = state["notices"] as? [String] ?? []
            if fields["running"] as? Bool == false {
                music = "notRunning"
                if opens, !openedMusic {
                    openedMusic = true
                    say("Music is not open. Opening it, behind what is in front, so that macOS can ask about it.")
                    open(["-g", "-a", "Music"])
                }
            } else if fields["allowed"] as? Bool == false {
                music = "refused"
                break
            } else if state.isEmpty || notices.contains("musicNotAnswering") {
                music = "notAnswering"
                if !saidToAllow {
                    saidToAllow = true
                    say("Music has not answered yet. If macOS is asking whether RateCue Remote Helper may control Music, allow it.")
                }
            } else {
                music = "allowed"
                break
            }
            guard Date() < musicBy else { break }
            Thread.sleep(forTimeInterval: 1)
        }
        switch music {
        case "allowed": say("macOS lets the helper control Music.")
        case "refused": say("macOS has not let the helper control Music. Allow it in System Settings, Privacy & Security, Automation: Music, under RateCue Remote Helper.")
        case "notRunning": say("Music is not open, so macOS has not been asked about it. Open Music and run this again.")
        default: say("Music is still not answering. macOS's question may be waiting on this Mac's screen.")
        }

        // Music's window, for Play Next. macOS puts no question for it, so the place is opened.
        var window = try client.request(["type": "windowAccess"])["allowed"] as? Bool == true
        if !window {
            say("")
            say("Play Next takes one more access, to Music's window, and macOS does not ask for it: it is given in System Settings.")
            if opens {
                open([WindowAccess.settingsURL.absoluteString])
                say("System Settings is open at the place. There:")
            } else {
                say("In System Settings, Privacy & Security:")
            }
            for (number, step) in WindowAccess.steps.enumerated() { say("  \(number + 1). \(step)") }
            let windowBy = Date().addingTimeInterval(wait)
            while !window, Date() < windowBy {
                Thread.sleep(forTimeInterval: 2)
                window = try client.request(["type": "windowAccess"])["allowed"] as? Bool == true
            }
        }
        say(window ? "macOS lets the helper use Music's window. Play Next is ready." : "The helper does not have the access to Music's window yet. Everything but Play Next works without it.")

        // What Music plays next. It tells that to the remotes it knows, and the helper is made one of
        // them here, unless it was said not to be.
        var upNext: Bool?
        var upNextSays: String?
        if wantsUpNext, music == "allowed" {
            var told = whatIsNext(client)
            if told.notPaired {
                say("")
                let added = try pairWithMusic(client, opens: opens, wait: wait)
                told = whatIsNext(client, after: added, opens: opens)
            }
            upNext = told.tracks != nil
            upNextSays = told.says
            say(upNext == true ? "Music tells the helper what it plays next. Up Next is ready." : "\(told.says ?? "") Everything but Up Next works without it.")
        }

        // Apple Music's Home is not turned on here. Apple does not know this helper yet and gives it none, so macOS would ask somebody
        // about it for nothing. Until Dec 29, 2026 it was turned on, and what nobody at the Mac can mend was among what is left to do.
        var home: (on: Bool, leave: String, apple: Bool?, says: String?)?
        // True once Apple is found to know the helper. What keeps Home from the remotes then is at this Mac.
        var appleKnows = false
        if wantsHome {
            let state = try client.request(["type": "homeLeave"])
            if state["on"] as? Bool == true {
                home = (true, state["leave"] as? String ?? "", nil, nil)
            } else {
                say("Apple Music's Home is left off: Apple does not know this helper yet, and gives it none. Searching Apple Music works without it.")
            }
            if home?.leave == "allowed" {
                say("Apple Music's Home is turned on. To turn it off: ratecue-remote-helper home --off")
                // Apple is asked afresh whether it knows the helper, and then for Home once, as a
                // remote would ask, so that what Apple answers is said here and not first on a
                // remote. A refusal the helper was given a moment ago does not answer in Apple's
                // place. What Home holds is counted and not shown.
                let known = knownToApple(client)
                appleKnows = known.known
                do {
                    if !known.known { throw RemoteClient.Failure.refused(code: "homeUnavailable", message: known.says ?? "Apple did not answer.", fields: [:]) }
                    let given = try client.request(["type": "home"], timeout: 45)["home"] as? [String: Any]
                    // With a station kept here there is an answer whatever Apple says, and the note
                    // in it is why Apple's part is missing.
                    if let note = given?["note"] as? String { throw RemoteClient.Failure.refused(code: "homeUnavailable", message: note, fields: [:]) }
                    let sections = (given?["sections"] as? [[String: Any]] ?? []).filter { $0["kept"] as? Bool != true }
                    let lines = sections.reduce(0) { $0 + (($1["items"] as? [Any])?.count ?? 0) }
                    home?.apple = true
                    say("Apple gave Home: \(sections.count) sections, \(lines) lines. A remote's Apple Music list shows it.")
                } catch let RemoteClient.Failure.refused(_, message, _) {
                    home?.apple = false
                    home?.says = message
                    say("Apple gave no Home. \(message)")
                    say("That is not mended at this Mac. The helper asks Apple again each time a remote asks for Home, and needs no restart for it.")
                } catch {
                    home?.apple = false
                    home?.says = "The helper did not answer about Home: \(error)"
                    say(home?.says ?? "")
                }
            } else if home != nil {
                say("Apple Music's Home is turned on, and macOS has not let the helper use Apple Music (\(home?.leave ?? "")). ratecue-remote-helper home says how it stands.")
            }
        }

        // The remotes. Whether one on the network reaches the helper is not something this command
        // can look at: macOS does not say how the local network stands. A remote that is connected
        // shows it, and so the count is given. While the helper cannot say which are paired it opens no pairing.
        var handsets: (paired: Int, connected: Int)?
        var handsetsProblem: String?
        do {
            let list = try client.request(["type": "handsets"])["handsets"] as? [[String: Any]] ?? []
            let (paired, connected) = (list.count, list.filter { $0["connected"] as? Bool == true }.count)
            handsets = (paired, connected)
            say("")
            if connected > 0 {
                say("\(connected) of \(paired) paired remote\(paired == 1 ? "" : "s") is connected now: the network reaches the helper.")
            } else if paired > 0 {
                say("\(paired) remote\(paired == 1 ? " is" : "s are") paired, and none is connected now. Not looked at: whether a remote on the network reaches this helper. Open the remote, and run this again to see it connected.")
            } else {
                say("No remote is paired. Not looked at: whether a remote on the network reaches this helper, which the first pairing shows.")
            }
        } catch let RemoteClient.Failure.refused(_, message, _) {
            handsetsProblem = message
        } catch {
            handsetsProblem = "The helper did not say which remotes are paired: \(error)."
        }

        let homeAtStake = appleKnows ? home : nil
        let ready = music == "allowed" && handsetsProblem == nil && window && upNext != false
            && (homeAtStake.map { $0.on && $0.leave == "allowed" && $0.apple == true } ?? true)
        if json {
            print(AtTheMac.setup(
                music: music, window: window, upNext: upNext, home: home, handsets: handsets, handsetsProblem: handsetsProblem, ready: ready
            ))
        } else {
            say("")
            for line in AtTheMac.setupEnding(
                music: music, window: window, upNext: upNext, upNextSays: upNextSays, home: homeAtStake, handsetsProblem: handsetsProblem
            ) { say(line) }
        }
        if !ready {
            client.close()
            exit(2)
        }
    }

    // MARK: Small things

    struct Problem: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    /// The running helper's log, which it keeps and trims itself. The commands of the person at the
    /// Mac say what they have to say on the terminal.
    nonisolated(unsafe) static var logFile: HelperLog?

    static func log(_ line: String) {
        if let logFile {
            logFile.write(line)
        } else {
            FileHandle.standardError.write(Data("\(line)\n".utf8))
        }
    }

    static func value(of name: String, in arguments: inout [String]) -> String? {
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        let value = arguments[index + 1]
        arguments.removeSubrange(index...(index + 1))
        return value
    }

    /// The same, where an option with nothing after it is no word to pass over.
    static func option(_ name: String, in arguments: inout [String]) throws -> String? {
        guard let value = value(of: name, in: &arguments) else {
            if arguments.contains(name) { throw Problem("\(name) needs a value. Nothing was done.") }
            return nil
        }
        return value
    }

    /// The number after an option. One that is none is not passed over for the usual one: whoever typed it meant something by it.
    static func number<Number>(_ name: String, in arguments: inout [String], _ read: (String) -> Number?) throws -> Number? {
        guard let value = try option(name, in: &arguments) else { return nil }
        guard let number = read(value) else { throw Problem("\(name) takes a number, and \"\(value)\" is not one. Nothing was done.") }
        return number
    }

    /// Holds what is left of a command's words against how many it takes, before anything is asked of anybody, as `remotectl`
    /// does. Until Dec 29, 2026 what a command did not know was passed over, and the command ran.
    static func only(_ most: Int, _ arguments: [String], for command: String) throws {
        if let option = arguments.first(where: { $0.hasPrefix("-") }) {
            throw Problem("\(command) has no option \(option), or has it once. Nothing was done. Run ratecue-remote-helper --help.")
        }
        guard arguments.count > most else { return }
        throw Problem("\(command) takes \(most == 0 ? "no word" : "one word") after it, and \"\(arguments[most])\" is one too many. Nothing was done.")
    }

    static func flag(_ name: String, in arguments: inout [String]) -> Bool {
        guard let index = arguments.firstIndex(of: name) else { return false }
        arguments.remove(at: index)
        return true
    }
}
