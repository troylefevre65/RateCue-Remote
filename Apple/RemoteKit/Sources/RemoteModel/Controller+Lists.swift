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
    /// The lines that have come.
    public var lines: [Entry] { watch.lines }
    /// How many lines the list has. Nil until the helper has said.
    public var total: Int? { watch.total }
    public var asking: Bool { watch.asking }
    /// True when the list's last line has come.
    public var complete: Bool { watch.complete }
    /// True when the list's first line is among those that have come. It is not once a letter far down was gone to.
    public var topped: Bool { watch.topped }
    /// Where each letter begins in the list. Empty for a list that has none.
    public var letters: [Letter] { watch.letters }
    /// Another number when the lines are others than before, and are to be shown from their first.
    public var run: Int { watch.run }
    /// How many lines were put before the first since then.
    public var before: Int { watch.before }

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
        choosing += 1
        list.onShow += 1
        if isOpen(list), list.total == nil || list.failed { again(list, unasked: true) }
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
        opened.watch.forget()
        opened.says(nil)
        opened.watch.begin()
    }

    /// Has the helper read a list from Music again, for a listener who wants to see what was just added.
    public func afresh(_ list: OpenList) {
        list.says(nil)
        list.watch.begin(fresh: true)
    }

    /// The listener has the line at `position` in sight. Near the end of what has come the page after it is asked
    /// for, and near the first the page before it.
    public func near(_ list: OpenList, _ position: Int) {
        list.watch.near(position)
        list.watch.nearTop(position)
    }

    /// The listener has a finger on a letter at a list's edge. Gives where the letter's first line is among the lines
    /// on show. Nil when it is not among them: with `ask`, which is when the finger was lifted, the page at the letter
    /// is then asked for, and its lines take the place of those on show when they have come.
    public func place(of letter: Letter, in list: OpenList, ask: Bool) -> Int? {
        if let place = list.watch.index(of: letter.offset) { return place }
        if ask, isOpen(list) {
            list.says(nil)
            _ = list.watch.to(letter.offset)
        }
        return nil
    }

    /// Asks again for what did not come of a list: the listener tapped what says so.
    public func again(_ list: OpenList) { again(list, unasked: false) }

    func again(_ list: OpenList, unasked: Bool) {
        guard !list.asking, unasked || list.failed else { return }
        list.says(nil)
        list.watch.again()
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
                    if list.watch.answered(asking, page) == .shown {
                        if list.isPlaylist { list.listing = playlist }
                        list.says(list.total == 0 ? nothing(list) : nil)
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
            if isOpen(list) { tell() }
        }
        if isOpen(list) { tell() }
    }

    private func nothing(_ list: OpenList) -> String {
        if list.catalog { return Says.noAlbumsBy }
        return list.isPlaylist ? Says.emptyPlaylist : Says.nothingListed(list.list, narrowed: list.of != nil)
    }
}
