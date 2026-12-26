// SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import RemoteModel
import SwiftUI

/// The app's window on an iPhone and an iPad. The library and Now Playing are both there all the time, and `Arrangement`
/// says by the window's size alone whether they are seen one at a time, side by side or one over the other. So what is open
/// stays open when an iPad is turned, when its window is made smaller, and when a phone is opened out.
struct RootView: View {
    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var options: Options
    /// Now Playing is over the library, where only one of the two is seen.
    @State private var playing = true
    /// A pairing link that another app read and opened this one with.
    @State private var link: OpenedLink?

    private struct OpenedLink: Identifiable {
        let id = UUID()
        let text: String
    }

    var body: some View {
        GeometryReader { room in
            let arrangement = Arrangement(wide: Int(room.size.width), high: Int(room.size.height))
            let sided = arrangement.kind != .oneAtATime
            let places = places(arrangement, room.size)
            ZStack(alignment: .topLeading) {
                Look.background.ignoresSafeArea()
                LibraryRoot(sided: sided) { withAnimation(.easeInOut(duration: 0.28)) { playing = true } }
                    .frame(width: places.library.width, height: places.library.height)
                    .offset(x: places.library.minX, y: places.library.minY)
                    .accessibilityHidden(!sided && playing)
                NowPlayingScreen(toLibrary: sided ? nil : { withAnimation(.easeInOut(duration: 0.28)) { playing = false } })
                    .frame(width: places.playing.width, height: places.playing.height)
                    .offset(x: places.playing.minX + (sided || playing ? 0 : room.size.width + 40), y: places.playing.minY)
                    .accessibilityHidden(!sided && !playing)
            }
        }
        .onOpenURL { link = OpenedLink(text: $0.absoluteString) }
        .sheet(item: $link) { PairScreen(controller: controller, opened: $0.text) }
        .onAppear(perform: keepOn)
        .onChange(of: options.keepScreenOn) { _ in keepOn() }
        // The digits are to be read across the room while somebody types them at the Mac.
        .onChange(of: controller.passcodeUnderWay) { _ in keepOn() }
    }

    private func places(_ arrangement: Arrangement, _ size: CGSize) -> (library: CGRect, playing: CGRect) {
        let whole = CGRect(origin: .zero, size: size)
        switch arrangement.kind {
        case .oneAtATime: return (whole, whole)
        case .sideBySide:
            let cut = CGFloat(arrangement.library.wide)
            return (CGRect(x: 0, y: 0, width: cut, height: size.height), CGRect(x: cut, y: 0, width: size.width - cut, height: size.height))
        case .oneOverTheOther:
            let cut = CGFloat(arrangement.library.high)
            return (CGRect(x: 0, y: 0, width: size.width, height: cut), CGRect(x: 0, y: cut, width: size.width, height: size.height - cut))
        }
    }

    private func keepOn() { UIApplication.shared.isIdleTimerDisabled = options.keepScreenOn || controller.passcodeUnderWay }
}

/// The library: its three shelves along the foot, and over them the bar with what plays.
struct LibraryRoot: View {
    /// True where Now Playing is beside this. The bar then says only what is becoming of a choice.
    let sided: Bool
    let toPlaying: () -> Void
    @EnvironmentObject private var controller: Controller
    /// Another number has the Apple Music shelf begin from its first screen.
    @State private var run = 0

    var body: some View {
        TabView(selection: Binding { controller.shelf } set: { controller.go(to: $0) }) {
            shelf(.appleMusic, "Apple Music", "magnifyingglass") { AppleMusicShelf() }.id(run)
            shelf(.library, "Library", "books.vertical") { LibraryShelf() }
            shelf(.playlists, "Playlists", "music.note.list") { PlaylistsShelf() }
        }
        // The tabs stay along the foot where the library has a part of an iPad's window.
        .environment(\.horizontalSizeClass, .compact)
        .environment(\.goToArtist) { artist in
            controller.albums(by: artist)
            run += 1
        }
        .onAppear { controller.shelvesShown() }
        .onDisappear { controller.choosingHidden() }
    }

    private func shelf(_ shelf: Controller.Shelf, _ title: String, _ mark: String, @ViewBuilder _ content: @escaping () -> some View) -> some View {
        NavigationView { content() }
            .navigationViewStyle(.stack)
            .safeAreaInset(edge: .bottom, spacing: 0) { PlayBar(sided: sided, toPlaying: toPlaying) }
            .tabItem { Label(title, systemImage: mark) }
            .tag(shelf)
    }
}

/// What plays, small, with play or pause and next. While something was chosen it says what becomes of it. A tap leads to
/// Now Playing.
struct PlayBar: View {
    let sided: Bool
    let toPlaying: () -> Void
    @EnvironmentObject private var controller: Controller

    var body: some View {
        let said = controller.said
        let progress = controller.progress
        let track = controller.state?.track
        if said != nil || progress != nil || (!sided && controller.pairing != nil) {
            HStack(spacing: 12) {
                Button(action: toPlaying) {
                    HStack(spacing: 12) {
                        if let said {
                            words(said, controller.saidDone ? Look.text : Look.warning)
                        } else if let progress {
                            words("\(progress.title): \(progress.words)", progress.failed ? Look.warning : Look.text)
                        } else if let track {
                            picture
                            VStack(alignment: .leading, spacing: 1) {
                                Text(track.title.isEmpty ? Says.noTitle : track.title).font(.subheadline.weight(.semibold)).foregroundColor(Look.text).lineLimit(1)
                                Text(track.artist).font(.footnote).foregroundColor(Look.dim).lineLimit(1)
                            }
                        } else {
                            words(controller.state.flatMap(Says.noTrack) ?? Says.link(controller.link, helper: controller.pairing?.helper), Look.dim)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(sided)
                .accessibilityHint(sided ? "" : "To Now Playing")
                if said == nil, progress == nil, track != nil {
                    let playing = controller.state?.music.player == .playing
                    mark(playing ? "pause.fill" : "play.fill", playing ? "Pause" : "Play") { controller.transport(playing ? .pause : .play) }
                    mark("forward.fill", "Next track") { controller.transport(.next) }
                } else if progress?.underWay == false {
                    mark("xmark", "Put away") { controller.putAway() }
                }
            }
            .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 6)
            .frame(minHeight: 56)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Look.dim.opacity(0.18), lineWidth: 0.5))
            .padding(.horizontal, 10).padding(.bottom, 6)
        }
    }

    @Environment(\.displayScale) private var scale

    @ViewBuilder private var picture: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Look.dim.opacity(0.18))
            .overlay { if let artwork = controller.artwork { Image(decorative: artwork.image, scale: scale).resizable().scaledToFill() } }
            .frame(width: 42, height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private func words(_ words: String, _ color: Color) -> some View {
        Text(words).font(.subheadline).foregroundColor(color).lineLimit(4).fixedSize(horizontal: false, vertical: true)
    }

    private func mark(_ name: String, _ spoken: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: name).font(.title3).foregroundColor(Look.text).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityLabel(spoken)
    }
}
#endif
