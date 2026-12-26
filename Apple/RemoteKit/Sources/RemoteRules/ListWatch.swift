// SPDX-License-Identifier: GPL-3.0-only

/// A list that comes a page at a time: a list of the library, or a playlist's tracks. It says when to
/// ask for a page, and which answer still counts.
///
/// A line is known by its place in the whole list, counted from 0. The list is shown whole from its
/// first page on, with as many places as the helper counts lines, and a place whose line has not come
/// is empty. So nothing on show moves when a page comes, and a letter is gone to at once.
///
/// The first page is asked for when the list is opened. From then on the places the listener has in
/// sight say what is asked for: the page after or before what has come as they near either end of it,
/// and for a place far from it the page around that place. What has come is one run of the list: the
/// lines far from where the listener went are let go, and come again when the listener goes back. A
/// library of tens of thousands of tracks is so never asked for whole.
///
/// The helper may read the library from Music again between two pages. A page then tells of another
/// list than the one on show, by its `revision` or by how many lines it counts, and the list is begun
/// again from its top. What is on show stays until the new top has come.
///
/// A page that did not come is not asked for again by itself: the listener asks, or the app does when
/// the helper or Music is back.
public final class ListWatch {
    /// Which page one asking is for: the list's top, the page after or before what has come, or the
    /// page around a place far from it.
    enum Way: Sendable { case top, after, before, around }

    /// One page asked of the helper: the lines after `offset`, and `fresh` when Music is to be asked
    /// anew.
    public struct Asking: Equatable, Sendable {
        public let offset: Int
        public let limit: Int
        public let fresh: Bool
        let turn: Int
        let way: Way
    }

    /// What became of an answer.
    public enum Then: Sendable {
        /// Its lines are on show.
        case shown
        /// It was for a list no longer wanted, and is dropped.
        case dropped
        /// It told of another list than the one on show, which is being asked for again from its top.
        case begunAgain
        /// It told of another list once more, after the list was begun again as often as it is unasked.
        /// It is not shown, and nothing more is asked for until the listener asks.
        case unfit
    }

    /// One page among the lines on show: where it begins in the helper's list, where it begins among
    /// the lines, and how many of them are its own.
    private struct Page {
        let offset: Int
        var index: Int
        let lines: Int
    }

    private let send: (Asking) -> Void

    /// The lines that have come, in order: one run of the list.
    public private(set) var lines: [Entry] = []
    /// How many lines the whole list has. Nil until its first page has come.
    public private(set) var total: Int?
    /// True while a page is on its way.
    public private(set) var asking = false
    /// Where each letter begins in the whole list, as the list's first page said. Empty for a list that
    /// has none.
    public private(set) var letters: [Letter] = []

    private var turn = 0
    /// The place of the first line that has come. It is more than 0 once the listener went far down.
    private var first = 0
    /// The place after the last that has come, with those this build could not read. The next page begins
    /// there.
    private var reached = 0
    private var pages: [Page] = []
    /// What says that two pages are of one list: the library's revision, and how many lines the list
    /// has.
    private var mark: String?
    /// True when no further page is asked for unasked: one did not come, or the helper's pages do not
    /// fit together.
    private var held = false
    /// How many times in a row a page did not fit.
    private var misfits = 0
    /// True when what is asked for next is the top of the list, and whether it is asked for fresh: it
    /// did not come, or no page fits what is on show any more.
    private var topless = false
    private var topFresh = false

    public init(send: @escaping (Asking) -> Void) { self.send = send }

    /// True when the list's last line has come.
    public var complete: Bool { total.map { reached >= $0 } ?? false }

    /// True when the page a place is on has come.
    public func has(_ place: Int) -> Bool { place >= first && place < reached }

    /// The line at a place. Nil where it has not come. A page may hold lines this build could not read:
    /// it then has as many empty places at its end.
    public func line(at place: Int) -> Entry? {
        guard has(place), let page = pages.last(where: { $0.offset <= place }), place - page.offset < page.lines else { return nil }
        return lines[page.index + place - page.offset]
    }

    /// Asks for the list from its top. What is on show stays until the answer has come. With `fresh`
    /// the helper reads the library from Music again.
    public func begin(fresh: Bool = false) {
        misfits = 0
        top(fresh: fresh)
    }

    private func top(fresh: Bool) {
        turn += 1
        held = false
        topless = false
        topFresh = fresh
        ask(.top, offset: 0, fresh: fresh)
    }

    private func ask(_ way: Way, offset: Int, limit: Int = Wire.page, fresh: Bool = false) {
        asking = true
        send(Asking(offset: offset, limit: limit, fresh: fresh, turn: turn, way: way))
    }

    /// The listener has a place in sight. What is missing there, or soon will be as the listener goes on,
    /// is asked for: one page at a time, so a screen says again what is in sight when a page has come.
    public func sees(_ place: Int) {
        guard !held, !asking, let total, place >= 0, place < total else { return }
        if !complete, place >= reached - Self.ahead, place < reached + Wire.page {
            ask(.after, offset: reached)
        } else if first > 0, place < first + Self.ahead, place >= first - Wire.page {
            let from = max(0, first - Wire.page)
            ask(.before, offset: from, limit: first - from)
        } else if !has(place) {
            // The lines just before it come too, for the listener may go up from there as well as down.
            ask(.around, offset: max(0, place - Self.ahead))
        }
    }

    /// Asks for what did not come: the top of the list, or what is missing where the listener is. Where
    /// the pages do not fit together, it is the top.
    public func again(seeing place: Int) {
        guard !asking else { return }
        held = false
        if total == nil || topless { begin(fresh: topFresh) } else { sees(place) }
    }

    /// A page has come.
    @discardableResult
    public func answered(_ asking: Asking, _ page: ListPage) -> Then {
        guard asking.turn == turn else { return .dropped }
        self.asking = false
        let told = "\(page.revision ?? "")|\(page.total)"
        if asking.way == .top {
            total = page.total
            letters = page.letters
            mark = told
            show(page, from: 0)
            return .shown
        }
        // The page before what is on show has to reach it, or a line would be left out between the two.
        let short = asking.way == .before && page.count != asking.limit
        guard told == mark, page.offset == asking.offset, !short else {
            // It is not a page of the list on show. Three times running, and the helper's pages do not
            // fit together at all.
            misfits += 1
            if misfits > Self.mostMisfits {
                held = true
                topless = true
                topFresh = false
                return .unfit
            }
            top(fresh: false)
            return .begunAgain
        }
        misfits = 0
        switch asking.way {
        case .around: show(page, from: asking.offset)
        case .before:
            for place in pages.indices { pages[place].index += page.lines.count }
            pages.insert(Page(offset: asking.offset, index: 0, lines: page.lines.count), at: 0)
            lines = page.lines + lines
            first = asking.offset
        case .after, .top:
            pages.append(Page(offset: reached, index: lines.count, lines: page.lines.count))
            lines += page.lines
            reached += page.count
        }
        // A helper that counts more lines than it sends is not asked for them over and over.
        if page.count == 0 { held = true }
        return .shown
    }

    /// Puts a page in the place of whatever is on show.
    private func show(_ page: ListPage, from offset: Int) {
        lines = page.lines
        first = offset
        reached = offset + page.count
        pages = [Page(offset: offset, index: 0, lines: page.lines.count)]
    }

    /// A page did not come. True when it was one that still counted. What is on show stays.
    @discardableResult
    public func failed(_ asking: Asking) -> Bool {
        guard asking.turn == turn else { return false }
        self.asking = false
        held = true
        if asking.way == .top { topless = true }
        return true
    }

    /// The list is no longer wanted. An answer still on its way is dropped.
    public func forget() {
        turn += 1
        asking = false
        held = false
        topless = false
        topFresh = false
        lines = []
        letters = []
        total = nil
        first = 0
        reached = 0
        pages = []
        mark = nil
        misfits = 0
    }

    /// How many lines before either end of what has come the next page is asked for.
    public static let ahead = 30

    /// How many times in a row a list is begun again because a page did not fit, before no more is
    /// asked for unasked.
    public static let mostMisfits = 2
}
