// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// The picture of the playing track, or a faint mark that says none came.
struct TrackPicture: View {
    @EnvironmentObject private var controller: Controller
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { room in
            let side = min(room.size.width, room.size.height)
            ZStack {
                if let picture = controller.artwork {
                    Image(decorative: picture.image, scale: scale)
                        .resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: side / 40, style: .continuous))
                        .shadow(color: .black.opacity(0.35), radius: side / 24, y: side / 60)
                        .id(picture.mark)
                        .transition(.opacity)
                } else if controller.state?.track != nil {
                    RoundedRectangle(cornerRadius: side / 40, style: .continuous).fill(Look.dim.opacity(0.10))
                        .overlay(Image(systemName: "music.note").font(.system(size: side * 0.22)).foregroundColor(Look.dim.opacity(0.35)))
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // The picture draws back a little while its track does not play.
            .scaleEffect(controller.state?.music.player == .playing ? 1 : 0.92)
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: controller.state?.music.player == .playing)
            .animation(.easeInOut(duration: 0.3), value: controller.artwork)
            .onAppear { tell(side) }
            .onChange(of: side) { tell($0) }
        }
        .accessibilityElement()
        .accessibilityLabel(controller.artwork == nil ? "No picture came for this track" : "Picture of the playing track")
    }

    private func tell(_ side: CGFloat) { if controller.state?.track != nil { controller.pictureHasRoom(Int(side * scale)) } }
}

/// The ground takes a color from the picture: its average, made deep in the dark look and pale in the light one, so far
/// that the dim words keep their contrast on it. It has given way to the look's own ground two thirds of the way down.
struct Ground: View {
    @EnvironmentObject private var controller: Controller
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let tint = controller.artwork.flatMap { Backdrop.tint($0.points, light: scheme == .light) }.map(Look.color)
        LinearGradient(stops: [.init(color: tint ?? Look.background, location: 0), .init(color: Look.background, location: 0.67)], startPoint: .top, endPoint: .bottom)
            .animation(.easeInOut(duration: 0.45), value: controller.artwork)
            .background(Look.background)
            .ignoresSafeArea()
    }
}

/// The format, as RateCue gives it: green where RateCue confirms it and amber where it is an estimate.
struct FormatPlace: View {
    @Binding var opened: Bool
    @EnvironmentObject private var controller: Controller

    var body: some View {
        if let state = controller.state, state.track != nil || state.format.text != nil {
            VStack(spacing: 6) {
                #if os(tvOS)
                pill(state)
                #else
                Button { withAnimation(.easeOut(duration: 0.2)) { opened.toggle() } } label: { pill(state) }
                    .buttonStyle(.plain)
                    .disabled(state.format.text == nil)
                    .accessibilityLabel(FormatWords.spoken(state.format).map { "RateCue: \($0)" } ?? "No format")
                #endif
                if opened, state.format.text != nil { rest(state) }
                // Why there is no format is not behind a tap.
                if let why = Says.noFormat(state) ?? Says.idleFormat(state) {
                    Text(why).font(.footnote).foregroundColor(Look.dim).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func pill(_ state: RemoteState) -> some View {
        let color = state.format.text == nil ? Look.dim : Look.format(state.format)
        return Text(state.format.text ?? "No format")
            .font(.footnote.weight(.semibold).monospacedDigit())
            .foregroundColor(color)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(color.opacity(0.14)))
            .lineLimit(1)
    }

    private func rest(_ state: RemoteState) -> some View {
        VStack(spacing: 2) {
            if let certainty = state.format.certainty { Text(certainty) }
            if let next = state.next.flatMap(FormatWords.upNext) { Text("Next: \(next)") }
            if let device = state.device { Text("Device: \(FormatWords.device(device))") }
        }
        .font(.footnote)
        .foregroundColor(Look.dim)
        .multilineTextAlignment(.center)
    }
}

/// Music's own shuffle and its repeat. Each shows what the helper says of Music, and changes when Music has, and not at the
/// tap. A helper that does not say the one or the other has no mark for it.
struct SettingMark: View {
    enum Which { case shuffle, repeats }
    let which: Which
    @EnvironmentObject private var controller: Controller

    var body: some View {
        switch which {
        case .shuffle:
            if let on = controller.state?.music.shuffle {
                mark("shuffle", on: on, spoken: on ? "Shuffle is on. A tap turns it off." : "Shuffle is off. A tap turns it on.") { controller.shuffle(!on) }
            }
        case .repeats:
            if let mode = controller.state?.music.repeats {
                mark(mode == .one ? "repeat.1" : "repeat", on: mode != .off, spoken: spoken(mode)) { controller.repeats(mode.next) }
            }
        }
    }

    private func mark(_ name: String, on: Bool, spoken: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: name)
                .font(.body.weight(.semibold))
                .foregroundColor(on ? Look.accent : Look.dim)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Look.accent.opacity(on ? 0.16 : 0)))
        }
        #if os(iOS)
        .buttonStyle(.plain)
        #endif
        .accessibilityLabel(spoken)
    }

    private func spoken(_ mode: MusicRepeat) -> String {
        switch mode {
        case .off: "Repeat is off. A tap repeats everything."
        case .all: "Everything repeats. A tap repeats the one track."
        case .one: "The one track repeats. A tap turns repeat off."
        }
    }
}

/// What the helper notes: a volume below 100%, an alert in Music, and what else keeps the sound from being right.
struct NoticeList: View {
    @EnvironmentObject private var controller: Controller
    @State private var asksForVolume = false

    var body: some View {
        if let state = controller.state {
            let notices = state.notices.compactMap { name in Says.notice(name, state).map { (name, $0) } }
            VStack(spacing: 8) {
                ForEach(notices, id: \.0) { name, words in
                    VStack(spacing: 6) {
                        Text(words).font(.footnote).foregroundColor(Look.warning).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        if Says.isAboutVolume(name) {
                            Button("Set to 100%") { asksForVolume = true }.font(.footnote.weight(.semibold))
                                .alert("Set Music's volume to 100%?", isPresented: $asksForVolume) {
                                    Button("Set to 100%") { controller.fullVolume() }
                                    Button("Cancel", role: .cancel) {}
                                } message: {
                                    Text(Says.beforeFullVolume)
                                }
                        }
                    }
                }
            }
        }
    }
}

/// The star and Add to playlist: what the app may change in the listener's library.
struct Accessories: View {
    @EnvironmentObject private var controller: Controller
    /// The track the playlists were offered for, by the name of its picture.
    @State private var adding: String?

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            star.frame(maxWidth: .infinity)
            add.frame(maxWidth: .infinity)
        }
        .onAppear { controller.accessoriesShown() }
        .onChange(of: controller.state?.track?.artwork) { if $0 != adding { adding = nil } }
    }

    @ViewBuilder private var star: some View {
        if controller.starAsked {
            function("star", Look.dim, "Asking Music…") {}.disabled(true)
        } else if let on = controller.state?.track?.favorite {
            function(on ? "star.fill" : "star", on ? Look.accent : Look.dim, on ? "Favorite" : "Not a favorite") { controller.favorite(!on) }
                .accessibilityHint(on ? "Takes the star off in Music." : "Marks the track as a favorite in Music.")
        } else {
            Text(Says.noStar).font(.footnote).foregroundColor(Look.dim).multilineTextAlignment(.center)
        }
    }

    @ViewBuilder private var add: some View {
        if controller.addAsked {
            function("text.badge.plus", Look.dim, "Asking Music…") {}.disabled(true)
        } else if let takers = controller.takers {
            if takers.isEmpty {
                Text(Says.noPlaylistTakes).font(.footnote).foregroundColor(Look.dim).multilineTextAlignment(.center)
            } else {
                function("text.badge.plus", Look.accent, "Add to a playlist") { adding = controller.state?.track?.artwork }
                    .sheet(isPresented: Binding { adding != nil } set: { if !$0 { adding = nil } }) {
                        if let ref = adding { Takers(ref: ref, takers: takers) { adding = nil } }
                    }
            }
        } else {
            function("text.badge.plus", Look.dim, Says.asking) {}.disabled(true)
        }
    }

    private func function(_ mark: String, _ color: Color, _ words: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            VStack(spacing: 8) {
                Image(systemName: mark).font(.system(size: 30)).foregroundColor(color).frame(height: 40)
                Text(words).font(.footnote).foregroundColor(Look.dim).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        #if os(iOS)
        .buttonStyle(.plain)
        #endif
    }

    private struct Takers: View {
        let ref: String
        let takers: [Entry]
        let done: () -> Void
        @EnvironmentObject private var controller: Controller

        var body: some View {
            NavigationView {
                List(Array(takers.enumerated()), id: \.offset) { _, playlist in
                    Button {
                        controller.add(ref, to: playlist)
                        done()
                    } label: {
                        EntryLine(entry: playlist)
                    }
                }
                .remoteList()
                .navigationTitle("Add \"\(controller.state?.track?.title ?? "")\"")
                .smallTitle()
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: done) } }
            }
            .navigationViewStyle(.stack)
        }
    }
}

/// How the connection stands, or what was last said, in a line.
struct LinkWords: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        if let said = controller.said {
            Text(said).foregroundColor(controller.saidDone ? Look.text : Look.warning)
        } else if let progress = controller.progress {
            Text("\(progress.title): \(progress.words)").foregroundColor(progress.failed ? Look.warning : Look.text)
        } else {
            Text(controller.pairing == nil ? "This remote is not paired" : Says.link(controller.link, helper: controller.pairing?.helper)).foregroundColor(Look.dim)
        }
    }
}
