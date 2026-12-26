// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// What was opened for a screen, and is put away when the screen goes for good. It is not when another screen
/// lies over it.
final class Opened<What: AnyObject>: ObservableObject {
    private let make: () -> What?
    private let close: (What) -> Void
    private(set) lazy var what: What? = make()

    init(make: @escaping () -> What?, close: @escaping (What) -> Void) {
        self.make = make
        self.close = close
    }

    deinit { if let what { close(what) } }
}

/// An album of Apple Music: a button that plays it from its top, its tracks in order, and the way to more by the
/// artist.
struct AlbumScreen: View {
    let entry: Entry
    @EnvironmentObject private var controller: Controller
    @StateObject private var opened: Opened<OpenAlbum>
    @Environment(\.goToArtist) private var goToArtist

    init(entry: Entry, controller: Controller) {
        self.entry = entry
        _opened = StateObject(wrappedValue: Opened(make: { [weak controller] in controller?.open(entry) }, close: { [weak controller] in controller?.close($0) }))
    }

    private var album: OpenAlbum? { opened.what }
    private var listing: AlbumListing? { album?.listing }

    var body: some View {
        List {
            Section {
                head
                if let said = album?.said { Reason(words: said, failed: album?.failed ?? false) { if let album { controller.again(album) } } }
                if album?.asking == true, listing == nil { Reason(words: Says.asking) }
            }
            .listRowBackground(Color.clear)
            if let listing {
                ForEach(discs(listing), id: \.number) { disc in
                    Section {
                        ForEach(Array(disc.tracks.enumerated()), id: \.offset) { _, track in
                            SongRow(entry: track, number: track.trackNumber, plain: track.artist == listing.artist)
                        }
                    } header: {
                        if listing.discs { Text("Disc \(disc.number)") }
                    }
                }
                if !listing.artist.isEmpty {
                    Section { Button("More by this artist") { goToArtist(listing.artist) } }
                }
            }
        }
        .remoteList()
        .navigationTitle(listing?.title ?? Says.named(entry))
        .smallTitle()
        .onAppear { if let album { controller.shown(album) } }
        .onDisappear { controller.choosingHidden() }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 16) {
                CoverView(name: listing?.artwork ?? entry.artwork, side: Measure.cover * 2.4)
                VStack(alignment: .leading, spacing: 4) {
                    Text(listing?.title ?? Says.named(entry)).font(.title3.bold()).foregroundColor(Look.text).lineLimit(3)
                    Text(listing?.artist ?? entry.artist).font(.subheadline).foregroundColor(Look.dim).lineLimit(2)
                    if let count = listing?.tracks.count ?? entry.trackCount { Text(Says.tracks(count)).font(.footnote).foregroundColor(Look.dim) }
                }
                Spacer(minLength: 0)
            }
            Button { if let listing { controller.play(listing) } } label: { Label("Play album", systemImage: "play.fill") }
                .buttonStyle(RemoteButton(main: true))
                .disabled(listing?.tracks.contains(where: \.playable) != true)
        }
        .padding(.vertical, 8)
    }

    private func discs(_ listing: AlbumListing) -> [(number: Int, tracks: [Entry])] {
        guard listing.discs else { return [(1, listing.tracks)] }
        return Dictionary(grouping: listing.tracks) { $0.discNumber ?? 1 }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
}

/// Leads to the search of Apple Music for an artist, from wherever an album is open.
private struct GoToArtist: EnvironmentKey { static let defaultValue: (String) -> Void = { _ in } }

extension EnvironmentValues {
    var goToArtist: (String) -> Void {
        get { self[GoToArtist.self] }
        set { self[GoToArtist.self] = newValue }
    }
}

extension View {
    /// A list on the app's own ground.
    @ViewBuilder func remoteList() -> some View {
        #if os(tvOS)
        listStyle(.grouped)
        #else
        if #available(iOS 16, *) {
            listStyle(.insetGrouped).scrollContentBackground(.hidden).background(Look.background.ignoresSafeArea())
        } else {
            listStyle(.insetGrouped)
        }
        #endif
    }

    @ViewBuilder func smallTitle() -> some View {
        #if os(tvOS)
        self
        #else
        navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
