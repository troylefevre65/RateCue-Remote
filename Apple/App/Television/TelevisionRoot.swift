// SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import RemoteModel
import SwiftUI

/// The app on an Apple TV: read across the room, and driven by the arrows, a click and Play/Pause of its remote. Now
/// Playing comes first, and what there is to choose from is in the tabs beside it.
struct RootView: View {
    enum Tab: Hashable { case playing, shelf(Controller.Shelf), settings }

    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var options: Options
    @State private var tab = Tab.playing
    @State private var link: OpenedLink?
    /// Another number has the Apple Music shelf begin from its first screen.
    @State private var run = 0

    private struct OpenedLink: Identifiable {
        let id = UUID()
        let text: String
    }

    var body: some View {
        TabView(selection: Binding(get: { tab }, set: choose)) {
            TelevisionPlaying(pair: { link = OpenedLink(text: "") }).tabItem { Label("Now Playing", systemImage: "play.circle") }.tag(Tab.playing)
            shelf(.appleMusic, "Apple Music", "magnifyingglass") { AppleMusicShelf() }.id(run)
            shelf(.library, "Library", "books.vertical") { LibraryShelf() }
            shelf(.playlists, "Playlists", "music.note.list") { PlaylistsShelf() }
            SettingsScreen().tabItem { Label("Settings", systemImage: "gearshape") }.tag(Tab.settings)
        }
        .background(Look.background.ignoresSafeArea())
        .environment(\.goToArtist) { artist in
            controller.albums(by: artist)
            run += 1
            tab = .shelf(.appleMusic)
        }
        // The button does here what it does in every player, whichever tab is open.
        .onPlayPauseCommand { controller.transport(.playpause) }
        .onOpenURL { link = OpenedLink(text: $0.absoluteString) }
        .fullScreenCover(item: $link) { PairScreen(controller: controller, opened: $0.text.isEmpty ? nil : $0.text) }
        .onAppear { keepOn() }
        .onChange(of: controller.passcodeUnderWay) { _ in keepOn() }
    }

    private func choose(_ next: Tab) {
        if case let .shelf(shelf) = next { controller.go(to: shelf) }
        tab = next
    }

    private func shelf(_ shelf: Controller.Shelf, _ title: String, _ mark: String, @ViewBuilder _ content: @escaping () -> some View) -> some View {
        NavigationView { content() }
            .overlay(alignment: .bottom) { Said().padding(.bottom, 24) }
            .onAppear { controller.shelvesShown() }
            .onDisappear { controller.choosingHidden() }
            .tabItem { Label(title, systemImage: mark) }
            .tag(Tab.shelf(shelf))
    }

    /// The digits are to be read while somebody types them at the Mac.
    private func keepOn() { UIApplication.shared.isIdleTimerDisabled = controller.passcodeUnderWay }

    /// What becomes of a choice, over the list it was made in.
    private struct Said: View {
        @EnvironmentObject private var controller: Controller

        var body: some View {
            if controller.said != nil || controller.progress != nil {
                LinkWords().font(.callout).padding(.horizontal, 32).padding(.vertical, 16)
                    .background(.regularMaterial, in: Capsule())
                    .transition(.opacity)
            }
        }
    }
}

/// Now Playing across the room: the picture at the left, large, and beside it the names, the position, the format and the
/// controls.
struct TelevisionPlaying: View {
    let pair: () -> Void
    @EnvironmentObject private var controller: Controller
    @State private var upNext = false
    @State private var accessories = false
    @State private var id = UUID()

    var body: some View {
        Group {
            if controller.pairing == nil { notPaired } else { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ground())
        .onAppear { controller.upNextShown(by: id) }
        .onDisappear { controller.upNextHidden(by: id) }
    }

    private var notPaired: some View {
        VStack(spacing: 32) {
            Text("This remote is not paired").font(.title2.bold()).foregroundColor(Look.text)
            Text("RateCue Remote controls Apple Music on a Mac that runs the RateCue Remote helper, and shows the format RateCue reports. Pair it with that Mac to begin.")
                .foregroundColor(Look.dim).multilineTextAlignment(.center).frame(maxWidth: 900)
            Button("Pair with the helper", action: pair).buttonStyle(RemoteButton(main: true)).frame(maxWidth: 560)
        }
    }

    private var content: some View {
        HStack(alignment: .center, spacing: 80) {
            Group {
                if upNext { UpNextView() } else { TrackPicture() }
            }
            .frame(width: 720, height: 720)
            VStack(alignment: .leading, spacing: 28) {
                LinkWords().font(.callout).lineLimit(3)
                if let state = controller.state {
                    names(state)
                    if state.track != nil { position }
                    HStack(spacing: 24) {
                        FormatPlace(opened: .constant(true))
                        Spacer(minLength: 0)
                    }
                    NoticeList()
                    controls(state)
                    if accessories, state.track != nil { Accessories() }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 760)
        }
        .padding(.horizontal, 40)
    }

    private func names(_ state: RemoteState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let track = state.track {
                Text(track.title.isEmpty ? Says.noTitle : track.title).font(.title2.bold()).foregroundColor(Look.text).lineLimit(2)
                Text([track.artist, track.album].filter { !$0.isEmpty }.joined(separator: " \u{2014} ")).foregroundColor(Look.dim).lineLimit(2)
            } else if let why = Says.noTrack(state) {
                Text(why).foregroundColor(Look.dim)
            }
        }
    }

    private var position: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            if let at = controller.position {
                VStack(spacing: 8) {
                    if let duration = controller.state?.track?.duration {
                        ProgressView(value: min(at, duration), total: duration).tint(Look.text)
                        HStack {
                            Text(FormatWords.time(at))
                            Spacer()
                            Text("-" + FormatWords.time(max(0, duration - at)))
                        }
                    } else {
                        Text(FormatWords.time(at))
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundColor(Look.dim)
            }
        }
    }

    private func controls(_ state: RemoteState) -> some View {
        let playing = state.music.player == .playing
        return VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 24) {
                mark("backward.fill", "Back: to the start of the track, or to the track before") { controller.transport(.back) }
                mark(playing ? "pause.fill" : "play.fill", playing ? "Pause" : "Play") { controller.transport(playing ? .pause : .play) }
                mark("forward.fill", "Next track") { controller.transport(.next) }
                // There is no finger to draw along the position here, so it is moved by fifteen seconds.
                mark("gobackward.15", "Fifteen seconds back") { if let at = controller.position { controller.seek(to: max(0, at - 15)) } }
                mark("goforward.15", "Fifteen seconds on") { if let at = controller.position { controller.seek(to: at + 15) } }
            }
            HStack(spacing: 24) {
                SettingMark(which: .shuffle)
                SettingMark(which: .repeats)
                if state.track != nil {
                    mark(accessories ? "star.circle.fill" : "star.circle", accessories ? "Put the star and Add to playlist away" : "The star, and Add to playlist") { accessories.toggle() }
                }
                if controller.upNextKnown, state.track != nil {
                    Button { upNext.toggle() } label: { Text("Up Next: \(controller.comes)").lineLimit(1) }
                        .accessibilityHint(upNext ? "Puts the list away." : "Shows what comes after this track.")
                }
            }
        }
        .disabled(!controller.link.isConnected)
    }

    private func mark(_ name: String, _ spoken: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: name).frame(width: 60) }.accessibilityLabel(spoken)
    }
}
#endif
