// SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import RemoteModel
import SwiftUI

/// The playing track on an iPhone and on an iPad: its picture as large as the room allows, the position, the format, the
/// names, and the controls. It is arranged after Apple's Remote app.
struct NowPlayingScreen: View {
    /// True where the library is beside this. The line over the two then has the connection and the way to Settings, the
    /// ground is the window's, and the library says what is becoming of a choice.
    var beside = false
    /// True for a room with little height, which has the picture beside the names.
    var sideways = false
    /// False while the library lies over this.
    var seen = true
    /// True while Settings or the pairing does.
    var covered = false
    /// Something of this is open that takes a while to read, for its root to know.
    @Binding var opened: Bool
    var toLibrary: () -> Void = {}
    var toSettings: () -> Void = {}
    var toPairing: () -> Void = {}
    /// To the words of the track that plays, where the device has a page with them.
    var toLyrics: () -> Void = {}
    @EnvironmentObject private var controller: Controller
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var letters
    /// The listener opened the list of what comes, which is then in the picture's place.
    @State private var upNext = false
    /// The star and Add to playlist are in the controls' place.
    @State private var accessories = false
    /// What stands behind the tap on the format is open.
    @State private var format = false
    @State private var questions = Questions()
    @AccessibilityFocusState private var voice: OnDevice?
    /// How far a finger has the picture aside. It goes back by itself, also when the system takes the finger's gesture away.
    @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.35, dampingFraction: 0.8))) private var swept: CGFloat = 0
    /// When this last went from sight.
    @State private var left: Date?
    @State private var id = UUID()
    /// How high what is said of the track is, how high the controls under it are, and how high what is said in the picture's place.
    @State private var saidNeeds: CGFloat = 0
    @State private var controlsNeed: CGFloat = 0
    @State private var insteadNeeds: CGFloat = 0

    /// How long after this went from sight Up Next is still open when it is come back to. From the library it is come back to
    /// as it was left. A phone taken up again after a while shows the picture.
    private static let upNextKept = 60.0
    /// The least height a picture is worth showing at.
    private static let least: CGFloat = 132

    /// How close together it all is, and the least height of the names and of the controls. With little height the notice of the device
    /// is over the names, as on Android: under them it would come out of sight.
    private struct Fit {
        let gap: CGFloat, names: CGFloat, controls: CGFloat
        var noticeOver = false
        static let ample = Fit(gap: 12, names: 60, controls: 84)
        static let low = Fit(gap: 8, names: 52, controls: 84)
        static let sideways = Fit(gap: 4, names: 52, controls: 64, noticeOver: true)
    }

    private var onShow: Bool { seen && phase != .background }
    /// Nothing lies over it either.
    private var inSight: Bool { onShow && !covered && questions.adding == nil }
    private var track: RemoteState.Track? { controller.state?.track }
    private var listed: Bool { upNext && track != nil && controller.upNextKnown }
    /// True where there are words in the picture's place, and a button at times.
    private var instead: Bool { controller.noTrack != nil }

    var body: some View {
        VStack(spacing: 0) {
            if !beside { top }
            if controller.hasHelper { content } else { NoHelper(pair: toPairing) }
        }
        .background { if !beside { Ground() } }
        .asks($questions)
        .onAppear {
            if onShow { shown() }
            controller.nowPlaying(inSight: inSight, by: id)
            controller.formatOpened(format, by: id)
        }
        .onDisappear {
            if onShow { hidden() }
            controller.nowPlaying(inSight: false, by: id)
            controller.formatOpened(false, by: id)
        }
        .onChange(of: onShow) { $0 ? shown() : hidden() }
        .onChange(of: inSight) { controller.nowPlaying(inSight: $0, by: id) }
        .onChange(of: format) { controller.formatOpened($0, by: id) }
        .onChange(of: listed || accessories || format) { opened = $0 }
    }

    private func shown() {
        if let left, Date().timeIntervalSince(left) > Self.upNextKept, !controller.passcodeUnderWay { upNext = false }
        left = nil
        controller.upNextShown(by: id)
    }

    /// The controls are what this has when it is come back to, and a playlist is not chosen unseen.
    private func hidden() {
        left = Date()
        accessories = false
        controller.upNextHidden(by: id)
    }

    /// The way to the library, the state of the connection, and the way to Settings.
    private var top: some View {
        HStack(spacing: 8) {
            Button(action: toLibrary) { Label("Library", systemImage: "chevron.backward").labelStyle(.titleAndIcon).frame(minHeight: 44).contentShape(Rectangle()) }
                .accessibilityLabel("Library: search, artists, albums and playlists")
                // With no helper there is nothing to choose from.
                .opacity(controller.hasHelper ? 1 : 0).disabled(!controller.hasHelper)
            // It keeps its room where there is nothing to say. A sentence has as many lines as it needs: with three at the most, and
            // smaller letters to get there, the two longest lost their ends from the first of the very large sizes on.
            ZStack { LinkWords().font(.footnote).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity)
            SettingsButton(act: toSettings)
        }
        .padding(.leading, 16).padding(.trailing, 6)
        .barSize()
        .clearOfTheCorner()
    }

    private var content: some View {
        GeometryReader { room in
            if sideways {
                let side = min(room.size.height, room.size.width * 0.5)
                HStack(spacing: 24) {
                    Group { if instead, insteadNeeds > room.size.height { Movable(opened: false) { pane } } else { pane } }.frame(width: side)
                    // As high as the picture where that is enough. So the controls stay where they are when there is more to say.
                    VStack(spacing: 0) {
                        if saidNeeds + controlsNeed > room.size.height {
                            Movable(opened: format) { said(.sideways) }
                        } else {
                            said(.sideways)
                            Spacer(minLength: 0)
                        }
                        controls(.sideways)
                    }
                    .frame(height: min(room.size.height, max(side, saidNeeds + controlsNeed)))
                    .frame(maxHeight: .infinity)
                }
                .padding(.horizontal, 24)
            } else {
                upright(room.size.height).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
        }
    }

    /// The picture has what the rest leaves it. Where that is too little, on a small phone with much to say or with large
    /// letters, what is over the controls can be moved. The controls stay where they are, and so does the way to put the list of
    /// what comes away.
    private func upright(_ height: CGFloat) -> some View {
        let fit = height < 620 ? Fit.low : .ample
        let picture = pane.padding(.horizontal, listed ? 0 : 24)
        let said = said(fit).padding(.horizontal, 24)
        let least = instead ? max(Self.least, insteadNeeds) : Self.least
        return VStack(spacing: fit.gap) {
            if saidNeeds + controlsNeed + least + 32 > height {
                Movable(opened: format) {
                    VStack(spacing: 10) {
                        picture.frame(height: listed ? max(least, height * 0.5) : least)
                        said
                    }
                }
            } else {
                VStack(spacing: 10) {
                    picture
                    said
                }
            }
            controls(fit).padding(.horizontal, 24)
        }
        .padding(.bottom, 10)
    }

    /// The picture, why there is none, or what comes after the track.
    @ViewBuilder private var pane: some View {
        if listed {
            UpNextView().transition(.opacity)
        } else if instead {
            NoTrack()
                .tellsItsHeight()
                .onPreferenceChange(High.self) { insteadNeeds = $0 }
                .frame(maxWidth: 420, maxHeight: .infinity).frame(maxWidth: .infinity)
        } else {
            TrackPicture()
                .offset(x: swept)
                .opacity(1 - min(Double(abs(swept)) / 400, 0.6))
                .contentShape(Rectangle())
                .onTapGesture { if track != nil { turnAccessories() } }
                .gesture(sweep)
                .isFor("picture")
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(accessories ? "Brings the controls back." : "Shows the star and Add to playlist in place of the controls.")
                .accessibilityHidden(track == nil)
                .transition(.opacity)
        }
    }

    /// The picture that was tapped is as it was. What came in another place is said.
    private func turnAccessories() {
        withAnimation(.easeInOut(duration: 0.16)) { accessories.toggle() }
        Aloud.say(accessories ? "The star and Add to playlist are shown." : "The controls are back.")
    }

    /// A sweep across the picture goes to the next track, or to the one before. The picture gives way to the finger meanwhile.
    private var sweep: some Gesture {
        DragGesture(minimumDistance: 16)
            .updating($swept) { drag, swept, _ in
                if controller.canAct, abs(drag.translation.width) > abs(drag.translation.height) * 2 { swept = drag.translation.width * 0.6 }
            }
            .onEnded { drag in
                let across = drag.translation.width
                guard controller.canAct, track != nil,
                      let sweep = Sweep(across: across, down: drag.translation.height, on: drag.predictedEndTranslation.width - across)
                else { return }
                controller.transport(sweep == .toNext ? .next : .previous)
            }
    }

    /// What is said of the track, under its picture or beside it: the position, the format, the names, and what else there is to say.
    private func said(_ fit: Fit) -> some View {
        VStack(spacing: fit.gap) {
            PositionBar().opacity(track == nil ? 0 : 1)
            VStack(spacing: 4) {
                HStack {
                    SettingMark(which: .shuffle)
                    Spacer(minLength: 4)
                    FormatPill(opened: $format, voice: $voice)
                    Spacer(minLength: 4)
                    SettingMark(which: .repeats)
                }
                FormatRest(opened: $format)
                if !format, !letters.isAccessibilitySize { CallOutLine(opened: $format) }
            }
            .place(.format)
            if fit.noticeOver { NoticeList(which: .track, questions: $questions, voice: $voice) }
            names.frame(minHeight: fit.names)
            if letters.isAccessibilitySize, !format { CallOutLine(opened: $format) }
            NoticeList(which: fit.noticeOver ? .rest : .all, questions: $questions, voice: $voice)
            SaidLines(choice: !beside)
        }
        .fixedSize(horizontal: false, vertical: true)
        .tellsItsHeight()
        .onPreferenceChange(High.self) { saidNeeds = $0 }
    }

    /// The controls, or the star and Add to playlist, and the way to what comes. They keep their place while there is no connection.
    private func controls(_ fit: Fit) -> some View {
        VStack(spacing: fit.gap) {
            Group {
                if accessories, track != nil { Accessories(questions: $questions).transition(.opacity) } else { Transport(high: fit.controls - 12).transition(.opacity) }
            }
            .frame(minHeight: fit.controls)
            // What comes after the track, and on an iPad the way to its words beside that: they have the whole window there, as on an
            // Android tablet. An iPhone has no such page.
            if track != nil, controller.upNextKnown || LyricsPage.isHere {
                HStack(spacing: 4) {
                    if controller.upNextKnown { comes }
                    if LyricsPage.isHere { lyrics }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .tellsItsHeight()
        .onPreferenceChange(High.self) { controlsNeed = $0 }
    }

    private var names: some View {
        VStack(spacing: 4) {
            if let track {
                Text(Says.named(track)).font(.title2.bold()).foregroundColor(Look.text).lineLimit(2).minimumScaleFactor(0.75)
                if !Says.under(track).isEmpty { Text(Says.under(track)).font(.subheadline).foregroundColor(Look.dim).lineLimit(2) }
            }
        }
        .multilineTextAlignment(.center)
        // They are the largest letters here. With the very largest, two names of two lines each would leave the picture nothing.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHidden(track == nil)
    }

    /// The way to the words of the track, which the Apple TV's app has under the same name.
    private var lyrics: some View {
        Button(action: toLyrics) {
            Label("Lyrics", systemImage: "quote.bubble")
                .labelStyle(.titleAndIcon)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .lineStyle()
        .isFor("lyrics")
        .foregroundColor(Look.accent)
        .barSize()
        .accessibilityHint("Shows the words of this track.")
    }

    /// The track that comes after this one. A tap opens the list of what is queued, in the picture's place.
    private var comes: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                upNext.toggle()
                // With the picture gone there is nothing to tap for the controls, so they come back.
                if upNext { accessories = false }
            }
            Aloud.say(upNext ? UpNextView.opened : UpNextView.closed)
        } label: {
            HStack(spacing: 6) {
                Text("Up Next:").foregroundColor(Look.dim)
                Text(controller.comes).foregroundColor(Look.text).lineLimit(1)
                Image(systemName: listed ? "chevron.down" : "chevron.up").font(.caption2).foregroundColor(Look.dim)
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .lineStyle()
        .isFor("up next")
        .barSize()
        .accessibilityLabel("Up Next: \(controller.comes)")
        .accessibilityHint(listed ? "Puts the list away." : "Shows what comes after this track.")
    }
}

/// What is over the controls, where there is no room for all of it. It can be moved, and fades out over them, which says that there is more.
/// What comes under the edge there is brought in sight, by the rules of `PageWatch`: the rest of what RateCue says, which a tap has asked
/// for, that Music does not play a track, and a notice that goes by itself. With VoiceOver nothing moves: it has the words read out.
private struct Movable<Content: View>: View {
    /// The rest of what RateCue says of the format is open.
    let opened: Bool
    @ViewBuilder let content: Content
    @EnvironmentObject private var controller: Controller
    @State private var page = Page()
    private static var fade: CGFloat { 20 }

    /// Where everything is by the last layout. Nothing is drawn by it, so a change of it draws nothing anew.
    private final class Page {
        var places: [PagePart: CGRect] = [:]
        var watch = PageWatch()
    }

    /// What is to be in sight. What a tap opened has the words of the device's notice too.
    private var wanted: PagePart? {
        opened ? .format : controller.state?.standstill != nil ? .standstill : controller.deviceNoticePasses ? .notice : nil
    }
    private var time: Int { Int(ProcessInfo.processInfo.systemUptime * 1_000) }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(showsIndicators: false) { content.padding(.bottom, Self.fade).place(.page).id(PagePart.page) }
                .place(.room)
                .coordinateSpace(name: PagePart.room)
                .onPreferenceChange(Places.self) { places in
                    page.places = places
                    guard let all = places[.page], let room = places[.room] else { return }
                    page.watch.stands(at: -all.minY, long: all.height, room: room.height, time: time)
                }
                .mask {
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Self.fade)
                    }
                }
                .task(id: wanted) {
                    // Its room opens first, or closes. Back to the beginning the page goes meanwhile.
                    if wanted != nil || page.watch.before != 0 { try? await Task.sleep(nanoseconds: 350_000_000) }
                    if !Task.isCancelled { go(reader) }
                }
        }
    }

    private func go(_ reader: ScrollViewProxy) {
        var to: Double?
        if let wanted {
            guard !Aloud.isHeard, let all = page.places[.page], let part = page.places[wanted] else { return }
            to = page.watch.goes(to: part.minY - all.minY, part.maxY - all.minY, edge: Self.fade, time: time)
        } else {
            to = page.watch.goesBack(time: time)
        }
        guard let to else { return }
        // The point that far down the page comes to the point that far down the room.
        withAnimation(.easeInOut(duration: 0.3)) { reader.scrollTo(PagePart.page, anchor: UnitPoint(x: 0.5, y: page.watch.share(to))) }
    }
}

/// What is called out of the playing track, with the rest of what RateCue says behind a tap on it. It stands under the format, and has its
/// room there with every track: what Music does to one is known a moment after it has begun, and the picture would get smaller then. In
/// large letters it stands under the names, which come first, and has no room where there is nothing to call out.
private struct CallOutLine: View {
    @Binding var opened: Bool
    @EnvironmentObject private var controller: Controller
    @Environment(\.dynamicTypeSize) private var letters

    var body: some View {
        if let state = controller.state, state.track != nil, Says.noFormat(state) == nil {
            let said = CallOut(state: state).contentShape(Rectangle()).onTapGesture { withAnimation(.easeOut(duration: 0.2)) { opened = true } }.isFor("format")
            if !letters.isAccessibilitySize {
                Text(" ").font(.footnote).hidden().frame(maxWidth: .infinity).overlay { said.lineLimit(1).minimumScaleFactor(0.6) }
            } else if Loudness.callOut(state) != nil {
                said.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The gear that leads to Settings.
struct SettingsButton: View {
    let act: () -> Void

    var body: some View { Button(action: act) { Image(systemName: "gearshape").frame(width: 44, height: 44).contentShape(Rectangle()) }.accessibilityLabel("Settings") }
}

/// Back, play or pause, and next. Play and pause are asked for outright, by what is on show.
struct Transport: View {
    let high: CGFloat
    @EnvironmentObject private var controller: Controller

    var body: some View {
        let playing = controller.isPlaying
        HStack(spacing: 0) {
            mark("backward.fill", 30, "Back: to the start of the track, or to the track before") { controller.transport(.back) }.isFor("back")
            mark(playing ? "pause.fill" : "play.fill", 46, playing ? "Pause" : "Play") { controller.transport(playing ? .pause : .play) }.isFor("play or pause")
            mark("forward.fill", 30, "Next track") { controller.transport(.next) }.isFor("next")
        }
        .foregroundColor(Look.text)
        .frame(maxWidth: 420)
        .closed(!controller.canAct)
    }

    private func mark(_ name: String, _ size: CGFloat, _ spoken: String, _ act: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            act()
        } label: {
            Image(systemName: name).font(.system(size: size)).frame(maxWidth: .infinity, minHeight: high).contentShape(Rectangle())
        }
        .lineStyle()
        .accessibilityLabel(spoken)
    }
}

/// Where the track is, and a way to another place in it. The time gone is at one end and the time left at the other.
struct PositionBar: View {
    @EnvironmentObject private var controller: Controller
    /// Where a finger has the bar. The helper is asked when it is lifted, and nothing is asked when the system takes the
    /// gesture away.
    @GestureState private var held: Double?
    /// Where that finger came down, and the track that was on then, by the name of its picture.
    @State private var taken: (at: CGPoint, track: String?)?

    private var duration: Double? { controller.state?.track?.duration.flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        let duration = duration
        TimelineView(.animation(minimumInterval: 0.5, paused: !controller.isPlaying)) { _ in
            let at = held ?? controller.position
            VStack(spacing: 2) {
                GeometryReader { room in
                    let part = duration.flatMap { all in at.map { min(max($0 / all, 0), 1) } } ?? 0
                    ZStack(alignment: .leading) {
                        Capsule().fill(Look.dim.opacity(0.28)).frame(height: held == nil ? 4 : 8)
                        Capsule().fill(Look.text).frame(width: room.size.width * part, height: held == nil ? 4 : 8)
                    }
                    .frame(height: 28)
                    // A finger has more room than the bar takes.
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 4)
                        .updating($held) { drag, held, _ in held = place(drag, room.size.width) }
                        .onChanged { drag in
                            if taken?.at != drag.startLocation { taken = (drag.startLocation, controller.state?.track?.artwork) }
                        }
                        .onEnded { drag in
                            if let taken, let place = place(drag, room.size.width) { controller.seek(to: place, in: taken.track) }
                            taken = nil
                        })
                    .padding(.vertical, -8)
                    .animation(.easeOut(duration: 0.15), value: held == nil)
                }
                .frame(height: 28)
                HStack {
                    Text(at.map(FormatWords.time) ?? "")
                    Spacer()
                    Text(FormatWords.left(at, of: duration))
                }
                .font(.caption.monospacedDigit())
                .foregroundColor(Look.dim)
                .barSize()
            }
            // Whoever was about to go to another place in the track that has ended means none in this one.
            .isFor(controller.state?.track.map { ["position", $0.artwork] })
            // In here, where it is drawn anew as the track goes on. VoiceOver would read an old place otherwise, and would read
            // the bar out where it is not shown.
            .accessibilityElement()
            .accessibilityLabel("Position in the track")
            .accessibilityValue(Says.position(controller.position, of: duration))
            .accessibilityAdjustableAction { controller.move(by: $0 == .increment ? 15 : -15) }
            .accessibilityHidden(controller.state?.track == nil)
        }
    }

    /// The place in the track under the finger. Nil where Music cannot be told to go anywhere.
    private func place(_ drag: DragGesture.Value, _ width: CGFloat) -> Double? {
        guard let duration, controller.canAct, width > 0 else { return nil }
        return min(max(Double(drag.location.x / width), 0), 1) * duration
    }
}
#endif
