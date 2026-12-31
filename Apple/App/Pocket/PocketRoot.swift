// SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import RemoteModel
import SwiftUI

/// The app's window on an iPhone and an iPad. The library and Now Playing are both there all the time, and `Arrangement`
/// says by the window's size alone whether they are seen one at a time, side by side or one over the other. So what is open
/// stays open when an iPad is turned, when its window is made smaller, and when a phone is opened out.
struct RootView: View {
    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var stand: Stand
    /// Now Playing is over the library, where only one of the two is seen.
    @State private var playing = true
    @State private var sheet: Sheet?
    /// Now Playing has the list of what comes open, the star, or what stands behind the tap on the format.
    @State private var opened = false
    /// The words of the track that plays have the window, on an iPad.
    @State private var lyrics = false
    /// What is to lie over the window once those words have gone from it.
    @State private var after: Sheet?

    /// What lies over the window, one at a time. The next takes the place of the one that is open. So a pairing link has its turn at
    /// once, though it comes from the iPhone's own camera while Settings or the pairing screen is open.
    private enum Sheet: Identifiable {
        case settings, pairing
        /// A pairing link that another app read and opened this one with.
        case link(UUID, String)

        var id: String {
            switch self {
            case .settings: "settings"
            case .pairing: "pairing"
            case let .link(id, _): id.uuidString
            }
        }
    }

    var body: some View {
        GeometryReader { room in
            let arrangement = Arrangement(wide: Int(room.size.width), high: Int(room.size.height))
            // With no helper there is nothing to choose from, and Now Playing has the window.
            let beside = arrangement.kind != .oneAtATime && controller.hasHelper
            let places = Places(beside ? arrangement : nil, room.size)
            ZStack(alignment: .topLeading) {
                // Both are seen on the ground of Now Playing, which has the picture's color.
                Group { if beside { Ground() } else { Look.background.ignoresSafeArea() } }
                LibraryRoot(beside: beside, covered: !beside && playing, toPlaying: { turn(to: true) })
                    .environment(\.listGround, beside ? .clear : Look.background)
                    .background { if beside { Look.panel } }
                    .clipShape(Panel(cuts: beside))
                    .frame(width: places.library.width, height: places.library.height)
                    .offset(x: places.library.minX, y: places.library.minY)
                    .opacity(beside || !playing ? 1 : 0)
                    .heard(beside || !playing)
                    // VoiceOver goes through the line over the two, the library and Now Playing one after the other, as they are looked at.
                    .accessibilitySortPriority(1)
                NowPlayingScreen(
                    beside: beside, sideways: beside ? arrangement.playing.sideways : arrangement.library.sideways, seen: beside || playing,
                    covered: sheet != nil || lyrics, opened: $opened, toLibrary: { turn(to: false) }, toSettings: { sheet = .settings },
                    toPairing: { sheet = .pairing }, toLyrics: { lyrics = true }
                )
                .environment(\.isCovered, !beside && !playing)
                .frame(width: places.playing.width, height: places.playing.height)
                .offset(x: places.playing.minX + (beside || playing ? 0 : 60), y: places.playing.minY)
                .opacity(beside || playing ? 1 : 0)
                .heard(beside || playing)
                if let line = places.line {
                    HStack {
                        Color.clear.frame(width: 44, height: 44)
                        ZStack { LinkWords().font(.footnote).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.center) }.frame(maxWidth: .infinity)
                        SettingsButton { sheet = .settings }
                    }
                    .padding(.horizontal, 12)
                    .barSize()
                    .frame(width: line.width, height: line.height)
                    .offset(x: line.minX, y: line.minY)
                    .accessibilityElement(children: .contain)
                    .accessibilitySortPriority(2)
                }
            }
            .presents(onStage(beside, places.library.offsetBy(dx: room.frame(in: .global).minX, dy: room.frame(in: .global).minY)))
            .onAppear { controller.library(covered: !beside && playing) }
            .onChange(of: !beside && playing) { controller.library(covered: $0) }
        }
        // The keyboard takes no height from the window: with less of it the library and Now Playing would part, and the field that was
        // just tapped would be gone.
        .ignoresSafeArea(.keyboard)
        .onChange(of: controller.hasHelper) {
            guard !$0 else { return }
            playing = true
            // With no helper there are no words, and Now Playing says what to do.
            lyrics = false
        }
        // A pairing link has its turn at once. The words go first: one page comes over the window at a time.
        .onOpenURL {
            // It is for a Mac, and not for the demo.
            guard !controller.isDemo else { return stand.leave(for: $0.absoluteString) }
            let link = Sheet.link(UUID(), $0.absoluteString)
            if lyrics { (after, lyrics) = (link, false) } else { sheet = link }
        }
        .fullScreenCover(isPresented: $lyrics) {
            if let next = after { (after, sheet) = (nil, next) }
            Aloud.begin("Now Playing")
        } content: {
            PocketLyrics { lyrics = false }.inTheChosenLook()
        }
        .sheet(item: $sheet) { which in
            Group {
                switch which {
                case .settings: SettingsScreen()
                case .pairing: PairScreen(controller: controller)
                case let .link(_, text): PairScreen(controller: controller, opened: text)
                }
            }
            // An open sheet keeps the look it was opened with, unless it is told of another too.
            .inTheChosenLook()
        }
        .asksBeforeItGetsLouder()
        .saysWhatCame(controller)
        .goesOn($playing)
        .demoMarked(leaves: true)
        .onAppear { if let link = stand.takesLink() { sheet = .link(UUID(), link) } }
    }

    /// Somebody may be reading in Settings, in the library, and where Now Playing has something open. Over Settings what plays may come
    /// after a while, and over a pairing it may not.
    private func onStage(_ beside: Bool, _ library: CGRect) -> OnStage {
        var screen = OnStage(reads: sheet != nil || opened || !beside && !playing, follows: lyrics, list: beside && sheet == nil && !lyrics ? library : nil)
        switch sheet {
        case .settings: screen.pages = 1
        case .pairing, .link: screen.waits = true
        case nil: break
        }
        return screen
    }

    private func turn(to playing: Bool) {
        Keyboard.hide()
        controller.tapDid()
        withAnimation(.easeOut(duration: 0.24)) { self.playing = playing }
        // The library's screens have their names at their top. Now Playing has none on it.
        Aloud.begin(playing ? "Now Playing" : nil)
    }

    /// The panel the library is on beside Now Playing: what is moved under its round corners is cut off by them. With the
    /// window to itself the library reaches to the edges of the screen, and nothing is cut off.
    private struct Panel: Shape {
        let cuts: Bool

        func path(in room: CGRect) -> Path {
            cuts ? RoundedRectangle(cornerRadius: 18, style: .continuous).path(in: room) : Path(room.insetBy(dx: -200, dy: -200))
        }
    }

    /// Where the two are in the window, and the line over them. With no arrangement each has the whole of it.
    private struct Places {
        var library: CGRect
        var playing: CGRect
        var line: CGRect?

        init(_ arrangement: Arrangement?, _ size: CGSize) {
            library = CGRect(origin: .zero, size: size)
            playing = library
            guard let arrangement else { return }
            let top = CGFloat(Arrangement.top)
            if arrangement.kind == .sideBySide {
                let cut = CGFloat(arrangement.library.wide)
                library = CGRect(x: 12, y: 8, width: cut - 12, height: size.height - 20)
                playing = CGRect(x: cut, y: top, width: size.width - cut, height: size.height - top)
                line = CGRect(x: cut, y: 0, width: size.width - cut, height: top)
            } else {
                let high = CGFloat(arrangement.library.high)
                library = CGRect(x: 12, y: top, width: size.width - 24, height: high)
                // The picture does not touch the panel over it.
                playing = CGRect(x: 0, y: top + high + 12, width: size.width, height: size.height - top - high - 12)
                line = CGRect(x: 0, y: 0, width: size.width, height: top)
            }
        }
    }
}

/// The library: its three shelves along the foot, and over them the bar with what plays.
struct LibraryRoot: View {
    /// True where Now Playing is beside this. The bar then says only what is becoming of a choice.
    let beside: Bool
    /// Now Playing lies over this.
    let covered: Bool
    let toPlaying: () -> Void
    @EnvironmentObject private var controller: Controller
    @Environment(\.dynamicTypeSize) private var size
    /// Another number has the Apple Music shelf begin from its first screen.
    @State private var searches = 0

    /// When all of it begins from its first screen. With another library, what was open is another helper's, or nobody's. And when the
    /// very large letters come or go while the app runs, iOS 27.3 draws the search field anew and goes on taking a tap where it was.
    private struct Begun: Hashable {
        let library: Int
        let letters: DynamicTypeSize
    }

    var body: some View {
        TabView(selection: Binding { controller.shelf } set: { controller.go(to: $0) }) {
            shelf(.appleMusic, "Apple Music", "magnifyingglass") { AppleMusicShelf() }.id(searches)
            shelf(.library, "Library", "books.vertical") { LibraryShelf() }
            shelf(.playlists, "Playlists", "music.note.list") { PlaylistsShelf() }
        }
        .id(Begun(library: controller.libraryBegun, letters: size.isAccessibilitySize ? size : .large))
        .environment(\.isCovered, covered)
        // The tabs stay along the foot where the library has a part of an iPad's window.
        .environment(\.horizontalSizeClass, .compact)
        .environment(\.goToArtist) { artist in
            controller.albums(by: artist)
            searches += 1
        }
    }

    private func shelf(_ shelf: Controller.Shelf, _ title: String, _ mark: String, @ViewBuilder _ content: @escaping () -> some View) -> some View {
        OneShelf(bar: PlayBar(beside: beside, toPlaying: toPlaying), content: content)
            .background(Unspoken(covered: covered))
            .tabItem { Label(title, systemImage: mark) }
            .tag(shelf)
    }

    /// A shelf and what is opened from it, with the bar over their foot. Each list keeps the bar's room free under its last
    /// line.
    private struct OneShelf<Content: View>: View {
        let bar: PlayBar
        @ViewBuilder let content: () -> Content
        @State private var high: CGFloat = 0

        var body: some View {
            NavigationView { content() }
                .navigationViewStyle(.stack)
                .environment(\.footRoom, high)
                // VoiceOver comes to it after the lines, and not first of all.
                .overlay(alignment: .bottom) { bar.tellsItsHeight().accessibilityElement(children: .contain).accessibilitySortPriority(-1) }
                .onPreferenceChange(High.self) { high = $0 }
        }
    }
}

/// Keeps VoiceOver out of tabs that something else lies over. SwiftUI's own word for that does not reach into a `TabView`,
/// so it is said to the view that holds them.
private struct Unspoken: UIViewRepresentable {
    let covered: Bool

    final class Feeler: UIView {
        var covered = false { didSet { tell() } }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            tell()
        }

        private func tell() {
            var next: UIResponder? = self
            while let one = next {
                if let tabs = one as? UITabBarController { tabs.view.accessibilityElementsHidden = covered }
                next = one.next
            }
        }
    }

    func makeUIView(context: Context) -> Feeler { Feeler() }
    func updateUIView(_ feeler: Feeler, context: Context) { feeler.covered = covered }
}

/// What plays, small, with play or pause and next. While something was chosen it says what becomes of it, and it says what
/// the helper would not do. A tap puts away what has ended and leads to Now Playing.
struct PlayBar: View {
    let beside: Bool
    let toPlaying: () -> Void
    @EnvironmentObject private var controller: Controller
    @Environment(\.displayScale) private var scale
    @Environment(\.dynamicTypeSize) private var letters
    @Environment(\.verticalSizeClass) private var height

    /// True where the button that opens Music is under the words. Beside it very large ones would have room for one or two to a line.
    /// A phone held on its side has that room, and none to spare under them.
    private var opensUnder: Bool { letters.isAccessibilitySize && height != .compact }

    var body: some View {
        let progress = controller.progress
        let track = controller.state?.track
        // Beside Now Playing it is there while there is something to say of a choice, and no longer.
        if controller.hasHelper, !beside || progress != nil {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Button {
                        controller.putAway()
                        if !beside { toPlaying() }
                    } label: {
                        HStack(spacing: 12) {
                            // It is the cover of what plays, and a choice is another song as a rule.
                            if !beside, progress == nil, track != nil { picture }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(title).font(.subheadline.weight(.semibold)).foregroundColor(Look.text).lineLimit(1)
                                let said = words
                                if !said.text.isEmpty {
                                    Text(said.text).font(.footnote).foregroundColor(said.color).lineLimit(said.lines)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .lineStyle()
                    .isFor("what plays", .bar)
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(Spoken.parts(title, words.text))
                    .accessibilityHint(beside ? "" : "Goes to Now Playing.")
                    if !opensUnder { openMusic }
                    if progress == nil, track != nil, controller.canAct {
                        let playing = controller.isPlaying
                        mark(playing ? "pause.fill" : "play.fill", playing ? "Pause" : "Play") { controller.transport(playing ? .pause : .play) }
                        mark("forward.fill", "Next track") { controller.transport(.next) }
                    }
                }
                if opensUnder { openMusic }
            }
            .padding(.leading, 10).padding(.trailing, 6).padding(.vertical, 6)
            .frame(minHeight: 56)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Look.dim.opacity(0.18), lineWidth: 0.5))
            .padding(.horizontal, 10).padding(.bottom, 6)
            .barSize()
        }
    }

    /// It is here also while the bar says that a song was refused because Music is not open. Where Now Playing is beside the library,
    /// that has it.
    @ViewBuilder private var openMusic: some View {
        if !beside, controller.progress?.underWay != true { OpenMusic(asked: "Opening…") { BarButton(underWay: $0) }.isFor("open Music", .bar) }
    }

    private var title: String {
        if let progress = controller.progress { return progress.title }
        guard let track = controller.state?.track else { return "Now Playing" }
        return track.title.isEmpty ? Says.noTitle : track.title
    }

    /// What plays is named on one line. What is becoming of a choice, what was refused, and why nothing plays have the lines they need: the
    /// bar is narrow, and after four lines the helper's longer words were cut in letters of the common size.
    private var words: (text: String, color: Color, lines: Int?) {
        if let progress = controller.progress {
            return (progress.words, progress.failed ? Look.warning : progress.underWay ? Look.accent : Look.dim, nil)
        }
        // What the helper would not do for a tap on the bar's own marks, for the moment it is said.
        if let said = controller.said { return (said, controller.saidDone ? Look.text : Look.warning, nil) }
        guard let state = controller.state else { return (controller.linkSaid, Look.warning, nil) }
        if let why = controller.noTrack { return (why, Look.dim, nil) }
        return (state.track.map { [$0.artist, $0.album].filter { !$0.isEmpty }.joined(separator: " \u{2014} ") } ?? "", Look.dim, 1)
    }

    /// A button with words that stands in the bar, as `RemoteButton` elsewhere.
    private struct BarButton: ButtonStyle {
        let underWay: Bool

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.footnote.weight(.semibold)).foregroundColor(underWay ? Look.dim : Look.onAccent).lineLimit(1).fixedSize()
                .padding(.horizontal, 14).frame(minHeight: 32).background(Capsule().fill(underWay ? Look.quiet : Look.accent))
                .opacity(configuration.isPressed ? 0.7 : 1)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
    }

    private var picture: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Look.dim.opacity(0.18))
            .overlay {
                if let artwork = controller.artwork {
                    Image(decorative: artwork.image, scale: scale).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note").font(.footnote).foregroundColor(Look.dim.opacity(0.6))
                }
            }
            .frame(width: 42, height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private func mark(_ name: String, _ spoken: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: name).font(.title3).foregroundColor(Look.text).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .lineStyle()
            .isFor(name.hasPrefix("forward") ? "next" : "play or pause", .bar)
            .accessibilityLabel(spoken)
    }
}
#endif
