// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// One of the library's lists, what a line of one holds, a playlist's tracks, or the albums of an artist of Apple
/// Music. The list is as long from the start as it is in the library, and its lines come a page at a time, for the places
/// the listener has in sight. So a letter is gone to at once, and nothing on show moves when a page comes.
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
                .smallTitle()
                .saysAloud(list.said)
                .onAppear { controller.shown(list) }
                .onDisappear { controller.hidden(list) }
        }
    }

    private struct Lines: View {
        let list: OpenList
        @EnvironmentObject private var controller: Controller
        @Environment(\.footRoom) private var foot
        @Environment(\.dynamicTypeSize) private var size
        /// The name at the head of the list is in sight. The bar over the list has it once it is not.
        @State private var headInSight = true

        /// A list of the library has its letters down the right edge, where it is long enough for them.
        private var letters: [Letter] { list.letters.count > 1 && (list.total ?? 0) >= 20 ? list.letters : [] }

        var body: some View {
            ScrollViewReader { reader in
                #if os(tvOS)
                HStack(spacing: 20) {
                    whole
                    if !letters.isEmpty {
                        // The lines fade out under the top of the screen. So the one before the letter goes there, and the letter's
                        // first is clear of it.
                        LetterColumn(letters: letters) { reader.scrollTo(max(0, $0.offset - 1), anchor: .top) }
                    }
                }
                #else
                whole
                    .overlay(alignment: .trailing) {
                        if !letters.isEmpty {
                            LetterStrip(letters: letters, stands: list.letterInSight) { reader.scrollTo($0.offset, anchor: .top) }.padding(.bottom, foot)
                                // Before the lines, and not after the last of them.
                                .accessibilitySortPriority(1)
                        }
                    }
                    .refreshable { controller.afresh(list) }
                #endif
            }
            #if os(tvOS)
            // The bar over a list would take a sixth of the screen. What it has on a phone is at the head of the lines here.
            .navigationBarHidden(true)
            #else
            .navigationTitle(list.of == nil || !headInSight ? list.title : "")
            .toolbar { ToolbarItem(placement: .primaryAction) { readAgain } }
            #endif
        }

        private var readAgain: some View {
            Button { controller.afresh(list) } label: { Image(systemName: "arrow.clockwise") }
                // While a page is on its way the list is not asked for afresh as well.
                .notYet(list.asking)
                .accessibilityLabel("Have this list read from Music again")
        }

        private var whole: some View {
            List {
                Section { head }.besideTheLines()
                lines
            }
            .remoteList()
            // Far down a list its head is out of sight, and with it what is said there of a page that did not come.
            .overlay(alignment: .bottom) {
                if !headInSight, list.failed, let said = list.said {
                    Reason(words: said, failed: true) { controller.again(list) }
                        .padding(Measure.margin)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Measure.corner, style: .continuous))
                        .frame(maxWidth: 720)
                        .padding(Measure.margin)
                        .padding(.bottom, foot)
                }
            }
        }

        @ViewBuilder private var head: some View {
            #if os(tvOS)
            HStack(alignment: .center) {
                names
                Spacer()
                readAgain.buttonStyle(MarkStyle())
            }
            #else
            names
            #endif
            if list.offers.count > 1 {
                Picker("List", selection: Binding { list.list } set: { controller.choose($0, on: list) }) {
                    ForEach(list.offers, id: \.self) { Text(Says.called($0)).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            if list.isPlaylist {
                // One over the other where the letters are too large for both in a line.
                Group { if size.isAccessibilitySize { VStack(spacing: 12) { ways } } else { HStack(spacing: 12) { ways } } }.disabled(!list.playable)
            }
            if list.isAlbum { Reason(words: Says.playsAlone) }
            // The lines on show stay while they are asked for again.
            if let said = list.said {
                Reason(words: said, failed: list.failed, again: list.failed ? { controller.again(list) } : nil)
            } else if list.asking, list.total == nil {
                Reason(words: Says.asking)
                    #if os(tvOS)
                    // With nothing here to be chosen, the focus would go up to the tabs and stay there when the lines come.
                    .focusable()
                    #endif
            }
        }

        @ViewBuilder private var ways: some View {
            Button { controller.playWhole(list) } label: { Label("Play", systemImage: "play.fill") }
                .buttonStyle(RemoteButton(main: true)).isFor("play all").accessibilityLabel("Play playlist")
            Button { controller.playWhole(list, shuffled: true) } label: { Label("Shuffle", systemImage: "shuffle") }
                .buttonStyle(RemoteButton()).isFor("shuffle all").accessibilityLabel("Shuffle playlist")
        }

        private var names: some View {
            VStack(alignment: .leading, spacing: 4) {
                if list.of != nil || Measure.namesEveryList { Text(list.title).font(.title2.bold()).foregroundColor(Look.text) }
                // Under an album's title is whose it is, and under an artist of Apple Music its genre, where the helper gave one.
                if let of = list.of, list.isAlbum || list.catalog, !Says.under(of).isEmpty { Text(Says.under(of)).foregroundColor(Look.dim) }
                if let total = list.total {
                    Text(list.isPlaylist ? Says.tracks(total) : Says.listed(list.list, total)).font(.footnote).foregroundColor(Look.dim)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .onAppear { headInSight = true }
            .onDisappear { headInSight = false }
        }

        private var lines: some View {
            let covers = list.lines.contains { $0.artwork != nil }
            let album = list.isAlbum
                ? Numbered(by: list.of?.artist ?? "", discs: Set(list.lines.compactMap(\.discNumber)).count > 1, tracks: list.lines) : nil
            return ForEach(0..<(list.total ?? 0), id: \.self) { place in
                // Each place is one view, whatever is in it. Where that could not be told beforehand, the system would go through every
                // place at each change of the list, which took seconds for 30,000.
                ZStack { Place(list: list, entry: list.line(at: place), covers: covers, album: album) }
                    .padding(.trailing, letters.isEmpty ? 0 : 14)
                    .onAppear { controller.sees(list, place) }
                    .onDisappear { controller.loses(list, place) }
            }
            .lines()
        }
    }

    /// One place of a list: its line, or an empty one of the same height while the line has not come.
    private struct Place: View {
        let list: OpenList
        let entry: Entry?
        let covers: Bool
        let album: Numbered?
        @Environment(\.dynamicTypeSize) private var letters

        var body: some View {
            if let entry {
                if entry.kind == .song {
                    SongRow(entry: entry, covers: covers && !list.isAlbum, album: album)
                } else {
                    EntryRow(entry: entry, covers: covers, catalog: list.catalog)
                }
            } else {
                HStack(spacing: 12) {
                    if covers { CoverPlace() }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\u{2026}").foregroundColor(Look.dim)
                        Text(" ").font(.subheadline)
                        if letters.isAccessibilitySize { Text(" ").font(.subheadline) }
                    }
                }
                .lineRoom()
                .accessibilityLabel("This line has not come yet")
            }
        }
    }
}

extension Letter {
    /// As it is read out. The helper's mark for every line that begins with none from A to Z has a name.
    fileprivate var said: String { letter == "#" ? "Numbers and others" : letter }
}

#if os(iOS)
/// The letters of a list down its right edge. A finger on one, or drawn along the edge, brings the list to the first
/// line under that letter. Where the edge is too short for every letter, some are written and the ones between are dots,
/// each with its share of the edge to be touched. To VoiceOver it is one thing, to be stepped up and down from the letter the
/// list stands at.
struct LetterStrip: View {
    let letters: [Letter]
    /// Gives the letter the list stands at, by its place among them. It is asked with the one last gone to.
    let stands: (Int?) -> Int
    let go: (Letter) -> Void
    /// The letter a finger is on. The system may take the finger's gesture away, and the next touch begins anew all the same.
    @GestureState private var touched: Int?
    /// The letter last gone to, and when.
    @State private var gone: (place: Int, at: Date)?

    var body: some View {
        // Drawn anew for whoever has it read out. The list moves on by itself then, and tells nobody.
        TimelineView(.animation(minimumInterval: 1, paused: !Aloud.isHeard)) { _ in
            edge
                .accessibilityElement()
                .accessibilityLabel("Go to letter")
                .accessibilityValue(letters.indices.contains(now) ? letters[now].said : "")
                .accessibilityAdjustableAction { step(to: now + ($0 == .increment ? 1 : -1)) }
        }
        .frame(width: 22)
        .onChange(of: letters) { _ in gone = nil }
    }

    /// The letter the list stands at. It takes a moment to come to the one it was sent to.
    private var now: Int {
        if let gone, Date().timeIntervalSince(gone.at) < 2 { return gone.place }
        return stands(gone?.place)
    }

    private func step(to place: Int) {
        guard letters.indices.contains(place) else { return }
        gone = (place, Date())
        go(letters[place])
    }

    private var edge: some View {
        GeometryReader { room in
            let shown = written(in: room.size.height)
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, words in
                    Text(words).font(.system(size: 11, weight: .semibold)).foregroundColor(Look.accent).frame(maxHeight: .infinity)
                }
            }
            .frame(width: 22, height: min(room.size.height, CGFloat(shown.count) * 16))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local).updating($touched) { drag, touched, _ in
                touched = place(drag.location.y, min(room.size.height, CGFloat(shown.count) * 16))
            })
            .frame(maxHeight: .infinity)
        }
        .frame(width: 22)
        .onChange(of: touched) { place in
            // The list may have come anew under the finger, with fewer letters.
            guard let place, letters.indices.contains(place) else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            step(to: place)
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

    private func place(_ y: CGFloat, _ height: CGFloat) -> Int { min(max(Int(y / height * CGFloat(letters.count)), 0), letters.count - 1) }
}
#else
/// The letters of a list in a column beside it. A click on one brings the list to the first line under that letter.
struct LetterColumn: View {
    let letters: [Letter]
    let go: (Letter) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(letters.enumerated()), id: \.offset) { _, letter in
                Button { go(letter) } label: { Text(letter.letter) }
                    .buttonStyle(Mark())
                    .accessibilityLabel(letter.said)
            }
        }
        .frame(maxHeight: .infinity)
        .focusSection()
    }

    private struct Mark: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

        private struct Face: View {
            let configuration: Configuration
            @Environment(\.isFocused) private var focused

            var body: some View {
                configuration.label
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(focused ? Look.background : Look.accent)
                    .frame(width: 56, height: 31)
                    .background(Capsule().fill(focused ? Look.text : .clear))
                    .scaleEffect(focused ? 1.3 : 1)
                    .zIndex(focused ? 1 : 0)
                    .animation(.easeOut(duration: 0.1), value: focused)
            }
        }
    }
}
#endif
