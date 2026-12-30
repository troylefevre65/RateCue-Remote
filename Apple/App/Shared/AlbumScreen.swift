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
    /// The names at the head are in sight. The bar over the tracks has the title once they are not.
    @State private var headInSight = true

    init(entry: Entry, controller: Controller) {
        self.entry = entry
        _opened = StateObject(wrappedValue: Opened(make: { [weak controller] in controller?.open(entry) }, close: { [weak controller] in controller?.close($0) }))
    }

    private var album: OpenAlbum? { opened.what }
    private var listing: AlbumListing? { album?.listing }
    private var waits: Bool { album?.asking == true && listing == nil }
    private var title: String { listing?.title ?? Says.named(entry) }
    private var artist: String { listing?.artist ?? entry.artist }
    private var edition: Edition? { listing?.edition ?? entry.edition }
    /// Apple's search service gives the first 200 tracks of an album. What its line counted is then the truer number.
    private var count: Int? { [listing?.tracks.count, entry.trackCount].compactMap { $0 }.max() }

    var body: some View {
        List {
            Section {
                head
                Button { if let listing { controller.play(listing) } } label: { Label("Play album", systemImage: "play.fill") }
                    .buttonStyle(RemoteButton(main: true))
                    .isFor("play all")
                    .disabled(!waits && listing?.tracks.contains(where: \.playable) != true)
                    .notYet(waits)
                if let album, let said = album.said {
                    Reason(words: said, failed: album.failed, again: album.failed ? { controller.again(album) } : nil)
                } else if waits {
                    Reason(words: Says.asking)
                }
            }
            .besideTheLines()
            if let listing {
                let numbered = Numbered(by: artist, edition: edition, tracks: listing.tracks)
                ForEach(discs(listing), id: \.number) { disc in
                    if listing.discs { Heading(title: "Disc \(disc.number)").besideTheLines() }
                    ForEach(Array(disc.tracks.enumerated()), id: \.offset) { _, track in SongRow(entry: track, album: numbered) }.lines()
                }
                // Here is where the listener looks for the ones that are missing.
                if let short = Says.cameShort(listing.tracks.count, counted: entry.trackCount) {
                    Text(short).font(.footnote).foregroundColor(Look.dim).padding(.vertical, 6).besideTheLines()
                }
            }
            // The first tracks come to where this would be, and a tap on it would play one of them.
            if !artist.isEmpty, !waits {
                // An album names its artist and gives no reference for one. The artist is searched for by name.
                Button("More by this artist") { goToArtist(artist) }.isFor("artist", .line).foregroundColor(Look.accent).padding(.vertical, 6).besideTheLines()
            }
        }
        .remoteList()
        .navigationTitle(headInSight ? "" : title)
        .smallTitle()
        .saysAloud(album?.said)
        .onAppear { if let album { controller.shown(album) } }
        .onDisappear { if let album { controller.hidden(album) } }
    }

    private var head: some View {
        HStack(alignment: .center, spacing: 16) {
            // An album of Apple Music's names its cover, from a helper that names covers.
            if let cover = listing?.artwork ?? entry.artwork { CoverView(name: cover, side: Measure.cover * 2.5) }
            VStack(alignment: .leading, spacing: 4) {
                Marked(explicit: edition == .explicit) {
                    Text(title).font(.title2.bold()).foregroundColor(Look.text).lineLimit(4).minimumScaleFactor(0.8)
                }
                let whose = Says.whose(artist, edition)
                if !whose.isEmpty { Text(whose).foregroundColor(Look.dim).lineLimit(2) }
                if let count { Text(Says.tracks(count)).font(.footnote).foregroundColor(Look.dim) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .onAppear { headInSight = true }
        .onDisappear { headInSight = false }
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
