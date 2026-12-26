// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// One of the library's lists, what a line of one holds, a playlist's tracks, or the albums of an artist of Apple
/// Music. The lines come a page at a time, as the listener nears the end of what has come.
struct ListScreen: View {
    @EnvironmentObject private var controller: Controller
    @StateObject private var opened: Opened<OpenList>

    /// What a line opens on.
    init(entry: Entry, catalog: Bool = false, controller: Controller) {
        _opened = StateObject(wrappedValue: Opened(
            make: { [weak controller] in controller?.openList(entry, catalog: catalog) }, close: { [weak controller] in controller?.close($0) }
        ))
    }

    /// A list of the whole library.
    init(list: LibraryList, controller: Controller) {
        _opened = StateObject(wrappedValue: Opened(make: { [weak controller] in controller?.open(list) }, close: { [weak controller] in controller?.close($0) }))
    }

    var body: some View {
        if let list = opened.what {
            Lines(list: list)
                .navigationTitle(list.title)
                .smallTitle()
                .onAppear { controller.shown(list) }
                .onDisappear { controller.hidden(list) }
        }
    }

    private struct Lines: View {
        let list: OpenList
        @EnvironmentObject private var controller: Controller
        /// The letter that was gone to and whose page is on its way.
        @State private var awaited: Letter?

        var body: some View {
            ScrollViewReader { reader in
                List {
                    Section { head }.listRowBackground(Color.clear)
                    Section { lines } footer: { foot }
                }
                .remoteList()
                .onChange(of: list.run) { _ in
                    // The lines are others than before, and are shown from their first.
                    awaited = nil
                    if !list.lines.isEmpty { reader.scrollTo(0, anchor: .top) }
                }
                #if os(iOS)
                .overlay(alignment: .trailing) {
                    // A list of the library has its letters down the right edge, where it is long enough for them.
                    if list.letters.count > 1, (list.total ?? 0) >= 20 { LetterStrip(letters: list.letters) { go(to: $0, lifted: $1, reader) } }
                }
                .refreshable { controller.afresh(list) }
                #endif
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if !list.catalog {
                        Button { controller.afresh(list) } label: { Image(systemName: "arrow.clockwise") }
                            .accessibilityLabel("Have this list read from Music again")
                    }
                }
            }
        }

        @ViewBuilder private var head: some View {
            if list.offers.count > 1 {
                Picker("List", selection: Binding { list.list } set: { controller.choose($0, on: list) }) {
                    ForEach(list.offers, id: \.self) { Text(Says.called($0)).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            if list.isPlaylist {
                HStack(spacing: 12) {
                    Button { controller.playWhole(list) } label: { Label("Play", systemImage: "play.fill") }
                        .buttonStyle(RemoteButton(main: true)).accessibilityLabel("Play playlist")
                    Button { controller.playWhole(list, shuffled: true) } label: { Label("Shuffle", systemImage: "shuffle") }
                        .buttonStyle(RemoteButton()).accessibilityLabel("Shuffle playlist")
                }
                .disabled(!list.playable)
            }
            if list.isAlbum { Reason(words: Says.playsAlone) }
            if let said = list.said { Reason(words: said, failed: list.failed) { controller.again(list) } }
            if list.asking, list.lines.isEmpty { Reason(words: Says.asking) }
        }

        private var lines: some View {
            let covers = list.lines.contains { $0.artwork != nil }
            // A line is known by its place in the whole list, so that lines put before the first do not move the others.
            return ForEach(Array(list.lines.enumerated()), id: \.offset) { place, entry in
                Group {
                    if entry.kind == .song {
                        SongRow(entry: entry, covers: covers, number: list.isAlbum ? entry.trackNumber : nil, plain: list.isAlbum)
                    } else {
                        EntryRow(entry: entry, covers: covers, catalog: list.catalog)
                    }
                }
                .id(place)
                .onAppear { controller.near(list, place) }
            }
        }

        @ViewBuilder private var foot: some View {
            if let total = list.total, total > 0, !list.lines.isEmpty {
                if list.asking {
                    Text(Says.asking)
                } else if list.complete, list.topped {
                    Text(list.isPlaylist ? Says.tracks(total) : list.catalog ? Says.albums(total) : Says.listed(list.list, total))
                }
            }
        }

        private func go(to letter: Letter, lifted: Bool, _ reader: ScrollViewProxy) {
            if let place = controller.place(of: letter, in: list, ask: lifted) { reader.scrollTo(place, anchor: .top) } else if lifted { awaited = letter }
        }
    }
}

#if os(iOS)
/// The letters of a list down its right edge. A finger on one, or drawn along the edge, brings the list to the first
/// line under that letter. Where the edge is too short for every letter, some are written and the ones between are dots,
/// each with its share of the edge to be touched.
struct LetterStrip: View {
    let letters: [Letter]
    let go: (Letter, _ lifted: Bool) -> Void
    @State private var touched: Int?

    var body: some View {
        GeometryReader { room in
            let shown = written(in: room.size.height)
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, words in
                    Text(words).font(.system(size: 11, weight: .semibold)).foregroundColor(Look.accent).frame(maxHeight: .infinity)
                }
            }
            .frame(width: 22, height: min(room.size.height, CGFloat(shown.count) * 16))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { touch($0.location.y, min(room.size.height, CGFloat(shown.count) * 16), lifted: false) }
                .onEnded { touch($0.location.y, min(room.size.height, CGFloat(shown.count) * 16), lifted: true) })
            .frame(maxHeight: .infinity)
        }
        .frame(width: 22)
        .accessibilityElement()
        .accessibilityLabel("Letters")
        .accessibilityValue(touched.map { letters[$0].letter } ?? letters[0].letter)
        .accessibilityAdjustableAction { direction in
            let next = (touched ?? 0) + (direction == .increment ? 1 : -1)
            guard letters.indices.contains(next) else { return }
            touched = next
            go(letters[next], true)
        }
    }

    private func written(in height: CGFloat) -> [String] {
        let most = max(3, Int(height / 13))
        guard letters.count > most else { return letters.map(\.letter) }
        // Every other place is a dot for the letters between the two beside it.
        let steps = (most + 1) / 2
        return (0..<steps).flatMap { step -> [String] in
            let letter = letters[step * (letters.count - 1) / max(1, steps - 1)].letter
            return step == steps - 1 ? [letter] : [letter, "•"]
        }
    }

    private func touch(_ y: CGFloat, _ height: CGFloat, lifted: Bool) {
        let place = min(max(Int(y / height * CGFloat(letters.count)), 0), letters.count - 1)
        if place != touched { UISelectionFeedbackGenerator().selectionChanged() }
        if place != touched || lifted { go(letters[place], lifted) }
        touched = lifted ? nil : place
    }
}
#endif
