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
                if controller.atHome { Reason(words: Says.toSearch(.catalog)) } else { SearchWords() }
            }
            .listRowBackground(Color.clear)
            if controller.atHome { StartRows() } else { found }
        }
        .remoteList()
        .searchField("Search Apple Music")
        .navigationTitle("Apple Music")
    }

    @ViewBuilder private var found: some View {
        if let found = controller.found, !found.isEmpty {
            let covers = found.contains { $0.artwork != nil }
            Section {
                ForEach(Array(found.enumerated()), id: \.offset) { _, entry in EntryRow(entry: entry, covers: covers, catalog: true) }
            }
        }
    }
}

/// What the start page has: Home's sections, the playlists, and at its end why there is no Home.
private struct StartRows: View {
    @EnvironmentObject private var controller: Controller

    private struct Block: Identifiable {
        let id: Int
        var title: String?
        var reason: String?
        var rows: [StartRow] = []
    }

    /// The page's rows, each under its heading.
    private var blocks: [Block] {
        var blocks: [Block] = []
        for row in controller.startPage {
            if case let .title(title, reason) = row {
                blocks.append(Block(id: blocks.count, title: title, reason: reason))
            } else {
                if blocks.isEmpty { blocks.append(Block(id: 0)) }
                if case .last = row { blocks.append(Block(id: blocks.count)) }
                blocks[blocks.count - 1].rows.append(row)
            }
        }
        return blocks
    }

    var body: some View {
        ForEach(blocks) { block in
            Section {
                ForEach(Array(block.rows.enumerated()), id: \.offset) { _, row in
                    switch row {
                    case let .note(words): Reason(words: words)
                    case let .line(line): HomeRow(line: line)
                    case let .own(playlist): EntryRow(entry: playlist)
                    case let .last(words, asks): Reason(words: words, again: asks ? { controller.again() } : nil)
                    case .title: EmptyView()
                    }
                }
            } header: {
                if let title = block.title {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                        if let reason = block.reason { Text(reason).font(.footnote).foregroundColor(Look.dim) }
                    }
                }
            }
        }
        if controller.homeAsking, controller.home == nil { Section { Reason(words: Says.asking) }.listRowBackground(Color.clear) }
    }
}

/// The library on the Mac: searched for artists, albums and songs at once, and with nothing searched for its own lists.
struct LibraryShelf: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        List {
            if controller.sought.allSatisfy(\.isWhitespace) {
                Section {
                    ForEach(LibraryList.allCases, id: \.self) { list in
                        NavigationLink { ListScreen(list: list, controller: controller) } label: {
                            Label { Text(Says.called(list)).foregroundColor(Look.text) } icon: { Image(systemName: mark(list)).foregroundColor(Look.accent) }
                        }
                    }
                } footer: {
                    Text(Says.toSearch(.library))
                }
            } else {
                Section { SearchWords() }.listRowBackground(Color.clear)
                group("Artists", controller.foundArtists)
                group("Albums", controller.foundAlbums)
                // Of a helper that searches for songs alone, they are one list with no name over it.
                group(controller.foundAlbums == nil && controller.foundArtists == nil ? nil : "Songs", controller.found)
            }
        }
        .remoteList()
        .searchField("Search the library")
        .navigationTitle("Library")
    }

    @ViewBuilder private func group(_ title: String?, _ entries: [Entry]?) -> some View {
        if let entries, !entries.isEmpty {
            Section {
                ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in EntryRow(entry: entry) }
            } header: {
                if let title { Text(title) }
            }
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
            if let said = controller.playlistsSaid {
                Section { Reason(words: said, failed: controller.playlistsFailed) { controller.again() } }.listRowBackground(Color.clear)
            } else if controller.playlistsAsking, controller.playlists == nil {
                Section { Reason(words: Says.asking) }.listRowBackground(Color.clear)
            }
            if let playlists = controller.playlists, !playlists.isEmpty {
                Section { ForEach(Array(playlists.enumerated()), id: \.offset) { _, playlist in EntryRow(entry: playlist) } }
            }
        }
        .remoteList()
        #if os(iOS)
        .refreshable { controller.again() }
        #endif
        .navigationTitle("Playlists")
    }
}

/// What a search says of itself: that it is under way, that it found nothing, or why it did not come.
private struct SearchWords: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        if let said = controller.searchSaid {
            Reason(words: said, failed: controller.searchFailed, again: controller.searchFailed ? { controller.again() } : nil)
        } else if controller.searching {
            Reason(words: Says.searching)
        }
    }
}

extension View {
    /// The search field of a list, with the words the two searched lists share.
    func searchField(_ prompt: String) -> some View { modifier(SearchField(prompt: prompt)) }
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
