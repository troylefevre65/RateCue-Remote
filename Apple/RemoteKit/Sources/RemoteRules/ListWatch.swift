// SPDX-License-Identifier: GPL-3.0-only

/// A list that comes a page at a time: a list of the library, or a playlist's tracks. It says when to
/// ask for a page, and which answer still counts.
///
/// The first page is asked for when the list is opened, and the next when the listener nears the end
/// of what has come. A library of tens of thousands of tracks is so never asked for whole.
///
/// A list of the library says with its first page where each letter begins. A letter that is not
/// among the lines that have come is gone to by asking for the page at its place: the lines on show
/// are then that page's, and no longer the list from its top. The pages before and after are asked
/// for as the listener nears either end of what has come, so the lines on show are always one run of
/// the list with nothing left out of its middle.
///
/// The helper may read the library from Music again between two pages. A page then tells of another
/// list than the one on show, by its `revision` or by how many lines it counts, and the list is begun
/// again from its top. What is on show stays until the new top has come.
///
/// A page that did not come is not asked for again by itself: the listener asks, or the app does when
/// the helper or Music is back.
public final class ListWatch {
    /// Which page one asking is for: the list's top, the page after or before what has come, or the
    /// page at a letter.
    enum Way: Sendable { case top, after, before, to }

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
    /// Goes up by one each time the lines on show are put in the place of others: when the top of the
    /// list has come, and when the page at a letter has. A screen that sees another number shows the
    /// lines from their first.
    public private(set) var run = 0
    /// How many lines were put before the first on show since the run began. A screen that sees the
    /// number grow moves its place down by as many, so that the listener's line stays put.
    public private(set) var before = 0

    private var turn = 0
    /// How many of the helper's lines come before the first on show. It is more than 0 once a letter
    /// far down was gone to.
    private var first = 0
    /// How many of the helper's lines come before the end of what is on show, with those this build
    /// could not read. The next page begins after them.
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
    /// True when the top of the list was last asked for and did not come, and whether it was asked for
    /// fresh.
    private var topless = false
    private var topFresh = false

    public init(send: @escaping (Asking) -> Void) { self.send = send }

    /// True when the list's last line has come.
    public var complete: Bool { total.map { reached >= $0 } ?? false }

    /// True when the list's first line is on show, as it is until a letter far down was gone to.
    public var topped: Bool { first == 0 }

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

    /// The listener has the line at `position` in sight. When that is near the end of what has come,
    /// the next page is asked for.
    public func near(_ position: Int) {
        guard !held, position >= lines.count - Self.ahead else { return }
        more()
    }

    /// The listener has the line at `position` in sight. When that is near the first of what has come,
    /// the page before it is asked for.
    public func nearTop(_ position: Int) {
        guard !held, position < Self.ahead else { return }
        earlier()
    }

    /// Asks for what did not come: the top of the list, or the page after what is on show.
    public func again() {
        guard !asking else { return }
        held = false
        if total == nil || topless { begin(fresh: topFresh) } else { more() }
    }

    private func more() {
        guard !asking, total != nil, !complete else { return }
        ask(.after, offset: reached)
    }

    private func earlier() {
        guard !asking, total != nil, first > 0 else { return }
        let from = max(0, first - Wire.page)
        ask(.before, offset: from, limit: first - from)
    }

    /// Where among the lines on show the helper's line after `offset` others is. Nil when it is not
    /// among them.
    public func index(of offset: Int) -> Int? {
        guard offset >= first, offset < reached, let page = pages.last(where: { $0.offset <= offset }), page.lines > 0 else { return nil }
        // A page may hold lines this build could not read. The place is then the nearest it has.
        return page.index + min(offset - page.offset, page.lines - 1)
    }

    /// The listener chose the letter that begins after `offset` lines. When that line is not on show,
    /// the page at it is asked for, and whatever page was on its way is no longer wanted. False when
    /// the list has no such line, or when the line is on show already.
    @discardableResult
    public func to(_ offset: Int) -> Bool {
        guard let total, offset >= 0, offset < total, index(of: offset) == nil else { return false }
        turn += 1
        held = false
        topless = false
        ask(.to, offset: offset)
        return true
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
            // It is not a page of the list on show. When the list was begun again for that twice
            // running, the helper's pages do not fit together at all.
            misfits += 1
            if misfits > Self.mostMisfits {
                held = true
                return .shown
            }
            top(fresh: false)
            return .begunAgain
        }
        misfits = 0
        switch asking.way {
        case .to: show(page, from: asking.offset)
        case .before:
            for place in pages.indices { pages[place].index += page.lines.count }
            pages.insert(Page(offset: asking.offset, index: 0, lines: page.lines.count), at: 0)
            lines = page.lines + lines
            first = asking.offset
            before += page.lines.count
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
        run += 1
        before = 0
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
        run += 1
        before = 0
    }

    /// How many lines before the end of what has come the next page is asked for.
    public static let ahead = 30

    /// How many times in a row a list is begun again because a page did not fit, before no more is
    /// asked for unasked.
    public static let mostMisfits = 2
}
