// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// One line of a list: its cover where the list has covers, its title, whose it is, and its length or how many
/// tracks it has. It carries no format: RateCue has one for what plays and for nothing else.
struct EntryLine: View {
    let entry: Entry
    /// True where some line of the list names a cover. Each line then keeps the place of one.
    var covers = false
    /// For a track of an album. It has its number then.
    var album: Numbered?
    @EnvironmentObject private var controller: Controller

    var body: some View {
        // One that is not to be tapped stands back, and so does one that Music goes past in a list.
        let back = !entry.playable || Says.goesPast(entry) != nil
        HStack(spacing: 12) {
            if covers { CoverView(name: entry.artwork).standsBack(back) }
            if let album, let number {
                ZStack(alignment: .trailing) {
                    Text(album.room).hidden()
                    Text(number)
                }
                .font(.callout.monospacedDigit()).lineLimit(1).fixedSize().foregroundColor(Look.dim)
                .frame(minWidth: album.discs ? 38 : 26, alignment: .trailing).standsBack(back)
            }
            NamesAndEnd(title: Says.named(entry), explicit: explicit, under: under, end: Says.beside(entry), back: back, playing: playing)
        }
        .lineRoom()
        .contentShape(Rectangle())
        .isFor(entry.item, .line)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            (playing ? "Playing: " : "") + Spoken.parts(number, Says.named(entry), explicit ? Says.explicit : nil, under, Says.besideSaid(entry))
        )
    }

    private var number: String? { album.map { $0.number(entry) } }

    private var explicit: Bool { entry.edition == .explicit }

    private var under: String {
        if let why = Says.unplayable(entry) ?? Says.goesPast(entry) { return why }
        guard let album else { return Says.under(entry) }
        return Says.whose(entry.artist == album.by ? "" : entry.artist, entry.edition == album.edition ? nil : entry.edition)
    }

    private var playing: Bool { entry.isPlaying(controller.state?.track) }
}

/// How the tracks of an album stand in its list: each with its number, and with its own artist only where that is another than the
/// album's. That a track is the clean version is said only where the album is not, since the album's head says it.
struct Numbered {
    let by: String
    let edition: Edition?
    /// True where the album has more than one disc and no headings for them. The disc's number is then before the track's.
    let discs: Bool
    /// As long as the longest number there is. Every line keeps that much room, so that the titles stand under one another, with large
    /// letters too.
    private(set) var room = ""

    init(by: String, edition: Edition? = nil, discs: Bool = false, tracks: [Entry]) {
        self.by = by
        self.edition = edition
        self.discs = discs
        room = tracks.map { number($0).map { $0 == "-" ? "-" : "0" } }.max { $0.count < $1.count }.map { String($0) } ?? ""
    }

    func number(_ track: Entry) -> String { track.trackNumber.map { discs ? "\(track.discNumber ?? 1)-\($0)" : "\($0)" } ?? "" }
}

/// The names in a line of a list, and what stands at its end: a length, or how many tracks there are. With very large letters
/// the end goes under the names, which then have the width of the line.
struct NamesAndEnd: View {
    let title: String
    var explicit = false
    var under = ""
    let end: String
    /// The line is not to be tapped, or Music goes past it.
    var back = false
    var playing = false
    @Environment(\.dynamicTypeSize) private var letters

    var body: some View {
        let large = letters.isAccessibilitySize
        let last = Text(end).font(.subheadline.monospacedDigit()).foregroundColor(Look.dim).lineLimit(1).standsBack(back)
        VStack(alignment: .leading, spacing: 2) {
            Marked(explicit: explicit) { Text(title).foregroundColor(playing ? Look.accent : Look.text).lineLimit(large ? 4 : 2) }.standsBack(back)
            if !under.isEmpty { Text(under).font(.subheadline).foregroundColor(Look.dim).lineLimit(large ? 3 : 1) }
            if large, !end.isEmpty { last }
        }
        Spacer(minLength: 8)
        if playing { Image(systemName: "speaker.wave.2.fill").font(.footnote).foregroundColor(Look.accent) }
        if !large { last.fixedSize() }
    }
}

/// A title with the mark of an explicit song or album after it: a letter in a small frame, in the color of the lesser words. It
/// stands beside the title and not in it, so a title that is too long for its lines is cut and the mark is there still.
struct Marked<Title: View>: View {
    let explicit: Bool
    @ViewBuilder let title: Title

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 6) {
            title
            if explicit {
                Text(Says.explicitMark).font(.caption2.bold()).foregroundColor(Look.dim).fixedSize()
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Look.dim, lineWidth: 1))
                    .accessibilityLabel(Says.explicit)
            }
        }
    }
}

extension View {
    /// A part of a line that is not to be tapped, or that Music goes past. It is plainly fainter than in another
    /// line and is still read: a title stands out from the ground by 4.5 to 1 in both looks. The words under the
    /// title never stand back. They say why, or what the line is, and are what is to be read there.
    func standsBack(_ back: Bool) -> some View { opacity(back ? 0.6 : 1) }

    /// A line that is not to be tapped. It is a button that is off, so that VoiceOver says as much. The system dims
    /// all of such a button, and of a link, with the words that say why. In this style it is left as it is drawn.
    ///
    /// On a television the focus goes to it as to any other, and a click does nothing: a list is moved by the focus alone, and would
    /// go no further than its last line that can be played.
    @ViewBuilder func still() -> some View {
        #if os(tvOS)
        Button {} label: { self }.accessibilityRemoveTraits(.isButton)
        #else
        Button {} label: { self }.buttonStyle(LineStyle()).disabled(true)
        #endif
    }
}

/// What VoiceOver reads for a line that has several parts: one after another, as sentences.
enum Spoken {
    /// Digits one by one, and not as one large number.
    static func digits(_ digits: String) -> String { digits.filter { !$0.isWhitespace }.map(String.init).joined(separator: " ") }

    static func parts(_ parts: String?...) -> String { self.parts(parts) }

    static func parts(_ parts: [String?]) -> String {
        parts.reduce(into: "") { said, part in
            var words = part ?? ""
            while let last = words.last, last == "." || last.isWhitespace { words.removeLast() }
            if !said.isEmpty, !words.isEmpty { said += said.hasSuffix(":") ? " " : ". " }
            said += words
        }
    }
}

/// A song's line: a tap plays it, and it has a second way, which is to play it next.
struct SongRow: View {
    let entry: Entry
    var covers = false
    var album: Numbered?
    @EnvironmentObject private var controller: Controller

    var body: some View {
        #if os(tvOS)
        if entry.playable { Button(action: play) { line }.contextMenu { ways } } else { line.still() }
        #else
        HStack(spacing: 0) {
            Button(action: play) { line }.lineStyle().disabled(!entry.playable)
            if entry.canPlayNext {
                // As high as the line, and a little into the edge, where a thumb comes from.
                Menu { ways } label: {
                    Image(systemName: "ellipsis").foregroundColor(Look.dim).barSize().frame(width: 44).frame(maxHeight: .infinity).contentShape(Rectangle())
                }
                .padding(.trailing, -8)
                .accessibilityLabel("Ways to play \(Says.named(entry))")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .contextMenu { ways }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if entry.canPlayNext { Button(action: playNext) { Label("Play next", systemImage: "text.insert") }.tint(Look.accent) }
        }
        #endif
    }

    private var line: some View { EntryLine(entry: entry, covers: covers, album: album) }

    @ViewBuilder private var ways: some View {
        if entry.canPlayNext {
            Button(action: playNext) { Label("Play next", systemImage: "text.insert") }
            Button(action: play) { Label("Play now", systemImage: "play") }
        }
    }

    private func play() {
        #if os(iOS)
        Keyboard.hide()
        #endif
        controller.play(entry)
    }

    private func playNext() {
        #if os(iOS)
        Keyboard.hide()
        #endif
        controller.playNext(entry)
    }
}

extension View {
    /// Asks before a song put next makes the music louder. It is asked over the whole of the app, since the line that was tapped may be gone
    /// by then.
    func asksBeforeItGetsLouder() -> some View { modifier(AsksLouder()) }
}

private struct AsksLouder: ViewModifier {
    @EnvironmentObject private var controller: Controller

    func body(content: Content) -> some View {
        let held = controller.held
        // The system takes the question from the screen at either answer, and says so before or after the button does what it does.
        let isOn = Binding { held != nil } set: { if !$0, let held { controller.letGo(held) } }
        content.background {
            Color.clear.alert(held?.question.title ?? "", isPresented: isOn, presenting: held) { held in
                WayBack(words: LouderNext.answers[0])
                Button(LouderNext.answers[1], role: .destructive) { controller.putNext(held) }
            } message: { Text($0.question.words) }
            .asksInSystemColors()
        }
    }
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
        default:
            if entry.playable {
                NavigationLink { ListScreen(entry: entry, catalog: catalog, controller: controller) } label: { line }
            } else {
                // A playlist with no tracks. It leads nowhere and has no mark for that at its end, where the number
                // stays in one column with the others.
                line.padding(.trailing, Measure.opens).still()
            }
        }
    }

    private var line: some View { EntryLine(entry: entry, covers: covers) }
}

/// A line of Home: an album opens, and a station or a playlist plays. One the helper does not play is dimmed.
struct HomeRow: View {
    let line: HomeLine
    @EnvironmentObject private var controller: Controller
    @Environment(\.dynamicTypeSize) private var letters

    var body: some View {
        if let album = line.album {
            NavigationLink { AlbumScreen(entry: album, controller: controller) } label: { face }
        } else if !line.offered {
            face.still()
        } else {
            Button {
                #if os(iOS)
                Keyboard.hide()
                #endif
                controller.play(line)
            } label: { face }
                .lineStyle()
        }
    }

    private var face: some View {
        let count = line.trackCount.map(Says.tracks) ?? ""
        return HStack(spacing: 12) {
            // The words under the title say what it is too. With very large letters they have the mark's room.
            if !letters.isAccessibilitySize {
                Image(systemName: line.kind == .station ? "dot.radiowaves.left.and.right" : line.kind == .playlist ? "music.note.list" : "square.stack")
                    .foregroundColor(Look.accent).frame(width: 28).standsBack(!line.offered)
            }
            NamesAndEnd(title: line.title, under: Says.under(line), end: count, back: !line.offered)
        }
        .lineRoom()
        .contentShape(Rectangle())
        .isFor(line, .line)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Spoken.parts(line.title, Says.under(line), count, line.offered ? nil : Says.homeNotPlayed))
    }
}
