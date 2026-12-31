// SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import RemoteModel
import SwiftUI

/// The app on an Apple TV: read across the room, and driven by the arrows, a click and Play/Pause of its remote. Now
/// Playing comes first, and what there is to choose from is in the tabs beside it.
struct RootView: View {
    private enum Tab: String, Codable {
        case playing, appleMusic, library, playlists, settings

        /// The list in it, where it has one of the three.
        var shelf: Controller.Shelf? { Controller.Shelf(rawValue: rawValue) }
    }

    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var stand: Stand
    @State private var tab = Tab.playing
    @State private var link: OpenedLink?
    /// Another number has the Apple Music shelf begin from its first screen.
    @State private var run = 0
    /// True while Now Playing has the list of what comes open, or the star.
    @State private var opened = false
    /// True while the words of the track lie over it.
    @State private var lyrics = false

    private struct OpenedLink: Identifiable {
        let id = UUID()
        let text: String
    }

    var body: some View {
        TabView(selection: Binding(get: { tab }, set: choose)) {
            TelevisionPlaying(opened: $opened, lyrics: $lyrics) { link = OpenedLink(text: "") }
                .tabItem { Label("Now Playing", systemImage: "play.circle") }.tag(Tab.playing)
            // With no helper there is nothing to choose from.
            if controller.hasHelper {
                // What was open in them is another helper's once the library has begun anew.
                shelf(.appleMusic, "Apple Music", "magnifyingglass") { AppleMusicShelf() }.id([controller.libraryBegun, run])
                shelf(.library, "Library", "books.vertical") { LibraryShelf() }.id([controller.libraryBegun])
                shelf(.playlists, "Playlists", "music.note.list") { PlaylistsShelf() }.id([controller.libraryBegun])
            }
            SettingsScreen().tabItem { Label("Settings", systemImage: "gearshape") }.tag(Tab.settings)
        }
        .background(Look.background.ignoresSafeArea())
        .environment(\.goToArtist) { artist in
            controller.albums(by: artist)
            run += 1
            tab = .appleMusic
        }
        // The button does here what it does in every player, whichever tab is open. It asks for what is not so on show, as the mark
        // does.
        .onPlayPauseCommand { controller.transport(controller.isPlaying ? .pause : .play) }
        .onOpenURL {
            // It is for a Mac, and not for the demo.
            if controller.isDemo { stand.leave(for: $0.absoluteString) } else { link = OpenedLink(text: $0.absoluteString) }
        }
        .fullScreenCover(item: $link) { PairScreen(controller: controller, opened: $0.text.isEmpty ? nil : $0.text).inTheChosenLook() }
        .asksBeforeItGetsLouder()
        .saysWhatCame(controller)
        .goesOn($tab)
        .demoMarked()
        .onAppear { if let text = stand.takesLink() { link = OpenedLink(text: text) } }
        .presents(OnStage(reads: tab != .playing || opened, follows: lyrics))
        // A removed remote has only the way back to its pairing.
        .onChange(of: controller.hasHelper) {
            guard !$0 else { return }
            lyrics = false
            if tab.shelf != nil { tab = .playing }
        }
    }

    private func choose(_ next: Tab) {
        if let shelf = next.shelf { controller.go(to: shelf) }
        tab = next
    }

    private func shelf(_ tab: Tab, _ title: String, _ mark: String, @ViewBuilder _ content: @escaping () -> some View) -> some View {
        NavigationView { content() }
            .overlay(alignment: .bottom) { Becoming().padding(.bottom, 24) }
            .tabItem { Label(title, systemImage: mark) }
            .tag(tab)
    }
}

/// What becomes of a choice, over the list it was made in, and what the helper would not do, over the page it was asked on.
struct Becoming: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        if controller.said != nil || controller.progress != nil {
            SaidLines().padding(.horizontal, 40).padding(.vertical, 18).background(.regularMaterial, in: Capsule()).transition(.opacity)
        }
    }
}

/// Now Playing across the room: the picture at the left, large, and beside it the names, the format, the position and the
/// controls.
struct TelevisionPlaying: View {
    /// What it has open, for its root to know.
    @Binding var opened: Bool
    /// The words of the track lie over it.
    @Binding var lyrics: Bool
    let pair: () -> Void
    @EnvironmentObject private var controller: Controller
    @Environment(\.dynamicTypeSize) private var letters
    /// The list of what comes is in the picture's place.
    @State private var upNext = false
    @State private var accessories = false
    @State private var questions = Questions()
    @State private var id = UUID()
    @FocusState private var focus: OnTelevision?
    @AccessibilityFocusState private var voice: OnDevice?

    private var track: RemoteState.Track? { controller.state?.track }
    private var listed: Bool { upNext && track != nil && controller.upNextKnown }

    var body: some View {
        Group {
            if controller.hasHelper { content } else { NoHelper(pair: pair) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ground())
        .asks($questions)
        .fullScreenCover(isPresented: $lyrics) { TelevisionLyrics { lyrics = false }.inTheChosenLook() }
        .onAppear {
            controller.upNextShown(by: id)
            controller.nowPlaying(inSight: questions.adding == nil, by: id)
        }
        .onDisappear {
            accessories = false
            controller.upNextHidden(by: id)
            controller.nowPlaying(inSight: false, by: id)
        }
        .onChange(of: listed || accessories) { opened = $0 }
        // The list of playlists lies over this.
        .onChange(of: questions.adding == nil) { controller.nowPlaying(inSight: $0, by: id) }
        // The button for the passcode goes once it is clicked. The focus would go to the nearest mark, which is the way back to
        // the track's start, and a second click would take it.
        .onChange(of: controller.passcodeUnderWay) { if $0, listed { focus = .upNext } }
        // So does the button that opens Music, once Music is open. Whoever clicks it again, since nothing seems to happen, is not to have Music
        // play.
        .onChange(of: controller.canOpenMusic) {
            guard !$0, focus == .open else { return }
            focus = .play
            controller.secondTap.changedInFocus()
        }
    }

    private var content: some View {
        HStack(alignment: .center, spacing: 90) {
            // The notices are under the picture, which gives way to them, so that the controls stay where they are.
            VStack(spacing: 24) {
                Group {
                    if listed {
                        UpNextView()
                    } else if controller.noTrack != nil {
                        NoTrack().focused($focus, equals: .open)
                    } else {
                        TrackPicture()
                    }
                }
                .frame(maxWidth: 700, maxHeight: 700)
                NoticeList(questions: $questions, voice: $voice)
            }
            .frame(width: 700)
            .focusSection()
            // Closer together with a row more, so that the names need not get smaller.
            VStack(alignment: .leading, spacing: accessories ? 24 : 30) {
                LinkWords().font(.callout).lineLimit(3)
                names
                if let state = controller.state { format(state) }
                PositionLine.television.opacity(track == nil ? 0 : 1)
                controls
                SaidLines()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: .infinity)
        .overlay(alignment: .top) { WayToPlay(focus: $focus).frame(height: 2) }
        .safeAreaInset(edge: .bottom, spacing: 16) { mastering }
    }

    @ViewBuilder private var names: some View {
        if let track {
            VStack(alignment: .leading, spacing: 8) {
                Text(Says.named(track)).font(.title2.bold()).foregroundColor(Look.text).lineLimit(2).minimumScaleFactor(0.75)
                if !Says.under(track).isEmpty { Text(Says.under(track)).foregroundColor(Look.dim).lineLimit(2) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }

    /// The format, and beside it the rest of what RateCue says. There is room for all of it here, so none of it is behind a
    /// click. What is called out has its line with every track: it is known a moment after one has begun, and the controls are to stay
    /// where they are.
    private func format(_ state: RemoteState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 28) {
                FormatPill(opened: .constant(true), voice: $voice)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(FormatRest.lines(state, noticed: controller.deviceShown?.notice != nil, level: false), id: \.self) { Text(letters.holding($0)) }
                }
                .font(.caption).foregroundColor(Look.dim).fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            }
            if track != nil {
                Text(" ").font(.footnote).hidden().frame(maxWidth: .infinity)
                    .overlay(alignment: .leading) { CallOut(state: state).lineLimit(1).minimumScaleFactor(0.6) }
            }
        }
    }

    /// How the track was mastered and what Music does to its level, in whole sentences, at the foot of the page. There are two lines for it
    /// with every track, for the same reason.
    private var mastering: some View {
        Text(" \n ").hidden().fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            .overlay(alignment: .topLeading) {
                if track != nil, let words = controller.state.flatMap(Says.level) { Text(letters.holding(words)).minimumScaleFactor(0.7) }
            }
            .font(.caption).foregroundColor(Look.dim)
            .accessibilityHidden(true)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 26) {
            TelevisionTransport(apart: 26, focus: $focus)
            HStack(spacing: 26) {
                SettingMark(which: .shuffle)
                SettingMark(which: .repeats)
                if track != nil {
                    let star = accessories ? "Put the star and Add to playlist away" : "The star, and Add to playlist"
                    RoundMark(name: "star.circle", spoken: star, on: accessories, focus: $focus) { accessories.toggle() }
                    RoundMark(name: "quote.bubble", spoken: "Lyrics", focus: $focus) { lyrics = true }
                    if controller.upNextKnown {
                        Button {
                            upNext.toggle()
                            Aloud.say(upNext ? UpNextView.opened : UpNextView.closed)
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "list.bullet")
                                Text("Up Next: \(controller.comes)").font(.callout).lineLimit(1)
                            }
                        }
                        .buttonStyle(MarkStyle(on: listed, wide: true))
                        .focused($focus, equals: .upNext)
                        .accessibilityHint(listed ? "Puts the list away." : "Shows what comes after this track.")
                    }
                }
            }
            if accessories, track != nil { Accessories(questions: $questions) }
        }
        .focusSection()
    }
}

extension PositionLine {
    /// As the TV has it.
    static var television: PositionLine { PositionLine(bar: 8, font: .caption) }
}

/// Where the focus is on a page with the transport, as far as it is sent on from there or held.
enum OnTelevision: Hashable { case way, open, play, upNext, mark(String) }

/// The transport: back, play or pause, the next track, and fifteen seconds back and on. Now Playing has it, and so has the page with the
/// track's words.
struct TelevisionTransport: View {
    /// The room between two of its marks.
    let apart: CGFloat
    let focus: FocusState<OnTelevision?>.Binding
    @EnvironmentObject private var controller: Controller

    var body: some View {
        HStack(spacing: apart) {
            RoundMark(name: "backward.fill", spoken: "Back: to the start of the track, or to the track before", focus: focus) { controller.transport(.back) }
            let playing = controller.isPlaying
            RoundMark(name: playing ? "pause.fill" : "play.fill", spoken: playing ? "Pause" : "Play", at: .play, focus: focus) {
                controller.transport(playing ? .pause : .play)
            }
            RoundMark(name: "forward.fill", spoken: "Next track", focus: focus) { controller.transport(.next) }
            // There is no finger to draw along the position here, so it is moved by fifteen seconds.
            RoundMark(name: "gobackward.15", spoken: "Fifteen seconds back", focus: focus) { move(by: -15) }.closed(controller.position == nil)
            RoundMark(name: "goforward.15", spoken: "Fifteen seconds on", focus: focus) { move(by: 15) }.closed(controller.position == nil)
        }
        .closed(!controller.canAct)
    }

    /// The time it has come to is said: the focus stays on the mark, and does not come to the position.
    private func move(by seconds: Double) {
        controller.move(by: seconds)
        Aloud.say(controller.position.map(FormatWords.timeSaid), atOnce: true)
    }
}

/// What the focus meets first on its way to the transport from elsewhere, and nobody sees. It would go to the nearest mark, which is one at
/// an end of the row, and is sent on to play or pause from here. On its way out it does not meet it.
struct WayToPlay: View {
    let focus: FocusState<OnTelevision?>.Binding
    @EnvironmentObject private var controller: Controller

    var body: some View {
        Color.clear
            .focusable(focus.wrappedValue == nil && controller.canAct)
            .focused(focus, equals: .way)
            // Sent on in the next turn: this is told while the focus is still being given.
            .onChange(of: focus.wrappedValue) { if $0 == .way { DispatchQueue.main.async { focus.wrappedValue = .play } } }
            .accessibilityHidden(true)
    }
}

/// A round button that says where the focus is.
struct RoundMark: View {
    let name: String
    let spoken: String
    var on = false
    var at: OnTelevision?
    let focus: FocusState<OnTelevision?>.Binding
    let act: () -> Void

    var body: some View {
        Button(action: act) { Image(systemName: name) }.buttonStyle(MarkStyle(on: on)).focused(focus, equals: at ?? .mark(name)).accessibilityLabel(spoken)
    }
}

/// A round button of a page with the transport, or with `wide` a long one with words. The one that is chosen is bright, and one that
/// stands for something that is on has the accent.
struct MarkStyle: ButtonStyle {
    var on = false
    var wide = false

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, on: on, wide: wide) }

    private struct Face: View {
        let configuration: Configuration
        let on: Bool
        let wide: Bool
        @Environment(\.isFocused) private var focused

        var body: some View {
            configuration.label
                .font(.system(size: 36, weight: .semibold))
                .foregroundColor(focused ? Look.background : on ? Look.accent : Look.text)
                .padding(.horizontal, wide ? 32 : 0)
                .frame(width: wide ? nil : 92, height: 92)
                .background(Capsule().fill(focused ? Look.text : on ? Look.accent.opacity(0.18) : Look.dim.opacity(0.16)))
                .scaleEffect(configuration.isPressed ? 0.96 : focused ? 1.08 : 1)
                .animation(.easeOut(duration: 0.12), value: focused)
        }
    }
}
#endif
