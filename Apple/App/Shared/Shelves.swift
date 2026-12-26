// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// Apple Music: searched for songs, albums or artists, and with nothing searched for the start page: Home, where the
/// helper has it, and the listener's own playlists.
struct AppleMusicShelf: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        List {
            Section {
                Picker("Search for", selection: Binding { controller.kind } set: { controller.choose($0) }) {
                    Text("Songs").tag(SearchKind.songs)
                    Text("Albums").tag(SearchKind.albums)
                    Text("Artists").tag(SearchKind.artists)
                }
                .pickerStyle(.segmented)
                ShelfWords()
            }
            .besideTheLines()
            if controller.atHome {
                ForEach(Array(controller.startPage.enumerated()), id: \.offset) { _, row in StartLine(row: row) }
            } else if let found = controller.found, !found.isEmpty {
                let covers = found.contains { $0.artwork != nil }
                ForEach(Array(found.enumerated()), id: \.offset) { _, entry in EntryRow(entry: entry, covers: covers, catalog: true) }.lines()
            }
        }
        .remoteList()
        .searchField("Search Apple Music")
        .placeTitle("Apple Music")
        .smallTitle()
        .shelf()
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
        List {
            if controller.sought.allSatisfy(\.isWhitespace) {
                ForEach(LibraryList.allCases, id: \.self) { list in
                    NavigationLink { ListScreen(list: list, controller: controller) } label: {
                        Label { Text(Says.called(list)).foregroundColor(Look.text) } icon: { Image(systemName: mark(list)).foregroundColor(Look.accent).frame(width: Measure.mark) }
                            .padding(.vertical, 6)
                            .lineRoom()
                    }
                }
                .lines()
            } else {
                ShelfWords().besideTheLines()
                // The short groups come first, so that none is under a long list of songs. Songs alone need no heading: an older
                // helper finds nothing else.
                let named = !(controller.foundArtists ?? []).isEmpty || !(controller.foundAlbums ?? []).isEmpty
                group("Artists", controller.foundArtists)
                group("Albums", controller.foundAlbums)
                group(named ? "Songs" : nil, controller.found)
            }
        }
        .remoteList()
        .searchField("Search the library")
        .placeTitle("Library")
        .smallTitle()
        .shelf()
    }

    @ViewBuilder private func group(_ title: String?, _ entries: [Entry]?) -> some View {
        if let entries, !entries.isEmpty {
            if let title { Heading(title: title).besideTheLines() }
            let covers = entries.contains { $0.artwork != nil }
            ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in EntryRow(entry: entry, covers: covers) }.lines()
        }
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

/// The listener's own playlists.
struct PlaylistsShelf: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        List {
            ShelfWords().besideTheLines()
            ForEach(Array((controller.playlists ?? []).enumerated()), id: \.offset) { _, playlist in EntryRow(entry: playlist) }.lines()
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

/// What stands over a list: how to search, that something is on its way, or why it did not come.
private struct ShelfWords: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        if let said = controller.shelfSaid { Reason(words: said.words, failed: said.failed, again: said.failed ? { controller.again() } : nil) }
    }
}

extension View {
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
