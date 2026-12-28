// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform

/// `remotectl`: the command-line client of the helper. It does what a handset can, over the same
/// protocol. Under `direct` and `trial` it still talks to Music itself, as it did in milestone M1.
@main
enum RemoteCtl {
    static let usage = """
        remotectl: a command-line remote for Apple Music, through the helper

        Usage: remotectl <command>

        Through the helper: the one running on this Mac, or with --paired the one this Mac's
        remotectl has paired with, found on the home network as a handset finds it.
          state                              What is playing, the format RateCue shows, and the notices.
          watch [<seconds>]                  Print each event the helper sends, for 60 seconds or as given.
          play | pause | playpause | next | back | previous
                                             Send Music the one command.
          seek <seconds>                     Move within the track.
          search <text> [--albums | --artists] [--library] [--limit <n>]
                                             Search Apple Music's catalog, or the library, for songs,
                                             for albums or for artists.
          album <album id>                   List a catalog album's tracks.
          artist <artist id>                 List the albums of an artist of Apple Music, by the id
                                             a search with --artists gave.
          playlists                          List the listener's own playlists.
          home                               List Home: the stations kept at the helper's Mac, and what
                                             Apple Music has picked for the account there, as the helper
                                             has it. An album's id is the one `album` and `choose` take,
                                             and a station's the one `choose-station` takes.
          updates [--fresh]                  Say whether a newer helper is released, and which app is
                                             the newest, as the helper found it within the last day.
                                             With --fresh the helper looks now.
          playlist <id> [--offset <n>] [--limit <n>] [--fresh]
                                             List the tracks of one of the listener's playlists.
                                             A line says when Music passes the track over: its tick
                                             is off in the library, or Music has no file for it.
          library <artists|albums|songs|genres|composers> [--artist <name>] [--album <title>]
                  [--genre <name>] [--composer <name>] [--offset <n>] [--limit <n>] [--fresh]
                                             List the library, or the part of it the names given narrow
                                             it to. Each line begins with the options that open it.
          choose <album id> [<track id>]     Play a catalog album, or one track of it.
          choose-library <id>                Play a library track by the id a list or a search gave.
          choose-playlist <id> [<track id> <place>]
                                             Play one of the listener's playlists, or the track that
                                             the playlist's list gave with that place. The playlist
                                             plays on from its top, and from that track. Where Music
                                             does not know the helper as one of its remotes, a track
                                             further down plays by itself, and Music stops after it.
                                             A playlist from its top takes --shuffle, which plays
                                             it in an order of Music's making. Every other choice
                                             turns Music's shuffle off.
          choose-station <id or link>        Play a station of Apple Music. Music's shuffle is left alone.
          shuffle <on|off>                   Turn Music's shuffle on or off.
          repeat <off|one|all>               Set Music's repeat.
          favorite <on|off>                  Mark the playing track as a favourite of the listener's,
                                             or take the mark off. `state` says how it stands.
          add-to-playlist <id>               Add the playing track to one of the listener's playlists,
                                             by the identifier `playlists` gives. That list says which
                                             take a track.
          choose-next <album id> <track id>  Put a catalog track after the one that plays.
          choose-next-library <id>           Put a library track after the one that plays.
          choose-next-playlist <id> <track id> <place>
                                             Put a track of a playlist after the one that plays.
                                             All three say so and ask first where that makes the music
                                             louder at once: Music can turn a station's track down, and
                                             a track put next ends that. With --louder they say it and
                                             do not ask.
          open-music                         Open Music on the helper's Mac when it is not open, behind
                                             what is in front there, and wait until it answers. Nothing
                                             is played.
          up-next                            List what Music has lined up after the track that plays,
                                             the next one first. A track that was put next says so,
                                             and so does one that Music picked itself.
          lyrics [--words]                   Say how many lines of lyrics there are for the track that
                                             plays, whether each has its time, and who has them. With
                                             --words the lyrics are printed. Where the helper has not
                                             looked them up yet it asks LRCLIB, a free service on the
                                             web, and sends it the track's title, artist, album and
                                             length.
          artwork <file.jpg> [--size <n>]    Save the current track's picture, <n> pixels across at
                                             most: \(Wire.usualPicture) unless given, and up to \(Wire.pictureSizes.upperBound).
          cover <album id> <file.jpg> [--size <n>]
                                             Save the cover a list shows for an album of Apple Music,
                                             which the helper has from Apple. Music is not asked. It
                                             is 300 pixels across unless given, and up to \(Wire.pictureSizes.upperBound).
                                             The name that `up-next --json` has for a line's cover
                                             does as well.
          volume <percent>                   Set Music's volume. Only 100 is accepted.
          raw <json>                         Send any request as written, and print the answer.

        Pairing, as a handset does it:
          helpers                            List the helpers found on the home network.
          pair <link or code> [--name <name>] [--host <address> --port <n>]
                                             Pair with a helper whose Mac has a pairing open: with the
                                             link its QR code holds, or with the six-digit code.
          unpair                             Forget the helper this Mac paired with.

        Without the helper:
          direct now | counts | picture      Music itself, as in milestone M1: what it plays and how
                                             it is set; how many tracks, streams and playlists the
                                             library has; the playing track's picture, asked for
                                             as the helper asks.
          direct changes [<seconds>]         Look at Music closely as it goes from one track to the
                                             next, for ten minutes or as given, and print what it
                                             says of its state and the position. It names no track,
                                             and sends Music nothing.
          direct alert                       Whether Music is showing an alert of its own, where it
                                             plays nothing it is sent. Music is asked nothing.
          direct search <text> [--limit <n>] | direct album <album id>
                                             Apple's search service, with no helper between.
          direct play <album id> [<track id>] [--settle <seconds>]
                                             Play a catalog album, or one track of it.
          direct pause | stop | next | back | repeat <off|one|all>
                                             Send Music the one command, or set its repeat.
          direct library <list> [--count] | direct playlists [--count] | direct playlist <id> [--count]
                                             Read the library, the list of playlists or a playlist
                                             from Music as the helper does, with the time it took,
                                             and say how many tracks Music passes over and, for a
                                             playlist, at which places. The library takes the
                                             options `library` takes. With --count only the counts
                                             are printed, and no title. Nothing is played.
          direct look track <id> | direct look playlist <id> [<track id>]
                                             Ask Music what the helper asks before it stops Music
                                             for a choice: how many tracks there are to play.
          direct choose-playlist <id> [<track id> <place>] [--next]
                                             Play a playlist, or play it from one of its tracks, as
                                             the helper does. --next sends one skip two seconds
                                             after the track is heard and says whether Music went
                                             on to another track. It names no track.
          trial prepare <queries.json> <plan.json>
          trial run <plan.json> <record.json> [--listen <seconds>] [--settle <seconds>] [--items <n,n,…>]
                                             The trials of M1 and M4: play every item of a plan for a
                                             moment, or the items named, and record what Music did and
                                             what RateCue's status showed of the track and the device.

        `--json` is for a program: each line that is printed is one JSON object, the helper's reply as it came
        and each event after it. What is refused, and what is asked first, is written beside that.
        `choose`, the transport commands, `direct play`, `direct choose-playlist` and `trial run`
        make Music play.
        `favorite` changes the listener's library, and the account's favourites with it.
        `add-to-playlist` changes one of the listener's playlists, and may add the track to the library.
        `shuffle` and every choice but a station change Music's shuffle setting. `repeat` and `direct repeat` set
        Music's repeat, and a choice made while Music repeats one track turns that repeat off.
        `choose-next` and its two kin change what Music plays after the current track, and Music's
        window with it.
        `--country <cc>` sets the store for `direct` and `trial`, `us` by default.
        A word too many, a number that is none, and an option that a command does not have are refused, and
        nothing is asked of the helper or of Music. With `--help` among its words it prints this and does nothing.
        """

    static func main() {
        // Each line is written as it is printed, also when the output goes to a file or a pipe.
        setvbuf(stdout, nil, _IOLBF, 0)
        var arguments = Array(CommandLine.arguments.dropFirst())
        do {
            let country = try option("--country", in: &arguments) ?? "us"
            usePairing = flag("--paired", in: &arguments)
            printsJSON = flag("--json", in: &arguments)
            // Asked for help anywhere among its words, it says what there is and does nothing else.
            guard let command = arguments.first, !arguments.contains("--help"), !arguments.contains("-h") else {
                print(usage)
                return
            }
            arguments.removeFirst()
            switch command {
            case "help": print(usage)
            case "helpers":
                try only(0...0, arguments, for: command)
                helpers()
            case "pair": try pair(&arguments)
            case "unpair":
                try only(0...0, arguments, for: command)
                try? FileManager.default.removeItem(at: ClientPairing.url)
                print("This Mac's pairing is forgotten. The helper still lists it until it is removed there.")
            case "direct": try Direct.command(&arguments, country: country)
            case "trial": try Trial.command(&arguments, country: country)
            default: try throughHelper(command, &arguments)
            }
        } catch {
            FileHandle.standardError.write(Data("remotectl: \(error)\n".utf8))
            exit(1)
        }
    }

    // MARK: Through the helper

    static func throughHelper(_ command: String, _ arguments: inout [String]) throws {
        var request: [String: Any]
        var afterReply: (([String: Any], RemoteClient) throws -> Void)?
        // A playlist from its top can be asked for shuffled, and nothing else can. The word is not
        // passed over for another choice, which would then play in its order unremarked.
        let shuffled = flag("--shuffle", in: &arguments)
        guard !shuffled || command == "choose-playlist" else { throw Problem("--shuffle is for choose-playlist, with a playlist's id alone.") }
        let louder = flag("--louder", in: &arguments)
        guard !louder || command.hasPrefix("choose-next") else { throw Problem("--louder is for choose-next and its two kin.") }
        printsWords = flag("--words", in: &arguments)
        guard !printsWords || command == "lyrics" else { throw Problem("--words is for lyrics.") }
        // Each command holds its words against how many it takes before anything is asked of anybody: `only` has why.
        switch command {
        case "state":
            try only(0...0, arguments, for: command)
            request = ["type": "state"]
        case "watch":
            try only(0...1, arguments, for: command)
            if let given = arguments.first, Double(given) == nil { throw Problem("watch takes a number of seconds, and \"\(given)\" is not one.") }
            request = ["type": "state"]
        case "play", "pause", "playpause", "next", "back", "previous":
            try only(0...0, arguments, for: command)
            request = ["type": "transport", "action": command]
        case "seek":
            try only(1...1, arguments, for: command)
            guard let position = arguments.first.flatMap(Double.init) else { throw Problem("seek needs a number of seconds.") }
            request = ["type": "transport", "action": "seek", "position": position]
        case "search":
            let albums = flag("--albums", in: &arguments)
            let artists = flag("--artists", in: &arguments)
            let library = flag("--library", in: &arguments)
            guard !(albums && artists) else { throw Problem("search takes --albums or --artists, and not both.") }
            let limit = try whole("--limit", in: &arguments) ?? 10
            try only(0...Int.max, arguments, for: command)
            request = [
                "type": "search", "text": arguments.joined(separator: " "), "scope": library ? "library" : "catalog",
                "kind": artists ? "artists" : albums ? "albums" : "songs", "limit": limit
            ]
        case "album":
            try only(1...1, arguments, for: command)
            guard let albumID = arguments.first.flatMap(Int.init) else { throw Problem("album needs an album id.") }
            request = ["type": "album", "album": ["source": "catalog", "albumId": albumID]]
        case "artist":
            try only(1...1, arguments, for: command)
            guard let artistID = arguments.first.flatMap(Int.init) else { throw Problem("artist needs an artist's id, which a search with --artists gives.") }
            request = ["type": "artist", "artist": ["source": "catalogArtist", "artistId": artistID]]
        case "playlists":
            try only(0...0, arguments, for: command)
            request = ["type": "playlists"]
        case "up-next":
            try only(0...0, arguments, for: command)
            request = ["type": "upNext"]
        case "open-music":
            try only(0...0, arguments, for: command)
            request = ["type": "openMusic"]
            afterReply = followOpening
        case "home":
            try only(0...0, arguments, for: command)
            request = ["type": "home"]
        case "updates":
            request = flag("--fresh", in: &arguments) ? ["type": "updates", "fresh": true] : ["type": "updates"]
            try only(0...0, arguments, for: command)
        case "playlist":
            let page = try pageOptions(&arguments)
            try only(1...1, arguments, for: command)
            guard let id = arguments.first else { throw Problem("playlist needs a playlist's id.") }
            request = ["type": "playlist", "playlist": ["source": "playlist", "playlistId": id]].merging(page) { first, _ in first }
        case "library":
            let page = try pageOptions(&arguments)
            let within = try partOptions(&arguments)
            try only(1...1, arguments, for: command)
            guard let list = arguments.first else { throw Problem("library needs a list: artists, albums, songs, genres or composers.") }
            var fields: [String: Any] = ["type": "library", "list": list]
            if !within.isEmpty { fields["within"] = within.merging(["source": "librarySet"]) { first, _ in first } }
            request = fields.merging(page) { first, _ in first }
        case "choose":
            try only(1...2, arguments, for: command)
            guard let albumID = arguments.first.flatMap(Int.init) else { throw Problem("choose needs an album id.") }
            var item: [String: Any] = ["source": "catalog", "albumId": albumID]
            // A track that is no number is not passed over: the whole album would play in its place, which nobody asked for.
            if arguments.count == 2 {
                guard let trackID = Int(arguments[1]) else {
                    throw Problem("choose takes a track id after the album's, and \"\(arguments[1])\" is not one. Nothing was asked.")
                }
                item["trackId"] = trackID
            }
            request = ["type": "play", "item": item]
            afterReply = followPlay
        case "choose-station":
            try only(1...1, arguments, for: command)
            guard let id = arguments.first.flatMap(StationID.read) else {
                throw Problem("choose-station needs a station's id, which `home` gives, or Apple Music's link to it.")
            }
            request = ["type": "play", "item": ["source": "station", "stationId": id]]
            afterReply = followPlay
        case "choose-library":
            try only(1...1, arguments, for: command)
            guard let id = arguments.first else { throw Problem("choose-library needs an id.") }
            request = ["type": "play", "item": ["source": "library", "libraryId": id]]
            afterReply = followPlay
        case "choose-playlist":
            try only(1...3, arguments, for: command)
            guard let id = arguments.first else { throw Problem("choose-playlist needs an id.") }
            if arguments.count >= 3, let place = Int(arguments[2]) {
                request = ["type": "play", "item": ["source": "playlistTrack", "playlistId": id, "libraryId": arguments[1], "index": place]]
            } else if arguments.count > 1 {
                throw Problem("choose-playlist takes a playlist's id alone, or with a track's id and its place.")
            } else {
                request = ["type": shuffled ? "playShuffled" : "play", "item": ["source": "playlist", "playlistId": id]]
            }
            if shuffled, request["type"] as? String != "playShuffled" { throw Problem("--shuffle is for a playlist from its top.") }
            afterReply = followPlay
        case "artwork":
            let size = try whole("--size", in: &arguments) ?? Wire.usualPicture
            try only(1...1, arguments, for: command)
            guard let path = arguments.first else { throw Problem("artwork needs a file to write.") }
            request = ["type": "artwork", "ref": "", "size": size]
            afterReply = { _, _ in }
            try saveArtwork(to: path, size: size)
            return
        case "volume":
            try only(1...1, arguments, for: command)
            guard let percent = arguments.first.flatMap(Int.init) else { throw Problem("volume needs a percent.") }
            request = ["type": "musicVolume", "percent": percent]
        case "shuffle":
            try only(1...1, arguments, for: command)
            guard let word = arguments.first, ["on", "off"].contains(word) else { throw Problem("shuffle needs on or off.") }
            request = ["type": "shuffle", "on": word == "on"]
        case "favorite":
            try only(1...1, arguments, for: command)
            guard let word = arguments.first, ["on", "off"].contains(word) else { throw Problem("favorite needs on or off.") }
            // The track is named as the state names it, so that the mark goes to the track that was
            // playing when this was asked, and to no other.
            let asking = try connect()
            let state = try asking.request(["type": "state"])["state"] as? [String: Any]
            asking.close()
            guard let ref = (state?["track"] as? [String: Any])?["artwork"] as? String else { throw Problem("Music has no current track.") }
            request = ["type": "favorite", "ref": ref, "on": word == "on"]
        case "lyrics":
            try only(0...0, arguments, for: command)
            // The track is named as the state names it, as for the star. That the service may be asked is said
            // by whoever runs this, whom the help tells what is sent.
            let asking = try connect()
            let state = try asking.request(["type": "state"])["state"] as? [String: Any]
            asking.close()
            guard let ref = (state?["track"] as? [String: Any])?["artwork"] as? String else { throw Problem("Music has no current track.") }
            request = ["type": "lyrics", "ref": ref, "ask": [LRCLIBRecords.name]]
        case "add-to-playlist":
            try only(1...1, arguments, for: command)
            guard let playlist = arguments.first, LibraryEntry.isPersistentID(playlist) else {
                throw Problem("add-to-playlist needs a playlist's identifier, from: remotectl playlists")
            }
            // The track is named as the state names it, as for the star.
            let asking = try connect()
            let state = try asking.request(["type": "state"])["state"] as? [String: Any]
            asking.close()
            guard let ref = (state?["track"] as? [String: Any])?["artwork"] as? String else { throw Problem("Music has no current track.") }
            request = ["type": "addToPlaylist", "ref": ref, "playlist": ["source": "playlist", "playlistId": playlist]]
        case "repeat":
            try only(1...1, arguments, for: command)
            guard let word = arguments.first, SongRepeat(rawValue: word) != nil else { throw Problem("repeat needs off, one or all.") }
            request = ["type": "repeat", "mode": word]
        case "choose-next":
            try only(2...2, arguments, for: command)
            guard arguments.count >= 2, let albumID = Int(arguments[0]), let trackID = Int(arguments[1]) else {
                throw Problem("choose-next needs an album id and a track id.")
            }
            request = ["type": "playNext", "item": ["source": "catalog", "albumId": albumID, "trackId": trackID]]
        case "choose-next-library":
            try only(1...1, arguments, for: command)
            guard let id = arguments.first else { throw Problem("choose-next-library needs an id.") }
            request = ["type": "playNext", "item": ["source": "library", "libraryId": id]]
        case "choose-next-playlist":
            try only(3...3, arguments, for: command)
            guard arguments.count >= 3, let place = Int(arguments[2]) else {
                throw Problem("choose-next-playlist needs a playlist's id, a track's id and its place.")
            }
            request = ["type": "playNext", "item": ["source": "playlistTrack", "playlistId": arguments[0], "libraryId": arguments[1], "index": place]]
        case "cover":
            let size = try whole("--size", in: &arguments) ?? 300
            try only(2...2, arguments, for: command)
            guard arguments.count >= 2 else { throw Problem("cover needs an album id and a file to write.") }
            try saveCover(named: Int(arguments[0]).map(CoverName.name(albumID:)) ?? arguments[0], to: arguments[1], size: size)
            return
        case "raw":
            try only(1...1, arguments, for: command)
            guard let text = arguments.first, let fields = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else {
                throw Problem("raw needs a JSON object.")
            }
            request = fields
        default: throw Problem("Unknown command \"\(command)\". Run remotectl --help.")
        }

        let client = try connect()
        defer { client.close() }
        if command.hasPrefix("choose-next") { try askBeforeItGetsLouder(client, isToldTo: louder) }
        let reply = try client.request(request, onEvent: { printEvent($0) })
        if command == "watch" {
            if printsJSON { printLine(reply) } else { printJSON(reply["state"] ?? reply) }
            let seconds = arguments.first.flatMap(Double.init) ?? 60
            let until = Date().addingTimeInterval(seconds)
            while Date() < until, let event = client.nextEvent(timeout: until.timeIntervalSinceNow) { printEvent(event) }
            return
        }
        printReply(command, reply)
        try afterReply?(reply, client)
    }

    /// Says that a track put next makes the music louder, where it does, and asks whether it is to be put next
    /// all the same: `LouderNext` has when, and in which words. With nobody at a terminal to answer, nothing is
    /// sent. It is all written beside what the command prints, which a program may read.
    static func askBeforeItGetsLouder(_ client: RemoteClient, isToldTo: Bool) throws {
        func write(_ text: String) { FileHandle.standardError.write(Data(text.utf8)) }
        let mayGo = try LouderNext.mayGo({ try client.request(["type": "state"])["state"] as? [String: Any] ?? [:] }, answer: { question in
            write("\(question.title). \(question.words)\n")
            if isToldTo { return true }
            guard isatty(STDIN_FILENO) == 1 else { throw Problem("Nothing was sent to Music. With --louder the track is put next all the same.") }
            write("\(LouderNext.answers[1])? [y/N] ")
            return ["y", "yes"].contains(readLine()?.trimmingCharacters(in: .whitespaces).lowercased() ?? "")
        })
        guard mayGo else { throw Problem("Nothing was sent to Music.") }
    }

    /// True when --json was given: a reply is printed as it came.
    nonisolated(unsafe) static var printsJSON = false

    /// True when --words was given: the lyrics themselves are printed, and not only how many lines there are.
    nonisolated(unsafe) static var printsWords = false

    /// True when --paired was given: use the pairing even when a helper runs on this Mac.
    nonisolated(unsafe) static var usePairing = false

    static func connect() throws -> RemoteClient {
        if !usePairing, HelperFile.isRunning(), let file = try? HelperFile.read() {
            let client = RemoteClient(port: file.port, trust: .pinned(file.certificate))
            do {
                try client.hello(token: file.token)
            } catch {
                client.close()
                throw Problem("The helper at port \(file.port) did not accept this client: \(error)")
            }
            return client
        }
        guard let pairing = ClientPairing.read() else {
            throw Problem(usePairing
                ? "This Mac has paired with no helper. Pair with: remotectl pair <link or code>"
                : "No helper is running on this Mac, and this Mac has paired with none.")
        }
        // As a handset does: by the helper's certificate, wherever the helper is now. Its address at
        // pairing is the fallback.
        let found = HelperBrowser.find().first { !$0.id.isEmpty && pairing.certificate.hasPrefix($0.id) }
        let address = found.flatMap { HelperBrowser.resolve($0) } ?? (pairing.host, UInt16(clamping: pairing.port))
        let client = RemoteClient(host: address.0, port: address.1, trust: .pinned(pairing.certificate))
        do {
            try client.hello(token: pairing.token)
        } catch {
            client.close()
            throw Problem("The helper \"\(pairing.helper)\" did not accept this client: \(error)")
        }
        return client
    }

    // MARK: Pairing

    static func helpers() {
        let found = HelperBrowser.find(for: 2)
        if found.isEmpty { print("No helper was found on the home network.") }
        for helper in found { print("\(helper.name)  (certificate begins \(helper.id))") }
    }

    static func pair(_ arguments: inout [String]) throws {
        let name = try option("--name", in: &arguments) ?? "remotectl on \(Host.current().localizedName ?? "a Mac")"
        let host = try option("--host", in: &arguments)
        var port: UInt16?
        if let given = try option("--port", in: &arguments) {
            guard let number = UInt16(given) else { throw Problem("--port takes a port's number, and \"\(given)\" is not one. Nothing was asked.") }
            port = number
        }
        guard !arguments.isEmpty else { throw Problem("pair needs the link or the digits that the helper's Mac shows.") }
        if let option = arguments.first(where: { $0.hasPrefix("--") }) { throw Problem("pair has no option \(option), or has it once. Nothing was asked.") }
        // The digits may come with the spaces they are shown with, and so as several arguments.
        let offered = arguments.joined(separator: " ")

        if let link = PairingLink(text: offered) {
            // The link names the helper's certificate, so no other is accepted.
            let client = RemoteClient(host: link.host, port: UInt16(link.port), trust: .pinned(link.certificate))
            defer { client.close() }
            let reply = try client.request(["type": "pair", "secret": link.secret, "name": name], timeout: 10)
            guard let token = reply["token"] as? String else { throw Problem("The helper sent no token.") }
            try ClientPairing(helper: reply["helper"] as? String ?? "", certificate: link.certificate, token: token, host: link.host, port: link.port).write()
            print("Paired with \"\(reply["helper"] ?? "the helper")\" by its link. Its certificate was checked against the link.")
            return
        }

        guard let typed = TypedCode(typed: offered) else { throw Problem("That is neither a pairing link nor the twelve digits of a pairing.") }
        let address: (host: String, port: UInt16)
        if let host, let port {
            address = (host, port)
        } else {
            let found = HelperBrowser.find(for: 2)
            guard found.count == 1, let helper = found.first else {
                throw Problem(found.isEmpty ? "No helper was found on the home network. Give --host and --port." : "More than one helper was found. Give --host and --port.")
            }
            guard let resolved = HelperBrowser.resolve(helper) else { throw Problem("The helper \"\(helper.name)\" could not be reached.") }
            address = resolved
        }
        let client = RemoteClient(host: address.host, port: address.port, trust: typed.namesTheHelper ? .named(typed) : .anyToBeCompared)
        defer { client.close() }
        let reply: [String: Any]
        do {
            reply = try client.request(["type": "pair", "code": typed.code, "name": name], timeout: 10)
        } catch RemoteClient.Failure.closed {
            guard typed.namesTheHelper, let seen = client.seenCertificate, !typed.fits(seen) else { throw RemoteClient.Failure.closed }
            throw Problem("A digit is mistyped, or what answered is not the Mac that shows these digits. Nothing was sent to it.")
        }
        guard let token = reply["token"] as? String, let certificate = client.seenCertificate else {
            throw Problem("The helper sent no token.")
        }
        try ClientPairing(helper: reply["helper"] as? String ?? "", certificate: certificate, token: token, host: address.host, port: Int(address.port)).write()
        if typed.namesTheHelper {
            print("Paired with \"\(reply["helper"] ?? address.host)\" by the typed digits. Its certificate was checked against them.")
            return
        }
        print("Paired with \"\(reply["helper"] ?? address.host)\" by the typed code.")
        print("Check number: \(Fingerprint.checkNumber(forCertificate: certificate))")
        print("It must be the number the helper's Mac shows. If it is not, something stands between: run remotectl unpair, and remove this client at the Mac.")
    }

    /// After a `play` request is accepted: print each stage until the sequence ends.
    static func followPlay(_ reply: [String: Any], _ client: RemoteClient) throws {
        let until = Date().addingTimeInterval(90)
        while let event = client.nextEvent(timeout: until.timeIntervalSinceNow) {
            printEvent(event)
            if event["type"] as? String == "play", let stage = event["stage"] as? String, stage == "playing" || stage == "failed" {
                if stage == "failed" {
                    client.close()
                    exit(2)
                }
                return
            }
        }
        throw Problem("The helper sent no end to the play sequence within 90 seconds.")
    }

    /// After `openMusic` is accepted: wait until the state says that Music is open and answers.
    static func followOpening(_ reply: [String: Any], _ client: RemoteClient) throws {
        let began = Date()
        let until = began.addingTimeInterval(90)
        var state = try client.request(["type": "state"], onEvent: { printEvent($0) })["state"] as? [String: Any] ?? [:]
        while Date() < until {
            let music = state["music"] as? [String: Any]
            // A Music that is open and that macOS does not let the helper control answers nothing, however long it is waited for.
            // Until Dec 28, 2026 it was said to be open and to answer.
            if music?["running"] as? Bool == true, music?["allowed"] as? Bool == false {
                throw Problem("Music is open, and macOS has not let the helper control it. Allow it in System Settings, Privacy & Security, Automation: Music, under RateCue Remote Helper.")
            }
            if music?["running"] as? Bool == true, (state["notices"] as? [String])?.contains("musicNotAnswering") != true {
                let seconds = Date().timeIntervalSince(began)
                if printsJSON {
                    printLine(["type": "opened", "seconds": (seconds * 10).rounded() / 10])
                } else {
                    print("Music is open and answers, \(String(format: "%.1f", seconds)) seconds after the helper said yes.")
                }
                return
            }
            guard let event = client.nextEvent(timeout: until.timeIntervalSinceNow) else { break }
            printEvent(event)
            if event["type"] as? String == "state" { state = event }
        }
        throw Problem("The helper did not say within 90 seconds that Music is open and answers.")
    }

    static func saveArtwork(to path: String, size: Int) throws {
        let client = try connect()
        defer { client.close() }
        let state = try client.request(["type": "state"])["state"] as? [String: Any]
        guard let ref = (state?["track"] as? [String: Any])?["artwork"] as? String else {
            throw Problem("Music has no current track.")
        }
        let reply = try client.request(["type": "artwork", "ref": ref, "size": size])
        guard let encoded = reply["data"] as? String, let data = Data(base64Encoded: encoded) else {
            throw Problem("The helper sent no picture.")
        }
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
        printSaved(data, reply, to: path)
    }

    /// Saves the cover a list gives for an album of the catalog, which the helper has from Apple's
    /// image host. Music is not asked.
    static func saveCover(named name: String, to path: String, size: Int) throws {
        let client = try connect()
        defer { client.close() }
        let reply = try client.request(["type": "artwork", "ref": name, "size": size])
        guard let encoded = reply["data"] as? String, let data = Data(base64Encoded: encoded) else {
            throw Problem("The helper sent no picture.")
        }
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
        printSaved(data, reply, to: path)
    }

    /// Says that a picture was written, in words or for a program.
    static func printSaved(_ data: Data, _ reply: [String: Any], to path: String) {
        let mime = reply["mime"] as? String ?? "?"
        if printsJSON {
            printLine(["type": "saved", "bytes": data.count, "mime": mime, "file": path])
        } else {
            print("\(data.count) bytes of \(mime) written to \(path)")
        }
    }

    // MARK: Printing

    static func printReply(_ command: String, _ reply: [String: Any]) {
        if printsJSON {
            printLine(reply)
        } else if let results = (reply["results"] ?? reply["playlists"]) as? [[String: Any]] {
            for result in results { print(line(for: result)) }
            print("\(results.count) found.")
        } else if let artist = reply["artist"] as? [String: Any] {
            let albums = artist["albums"] as? [[String: Any]] ?? []
            print("\(artist["title"] ?? "")")
            for album in albums { print("  " + line(for: album)) }
            print("\(albums.count) albums.")
        } else if let album = reply["album"] as? [String: Any] {
            print("\(album["title"] ?? "") | \(album["artist"] ?? "")")
            for track in album["tracks"] as? [[String: Any]] ?? [] { print("  " + line(for: track)) }
        } else if let library = reply["library"] as? [String: Any] {
            let items = library["items"] as? [[String: Any]] ?? []
            for item in items { print(line(for: item)) }
            if let letters = library["letters"] as? [[String: Any]], !letters.isEmpty {
                print("Letters begin at number: " + letters.map { "\($0["letter"] ?? "?") \(($0["offset"] as? Int ?? 0) + 1)" }.joined(separator: ", ") + ".")
            }
            print("\(items.count) of \(library["total"] ?? "?") \(library["list"] ?? ""), from number \((library["offset"] as? Int ?? 0) + 1). Revision \(library["revision"] ?? "?").")
        } else if let playlist = reply["playlist"] as? [String: Any] {
            let tracks = playlist["tracks"] as? [[String: Any]] ?? []
            print("\(playlist["title"] ?? "")")
            for track in tracks { print("  " + line(for: track)) }
            print("\(tracks.count) of \(playlist["total"] ?? "?") tracks, from number \((playlist["offset"] as? Int ?? 0) + 1).")
        } else if let upNext = reply["upNext"] as? [String: Any] {
            let tracks = upNext["tracks"] as? [[String: Any]] ?? []
            for (place, track) in tracks.enumerated() {
                var parts = ["title", "artist", "album"].compactMap { track[$0] as? String }
                if track["putNext"] as? Bool == true { parts.append("put next") }
                if track["autoplay"] as? Bool == true { parts.append("picked by Music") }
                print("\(place + 1)  " + parts.joined(separator: " | "))
            }
            print(tracks.isEmpty ? "Nothing is lined up." : "\(tracks.count) lined up" + (upNext["more"] as? Bool == true ? ", and more after them." : "."))
        } else if let updates = reply["updates"] as? [String: Any] {
            for line in UpdatesWords.lines(updates) { print(line) }
        } else if let lyrics = reply["lyrics"] as? [String: Any] {
            let lines = lyrics["lines"] as? [[String: Any]] ?? []
            let from = lyrics["from"] as? String ?? "?"
            if printsWords {
                for line in lines { print(((line["at"] as? Double).map { String(format: "%7.2f  ", $0) } ?? "") + (line["text"] as? String ?? "")) }
            }
            if lyrics["instrumental"] as? Bool == true {
                print("Nothing is sung in this track, as \(from) has it.")
            } else if lines.isEmpty {
                print("\(from) has no lyrics for this track.")
            } else {
                print("Lines of lyrics from \(from): \(lines.count), \(lines.contains { $0["at"] != nil } ? "each with its time" : "without times").")
            }
        } else if let home = reply["home"] as? [String: Any] {
            let sections = home["sections"] as? [[String: Any]] ?? []
            var lines = 0
            for section in sections {
                let reason = (section["reason"] as? String).map { " (\($0))" } ?? ""
                print("\(section["title"] as? String ?? "")\(reason)")
                for item in section["items"] as? [[String: Any]] ?? [] {
                    lines += 1
                    var parts = [item["kind"] as? String ?? "?", item["title"] as? String ?? ""]
                    if let artist = item["artist"] as? String { parts.append(artist) }
                    if let count = item["trackCount"] as? Int { parts.append("\(count) tracks") }
                    let played = item["item"] as? [String: Any]
                    if let albumID = played?["albumId"] as? Int {
                        parts.append("album id \(albumID)")
                    } else if let stationID = played?["stationId"] as? String {
                        parts.append("station id \(stationID)")
                    } else {
                        parts.append("not played by the helper")
                    }
                    print("  " + parts.joined(separator: " | "))
                }
            }
            print("\(sections.count) sections, \(lines) lines.")
            if let note = home["note"] as? String { print(note) }
        } else if let state = reply["state"] {
            printJSON(state)
        } else {
            var rest = reply
            rest["id"] = nil
            printJSON(rest)
        }
    }

    static func line(for result: [String: Any]) -> String {
        let item = result["item"] as? [String: Any] ?? [:]
        let id: String
        switch item["source"] as? String {
        case "catalog": id = "album \(item["albumId"] ?? "?")" + (item["trackId"].map { " track \($0)" } ?? "")
        case "library": id = "library \(item["libraryId"] ?? "?")"
        case "playlist": id = "playlist \(item["playlistId"] ?? "?")"
        case "catalogArtist": id = "artist \(item["artistId"] ?? "?")"
        case "station": id = "station \(item["stationId"] ?? "?")"
        case "playlistTrack": id = "playlist \(item["playlistId"] ?? "?") \(item["libraryId"] ?? "?") \(item["index"] ?? "?")"
        case "librarySet":
            // As the options that open it, so that a line can be copied into the next command.
            id = ["artist", "album", "genre", "composer"].compactMap { key in
                (item[key] as? String).map { "--\(key) \"\($0)\"" }
            }.joined(separator: " ")
        default: id = "?"
        }
        var parts = ["\(result["title"] ?? "")"]
        if let artist = result["artist"] as? String, !artist.isEmpty { parts.append(artist) }
        if let album = result["album"] as? String { parts.append(album) }
        if let genre = result["genre"] as? String { parts.append(genre) }
        switch result["edition"] as? String {
        case "explicit"?: parts.append("explicit")
        case "clean"?: parts.append("clean version")
        default: break
        }
        if let picture = result["artwork"] as? String { parts.append("picture \(picture)") }
        if result["takesTracks"] as? Bool == true { parts.append("takes a track") }
        if let number = result["trackNumber"] { parts.append("no. \(number)") }
        if let year = result["year"] { parts.append("\(year)") }
        if let count = result["albumCount"] { parts.append("\(count) albums") }
        if let count = result["trackCount"] { parts.append("\(count) tracks") }
        if result["streamable"] as? Bool == false { parts.append("cannot be streamed") }
        switch result["passedOver"] as? String {
        case "unticked"?: parts.append("passed over: not ticked")
        case "noFile"?: parts.append("passed over: Music has no file for it")
        case let other?: parts.append("passed over: \(other)")
        case nil: break
        }
        return "\(id)  " + parts.joined(separator: " | ")
    }

    static func printEvent(_ event: [String: Any]) {
        // For a program every line is one JSON object: the event as it came. Until Dec 28, 2026 the events were printed in words with
        // --json too, between the lines of a reply that was spread over many, so that nothing could read the whole.
        guard !printsJSON else { return printLine(event) }
        switch event["type"] as? String {
        case "play":
            var text = "play: \(event["stage"] ?? "?")"
            if let track = event["track"], let of = event["of"] { text += " to track \(track) of \(of)" }
            if let message = event["message"] { text += ": \(message) (\(event["reason"] ?? "?"))" }
            print(text)
        case "state":
            let track = event["track"] as? [String: Any]
            let music = event["music"] as? [String: Any]
            let format = event["format"] as? [String: Any]
            let title = track.map { "\($0["title"] ?? "") | \($0["album"] ?? "")" } ?? "no current track"
            let position = (track?["position"] as? Double).map { String(format: " at %.1f s", $0) } ?? ""
            let star = (track?["favorite"] as? Bool).map { $0 ? " | a favourite" : " | not a favourite" } ?? ""
            let notices = (event["notices"] as? [String] ?? []).joined(separator: ", ")
            if music?["running"] as? Bool == false {
                print("state: Music is not running" + (music?["canOpen"] as? Bool == true ? ", and can be opened" : ""))
                return
            }
            if music?["allowed"] as? Bool == false {
                print("state: macOS has not let the helper control Music")
                return
            }
            let shuffle = ((music?["shuffle"] as? Bool).map { $0 ? " | shuffle on" : " | shuffle off" } ?? "")
                + ((music?["repeat"] as? String).map { " | repeat \($0)" } ?? "")
            print("state: \(music?["player"] ?? "?") | \(title)\(position)\(star) | format \(format?["text"] ?? "none") (\(format?["level"] ?? "none"))\(shuffle)" + (notices.isEmpty ? "" : " | \(notices)"))
        default:
            print(Messages.text(event))
        }
    }

    /// One JSON object on one line, which is what --json prints: a program reads it line by line.
    static func printLine(_ value: [String: Any]) { print(Messages.text(value)) }

    static func printJSON(_ value: Any) {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else {
            print(value)
            return
        }
        print(String(decoding: data, as: UTF8.self))
    }

    // MARK: Arguments

    struct Problem: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    /// Removes `name <value>` from the arguments and returns the value.
    static func option(_ name: String, in arguments: inout [String]) throws -> String? {
        guard let index = arguments.firstIndex(of: name) else { return nil }
        guard index + 1 < arguments.count else { throw Problem("\(name) needs a value.") }
        let value = arguments[index + 1]
        arguments.removeSubrange(index...(index + 1))
        return value
    }

    /// Removes `name <number>` from the arguments and returns the number. One that is no whole number is not passed over for
    /// the usual one: whoever typed it meant something by it.
    static func whole(_ name: String, in arguments: inout [String]) throws -> Int? {
        guard let value = try option(name, in: &arguments) else { return nil }
        guard let number = Int(value) else { throw Problem("\(name) takes a whole number, and \"\(value)\" is not one. Nothing was asked.") }
        return number
    }

    /// Holds what is left of a command's words against how many it takes, before anything is asked of anybody. An option that
    /// the command does not have, and a word too many, end it there: until Dec 28, 2026 both were passed over, and what was
    /// asked was not what was typed. Too few are said by the command itself, which knows what is missing.
    static func only(_ takes: ClosedRange<Int>, _ arguments: [String], for command: String) throws {
        if let option = arguments.first(where: { $0.hasPrefix("--") }) {
            throw Problem("\(command) has no option \(option), or has it once. Nothing was asked. Run remotectl --help.")
        }
        guard arguments.count > takes.upperBound else { return }
        let most = takes.upperBound == 0 ? "no word after it" : takes.upperBound == 1 ? "one word after it" : "\(takes.upperBound) words after it at the most"
        throw Problem("\(command) takes \(most), and \"\(arguments[takes.upperBound])\" is one too many. Nothing was asked.")
    }

    /// Removes --offset, --limit and --fresh from the arguments and returns them as a request's fields.
    static func pageOptions(_ arguments: inout [String]) throws -> [String: Any] {
        var fields: [String: Any] = [:]
        if let offset = try whole("--offset", in: &arguments) { fields["offset"] = offset }
        if let limit = try whole("--limit", in: &arguments) { fields["limit"] = limit }
        if flag("--fresh", in: &arguments) { fields["fresh"] = true }
        return fields
    }

    /// Removes --artist, --album, --genre and --composer from the arguments and returns the names given.
    static func partOptions(_ arguments: inout [String]) throws -> [String: Any] {
        var names: [String: Any] = [:]
        for key in ["artist", "album", "genre", "composer"] {
            if let name = try option("--\(key)", in: &arguments) { names[key] = name }
        }
        return names
    }

    /// Removes `name` from the arguments and says whether it was there.
    static func flag(_ name: String, in arguments: inout [String]) -> Bool {
        guard let index = arguments.firstIndex(of: name) else { return false }
        arguments.remove(at: index)
        return true
    }
}
