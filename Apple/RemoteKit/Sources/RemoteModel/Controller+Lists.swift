// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteRules

/// One screen of the library's lists: a list of the whole library, what an artist, a genre or a composer has,
/// an album's songs, or a playlist's tracks. Its lines come a page at a time.
///
/// The albums of an artist of Apple Music's catalog are shown by the same screen. They come in one answer, and
/// each opens as an album of Apple Music does.
public final class OpenList {
    /// The line this was opened from. Nil for a list of the whole library.
    public let of: Entry?
    /// The lists the screen offers, in the order it offers them. A playlist has its tracks, and no lists.
    public let offers: [LibraryList]
    /// True for an artist of Apple Music's catalog, found by a search there, and not one of the library.
    public let catalog: Bool
    /// The list in front.
    public internal(set) var list: LibraryList
    /// Why there is nothing to show, or why no more came.
    public private(set) var said: String?
    /// True when `said` tells of something that went wrong.
    public private(set) var failed = false
    /// A playlist's name, and the reference that plays it from its top, as the helper last gave them.
    public internal(set) var listing: PlaylistListing?
    var onShow = 0
    fileprivate(set) var watch: ListWatch!
    /// The places of the lines in sight, and the one that came into sight last.
    fileprivate var sight: Set<Int> = []
    fileprivate var latest = 0

    fileprivate init(of: Entry?, offers: [LibraryList], list: LibraryList, catalog: Bool) {
        self.of = of
        self.offers = offers
        self.list = list
        self.catalog = catalog
    }

    /// True for a playlist's tracks.
    public var isPlaylist: Bool { of?.kind == .playlist }
    /// True for the songs of one album of the library, each of which plays by itself.
    public var isAlbum: Bool { of?.kind == .album }
    /// How many lines the list has. Nil until the helper has said.
    public var total: Int? { watch.total }
    /// The line at a place of the list, counted from 0. Nil where it has not come.
    public func line(at place: Int) -> Entry? { watch.line(at: place) }
    /// The lines that have come, which are one run of the list and not always its first.
    public var lines: [Entry] { watch.lines }
    public var asking: Bool { watch.asking }
    /// Where each letter begins in the list. Empty for a list that has none.
    public var letters: [Letter] { watch.letters }

    /// The letter the list stands at, by its place among `letters`, for whoever has them read out. It is the one last gone to for as
    /// long as its first line is in sight or on its way, which near the list's end is not at the top. Else it is the one that the
    /// first line in sight is under.
    public func letterInSight(gone: Int? = nil) -> Int {
        if let gone, letters.indices.contains(gone) {
            let first = letters[gone].offset
            if sight.contains(first) || asking && !watch.has(first) { return gone }
        }
        return letters.lastIndex { $0.offset <= sight.min() ?? 0 } ?? 0
    }

    /// Where the listener is: at the line in sight that has not come and is nearest to the one that came into sight last,
    /// or at that one.
    fileprivate var place: Int { sight.filter { !watch.has($0) }.min { abs($0 - latest) < abs($1 - latest) } ?? latest }

    /// What the screen is called.
    public var title: String {
        if let name = listing?.title, !name.allSatisfy(\.isWhitespace) { return name }
        return of.map(Says.named) ?? Says.called(list)
    }

    /// True for a playlist that has tracks to play, as far as the helper has said.
    public var playable: Bool { isPlaylist && (total ?? of?.trackCount) != 0 }

    func says(_ words: String?, failed: Bool = false) {
        said = words
        self.failed = failed
    }
}

extension Controller {
    /// Opens a list of the whole library.
    public func open(_ list: LibraryList) -> OpenList { shelve(of: nil, offers: [list], list: list) }

    /// Opens a line of a list: an artist, an album, a genre or a composer of the library, or a playlist. An artist
    /// that a search of Apple Music found opens on its albums there: `catalog` says that it is one. Nil for a song,
    /// which is played and not opened.
    public func openList(_ entry: Entry, catalog: Bool = false) -> OpenList? {
        if catalog { return entry.kind == .artist ? shelve(of: entry, offers: [], list: .albums, catalog: true) : nil }
        let offers: [LibraryList]
        switch entry.kind {
        case .artist, .composer: offers = [.albums, .songs]
        case .genre: offers = [.artists, .albums, .songs]
        case .album: offers = [.songs]
        case .playlist: offers = []
        case .song: return nil
        }
        return shelve(of: entry, offers: offers, list: offers.contains(.albums) ? .albums : .songs)
    }

    private func shelve(of: Entry?, offers: [LibraryList], list: LibraryList, catalog: Bool = false) -> OpenList {
        secondTap.opens()
        let opened = OpenList(of: of, offers: offers, list: list, catalog: catalog)
        opened.watch = ListWatch { [weak self, weak opened] asking in if let opened { self?.page(opened, asking) } }
        lists.append(opened)
        opened.watch.begin()
        return opened
    }

    /// A screen of a list was put away.
    public func close(_ list: OpenList) {
        list.watch.forget()
        lists.removeAll { $0 === list }
    }

    /// A screen of a list has come on show. A list that did not come is asked for again.
    public func shown(_ list: OpenList) {
        secondTap.came(at: clock.tick())
        choosing += 1
        list.onShow += 1
        if looking, isOpen(list), list.total == nil || list.failed { again(list, unasked: true) }
    }

    public func hidden(_ list: OpenList) {
        choosing -= 1
        list.onShow -= 1
    }

    private func isOpen(_ list: OpenList) -> Bool { lists.contains { $0 === list } }

    /// The listener chose another of the lists a screen offers.
    public func choose(_ list: LibraryList, on opened: OpenList) {
        guard list != opened.list, opened.offers.contains(list) else { return }
        opened.list = list
        opened.sight = []
        opened.latest = 0
        opened.watch.forget()
        opened.says(nil)
        opened.watch.begin()
    }

    /// Has the helper read a list from Music again, for a listener who wants to see what was just added. While a page of it is on its
    /// way it is not asked for afresh as well.
    public func afresh(_ list: OpenList) {
        guard !list.asking else { return }
        list.says(nil)
        list.watch.begin(fresh: true)
    }

    /// The line at a place of a list has come into sight. What is missing there, or soon will be, is asked for.
    public func sees(_ list: OpenList, _ place: Int) {
        list.sight.insert(place)
        list.latest = place
        list.watch.sees(place)
    }

    /// The line at a place of a list has gone from sight.
    public func loses(_ list: OpenList, _ place: Int) { list.sight.remove(place) }

    /// Asks again for what did not come of a list: the listener tapped what says so.
    public func again(_ list: OpenList) {
        tapDid()
        again(list, unasked: false)
    }

    func again(_ list: OpenList, unasked: Bool) {
        guard !list.asking, unasked || list.failed else { return }
        list.says(nil)
        list.watch.again(seeing: list.place)
        tell()
    }

    /// Plays the playlist a screen shows: from its top and in its own order, or `shuffled`, which is in an order Music
    /// makes up for the one playing.
    public func playWhole(_ list: OpenList, shuffled: Bool = false) {
        guard let entry = list.of, list.playable else { return }
        choose(list.title, list.listing?.item ?? entry.item, shuffled: shuffled)
    }

    /// Asks the helper for a page of a list. `ListWatch` says when to, and whether the answer still counts.
    private func page(_ list: OpenList, _ asking: ListWatch.Asking) {
        let request: Request
        if let of = list.of, list.catalog {
            // An artist of Apple Music has its albums in one answer, which is the whole of the list.
            request = .artist(of.item)
        } else if let of = list.of, list.isPlaylist {
            request = .playlist(of.item, offset: asking.offset, limit: asking.limit, fresh: asking.fresh)
        } else {
            request = .library(list.list, within: list.of?.item, offset: asking.offset, limit: asking.limit, fresh: asking.fresh)
        }
        session.request(request) { [weak self, weak list] outcome in
            guard let self, let list else { return }
            switch outcome {
            case let .done(reply):
                let playlist = reply.playlist
                let page = list.catalog ? reply.artist.map { ListPage(lines: $0.albums, total: $0.albums.count, offset: 0) } : playlist?.page ?? reply.library?.page
                if let page {
                    switch list.watch.answered(asking, page) {
                    case .shown:
                        if list.isPlaylist { list.listing = playlist }
                        list.says(list.total == 0 ? nothing(list) : nil)
                    case .unfit: list.says(Says.listChanged, failed: true)
                    case .dropped, .begunAgain: break
                    }
                } else if list.watch.failed(asking) {
                    list.says(Says.noList, failed: true)
                }
            case let .refused(error):
                guard list.watch.failed(asking) else { break }
                list.says(list.catalog ? Says.unlistedArtist(error) : Says.unlisted(error), failed: true)
                // The helper has an artist's albums from Apple's search service, and is held to the service's limit.
                if list.catalog, let wait = wait(error) {
                    _ = clock.after(wait) { [weak self, weak list] in
                        if let self, let list, isOpen(list), list.failed { again(list, unasked: true) }
                    }
                }
            case let .lost(connected): if list.watch.failed(asking) { list.says(Says.unanswered(connected: connected), failed: true) }
            }
            guard isOpen(list) else { return }
            // The listener may have gone on while the page was on its way.
            if !list.failed { list.watch.sees(list.place) }
            tell()
        }
        if isOpen(list) { tell() }
    }

    private func nothing(_ list: OpenList) -> String {
        if list.catalog { return Says.noAlbumsBy }
        return list.isPlaylist ? Says.emptyPlaylist : Says.nothingListed(list.list, narrowed: list.of != nil)
    }
}
