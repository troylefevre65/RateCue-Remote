// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// One line of a list: its cover where the list has covers, its title, whose it is, and its length or how many
/// tracks it has.
struct EntryLine: View {
    let entry: Entry
    /// True where some line of the list names a cover. Each line then keeps the place of one.
    var covers = false
    /// Before the title, for a track of an album: its number.
    var number: Int?
    /// Under the title in place of whose it is, where the screen says that already.
    var plain = false
    @EnvironmentObject private var controller: Controller

    var body: some View {
        HStack(spacing: 12) {
            if covers { CoverView(name: entry.artwork) }
            if let number {
                Text("\(number)").font(.callout.monospacedDigit()).foregroundColor(Look.dim).frame(minWidth: 28, alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(Says.named(entry)).font(.body).foregroundColor(playing ? Look.accent : Look.text).lineLimit(2)
                if let under { Text(under).font(.subheadline).foregroundColor(Look.dim).lineLimit(1) }
            }
            Spacer(minLength: 8)
            if playing { Image(systemName: "speaker.wave.2.fill").font(.footnote).foregroundColor(Look.accent).accessibilityHidden(true) }
            Text(Says.beside(entry)).font(.subheadline.monospacedDigit()).foregroundColor(Look.dim).lineLimit(1).fixedSize()
        }
        .opacity(entry.playable ? 1 : 0.45)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spoken)
    }

    private var under: String? {
        let words = Says.unplayable(entry) ?? Says.goesPast(entry) ?? (plain ? "" : Says.under(entry))
        return words.isEmpty ? nil : words
    }

    private var spoken: String {
        (playing ? "Playing: " : "") + [Says.named(entry), under, Says.beside(entry)].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: ", ")
    }

    /// True for the track Music has.
    private var playing: Bool {
        guard entry.kind == .song, let track = controller.state?.track, !entry.title.isEmpty else { return false }
        return track.title == entry.title && track.artist == entry.artist && (entry.album == nil || entry.album == track.album)
    }
}

/// A song's line: a tap plays it, and it has a second way, which is to play it next.
struct SongRow: View {
    let entry: Entry
    var covers = false
    var number: Int?
    var plain = false
    @EnvironmentObject private var controller: Controller

    var body: some View {
        #if os(tvOS)
        Button(action: play) { EntryLine(entry: entry, covers: covers, number: number, plain: plain) }
            .disabled(!entry.playable)
            .contextMenu { ways }
        #else
        HStack(spacing: 4) {
            Button(action: play) { EntryLine(entry: entry, covers: covers, number: number, plain: plain) }
                .buttonStyle(.plain)
                .disabled(!entry.playable)
            if entry.canPlayNext {
                Menu { ways } label: {
                    Image(systemName: "ellipsis").foregroundColor(Look.dim).frame(width: 36, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Ways to play \(Says.named(entry))")
            }
        }
        .contextMenu { ways }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if entry.canPlayNext { Button { controller.playNext(entry) } label: { Label("Play next", systemImage: "text.insert") }.tint(Look.accent) }
        }
        #endif
    }

    @ViewBuilder private var ways: some View {
        if entry.canPlayNext { Button { controller.playNext(entry) } label: { Label("Play next", systemImage: "text.insert") } }
        if entry.playable { Button(action: play) { Label("Play now", systemImage: "play") } }
    }

    private func play() { controller.play(entry) }
}

/// Any line of a list: a song plays, and everything else opens.
struct EntryRow: View {
    let entry: Entry
    var covers = false
    /// True for what a search of Apple Music found. An artist there opens on its albums.
    var catalog = false
    @EnvironmentObject private var controller: Controller

    var body: some View {
        switch entry.kind {
        case .song: SongRow(entry: entry, covers: covers)
        case .album where catalog: NavigationLink { AlbumScreen(entry: entry, controller: controller) } label: { line }
        default: NavigationLink { ListScreen(entry: entry, catalog: catalog, controller: controller) } label: { line }.disabled(!entry.playable)
        }
    }

    private var line: some View { EntryLine(entry: entry, covers: covers) }
}

/// A line of Home: an album opens, and a station or a playlist plays. One the helper does not play is dimmed.
struct HomeRow: View {
    let line: HomeLine
    @EnvironmentObject private var controller: Controller

    var body: some View {
        if let album = line.album {
            NavigationLink { AlbumScreen(entry: album, controller: controller) } label: { face }
        } else {
            Button { controller.play(line) } label: { face }.disabled(!line.offered)
            #if os(iOS)
                .buttonStyle(.plain)
            #endif
        }
    }

    private var face: some View {
        HStack(spacing: 12) {
            Image(systemName: line.kind == .station ? "dot.radiowaves.left.and.right" : line.kind == .playlist ? "music.note.list" : "square.stack")
                .foregroundColor(Look.accent).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(line.title).foregroundColor(Look.text).lineLimit(2)
                Text(line.offered ? Says.under(line) : Says.homeNotPlayed).font(.subheadline).foregroundColor(Look.dim).lineLimit(1)
            }
            Spacer(minLength: 8)
            if let count = line.trackCount { Text(Says.tracks(count)).font(.subheadline).foregroundColor(Look.dim).fixedSize() }
        }
        .opacity(line.offered ? 1 : 0.45)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
