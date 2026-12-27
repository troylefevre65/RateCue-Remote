// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// Apple Music: searched for songs, albums or artists, and with nothing searched for the start page: Home, where the
/// helper has it, and the listener's own playlists.
struct AppleMusicShelf: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        Held(Shelved(.appleMusic, controller)) { shown in
            #if os(tvOS)
            // The letters stand over the list, so the start page is at its top whenever somebody types.
            List {
                head(shown)
                if shown.nothingSought { start(shown) } else { found(shown) }
            }
            #else
            // What was found lies over the start page, which is where it was left once the words are gone again.
            List {
                head(shown)
                start(shown)
            }
            .liesUnder(!shown.nothingSought) {
                List {
                    head(shown)
                    found(shown)
                }
                .beginsAtItsTop(shown.found.query, Top.ofTheList)
            }
            #endif
        }
        .remoteList()
        .searchField("Search Apple Music")
        .placeTitle("Apple Music")
        .smallTitle()
        .shelf()
    }

    private func head(_ shown: Shelved) -> some View {
        Section {
            Picker("Search for", selection: Binding { controller.kind } set: { controller.choose($0) }) {
                Text("Songs").tag(SearchKind.songs)
                Text("Albums").tag(SearchKind.albums)
                Text("Artists").tag(SearchKind.artists)
            }
            .pickerStyle(.segmented)
            .id(Top.ofTheList)
            ShelfWords(said: shown.said)
        }
        .besideTheLines()
    }

    private func start(_ shown: Shelved) -> some View { ForEach(Array(shown.start.enumerated()), id: \.offset) { _, row in StartLine(row: row) } }

    @ViewBuilder private func found(_ shown: Shelved) -> some View {
        if let found = shown.found.lines, !found.isEmpty {
            let covers = found.contains { $0.artwork != nil }
            ForEach(Array(found.enumerated()), id: \.offset) { _, entry in EntryRow(entry: entry, covers: covers, catalog: true) }.lines()
        }
    }
}

/// A row of the start page: a heading, a line of Home, one of the listener's own playlists, or words.
private struct StartLine: View {
    let row: StartRow
    @EnvironmentObject private var controller: Controller

    var body: some View {
        switch row {
        case let .note(words): Text(words).font(.footnote).foregroundColor(Look.dim).besideTheLines()
        case let .title(title, reason): Heading(title: title, reason: reason).besideTheLines()
        case let .line(line): HomeRow(line: line).lines()
        case let .own(playlist): EntryRow(entry: playlist).lines()
        case let .last(words, asks):
            Button { controller.again() } label: {
                Text(words).font(.footnote).foregroundColor(Look.dim).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    .wideOfTheFinger()
            }
            .lineStyle()
            .disabled(!asks)
            .accessibilityHint(asks ? "Asks whether there is a Home now." : "")
            .padding(.top, 14)
            .besideTheLines()
        }
    }
}

/// The library on the Mac: searched for artists, albums and songs at once, and with nothing searched for its own lists.
struct LibraryShelf: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        Held(Shelved(.library, controller)) { shown in
            List {
                if shown.nothingSought {
                    ForEach(LibraryList.allCases, id: \.self) { list in
                        NavigationLink { ListScreen(list: list, controller: controller) } label: {
                            Label { Text(Says.called(list)).foregroundColor(Look.text) } icon: { Image(systemName: mark(list)).foregroundColor(Look.accent).frame(width: Measure.mark) }
                                .padding(.vertical, 6)
                                .lineRoom()
                        }
                    }
                    .lines()
                } else {
                    ForEach(Array(FoundRow.rows(shown.said, shown.found).enumerated()), id: \.offset) { _, row in FoundLine(row: row) }
                }
            }
            .beginsAtItsTop(shown.found.query, 0)
        }
        .remoteList()
        .searchField("Search the library")
        .placeTitle("Library")
        .smallTitle()
        .shelf()
    }

    private func mark(_ list: LibraryList) -> String {
        switch list {
        case .artists: "music.mic"
        case .albums: "square.stack"
        case .songs: "music.note"
        case .genres: "guitars"
        case .composers: "music.quarternote.3"
        }
    }
}

/// A row of what the library has for the words: what is said of the search, a heading, or a line that was found.
private enum FoundRow {
    case words(Controller.Said), heading(String), line(Entry, covers: Bool)

    static func rows(_ said: Controller.Said?, _ found: Finding) -> [FoundRow] {
        // The short groups come first, so that none is under a long list of songs. Songs alone need no heading: an older helper finds
        // nothing else.
        let named = !(found.artists ?? []).isEmpty || !(found.albums ?? []).isEmpty
        return (said.map { [.words($0)] } ?? []) + group("Artists", found.artists) + group("Albums", found.albums) + group(named ? "Songs" : nil, found.lines)
    }

    private static func group(_ title: String?, _ entries: [Entry]?) -> [FoundRow] {
        guard let entries, !entries.isEmpty else { return [] }
        let covers = entries.contains { $0.artwork != nil }
        return (title.map { [.heading($0)] } ?? []) + entries.map { .line($0, covers: covers) }
    }
}

private struct FoundLine: View {
    let row: FoundRow

    var body: some View {
        switch row {
        case let .words(said): ShelfWords(said: said).besideTheLines()
        case let .heading(title): Heading(title: title).besideTheLines()
        case let .line(entry, covers): EntryRow(entry: entry, covers: covers).lines()
        }
    }
}

/// The listener's own playlists.
struct PlaylistsShelf: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        Held(Shelved(.playlists, controller)) { shown in
            List {
                ShelfWords(said: shown.said).besideTheLines()
                ForEach(Array(shown.playlists.enumerated()), id: \.offset) { _, playlist in EntryRow(entry: playlist) }.lines()
            }
        }
        .remoteList()
        #if os(iOS)
        .refreshable { controller.again() }
        #endif
        .placeTitle("Playlists")
        .smallTitle()
        .shelf()
    }
}

/// All that one of the three lists shows.
private struct Shelved {
    let said: Controller.Said?
    let nothingSought: Bool
    /// The start page, which is on show while nothing is searched for.
    let start: [StartRow]
    let found: Finding
    let playlists: [Entry]

    init(_ shelf: Controller.Shelf, _ controller: Controller) {
        said = controller.said(on: shelf)
        nothingSought = controller.sought.allSatisfy(\.isWhitespace)
        start = shelf == .appleMusic ? controller.startPage : []
        found = shelf == .playlists ? Finding() : controller.finding(in: shelf == .library ? .library : .catalog)
        playlists = shelf == .playlists ? controller.playlists ?? [] : []
    }
}

/// What a list shows. Once something that was opened from it lies over it, it goes on showing what it did then. A line that went
/// would take along what was opened from it, and lines do go meanwhile: other words are searched for in the next list, or Home and
/// the playlists come anew.
private struct Held<What, Content: View>: View {
    let now: What
    let content: (What) -> Content
    @State private var held: What?

    init(_ now: What, @ViewBuilder content: @escaping (What) -> Content) {
        self.now = now
        self.content = content
    }

    var body: some View { content(held ?? now).onAppear { held = nil }.onDisappear { held = now } }
}

/// What stands over a list: how to search, that something is on its way, or why it did not come.
private struct ShelfWords: View {
    let said: Controller.Said?
    @EnvironmentObject private var controller: Controller

    var body: some View {
        if let said { Reason(words: said.words, failed: said.failed, again: said.failed ? { controller.again() } : nil) }
    }
}

/// The first row of a list, where it has no place of its own to be known by.
private enum Top { case ofTheList }

extension View {
    /// What another search found begins at its top, wherever in the list the listener was. On a television the letters stand over the
    /// list, so it is at its top whenever somebody types.
    @ViewBuilder fileprivate func beginsAtItsTop(_ found: SearchWatch.Query?, _ top: some Hashable) -> some View {
        #if os(tvOS)
        self
        #else
        ScrollViewReader { reader in onChange(of: found) { _ in reader.scrollTo(top, anchor: .top) } }
        #endif
    }

    /// Another list lies over this one for a while. This one stays as it is meanwhile, the place it was left at with it, and nobody is
    /// led to it.
    fileprivate func liesUnder(_ covered: Bool, @ViewBuilder _ other: () -> some View) -> some View {
        ZStack {
            opacity(covered ? 0 : 1).disabled(covered).accessibilityElement(children: .contain).accessibilityHidden(covered)
            if covered { other() }
        }
    }

    /// The search field of a list, with the words the two searched lists share.
    func searchField(_ prompt: String) -> some View { modifier(SearchField(prompt: prompt)) }

    /// One of the three lists. The controller is told while it is on show.
    fileprivate func shelf() -> some View { modifier(Shelf()) }
}

private struct Shelf: ViewModifier {
    @EnvironmentObject private var controller: Controller

    func body(content: Content) -> some View { content.onAppear { controller.shelvesShown() }.onDisappear { controller.shelvesHidden() } }
}

private struct SearchField: ViewModifier {
    let prompt: String
    @EnvironmentObject private var controller: Controller

    func body(content: Content) -> some View {
        let words = Binding { controller.sought } set: { controller.typed($0) }
        #if os(tvOS)
        content.searchable(text: words, prompt: prompt).onSubmit(of: .search) { controller.submitted(controller.sought) }
        #else
        content
            .searchable(text: words, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
            .onSubmit(of: .search) { controller.submitted(controller.sought) }
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
        #endif
    }
}
