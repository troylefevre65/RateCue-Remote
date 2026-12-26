// SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import RemoteModel
import SwiftUI

/// The playing track on an iPhone and on an iPad: its picture as large as the room allows, the position, the format, the
/// names, and the controls.
struct NowPlayingScreen: View {
    /// Leads back to the library. Nil where the library is beside this.
    var toLibrary: (() -> Void)?
    @EnvironmentObject private var controller: Controller
    @State private var settings = false
    @State private var pairing = false
    /// The list of what comes is in the picture's place.
    @State private var upNext = false
    /// The star and Add to playlist are in the controls' place.
    @State private var accessories = false
    @State private var format = false
    @State private var swept: CGFloat = 0
    @State private var id = UUID()

    var body: some View {
        VStack(spacing: 0) {
            top
            if controller.pairing == nil { notPaired } else { content }
        }
        .background(Ground())
        .sheet(isPresented: $settings) { SettingsScreen() }
        .sheet(isPresented: $pairing) { PairScreen(controller: controller) }
        .onAppear { controller.upNextShown(by: id) }
        .onDisappear { controller.upNextHidden(by: id) }
    }

    private var top: some View {
        HStack(spacing: 8) {
            if let toLibrary {
                Button(action: toLibrary) { Label("Library", systemImage: "chevron.backward").labelStyle(.titleAndIcon) }
                    .accessibilityHint("Search, artists, albums and playlists")
            }
            LinkWords().font(.footnote).lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            Button { settings = true } label: { Image(systemName: "gearshape").frame(width: 44, height: 44) }.accessibilityLabel("Settings")
        }
        .padding(.leading, 16).padding(.trailing, 6)
        .frame(minHeight: 44)
    }

    private var notPaired: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "hifispeaker.and.homepod").font(.system(size: 56)).foregroundColor(Look.dim)
            Text("This remote is not paired").font(.title2.bold()).foregroundColor(Look.text)
            Text("RateCue Remote controls Apple Music on a Mac that runs the RateCue Remote helper, and shows the format RateCue reports. Pair it with that Mac to begin.")
                .foregroundColor(Look.dim).multilineTextAlignment(.center)
            Button("Pair with the helper") { pairing = true }.buttonStyle(RemoteButton(main: true)).frame(maxWidth: 340)
            Spacer()
        }
        .padding(24)
    }

    private var content: some View {
        GeometryReader { room in
            // With the phone on its side, and on a small iPad's half, the picture is beside the names.
            if room.size.width > room.size.height * 1.15 {
                HStack(spacing: 24) {
                    pane.frame(width: min(room.size.height, room.size.width * 0.5))
                    ScrollView(showsIndicators: false) { below.padding(.vertical, 8).frame(minHeight: room.size.height) }
                }
                .padding(.horizontal, 24)
            } else {
                VStack(spacing: 12) {
                    pane.padding(.horizontal, upNext ? 0 : 24)
                    below.padding(.horizontal, 24)
                }
                .padding(.bottom, 12)
                .frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
        }
    }

    /// The picture, or what comes after its track.
    @ViewBuilder private var pane: some View {
        if upNext {
            UpNextView().transition(.opacity)
        } else {
            TrackPicture()
                .offset(x: swept)
                .opacity(1 - min(Double(abs(swept)) / 400, 0.6))
                .contentShape(Rectangle())
                .onTapGesture { if controller.state?.track != nil { withAnimation(.easeInOut(duration: 0.2)) { accessories.toggle() } } }
                .gesture(sweep)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(accessories ? "Brings the controls back." : "Shows the star and Add to playlist in place of the controls.")
                .transition(.opacity)
        }
    }

    /// A quick sweep across the picture goes to the next track, or to the one before. A slow drag, and one up or down, asks
    /// for nothing.
    private var sweep: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { if abs($0.translation.width) > abs($0.translation.height) * 2 { swept = $0.translation.width * 0.6 } }
            .onEnded { drag in
                let across = drag.translation.width
                let quick = abs(drag.predictedEndTranslation.width) > abs(across) * 1.3
                if abs(across) >= 56, abs(across) >= abs(drag.translation.height) * 2, quick {
                    controller.transport(across < 0 ? .next : .previous)
                }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { swept = 0 }
            }
    }

    @ViewBuilder private var below: some View {
        VStack(spacing: 14) {
            if let state = controller.state {
                if state.track != nil { PositionBar() }
                HStack(alignment: .top) {
                    SettingMark(which: .shuffle)
                    Spacer(minLength: 4)
                    FormatPlace(opened: $format)
                    Spacer(minLength: 4)
                    SettingMark(which: .repeats)
                }
                names(state)
                NoticeList()
                Group {
                    if accessories, state.track != nil { Accessories() } else { Transport() }
                }
                .frame(minHeight: 84)
            } else {
                Reason(words: Says.link(controller.link, helper: controller.pairing?.helper)).multilineTextAlignment(.center)
            }
            if controller.upNextKnown, controller.state?.track != nil { comes }
        }
        .onChange(of: controller.state?.track == nil) { if $0 { accessories = false } }
    }

    private func names(_ state: RemoteState) -> some View {
        VStack(spacing: 4) {
            if let track = state.track {
                Text(track.title.isEmpty ? Says.noTitle : track.title).font(.title2.bold()).foregroundColor(Look.text).lineLimit(2).minimumScaleFactor(0.8)
                Text([track.artist, track.album].filter { !$0.isEmpty }.joined(separator: " \u{2014} ")).font(.subheadline).foregroundColor(Look.dim).lineLimit(2)
            } else if let why = Says.noTrack(state) {
                Text(why).foregroundColor(Look.dim)
            }
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
    }

    /// The track that comes after this one. A tap opens the list of what is queued.
    private var comes: some View {
        Button { withAnimation(.easeInOut(duration: 0.2)) { upNext.toggle() } } label: {
            HStack(spacing: 6) {
                Text("Up Next:").foregroundColor(Look.dim)
                Text(controller.comes).foregroundColor(Look.text).lineLimit(1)
                Image(systemName: upNext ? "chevron.down" : "chevron.up").font(.caption2).foregroundColor(Look.dim)
            }
            .font(.footnote)
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Up Next: \(controller.comes)")
        .accessibilityHint(upNext ? "Puts the list away." : "Shows what comes after this track.")
    }
}

/// Back, play or pause, and next.
struct Transport: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        let playing = controller.state?.music.player == .playing
        HStack(spacing: 0) {
            mark("backward.fill", 30, "Back: to the start of the track, or to the track before") { controller.transport(.back) }
            mark(playing ? "pause.fill" : "play.fill", 46, playing ? "Pause" : "Play") { controller.transport(playing ? .pause : .play) }
            mark("forward.fill", 30, "Next track") { controller.transport(.next) }
        }
        .foregroundColor(Look.text)
        .disabled(!controller.link.isConnected)
    }

    private func mark(_ name: String, _ size: CGFloat, _ spoken: String, _ act: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            act()
        } label: {
            Image(systemName: name).font(.system(size: size)).frame(maxWidth: .infinity, minHeight: 72).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
    }
}

/// Where the track is, and a way to another place in it. The time gone is at one end and the time left at the other.
struct PositionBar: View {
    @EnvironmentObject private var controller: Controller
    /// Where a finger has the bar. The helper is asked when it is lifted.
    @State private var held: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let duration = controller.state?.track?.duration
            let at = held ?? controller.position
            VStack(spacing: 2) {
                GeometryReader { room in
                    let part = duration.flatMap { all in at.map { min(max($0 / all, 0), 1) } } ?? 0
                    ZStack(alignment: .leading) {
                        Capsule().fill(Look.dim.opacity(0.28)).frame(height: held == nil ? 4 : 8)
                        Capsule().fill(Look.text).frame(width: room.size.width * part, height: held == nil ? 4 : 8)
                    }
                    .frame(height: 28)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 4)
                        .onChanged { drag in if let duration { held = min(max(Double(drag.location.x / room.size.width), 0), 1) * duration } }
                        .onEnded { _ in
                            if let held { controller.seek(to: held) }
                            held = nil
                        })
                    .animation(.easeOut(duration: 0.15), value: held == nil)
                }
                .frame(height: 28)
                HStack {
                    Text(at.map(FormatWords.time) ?? "")
                    Spacer()
                    if let duration, let at { Text("-" + FormatWords.time(max(0, duration - at))) }
                }
                .font(.caption.monospacedDigit())
                .foregroundColor(Look.dim)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Position in the track")
        .accessibilityValue(controller.position.map(FormatWords.time) ?? "")
        .accessibilityAdjustableAction { direction in
            guard let at = controller.position else { return }
            controller.seek(to: max(0, at + (direction == .increment ? 15 : -15)))
        }
    }
}
#endif
