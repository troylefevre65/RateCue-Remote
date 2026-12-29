// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteRules

/// An album the listener opened: the line it was opened from, and its tracks once the helper has listed
/// them.
public final class OpenAlbum {
    public let entry: Entry
    public internal(set) var listing: AlbumListing?
    /// True while the helper is asked for the tracks.
    public internal(set) var asking = false
    /// Why there are no tracks to show.
    public internal(set) var said: String?
    /// True when `said` tells of something that went wrong.
    public internal(set) var failed = false
    var again: (any Pending)?
    var onShow = 0

    init(_ entry: Entry) { self.entry = entry }
}

/// What a search of Apple Music or of the library found, and what is said of it.
public struct Finding {
    /// The songs, albums or artists of Apple Music, as it was searched for them. Of the library these are the songs. Nil when nothing
    /// is searched for, and until an answer has come.
    public internal(set) var lines: [Entry]?
    /// The albums and the artists of the library. Nil of Apple Music, and where the helper gave none.
    public internal(set) var albums: [Entry]?
    public internal(set) var artists: [Entry]?
    /// Why the search has nothing to show, when it has nothing.
    public internal(set) var said: String?
    /// True when `said` tells of something that went wrong, and not of a search that found nothing.
    public internal(set) var failed = false
    /// True while the helper is asked.
    var underWay = false
    /// What the lines were searched for.
    public internal(set) var query: SearchWatch.Query?
    /// The same, and nil where nothing was found. It changes when a search has brought something: another one, or the same one
    /// once more where it had brought nothing.
    public var brought: SearchWatch.Query? { [lines, albums, artists].allSatisfy { $0?.isEmpty ?? true } ? nil : query }

    /// Nothing is found, and nothing is said.
    public init() {}

    /// What was found goes, with what was said of it. A search on its way goes on.
    mutating func empty() {
        lines = nil
        albums = nil
        artists = nil
        query = nil
        says(nil)
    }

    mutating func says(_ words: String?, failed: Bool = false) {
        said = words
        self.failed = failed
    }
}

/// Searching, opening an album, and choosing what to play.
extension Controller {
    /// How many results a search is asked for: the most the helper gives.
    static let mostResults = 50

    // MARK: Which screen is on show

    /// What the library has in front: which list, what Apple Music is searched for, and the words.
    public struct Front: Codable, Equatable, Sendable {
        let shelf: Shelf
        let kind: SearchKind
        let sought: String
    }

    public var front: Front { Front(shelf: shelf, kind: kind, sought: sought) }

    /// Has the library go on with what it had in front as the app was left, once the app has been started again.
    public func goOn(with front: Front) {
        (shelf, kind, sought) = (front.shelf, front.kind, front.sought)
        // The screen that shows them may be there already.
        if looking { lookAtTheShelf() }
        tell()
    }

    /// A screen with one of the three lists has come on show. The playlists may have changed at the Mac, so they are
    /// asked for again.
    public func shelvesShown() {
        choosing += 1
        shelvesOnShow += 1
        if looking { lookAtTheShelf() }
    }

    public func shelvesHidden() {
        choosing -= 1
        shelvesOnShow -= 1
    }

    func lookAtTheShelf() { if shelf == .playlists { wantPlaylists() } else { look(submitted: true) } }

    /// True while this list itself is in sight, and nothing that was opened from it, with a helper there to be asked.
    func sees(_ shelf: Shelf) -> Bool { shelvesOnShow > 0 && !covered && shelf == self.shelf && link.isConnected }

    /// A screen of an album has come on show. Tracks that never came are asked for again.
    public func shown(_ album: OpenAlbum) {
        secondTap.came(at: clock.tick())
        choosing += 1
        album.onShow += 1
        if looking, album.listing == nil { list(album) }
    }

    public func hidden(_ album: OpenAlbum) {
        choosing -= 1
        album.onShow -= 1
    }

    /// The listener chose one of the three lists.
    public func go(to shelf: Shelf) {
        guard shelf != self.shelf else { return }
        byName = false
        put(inFront: shelf)
        lookAtTheShelf()
        tell()
    }

    private func put(inFront shelf: Shelf) {
        // What waits to be searched for there waits until the listener is back.
        searches(scope).rest()
        self.shelf = shelf
        // What was found here before is shown again, where it was found for the words there are now.
        if let query = finding.query, query.text != SearchWatch.words(sought) { change(scope) { $0.empty() } }
    }

    // MARK: Searching

    /// What a search of Apple Music or of the library found.
    public func finding(in scope: SearchScope) -> Finding { findings[scope] ?? Finding() }

    /// Where the list in front is searched. The playlists are not.
    private var scope: SearchScope { shelf == .library ? .library : .catalog }

    /// What was found there, and what is said of it.
    public var finding: Finding { finding(in: scope) }

    /// How much was found, for whoever has the screen read out. Empty when it was nothing, which is said in words of its own.
    public var foundSaid: String {
        let found = finding
        return found.query.map { Says.searchFound($0, lines: found.lines?.count ?? 0, artists: found.artists?.count ?? 0, albums: found.albums?.count ?? 0) } ?? ""
    }

    private func change(_ scope: SearchScope, _ change: (inout Finding) -> Void) { change(&findings[scope, default: Finding()]) }

    /// True while a search in the list in front is on its way, or waits to be sent.
    public var searching: Bool { searching(in: scope) }

    private func searching(in scope: SearchScope) -> Bool { finding(in: scope).underWay || searches(scope).waiting }

    /// The words in the search field changed. The search goes out when typing has paused.
    public func typed(_ text: String) {
        guard text != sought else { return }
        byName = false
        sought = text
        look(submitted: false)
    }

    /// The listener submitted the search field. The search goes out now.
    public func submitted(_ text: String) {
        byName = false
        sought = text
        look(submitted: true)
    }

    /// The listener chose what Apple Music is searched for: songs, albums or artists.
    public func choose(_ kind: SearchKind) {
        guard kind != self.kind else { return }
        byName = false
        self.kind = kind
        look(submitted: true)
    }

    /// "More by this artist": searches Apple Music for the artist by name, and the artist found opens on its
    /// albums. An album names its artist and gives no reference for one, so the name is what there is to go by.
    /// Of a helper that finds no artists, the albums are searched for the name.
    public func albums(by artist: String) {
        tapDid()
        kind = artistsUnknown ? .albums : .artists
        byName = !artistsUnknown
        sought = artist
        put(inFront: .appleMusic)
        look(submitted: true)
    }

    private var query: SearchWatch.Query { SearchWatch.Query(sought, scope, scope == .library ? .songs : kind) }

    /// Has the search field's words searched for, where the list in front is one that is searched.
    func look(submitted: Bool) {
        guard shelf != .playlists else { return }
        let query = query
        let wanted = submitted ? searches(scope).submitted(query) : searches(scope).typed(query)
        if !wanted {
            // Too little to search for: what was found for more is no longer wanted.
            findings[scope] = nil
        } else if let found = finding.query, found.kind != query.kind {
            // Songs are not shown as albums.
            change(scope) { $0.empty() }
        }
        // With nothing searched for, the Apple Music list is the start page: Home, and the playlists under it.
        if atHome, looking {
            homes.wanted()
            wantPlaylistsForTheStart()
        }
        tell()
    }

    /// Sends a search. `SearchWatch` says when to, and whether the answer still counts.
    ///
    /// One request gives one kind. The library is searched for songs, for albums and for artists, by three
    /// requests, and what the three found is shown together when the last has been answered.
    ///
    /// Of a search that is sent again by itself nothing is shown until it is answered.
    func search(_ asking: SearchWatch.Asking) {
        let query = asking.query
        if !asking.again {
            if query.scope == .catalog { late = nil }
            change(query.scope) {
                $0.underWay = true
                $0.says(nil)
            }
        }
        if query.scope == .library {
            var answers: [SearchKind: Outcome] = [:]
            for kind in SearchKind.allCases {
                session.request(.search(query.text, query.scope, kind, limit: Self.mostResults)) { [weak self] outcome in
                    answers[kind] = outcome
                    if answers.count == SearchKind.allCases.count, let songs = answers[.songs] { self?.searched(asking, songs, answers[.albums], answers[.artists]) }
                }
            }
        } else {
            session.request(.search(query.text, query.scope, query.kind, limit: Self.mostResults)) { [weak self] in self?.searched(asking, $0) }
        }
        if !asking.again { tell() }
    }

    /// A search has been answered. A refusal of the library's albums or artists is no more than a group that is
    /// not there: a helper that is older searches the library for songs alone.
    private func searched(_ asking: SearchWatch.Asking, _ outcome: Outcome, _ albums: Outcome? = nil, _ artists: Outcome? = nil) {
        let query = asking.query
        let watch = searches(query.scope)
        guard watch.counts(asking) else { return }
        func results(_ outcome: Outcome?) -> [Entry]? { if case let .done(reply)? = outcome { reply.results } else { nil } }
        // Sent again by itself, a search that brings nothing changes nothing: what it found before stays on show. The handset may
        // have been locked just then, so it is sent once more, as after an answer that did not have everything.
        if asking.again, results(outcome) == nil {
            var wait: Int?
            if case let .refused(error) = outcome { wait = error.retryAfter }
            return watch.unfinished(asking, seconds: wait)
        }
        var now = Finding()
        now.albums = results(albums)
        now.artists = results(artists)
        switch outcome {
        case let .done(reply):
            if let songs = reply.results {
                now.lines = songs
                now.query = query
                let nothing = songs.isEmpty && now.albums?.isEmpty ?? true && now.artists?.isEmpty ?? true
                let everyKind = now.albums != nil && now.artists != nil
                now.says(nothing ? Says.nothingFound(query.text, query.scope, query.kind, everyKind: everyKind, originals: reply.originals) : nil)
            } else {
                watch.failed(asking)
                now.says(Says.noList, failed: true)
            }
        case let .refused(error) where query.scope == .catalog && query.kind == .artists && error.isBadRequest:
            // A helper built before it found artists. That is no fault, and is said in plain words where the search is
            // typed.
            artistsUnknown = true
            if byName {
                byName = false
                kind = .albums
                findings[query.scope] = nil
                return look(submitted: true)
            }
            // It is not asked the same again for as long as it is this helper: the search stays the one last sent.
            now.lines = []
            now.query = query
            now.says(Says.artistsOlderHelper)
        case let .refused(error):
            now.says(Says.refused(error), failed: true)
            // Told to wait, the search is sent again when the wait is over, if its list is still in front.
            if error.code == Errors.searchLimited { watch.limited(asking, seconds: error.retryAfter) } else { watch.failed(asking) }
            if query.scope != scope || shelf == .playlists { watch.rest() }
        case let .lost(connected):
            watch.failed(asking)
            now.says(Says.unanswered(connected: connected), failed: true)
        }
        if case let .done(reply) = outcome, now.query != nil, let wait = reply.retryAfter { watch.unfinished(asking, seconds: wait) }
        if asking.again { return came(now) }
        findings[query.scope] = now
        tell()
    }

    /// A search of Apple Music that was sent again by itself has brought this. The list takes it when it is at its top, where the new
    /// lines come in. Whoever reads further down has nothing change under the eyes or the finger, and finds them on the way back up.
    /// Where nothing had been found nothing can move, and what came is shown wherever the list is. It is there to bring more, and takes
    /// nothing away: where it found nothing and there were lines, they stay.
    private func came(_ now: Finding) {
        if now.brought == nil, finding(in: .catalog).brought != nil { return }
        guard takesLines || finding(in: .catalog).brought == nil else { return late = now }
        late = nil
        // By then something else may have been searched for.
        guard now.query == finding(in: .catalog).query else { return }
        if now.lines != finding(in: .catalog).lines { linesCame += 1 }
        findings[.catalog] = now
        tell()
    }

    /// The list of what Apple Music was searched for is at its top, or it is not. On a television it is not, for this, while one of
    /// its lines has the focus: the line would take the focus along to wherever it goes.
    public func foundTakesLines(_ takes: Bool) {
        takesLines = takes
        if takes, let late { came(late) }
    }

    /// The helper behind a new connection may be another build, which has what the last had not.
    func forgetWhatTheLastHelperLacked() {
        if artistsUnknown, finding(in: .catalog).query?.kind == .artists {
            // What says that the helper finds no artists is put away, and the search is sent again.
            searches(.catalog).forget()
            findings[.catalog] = nil
        }
        artistsUnknown = false
    }

    // MARK: The start page

    /// True while the Apple Music list has nothing searched for. It shows the start page then: Home, where the
    /// helper has it, and the listener's own playlists under it.
    public var atHome: Bool { shelf == .appleMusic && sought.allSatisfy(\.isWhitespace) }

    /// Apple Music's Home, as the helper last gave it. Nil until it has, and where the helper has none to give.
    public var home: HomeListing? { homes.listing }
    public var homeAsking: Bool { homes.asking }

    /// What the start page has on it, in its order. Why there is no Home stands at its end, where that is no fault.
    public var startPage: [StartRow] {
        StartPage.rows(
            home: homes.listing, playlists: playlists ?? [], playlistsTitle: "Playlists", why: homes.failed ? nil : homes.why,
            asks: homes.notAllowed || homes.unavailable || homes.listing?.note != nil
        )
    }

    /// True until the app's first try for a connection has ended, as it is for a moment after its start. What could not be asked
    /// for meanwhile has not failed yet: `resume` asks for it again as soon as there is a connection.
    private var connecting: Bool {
        switch link {
        case .idle, .looking(failures: 0, _): true
        default: false
        }
    }

    /// Words that stand over a list. With `failed` they tell of something that went wrong, and a tap on them asks again.
    public struct Said: Equatable {
        public let words: String
        public let failed: Bool
    }

    /// What stands over one of the three lists: how to search, that something is on its way, or why it did not come.
    public func said(on shelf: Shelf) -> Said? {
        let nothingSought = sought.allSatisfy(\.isWhitespace)
        switch shelf {
        case .playlists:
            let waits = playlistsFailed && connecting
            if let playlistsSaid, !waits { return Said(words: playlistsSaid, failed: playlistsFailed) }
            // The playlists on show stay while they are asked for again.
            return playlists == nil && (playlistsAsking || waits) ? Said(words: Says.asking, failed: false) : nil
        case .appleMusic where nothingSought:
            // Without a Home the place says how to search, and nothing else: why there is none is said at the end of the page. Only
            // a fault is said here.
            if homes.failed { return homes.said.map { Said(words: $0, failed: true) } }
            if homes.listing?.sections.isEmpty == false { return nil }
            return Said(words: homes.asking && homes.why == nil ? Says.asking : Says.toSearch(.catalog), failed: false)
        // With nothing searched for, the library has its own lists, which need no words.
        case .library where nothingSought: return nil
        case .appleMusic: return said(of: .catalog)
        case .library: return said(of: .library)
        }
    }

    private func said(of scope: SearchScope) -> Said? {
        let found = finding(in: scope)
        let waits = found.failed && connecting
        if let said = found.said, !waits { return Said(words: said, failed: found.failed) }
        let words = waits || searching(in: scope) ? Says.searching : found.lines == nil ? Says.toSearch(scope) : nil
        return words.map { Said(words: $0, failed: false) }
    }

    func askForHome(_ asking: HomeWatch.Asking) {
        session.request(.home) { [weak self] outcome in
            guard let self, homes.answered(asking, outcome) else { return }
            tell()
        }
    }

    /// The start page lists the playlists under Home. `StartAsking` says when they are asked for: when there are
    /// none to show or those there are are old, and then not at the hello, not just after a command of the
    /// listener's and not while a choice is under way.
    func wantPlaylistsForTheStart() {
        startAsking?.cancel()
        startAsking = nil
        guard !playlistsAsking else { return }
        let now = clock.tick()
        guard let wait = StartAsking.wait(
            have: playlists != nil, age: playlistsCame.map { surroundings.today() - $0 }, sinceHello: connectedAt.map { now - $0 },
            sinceCommand: commandAt.map { now - $0 }, busy: progress?.underWay == true
        ) else { return }
        guard wait > 0 else { return wantPlaylists() }
        // After the wait the page looks again: a tap may have come meanwhile, or the page may have gone.
        startAsking = clock.after(wait) { [weak self] in
            guard let self else { return }
            startAsking = nil
            if atHome, looking { wantPlaylistsForTheStart() }
        }
    }

    /// Asks for the playlists. The ones on show stay until the answer has come.
    func wantPlaylists() {
        guard !playlistsAsking else { return }
        playlistsAsking = true
        playlistsSaid = nil
        playlistsFailed = false
        session.request(.playlists) { [weak self] outcome in
            guard let self else { return }
            playlistsAsking = false
            switch outcome {
            case let .done(reply):
                playlists = reply.playlists
                playlistsFailed = playlists == nil
                playlistsCame = playlists == nil ? nil : surroundings.today()
                if let playlistsCame { keepThePlaylists(reply, cameAt: playlistsCame) }
                playlistsSaid = playlists.map { $0.isEmpty ? Says.noPlaylists : nil } ?? Says.noList
            case let .refused(error):
                playlistsFailed = true
                playlistsSaid = Says.refused(error)
            case let .lost(connected):
                playlistsFailed = true
                playlistsSaid = Says.unanswered(connected: connected)
            }
            tell()
        }
        tell()
    }

    /// Asks again for the list in front: the playlists afresh, a search that came to nothing, and a Home that did
    /// not come. A search that was answered is left as it is.
    public func again() {
        tapDid()
        if shelf == .playlists {
            wantPlaylists()
        } else if atHome {
            homes.again()
            tell()
        } else {
            look(submitted: true)
        }
    }

    // MARK: An album

    /// Opens an album from a line, and asks the helper for its tracks.
    public func open(_ entry: Entry) -> OpenAlbum {
        secondTap.opens()
        let album = OpenAlbum(entry)
        albums.append(album)
        list(album)
        return album
    }

    /// An album's screen was put away. Its tracks are not asked for again.
    public func close(_ album: OpenAlbum) {
        album.again?.cancel()
        album.again = nil
        albums.removeAll { $0 === album }
    }

    /// Asks for an album's tracks again, where there are none to show.
    public func again(_ album: OpenAlbum) {
        tapDid()
        if album.listing == nil { list(album) }
    }

    private func list(_ album: OpenAlbum) {
        // One that was put away behind its screen is asked nothing more: the helper may be another by now.
        guard !album.asking, albums.contains(where: { $0 === album }) else { return }
        album.asking = true
        album.said = nil
        album.failed = false
        session.request(.album(album.entry.item)) { [weak self, weak album] outcome in
            guard let self, let album else { return }
            album.asking = false
            switch outcome {
            case let .done(reply):
                album.listing = reply.album
                album.failed = album.listing == nil
                if album.failed { album.said = Says.noList }
            case let .refused(error):
                album.failed = true
                album.said = Says.refused(error, again: Says.askingAgain)
                // The helper looks an album up at Apple's search service, and is held to the same limit there.
                if let wait = wait(error), albums.contains(where: { $0 === album }) {
                    album.again?.cancel()
                    album.again = clock.after(wait) { [weak self, weak album] in
                        guard let self, let album else { return }
                        album.again = nil
                        if album.listing == nil, albums.contains(where: { $0 === album }) { list(album) }
                    }
                }
            case let .lost(connected):
                album.failed = true
                album.said = Says.unanswered(connected: connected)
            }
            tell()
        }
        tell()
    }

    /// How long to wait before the same is asked again, in milliseconds, where the helper said to wait.
    func wait(_ error: RemoteError) -> Int? {
        guard error.code == Errors.searchLimited, let wait = error.retryAfter, wait > 0 else { return nil }
        return min(wait, SearchWatch.longestWait) * 1_000
    }

    // MARK: Choosing what to play

    /// What the helper says of the listener's last choice, while it happens and for a moment after. What it says
    /// of a track asked to play next comes first: it is one answer and soon put away.
    public var progress: PlayWatch.Progress? { nexts.progress ?? plays.progress }

    /// Puts away what is said of the last choice, and of the last track asked to play next, once each has ended.
    public func putAway() {
        tapDid()
        nexts.dismiss()
        plays.dismiss()
    }

    /// Plays a song or a playlist. What cannot be played is not asked for, and everything else is opened and never
    /// played.
    public func play(_ entry: Entry) {
        guard entry.kind == .song || entry.kind == .playlist, entry.playable else { return }
        chose([entry])
        choose(Says.named(entry), entry.item)
    }

    /// Plays a line of Home that is not an album: a playlist or a station that the helper gave a reference for.
    public func play(_ line: HomeLine) {
        guard let item = line.item, line.kind != .album else { return }
        choose(line.title, item)
    }

    /// Plays an album from its first track.
    public func play(_ album: AlbumListing) {
        chose(album.tracks)
        choose(album.title, album.item)
    }

    /// Asks the helper to play what was chosen. Either request is accepted at once and followed in the same
    /// events.
    func choose(_ title: String, _ item: ItemReference, shuffled: Bool = false) {
        // Two taps on a song ask for it once. Asked for twice, Music would begin it, and then begin it again.
        tapDid()
        // What was said of a track asked to play next lies over a choice's stages. Once it has ended, a new choice
        // puts it away: the listener has gone on, and is to see this one.
        nexts.dismiss()
        let choice = plays.choose(title, shuffled: shuffled)
        commandAt = clock.tick()
        let id = session.request(shuffled ? .playShuffled(item) : .play(item)) { [weak self] in self?.plays.answered(choice, $0) }
        plays.sent(choice, id: id)
    }

    /// A song held back until the listener has answered what is asked with it.
    public struct Held: Identifiable, Equatable {
        public let id = UUID()
        public let question: LouderNext.Question
        let entry: Entry
        /// When it was asked.
        let at: Int
    }

    /// Has a song play after the track that plays, with what Music was on going on after it. Where that makes the music louder the listener
    /// is asked first, by `held`, and nothing is sent before the answer.
    public func playNext(_ entry: Entry) {
        guard entry.canPlayNext else { return }
        tapDid()
        letGo()
        if let question = state.flatMap(LouderNext.asks) { ask(question, of: entry) } else { putNext(entry) }
    }

    /// The listener chose to go on. Another track may play by now, so what was asked is held against that, and is asked once more where the
    /// music would get louder than was said. So it is after an answer that came sooner than anybody reads, as from a second tap on what
    /// asked it.
    public func putNext(_ asked: Held) {
        tapDid()
        letGo()
        let unread = clock.tick() - asked.at < Self.asksAgainAfter
        guard unread || asksAgain(asked) != nil else { return putNext(asked.entry) }
        // The question that was answered has to be off the screen before another can come, and a second tap is not to answer both.
        askingAgain = clock.after(Self.asksAgainAfter) { [weak self] in
            guard let self else { return }
            askingAgain = nil
            let question = unread ? state.flatMap(LouderNext.asks) : asksAgain(asked)
            if let question { ask(question, of: asked.entry) } else { putNext(asked.entry) }
        }
    }

    /// The question is off the screen. Unless the answer was to go on, the song is let go with it, and nothing was sent.
    public func letGo(_ asked: Held) {
        tapDid()
        if held?.id == asked.id { letGo() }
    }

    func letGo() {
        askingAgain?.cancel()
        askingAgain = nil
        guard held != nil else { return }
        held = nil
        tell()
    }

    static let asksAgainAfter = 700
    /// How long a question waits for its answer with the app out of sight. Its words are of the track that played as it was asked, and nobody
    /// may know any more which song it was for.
    static let waitsOutOfSight = 300_000

    private func asksAgain(_ asked: Held) -> LouderNext.Question? { state.flatMap { LouderNext.asksAgain($0, said: asked.question) } }

    private func ask(_ question: LouderNext.Question, of entry: Entry) {
        held = Held(question: question, entry: entry, at: clock.tick())
        tell()
    }

    /// Asks the helper for it. Whether there is a track to put the song after is the helper's to say.
    private func putNext(_ entry: Entry) {
        // Music gives a track put next the cover of what played as it was put in. The line's own cover is kept for it.
        chose([entry])
        let choice = nexts.next(Says.named(entry))
        commandAt = clock.tick()
        let id = session.request(.playNext(entry.item)) { [weak self] outcome in
            guard let self else { return }
            nexts.answered(choice, outcome)
            if case .done = outcome { lookFor(entry, choice) }
        }
        nexts.sent(choice, id: id)
    }

    /// Looks in Up Next for the track the helper has just taken to play next, and has what the look finds said with
    /// the choice. So the listener reads that the track is next, and need not wait to hear it.
    private func lookFor(_ entry: Entry, _ choice: PlayWatch.Choice) {
        nexts.looking(choice)
        let looks = queue.putNext(entry.title, by: entry.artist) { [weak self] in self?.nexts.looked(choice, $0) }
        if !looks { nexts.looked(choice, .notRead) }
    }

    /// What is said of a choice has changed.
    func spoke() {
        let underWay = plays.progress?.underWay == true
        // What Music has queued is another once a sequence has ended, also where the track is the same.
        if sequenceUnderWay, !underWay { queue.choiceEnded() }
        sequenceUnderWay = underWay
        tell()
    }

    // MARK: Up Next

    /// What comes after the playing track. Nil until the helper has said, and where it has none to give.
    public var upNext: UpNextListing? { queue.listing }
    /// True once this helper has answered for Up Next. One built before it never does, and nothing is said of it
    /// then.
    public var upNextKnown: Bool { queue.known }

    /// The title that comes, or why none is named: what stands after the words Up Next.
    public var comes: String { Says.comes(queue.listing, said: queue.said, repeats: state?.music.repeats, notPaired: passcode != nil) }

    /// How it stands with the passcode that has Music say what plays next. Nil unless Music does not know the
    /// helper. The answer for the list says so, and so do digits that the helper waits for.
    public var passcode: PasscodeWatch.Shown? { queue.notPaired || passcodes.underWay ? passcodes.shown : nil }
    public var passcodeUnderWay: Bool { passcodes.underWay }

    public var upNextRows: [UpNextRow] { UpNextPage.rows(queue.listing, repeats: state?.music.repeats) }
    /// What stands in the list's place while it has no line.
    public var upNextInstead: UpNextInstead? { UpNextPage.instead(queue.listing, said: queue.said, repeats: state?.music.repeats, passcode: passcode) }

    /// Now Playing has come on show, on this screen. What comes after the track is asked for while it is.
    public func upNextShown(by screen: AnyHashable) {
        queue.shown(by: screen)
        passcodes.seen(by: screen)
    }

    public func upNextHidden(by screen: AnyHashable) {
        queue.hidden(by: screen)
        passcodes.unseen(by: screen)
    }

    /// The listener opened the list of what comes.
    public func upNextOpened() { queue.opened() }

    /// The listener put it away. Digits that were on it can be typed in Music all the same.
    public func upNextPutAway() { passcodes.putAway() }

    /// The listener asked for the digits.
    public func showPasscode() { passcodes.begin() }

    func askForPasscode(_ asking: PasscodeWatch.Asking) {
        session.request(.musicPairing(open: asking.open)) { [weak self] in self?.passcodes.answered(asking, $0) }
    }

    func askForUpNext(_ asking: UpNextWatch.Asking) {
        session.request(.upNext) { [weak self] in self?.queue.answered(asking, $0) }
    }

    // MARK: What a new connection, and a Music that is back, have asked again

    /// Connected again: what a screen on show asked for and never got is asked for again.
    func resume() {
        guard looking else { return }
        if shelf == .playlists {
            if playlists == nil || playlistsFailed { wantPlaylists() }
        } else if finding.lines == nil, !searching {
            look(submitted: true)
        } else {
            searches(scope).back()
        }
        for album in albums where album.listing == nil { list(album) }
        for list in lists where list.onShow > 0 && (list.total == nil || list.failed) { again(list, unasked: true) }
    }

    /// Music was not there to ask, and now is. The library and the playlists are Music's to give, so one of them that
    /// was refused is asked for again. Apple Music is searched without Music.
    func musicIsBack() {
        guard looking else { return }
        switch shelf {
        case .playlists: if playlistsFailed { wantPlaylists() }
        case .library: if finding.failed { look(submitted: true) }
        case .appleMusic: if atHome, playlistsFailed { wantPlaylistsForTheStart() }
        }
        for list in lists where list.onShow > 0 && list.failed { again(list, unasked: true) }
    }

    /// The pairing is another, or there is none.
    func putAwayTheLibrary() {
        libraryBegun += 1
        searches(.catalog).forget()
        searches(.library).forget()
        findings = [:]
        sought = ""
        byName = false
        playlists = nil
        playlistsCame = nil
        playlistsSaid = nil
        playlistsFailed = false
        homes.forget()
        queue.forget()
        passcodes.forget()
        albums.forEach(close)
        lists.forEach(close)
    }
}
