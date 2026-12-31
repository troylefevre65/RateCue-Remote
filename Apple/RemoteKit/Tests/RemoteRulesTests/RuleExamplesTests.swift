// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteTestSupport
import Testing
@testable import RemoteRules

/// The rules this package shares with the app for Android, held against the examples in `Protocol/rules`. The test of the
/// Kotlin reads the same files, so a rule that is changed on one side and not on the other fails a test.
@Suite struct RuleExamplesTests {
    /// What a rule gives for what an example has go in.
    private typealias Rule = (JSONObject) throws -> JSON

    /// Every kind of example in the file has to be known here, and every example to come out as it is written.
    private func holds(_ name: String, _ rules: [String: Rule], as same: (JSON, JSON) -> Bool = { $0 == $1 }) throws {
        let examples = try #require(try Fixtures.rule(name).list("cases")).compactMap(\.asObject)
        #expect(!examples.isEmpty)
        #expect(Set(examples.compactMap { $0.text("of") }) == Set(rules.keys), "What there are examples of, and the rules")
        for one in examples {
            guard let of = one.text("of"), let given = one.part("given"), let rule = rules[of] else { continue }
            let (wanted, gives) = (without(nulls: one["gives"] ?? .null), without(nulls: try rule(given)))
            #expect(same(wanted, gives), """
                \(of) of \(JSON.object(given).written) is to give \(wanted.written), and gives \(gives.written). \(one.text("why") ?? "")
                """)
        }
    }

    /// A field that is null and one that is not there are the same.
    private func without(nulls value: JSON) -> JSON {
        switch value {
        case let .list(values): .list(values.map(without(nulls:)))
        case let .object(fields): .object(fields.filter { $0.value != .null }.mapValues(without(nulls:)))
        default: value
        }
    }

    private func words(_ text: String?) -> JSON { text.map(JSON.text) ?? .null }
    private func whole(_ number: Int?) -> JSON { number.map(JSON.whole) ?? .null }

    /// The helper's tests read these as well: it shows what an app is to know it by.
    @Test func theTypedDigitsNameTheHelper() throws {
        func certificate(_ given: JSONObject) throws -> Fingerprint { try #require(Fingerprint(parsing: try text(given, "certificate"))) }
        try holds("typed-code", [
            "digits": { given in .text(TypedCode(code: try text(given, "code"), certificate: try certificate(given)).digits) },
            "typed": { given in
                TypedCode(typed: try text(given, "text")).map { .object(["code": .text($0.code), "namesTheHelper": .flag($0.namesTheHelper)]) } ?? .null
            },
            "fits": { given in .flag(try #require(TypedCode(typed: try text(given, "text"))).fits(try certificate(given))) }
        ])
    }

    // MARK: What goes in

    private func state(_ given: JSONObject) throws -> RemoteState { try #require(given.part("state").flatMap(RemoteState.init)) }
    private func entry(_ given: JSONObject, _ key: String = "entry") throws -> Entry { try #require(given.part(key).flatMap(Entry.init)) }
    private func upNext(_ given: JSONObject) -> UpNextListing? { given.part("upNext").flatMap(UpNextListing.init) }
    private func line(_ given: JSONObject) throws -> UpNextLine { UpNextLine(try #require(given.part("line"))) }
    private func repeats(_ given: JSONObject) -> MusicRepeat? { given.text("repeat").flatMap(MusicRepeat.init(rawValue:)) }
    private func list(_ given: JSONObject) throws -> LibraryList { try #require(given.text("list").flatMap(LibraryList.init(rawValue:))) }
    private func scope(_ given: JSONObject) throws -> SearchScope { try #require(given.text("scope").flatMap(SearchScope.init(rawValue:))) }
    private func flag(_ given: JSONObject, _ key: String) throws -> Bool { try #require(given.flag(key) as Bool?) }
    private func whole(_ given: JSONObject, _ key: String) throws -> Int { try #require(given.whole(key)) }
    private func text(_ given: JSONObject, _ key: String) throws -> String { try #require(given.text(key)) }
    /// Where the device of an example is. An example with no day in it does not say.
    private func zone(_ given: JSONObject) throws -> TimeZone { try #require(TimeZone(identifier: given.text("zone") ?? "UTC")) }

    /// A refusal, written as the helper's reply has it.
    private func error(_ given: JSONObject) throws -> RemoteError {
        let fields = try #require(given.part("error")).merging(["ok": .flag(false)]) { $1 }
        guard case let .reply(reply) = Incoming(reading: JSON.object(fields).written) else { throw Fixtures.NotThere(name: "error") }
        return try #require(reply.error)
    }

    private func event(_ given: JSONObject) throws -> PlayEvent {
        let fields = try #require(given.part("event")).merging(["type": .text("play"), "request": .whole(7)]) { $1 }
        guard case let .play(event) = Incoming(reading: JSON.object(fields).written) else { throw Fixtures.NotThere(name: "event") }
        return event
    }

    private func link(_ given: JSONObject) throws -> Link {
        let link = try #require(given.part("link"))
        return switch link.text("is") {
        case "idle": .idle
        case "looking": .looking(failures: try whole(link, "failures"), why: link.text("why"))
        case "connected": .connected(helperVersion: "0.3.10")
        case "removed": .removed
        case "unsupported": .unsupported(helperSpeaks: try #require(link.list("helperSpeaks")).compactMap(\.asWhole))
        default: throw Fixtures.NotThere(name: "link")
        }
    }

    private func found(_ given: JSONObject) throws -> UpNextFound {
        if let at = given.part("found")?.whole("at") { return .at(at) }
        return switch given.text("found") {
        case "missing": .missing
        case "notRead": .notRead
        default: throw Fixtures.NotThere(name: "found")
        }
    }

    private func passcode(_ given: JSONObject) throws -> PasscodeWatch.Shown? {
        guard let passcode = given.part("passcode") else { return nil }
        return switch passcode.text("is") {
        case "none": .nothing
        case "asked": .asked
        case "digits": .digits(try text(passcode, "digits"), name: passcode.text("name"), minutes: passcode.whole("minutes"))
        case "ranOut": .ranOut
        case "failed": .failed(try text(passcode, "words"))
        default: throw Fixtures.NotThere(name: "passcode")
        }
    }

    // MARK: The rules

    @Test func aFormatAndATimeInWords() throws {
        try holds("format-words", [
            "rate": { words(FormatWords.rate(try whole($0, "hertz"))) },
            "format": { words(FormatWords.format(try whole($0, "rateHz"), $0.whole("bitDepth"))) },
            "upNext": { words(FormatWords.upNext(try #require(try state($0).next))) },
            "device": { words(FormatWords.device(try #require(try state($0).device))) },
            "unbroken": { words(FormatWords.unbroken(try text($0, "words"))) },
            "parted": { words(FormatWords.parted(try text($0, "words"))) },
            "level": { words(FormatWords.level(try state($0))) },
            "spoken": { words(FormatWords.spoken(try state($0).format)) },
            "time": { words(FormatWords.time(try #require($0.number("seconds")))) },
            "timeSaid": { words(FormatWords.timeSaid(try #require($0.number("seconds")))) }
        ])
    }

    @Test func howATrackWasMasteredAndWhatItCostsThatMusicTurnsItDown() throws {
        try holds("loudness", ["callOut": { words(Loudness.callOut(try state($0))) }, "praises": { .flag(Loudness.praises(try state($0))) }])
    }

    @Test func whatIsAskedBeforeASongIsPutNext() throws {
        func written(_ question: LouderNext.Question?) -> JSON { question.map { .object(["title": .text($0.title), "words": .text($0.words)]) } ?? .null }
        try holds("louder-next", [
            "asks": { written(LouderNext.asks(try state($0))) },
            "asksAgain": { given in
                let before = try #require(given.part("said").flatMap(RemoteState.init))
                let said = try #require(LouderNext.asks(before))
                return written(LouderNext.asksAgain(try state(given), said: said))
            },
            "answers": { _ in .list(LouderNext.answers.map(JSON.text)) }
        ])
    }

    /// Each example is a run of things that happen, and what is so after them.
    @MainActor @Test func whatPlaysShownAlone() throws {
        try holds("presentation-watch", ["after": { given in
            let clock = HandClock()
            var isFree = true
            let watch = PresentationWatch(clock: clock, mayBegin: { isFree }, changed: {})
            for step in try #require(given.list("steps")).compactMap(\.asObject) {
                let what = try #require(step.count == 1 ? step.keys.first : nil)
                switch what {
                case "on": watch.isOn = try flag(step, what)
                case "music": watch.music(plays: try text(step, what) == "plays", hasTrack: try text(step, what) != "none")
                case "touched": watch.touched()
                case "reads": watch.reads = try flag(step, what)
                case "held": watch.isHeld = try flag(step, what)
                case "free": isFree = try flag(step, what)
                case "pass": clock.pass(try whole(step, what))
                default: throw Fixtures.NotThere(name: what)
                }
            }
            return .object(["keepsOn": .flag(watch.keepsOn), "isAlone": .flag(watch.isAlone)])
        }])
    }

    /// Each example is a run of things that happen, and then a finger that comes down.
    @Test func whichTapIsTheSecondHalfOfTheOneBefore() throws {
        try holds("second-tap", [
            "isSecond": { given in
                let (taps, finger) = (try taps(given), try finger(given))
                return .flag(taps.isSecond(x: finger.x, y: finger.y, at: finger.at))
            },
            "turns": { given in .flag(try taps(given).turns(.player, at: try whole(given, "at"))) }
        ])
    }

    private func finger(_ of: JSONObject) throws -> (x: Double, y: Double, at: Int) {
        (try #require(of.number("x")), try #require(of.number("y")), try whole(of, "at"))
    }

    /// The rule, once it was told of these steps.
    private func taps(_ given: JSONObject) throws -> SecondTap {
        let taps = SecondTap()
        var last = 0
        for step in try #require(given.list("steps")).compactMap(\.asObject) {
            let what = try #require(step.count == 1 ? step.keys.first : nil)
            switch what {
            case "tapped":
                let tap = try finger(try #require(step.part(what)))
                taps.tapped(x: tap.x, y: tap.y, at: tap.at)
                last = tap.at
            case "opens": taps.opens()
            case "arrives": taps.arrives(at: try whole(step, what))
            case "covered": taps.covered(at: try whole(step, what))
            case "uncovered":
                let keyboard = try #require(step.part(what))
                taps.uncovered(from: try #require(keyboard.number("from")), at: try whole(keyboard, "at"))
            case "changed":
                let place = try #require(step.part(what))
                let edges = try ["left", "right", "top", "bottom"].map { try #require(place.number($0)) }
                taps.changed(across: edges[0]...edges[1], down: edges[2]...edges[3], at: try whole(place, "at"))
            case "came": taps.came(at: try whole(step, what))
            case "did": taps.did(at: try whole(step, what))
            case "turns": _ = taps.turns(.player, at: last)
            case "turned", "turnedToPause": taps.turned(.player, toPause: what == "turnedToPause", at: try whole(step, what))
            case "kept": taps.kept(at: try whole(step, what))
            default: throw Fixtures.NotThere(name: what)
            }
        }
        return taps
    }

    @Test func whatTheAppSaysOfTheMacAndOfWhatPlays() throws {
        try holds("says", saysOfTheMac.merging(saysOfUpNext) { $1 }.merging(saysOfRefusals) { $1 }.merging(saysOfLists) { $1 })
    }

    private var saysOfTheMac: [String: Rule] {
        [
            "link": { words(Says.link(try link($0), helper: $0.text("helper"))) },
            "noTrack": { words(Says.noTrack(try state($0), sinceClosed: $0.whole("sinceClosed"))) },
            "position": { words(Says.position($0.number("at"), of: $0.number("duration")).nonEmpty) },
            "noFormat": { words(Says.noFormat(try state($0))) },
            "idleFormat": { words(Says.idleFormat(try state($0))) },
            "level": { words(Says.level(try state($0))) },
            "isAboutVolume": { .flag(Says.isAboutVolume(try text($0, "notice"))) },
            "notice": { words(Says.notice(try text($0, "notice"), try state($0))) },
            "player": { words(Says.player(try state($0))) },
            "stage": { words(Says.stage(try event($0), shuffled: try flag($0, "shuffled"))) },
            "unanswered": { words(Says.unanswered(connected: try flag($0, "connected"))) },
            "released": { words(Says.released(try #require($0.part("release").flatMap(Releases.Release.init)), in: try zone($0))) },
            "helperRelease": { words(Says.helperRelease(Releases(try #require($0.part("updates"))), in: try zone($0))) }
        ]
    }

    private var saysOfUpNext: [String: Rule] {
        [
            "found": { words(Says.found(try found($0))) },
            "comes": { words(Says.comes(upNext($0), said: $0.text("said"), repeats: repeats($0), notPaired: try flag($0, "notPaired"))) },
            "namedNext": { words(Says.named(try line($0))) },
            "underNext": { words(Says.under(try line($0))) },
            "typeIt": { words(Says.typeIt($0.text("name"))) },
            "onceTyped": { words(Says.onceTyped($0.whole("minutes"))) }
        ]
    }

    private var saysOfRefusals: [String: Rule] {
        [
            "refused": {
                words(Says.refused(try error($0), again: try text($0, "again") == "askingAgain" ? Says.askingAgain : Says.searchingAgain))
            },
            "notNext": { words(Says.notNext(try error($0))) },
            "notShuffled": { words(Says.notShuffled(try error($0))) },
            "unlisted": { words(Says.unlisted(try error($0))) },
            "unlistedArtist": { words(Says.unlistedArtist(try error($0))) },
            "notAdded": { words(Says.notAdded(try error($0))) },
            "noReleases": { words(Says.noReleases(try error($0))) },
            "staysFor": { .whole(Says.staysFor(try text($0, "words"))) }
        ]
    }

    private var saysOfLists: [String: Rule] {
        [
            "toSearch": { words(Says.toSearch(try scope($0))) },
            "nothingFound": {
                let kind = try #require(SearchKind(rawValue: try text($0, "kind")))
                return words(Says.nothingFound(
                    try text($0, "text"), try scope($0), kind, everyKind: try flag($0, "everyKind"), originals: $0.flag("originals") == true
                ))
            },
            "searchFound": {
                // The library is searched for all three at once, and is asked for no kind.
                let query = SearchWatch.Query("", try scope($0), $0.text("kind").flatMap(SearchKind.init) ?? .songs)
                let (songs, albums, artists) = ($0.whole("songs") ?? 0, $0.whole("albums") ?? 0, $0.whole("artists") ?? 0)
                guard query.scope == .catalog else { return words(Says.searchFound(query, lines: songs, artists: artists, albums: albums).nonEmpty) }
                return words(Says.searchFound(query, lines: query.kind == .songs ? songs : query.kind == .albums ? albums : artists).nonEmpty)
            },
            "named": { words(Says.named(try entry($0))) },
            "under": { words(Says.under(try entry($0))) },
            "whose": { words(Says.whose(try text($0, "artist"), $0.text("edition").flatMap(Edition.init)).nonEmpty) },
            "beside": { words(Says.beside(try entry($0))) },
            "unplayable": { words(Says.unplayable(try entry($0))) },
            "goesPast": { words(Says.goesPast(try entry($0))) },
            "listed": { words(Says.listed(try list($0), try whole($0, "count"))) },
            "nothingListed": { words(Says.nothingListed(try list($0), narrowed: try flag($0, "narrowed"))) },
            "cameShort": { words(Says.cameShort(try whole($0, "came"), counted: $0.whole("counted"))) },
            "added": { words(Says.added(to: try entry($0, "playlist"), andLibrary: try flag($0, "toLibrary"))) },
            "underHome": { words(Says.under(try #require($0.part("line").flatMap(HomeLine.init)))) }
        ]
    }

    /// The words that never change, each under the name it has in both apps.
    @Test func theSentencesOfTheApps() throws {
        let here = [
            "addLost": Says.addLost, "addUnanswered": Says.addUnanswered, "afterThose": Says.afterThose, "artistsOlderHelper": Says.artistsOlderHelper,
            "artistOlderHelper": Says.artistOlderHelper, "asking": Says.asking, "askingAgain": Says.askingAgain,
            "autoplay": Says.autoplay, "autoplayWhy": Says.autoplayWhy, "beforeFullVolume": Says.beforeFullVolume,
            "cleanVersion": Says.cleanVersion, "explicit": Says.explicit, "explicitMark": Says.explicitMark,
            "firstHelper": Says.firstHelper, "firstInstall": Says.firstInstall, "firstPair": Says.firstPair,
            "firstRateCue": Says.firstRateCue, "firstSend": Says.firstSend, "firstWhat": Says.firstWhat,
            "firstWhere": Says.firstWhere, "firstWhichMac": Says.firstWhichMac,
            "projectLink": Says.projectLink, "projectPage": Says.projectPage,
            "emptyPlaylist": Says.emptyPlaylist, "helpersAccount": Says.helpersAccount, "homeEmpty": Says.homeEmpty,
            "homeNotAll": Says.homeNotAll, "homeNotPlayed": Says.homeNotPlayed, "homeOlderHelper": Says.homeOlderHelper,
            "listChanged": Says.listChanged, "moreUpNext": Says.moreUpNext, "musicDoesNotKnow": Says.musicDoesNotKnow,
            "musicNotOpenedYet": Says.musicNotOpenedYet, "musicStarting": Says.musicStarting,
            "nextLost": Says.nextLost, "nextNoAnswer": Says.nextNoAnswer, "nextOlderHelper": Says.nextOlderHelper,
            "nextTaken": Says.nextTaken, "nothingButThis": Says.nothingButThis, "nothingUpNext": Says.nothingUpNext,
            "notStreamed": Says.notStreamed, "noAlbum": Says.noAlbum, "noAlbumsBy": Says.noAlbumsBy,
            "noArtist": Says.noArtist, "noFile": Says.noFile, "noList": Says.noList,
            "noPasscode": Says.noPasscode, "noPlaylists": Says.noPlaylists, "noPlaylistTakes": Says.noPlaylistTakes,
            "noReleasesSaid": Says.noReleasesSaid, "noTitle": Says.noTitle, "olderHelper": Says.olderHelper,
            "oneRepeats": Says.oneRepeats, "passcodeRanOut": Says.passcodeRanOut, "playsAlone": Says.playsAlone,
            "playAsked": Says.playAsked, "playLost": Says.playLost, "playNotConnected": Says.playNotConnected,
            "playNoAnswer": Says.playNoAnswer, "playNoEnd": Says.playNoEnd, "putNext": Says.putNext,
            "searching": Says.searching, "searchingAgain": Says.searchingAgain, "showAnotherPasscode": Says.showAnotherPasscode,
            "showPasscode": Says.showPasscode, "shuffled": Says.shuffled, "shuffleOlderHelper": Says.shuffleOlderHelper,
            "tapLost": Says.tapLost, "unticked": Says.unticked, "upNext": Says.upNext
        ]
        let shared = try #require(try Fixtures.rule("says").part("sentences"))
        #expect(Set(shared.keys) == Set(here.keys))
        for (name, sentence) in here { #expect(shared.text(name) == sentence, "\(name)") }
        // One that was added to the source and is not above is one the other app may not have.
        let source = try String(contentsOf: Fixtures.folder.appendingPathComponent("../Apple/RemoteKit/Sources/RemoteRules/Says.swift"), encoding: .utf8)
        let added = source.components(separatedBy: "public static let ").dropFirst().map { String($0.prefix { $0.isLetter }) }.filter { here[$0] == nil }
        #expect(added == [])
    }

    @Test func thePageOfUpNext() throws {
        func row(_ row: UpNextRow) -> JSON {
            switch row {
            case let .note(note): .object(["note": .text(note)])
            case let .title(title, reason): .object(["title": .text(title), "reason": words(reason)])
            case let .line(line): .object(["line": .text(line.title)])
            case let .last(last): .object(["last": .text(last)])
            }
        }
        try holds("up-next-page", [
            "rows": { .list(UpNextPage.rows(upNext($0), repeats: repeats($0)).map(row)) },
            "instead": {
                guard let instead = UpNextPage.instead(upNext($0), said: $0.text("said"), repeats: repeats($0), passcode: try passcode($0)) else { return .null }
                return .object([
                    "words": .text(instead.words), "digits": words(instead.digits), "after": words(instead.after), "offer": words(instead.offer)
                ])
            },
            "place": { whole(try #require(upNext($0)).place(of: try text($0, "title"), by: try text($0, "artist"))) }
        ])
    }

    @Test func theStartPage() throws {
        func row(_ row: StartRow) -> JSON {
            switch row {
            case let .note(note): .object(["note": .text(note)])
            case let .title(title, reason): .object(["title": .text(title), "reason": words(reason)])
            case let .line(line): .object(["line": .text(line.title)])
            case let .own(playlist): .object(["own": .text(playlist.title)])
            case let .last(last, asks): .object(["last": .text(last), "asks": .flag(asks)])
            }
        }
        try holds("start-page", [
            "rows": {
                .list(StartPage.rows(
                    home: $0.part("home").flatMap(HomeListing.init), playlists: try #require(Entry.list($0, "playlists")),
                    playlistsTitle: try text($0, "playlistsTitle"), why: $0.text("why"), asks: try flag($0, "asks")
                ).map(row))
            },
            "wait": {
                whole(StartAsking.wait(
                    have: try flag($0, "have"), age: $0.whole("age"), sinceHello: $0.whole("sinceHello"), sinceCommand: $0.whole("sinceCommand"),
                    busy: try flag($0, "busy")
                ))
            }
        ])
    }

    @Test func howAWindowIsShared() throws {
        func room(_ room: Arrangement.Room) -> JSON {
            .object(["wide": .whole(room.wide), "high": .whole(room.high), "sideways": .flag(room.sideways)])
        }
        try holds("arrangement", [
            "of": {
                let shared = Arrangement(wide: try whole($0, "wide"), high: try whole($0, "high"))
                return .object(["kind": .text("\(shared.kind)"), "library": room(shared.library), "playing": room(shared.playing)])
            },
            "isTablet": { .flag(Arrangement.isTablet(shorterSide: try whole($0, "shorterSide"))) }
        ])
    }

    /// A color is written as #AARRGGBB. The least part of one may come out one higher or lower, by the way a machine rounds.
    @Test func theColorBehindThePicture() throws {
        func color(_ written: String?) -> Int? { written.flatMap { $0.hasPrefix("#") ? Int($0.dropFirst(), radix: 16) : nil } }
        func written(_ color: Int) -> JSON { .text("#" + String(format: "%08X", color)) }
        func close(_ one: JSON, _ other: JSON) -> Bool {
            guard let one = color(one.asText), let other = color(other.asText) else { return one == other }
            return [0, 8, 16, 24].allSatisfy { abs((one >> $0 & 0xFF) - (other >> $0 & 0xFF)) <= 1 }
        }
        try holds("backdrop", [
            "tint": {
                let points = try #require($0.list("points")).map { try #require(color($0.asText)) }
                return Backdrop.tint(points, light: try flag($0, "light")).map(written) ?? .null
            },
            "lightness": {
                let sixPlaces = (Backdrop.lightness(try #require(color($0.text("color")))) * 1_000_000).rounded() / 1_000_000
                return Int(exactly: sixPlaces).map(JSON.whole) ?? .number(sixPlaces)
            },
            "between": {
                written(Backdrop.between(try #require(color($0.text("from"))), try #require(color($0.text("to"))), part: try #require($0.number("part"))))
            }
        ], as: close)
    }

    @Test func aPositionThatWasLetGo() throws {
        try holds("seek-watch", [
            "holds": {
                .flag(SeekWatch.holds(
                    at: try #require($0.number("to")), since: try whole($0, "since"), answered: $0.whole("answered"), position: $0.number("position")
                ))
            }
        ])
    }

    @Test func whatTheHelpersClockReads() throws {
        try holds("helper-clock", ["reads": { given in
            var clock = HelperClock()
            for state in try #require(given.list("states")).compactMap(\.asObject) {
                clock.saw(helperMillis: try whole(state, "made"), tick: try whole(state, "came"))
            }
            return whole(clock.millis(at: try whole(given, "tick")))
        }])
    }

    @Test func whatStaysOnShow() throws {
        try holds("state-watch", [
            "stays": {
                .flag(StateWatch.stays(
                    $0.part("shown").flatMap(RemoteState.init), though: $0.part("came").flatMap(RemoteState.init), since: try whole($0, "since")
                ))
            }
        ])
    }

    @Test func aDeviceThatDoesNotHaveTheTracksFormat() throws {
        try holds("device-watch", [
            "shown": {
                let (since, ways) = (try whole($0, "since"), $0.part("ways"))
                func way(_ word: String, _ first: DeviceWay) -> DeviceWay { ways?.text(word).flatMap(DeviceWay.init) ?? first }
                return DeviceWatch.shown(
                    $0.part("state").flatMap(RemoteState.init),
                    DeviceWays(differs: way("differs", DeviceWays().differs), onPurpose: way("onPurpose", DeviceWays().onPurpose)),
                    since: since, stood: $0.whole("stood") ?? since, up: $0.whole("up"), away: $0.text("away"), open: $0.flag("open") ?? false,
                    lasts: $0.whole("lasts") ?? DeviceWatch.lasts
                )
                .map { .object(["mark": .text($0.mark.rawValue), "notice": words($0.notice)]) } ?? .null
            },
            "staysAway": {
                .flag(DeviceWatch.staysAway($0.part("state").flatMap(RemoteState.init), of: try #require(DeviceMatch(rawValue: try text($0, "of")))))
            },
            "behindTheTap": {
                DeviceWatch.behindTheTap(try state($0), noticed: try flag($0, "noticed"))
                    .map { .object(["format": words($0.format), "match": words($0.match)]) } ?? .null
            }
        ])
    }

    @Test func whichLineOfAListPlays() throws {
        try holds("playing-line", ["isPlaying": { .flag(try entry($0).isPlaying(try state($0).track)) }])
    }

    @Test func whereAnAddressIs() throws {
        try holds("home-network", ["scope": { words(HomeNetwork.scope(try text($0, "address")).map { "\($0)" }) }])
    }
}
