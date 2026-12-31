// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// The picture of the playing track, or a faint mark that says none came.
struct TrackPicture: View {
    /// True where what plays is shown alone: one that came for less room is asked for once more.
    var alone = false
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
            .scaleEffect(controller.isPlaying ? 1 : 0.86)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: controller.isPlaying)
            .animation(.easeInOut(duration: 0.3), value: controller.artwork)
            .onAppear { tell(side) }
            .onChange(of: side) { tell($0) }
            .onChange(of: controller.state?.track != nil) { _ in tell(side) }
        }
        .accessibilityElement()
        .accessibilityLabel(controller.artwork == nil ? "No picture came for this track" : "Picture of the playing track")
    }

    private func tell(_ side: CGFloat) {
        guard controller.state?.track != nil else { return }
        let pixels = Int(side * scale)
        if alone { controller.pictureStandsAlone(pixels) } else { controller.pictureHasRoom(pixels) }
    }
}

/// Why there is no track, in its picture's place, and the button that opens Music where Music is closed.
struct NoTrack: View {
    @EnvironmentObject private var controller: Controller
    /// Where VoiceOver is. The button goes once Music is open, and from there it is sent on to the words, which are others then.
    @AccessibilityFocusState private var voice: Part?
    private enum Part { case words, button }

    var body: some View {
        VStack(spacing: Measure.margin) {
            Text(controller.noTrack ?? "").font(.title3).foregroundColor(Look.dim).accessibilityFocused($voice, equals: .words)
            OpenMusic { RemoteButton(main: true, underWay: $0) }.frame(maxWidth: Measure.touch * 6).accessibilityFocused($voice, equals: .button)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: controller.canOpenMusic) { if !$0, voice == .button { voice = .words } }
    }
}

/// Has the helper open Music. It is there while Music is closed at the Mac and the helper opens it when it is asked. Nothing else in
/// the app opens Music, and nothing is played by it. From the tap until Music is there it reads `asked`, and `style` has how it looks
/// then and before.
struct OpenMusic<Style: ButtonStyle>: View {
    private static var opening: String { "Opening Music…" }
    var asked = Self.opening
    let style: (_ opening: Bool) -> Style
    @EnvironmentObject private var controller: Controller

    var body: some View {
        if controller.canOpenMusic {
            let opening = controller.musicOpening
            Button(opening ? asked : "Open Music") {
                guard !opening else { return }
                controller.openMusic()
                // The words under the finger are others now, which is not said by itself. What is only heard needs no short form.
                Aloud.say(Self.opening)
            }
            .buttonStyle(style(opening))
            .notYet(opening, faint: false)
        }
    }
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

/// The format in its small place, as RateCue gives it: green where RateCue confirms it and amber where it is an estimate.
/// A tap opens the rest of what RateCue says.
///
/// Where Music turns the track down or up by itself, how far stands after the format, in a color of its own. It says nothing of
/// how sure the format is, and it is not Music's volume slider, which is a notice with a button that puts it back. Where the device does
/// not have the track's format a mark stands before it, unless the listener wants none.
///
/// What a notice says of the device is said with the format once the notice has gone. So VoiceOver is sent here if it was there.
struct FormatPill: View {
    @Binding var opened: Bool
    let voice: AccessibilityFocusState<OnDevice?>.Binding
    /// The size of its letters where it is to be read across the room, with nothing but the names beside it. Nil for its small place.
    var size: CGFloat?
    @EnvironmentObject private var controller: Controller
    @Environment(\.dynamicTypeSize) private var letters

    var body: some View {
        if let state = controller.state {
            let noticed = controller.deviceShown?.notice != nil
            let rest = FormatRest.lines(state, noticed: noticed)
            Group {
                #if os(tvOS)
                face(state)
                #else
                Button { withAnimation(.easeOut(duration: 0.2)) { opened.toggle() } } label: { face(state) }
                    .lineStyle()
                    .isFor("format")
                    .disabled(Says.noFormat(state) != nil || rest.isEmpty)
                #endif
            }
            .accessibilityLabel(spoken(state, rest))
            .accessibilityFocused(voice, equals: .format)
            .onChange(of: noticed) { if !$0, voice.wrappedValue == .notice { voice.wrappedValue = .format } }
        }
    }

    private func face(_ state: RemoteState) -> some View {
        let text = Says.noFormat(state) == nil ? state.format.text : nil
        let color = text == nil ? Look.dim : Look.format(state.format)
        let level = Says.noFormat(state) == nil ? FormatWords.level(state) : nil
        return words(text ?? (Says.noFormat(state) == nil ? "\u{2014}" : "No format"), color, level)
            .font((size.map { Font.system(size: $0) } ?? .footnote).weight(.semibold).monospacedDigit())
            // With large letters it is made smaller, and never cut: it is what this app is for.
            .minimumScaleFactor(0.4)
            .multilineTextAlignment(.center)
            // In three lines the very largest would leave nothing for the names.
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            .padding(.horizontal, size.map { ($0 * 0.58).rounded() } ?? 12).padding(.vertical, size.map { ($0 * 0.24).rounded() } ?? 5)
            // As round as it can be with one line, and no rounder with two, so that no letter stands in a corner.
            .background(RoundedRectangle(cornerRadius: size.map { ($0 * 0.84).rounded() } ?? 21, style: .circular).fill(color.opacity(0.14)))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }

    /// The format with the device's mark before it, and the level after it in the same line. Where there is no room for both the level
    /// goes onto a second one: the format itself is held together, and only the space between the two can break. With the largest letters
    /// each has its own line, and the format two, since one line for more would make them small again. The mark is with the level then:
    /// it is not made smaller with the format's letters, and would tower over them.
    @ViewBuilder private func words(_ format: String, _ color: Color, _ level: String?) -> some View {
        let mark = controller.deviceShown.map { $0.mark.sign + Text("\u{A0}") }
        let level = level.map { Text($0).foregroundColor(Look.level) }
        if letters.isAccessibilitySize {
            VStack(spacing: 0) {
                let lines = letters.holding(format).replacingOccurrences(of: "/ ", with: "/\n").components(separatedBy: "\n")
                ForEach(lines, id: \.self) { Text($0).foregroundColor(color).lineLimit(1) }
                // Side by side and not as one text: the mark in it is not made smaller, and the level would be far more than it has to.
                if mark != nil || level != nil { HStack(spacing: 0) { mark.fixedSize(); level.lineLimit(1) } }
            }
        } else {
            let first = (mark ?? Text("")) + Text(letters.holding(format)).foregroundColor(color)
            if let level { (first + Text("  ") + level).lineLimit(2) } else { first.lineLimit(1) }
        }
    }

    /// Read out as RateCue reads it: the format, then how sure it is.
    private func spoken(_ state: RemoteState, _ rest: [String]) -> String {
        Spoken.parts(["RateCue: \(Says.noFormat(state) == nil ? state.format.text ?? "No format" : "No format")"] + rest)
    }
}

/// The rest of what RateCue says: how sure the format is, the next track's, the device's, and whether that is the track's. With no
/// format it says why, and that is not behind a tap.
struct FormatRest: View {
    @Binding var opened: Bool
    /// Where its lines stand: in the middle under a format that is in the middle, and at the left under one that begins there.
    var side = HorizontalAlignment.center
    @EnvironmentObject private var controller: Controller
    @Environment(\.dynamicTypeSize) private var letters

    var body: some View {
        if let state = controller.state, opened || Says.noFormat(state) != nil {
            VStack(alignment: side, spacing: 2) { ForEach(Self.lines(state, noticed: controller.deviceShown?.notice != nil), id: \.self) { Text(letters.holding($0)) } }
                .font(.footnote)
                .foregroundColor(Look.dim)
                .multilineTextAlignment(side == .center ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                #if !os(tvOS)
                // In large letters the format itself may be out of sight by the end of it.
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { opened = false } }
                .isFor("format")
                #endif
                .accessibilityHidden(true)
        }
    }

    /// `noticed` is true while what RateCue says of the device stands in plain view, and `level` is false where what Music does to the
    /// track's level stands in another place.
    static func lines(_ state: RemoteState, noticed: Bool, level: Bool = true) -> [String] {
        if let why = Says.noFormat(state) { return [why] }
        let device = DeviceWatch.behindTheTap(state, noticed: noticed)
        // While Music does not play RateCue has no format, and that is said in place of its word for one it could not find.
        return [
            Says.idleFormat(state) ?? state.format.certainty, level ? Says.level(state) : nil, state.next.flatMap(FormatWords.upNext).map { "Next: \($0)" },
            device?.format.map { "Device: \($0)" }, device?.match
        ]
        .compactMap { $0?.isEmpty == false ? $0 : nil }
    }
}

/// How the playing track was mastered, where that is to be called out, and how many of its bits get through where Music turns it down. A
/// loud master and lost bits have the color of the arrow, and a dynamic master is good news and has that of the names. It is for the eyes
/// alone. Whoever has the format read out has it in the words that belong to the format.
struct CallOut: View {
    let state: RemoteState
    /// The size of its letters where it is to be read across the room.
    var size: CGFloat?

    var body: some View {
        if Says.noFormat(state) == nil, let words = Loudness.callOut(state) {
            Text(words)
                .font((size.map { Font.system(size: $0) } ?? .footnote).weight(.semibold).monospacedDigit())
                .foregroundColor(Loudness.praises(state) ? Look.text : Look.level)
                .accessibilityHidden(true)
        }
    }
}

/// Where the track is, to be looked at alone: a bar this high, with the time gone at one end and the time left at the other.
struct PositionLine: View {
    let bar: CGFloat
    let font: Font
    @EnvironmentObject private var controller: Controller

    var body: some View {
        let duration = controller.state?.track?.duration.flatMap { $0 > 0 ? $0 : nil }
        TimelineView(.animation(minimumInterval: 0.5, paused: !controller.isPlaying)) { _ in
            let at = controller.position
            VStack(spacing: bar * 1.25) {
                GeometryReader { room in
                    let part = duration.flatMap { all in at.map { min(max($0 / all, 0), 1) } } ?? 0
                    ZStack(alignment: .leading) {
                        Capsule().fill(Look.dim.opacity(0.28))
                        Capsule().fill(Look.text).frame(width: room.size.width * part)
                    }
                }
                .frame(height: bar)
                HStack {
                    Text(at.map(FormatWords.time) ?? "")
                    Spacer()
                    Text(FormatWords.left(at, of: duration))
                }
                .font(font.monospacedDigit())
                .foregroundColor(Look.dim)
            }
            // In here, where it is drawn anew as the track goes on. VoiceOver would read an old place otherwise, and would read
            // the bar out where it is not shown.
            .accessibilityElement()
            .accessibilityLabel("Position in the track")
            .accessibilityValue(Says.position(controller.position, of: duration))
            .accessibilityHidden(controller.state?.track == nil)
        }
    }
}

/// Music's own shuffle and its repeat. Each shows what the helper says of Music, and changes when Music has, and not at the
/// tap. One the helper does not say has no mark, and its room is kept, so that the format stays in the middle.
struct SettingMark: View {
    enum Which { case shuffle, repeats }
    let which: Which
    @EnvironmentObject private var controller: Controller
    #if os(tvOS)
    private static let press = "A click"
    #else
    private static let press = "A tap"
    #endif

    var body: some View {
        Group {
            switch which {
            case .shuffle:
                if let on = controller.state?.music.shuffle {
                    mark("shuffle", on: on, spoken: on ? "Shuffle is on. \(Self.press) turns it off." : "Shuffle is off. \(Self.press) turns it on.") { controller.shuffle(!on) }
                }
            case .repeats:
                if let mode = controller.state?.music.repeats {
                    mark(mode == .one ? "repeat.1" : "repeat", on: mode != .off, spoken: spoken(mode)) { controller.repeats(mode.next) }
                }
            }
        }
        .frame(minWidth: 44, minHeight: 44)
    }

    private func mark(_ name: String, on: Bool, spoken: String, _ act: @escaping () -> Void) -> some View {
        #if os(tvOS)
        Button(action: act) { Image(systemName: name) }.buttonStyle(MarkStyle(on: on)).closed(!controller.canAct).accessibilityLabel(spoken)
        #else
        Button(action: act) {
            Image(systemName: name)
                .font(.body.weight(.semibold))
                .foregroundColor(on ? Look.accent : Look.dim)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Look.accent.opacity(on ? 0.16 : 0)))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .lineStyle()
        .isFor(which)
        .closed(!controller.canAct)
        .accessibilityLabel(spoken)
        .barSize()
        #endif
    }

    private func spoken(_ mode: MusicRepeat) -> String {
        switch mode {
        case .off: "Repeat is off. \(Self.press) repeats everything."
        case .all: "Everything repeats. \(Self.press) repeats the one track."
        case .one: "The one track repeats. \(Self.press) turns repeat off."
        }
    }
}

extension View {
    /// A control that is there and cannot be used now. One that `waits` for an answer does nothing until it has come. On a television
    /// it keeps the focus all the same: the focus would go to whatever else there is, and would not come back.
    func closed(_ closed: Bool, waits: Bool = false) -> some View {
        #if os(tvOS)
        let off = closed
        #else
        let off = closed || waits
        #endif
        return disabled(off).opacity(closed || waits ? 0.35 : 1)
    }

    /// The same for a button in the app's own style, which is fainter by itself while it is off. One that says what is being done is
    /// not to be `faint`.
    @ViewBuilder func notYet(_ waits: Bool, faint: Bool = true) -> some View {
        #if os(tvOS)
        opacity(waits && faint ? 0.45 : 1)
        #else
        disabled(waits)
        #endif
    }
}

/// What Now Playing asks before something is done: which playlist the track is to go into, and whether Music's volume is to go to
/// 100%. It is asked over the whole of Now Playing, so that it stays while what is under it is arranged anew, as when the device is
/// turned.
struct Questions {
    /// The track that plays, and the playlists it was offered. They stay as they were when they were offered: a list that came anew
    /// under a finger would have another playlist where the one was that is tapped.
    struct Adding: Identifiable {
        let id = UUID()
        /// The name of the track's picture. A choice made after Music has gone on adds nothing, and the list goes when the track does.
        let track: String
        let title: String
        let playlists: [Entry]
    }

    var adding: Adding?
    var fullVolume = false
}

extension View {
    /// Asks them over this.
    func asks(_ questions: Binding<Questions>) -> some View { modifier(Asks(questions: questions)) }
}

private struct Asks: ViewModifier {
    @Binding var questions: Questions
    @EnvironmentObject private var controller: Controller

    /// The volume is below 100%, and the helper says so.
    private var volumeIsNoted: Bool { controller.state?.notices.contains(where: Says.isAboutVolume) == true }

    func body(content: Content) -> some View {
        content
            .sheet(item: $questions.adding) { Takers(adding: $0) { questions.adding = nil }.inTheChosenLook() }
            .onChange(of: controller.state?.track?.artwork) { if let adding = questions.adding, $0 != adding.track { goes { $0.adding = nil } } }
            .background {
                Color.clear.alert("Set Music's volume to 100%?", isPresented: $questions.fullVolume) {
                    WayBack()
                    Button("Set to 100%", role: .destructive) { controller.fullVolume() }
                } message: {
                    Text(Says.beforeFullVolume)
                }
                .asksInSystemColors()
            }
            // Somebody has set it at the Mac. The question would come up by itself with the next such notice.
            .onChange(of: volumeIsNoted) { if !$0, questions.fullVolume { goes { $0.fullVolume = false } } }
    }

    /// A question goes by itself, and the page under it is there.
    private func goes(_ close: (inout Questions) -> Void) {
        #if os(iOS)
        controller.questionGoes()
        #endif
        close(&questions)
    }
}

/// Where VoiceOver finds RateCue's words on the device: in the notice while there is one, and with the format else.
enum OnDevice { case format, notice }

/// What keeps the sound from being right, or may: that Music came to a track and does not play it, RateCue's words on a device that does
/// not have the track's format, and under them what the helper notes, as a volume below 100% or an alert in Music. The volume alone is
/// something the app can put right, and has a button.
struct NoticeList: View {
    /// What of it is here: what is said of the track, which is the first two, the rest, or all.
    enum Which { case track, rest, all }
    var which = Which.all
    /// True where what plays is shown alone. Nothing is to be clicked or put away there, and what RateCue says of the device stands there at
    /// any time: that it has the track's format is good news, and there is no tap to look behind.
    var alone = false
    /// Where its words stand: in the middle under a picture, and at the left under others that begin there.
    var side = HorizontalAlignment.center
    var font = Font.footnote
    /// False where there is nothing to do about what is noted, as on the page with a track's words: that is on Now Playing.
    var acts = true
    @Binding var questions: Questions
    let voice: AccessibilityFocusState<OnDevice?>.Binding
    @EnvironmentObject private var controller: Controller
    /// What there is to see of the device. It follows the controller's a step behind, so that nothing but the notice's own coming and
    /// going, and what makes room for it, is seen to move.
    @State private var device: DeviceWatch.Shown?
    /// The same of a Music that stands still.
    @State private var standstill: RemoteState.Standstill?
    @Environment(\.dynamicTypeSize) private var letters

    var body: some View {
        VStack(alignment: side, spacing: 8) {
            // They are there for as long as the helper has them, and no tap puts them away: they say why nothing is heard.
            if which != .rest, let standstill { line(standstill.text, amiss: !standstill.over).place(.standstill).transition(.opacity) }
            if alone { ofTheDevice } else if which != .rest, let device, let words = device.notice {
                DeviceNotice(word: device.mark, words: words).accessibilityFocused(voice, equals: .notice).place(.notice)
            }
            if which != .track, let state = controller.state {
                ForEach(state.notices.compactMap { name in Says.notice(name, state).map { (name, $0) } }, id: \.0) { name, words in
                    VStack(spacing: 6) {
                        line(words)
                        if !alone, acts, Says.isAboutVolume(name) {
                            Button { questions.fullVolume = true } label: { Text("Set to 100%").wideOfTheFinger() }.isFor("volume").font(.footnote.weight(.semibold))
                        }
                    }
                }
            }
        }
        .multilineTextAlignment(side == .center ? .center : .leading)
        .onAppear { (device, standstill) = (controller.deviceShown, controller.state?.standstill) }
        .onChange(of: controller.deviceShown) { shown in withAnimation(.easeInOut(duration: 0.3)) { device = shown } }
        .onChange(of: controller.state?.standstill) { now in withAnimation(.easeInOut(duration: 0.3)) { standstill = now } }
    }

    /// With no format it says why.
    @ViewBuilder private var ofTheDevice: some View {
        if let state = controller.state, state.track != nil {
            let why = Says.noFormat(state)
            let said = why == nil ? DeviceWatch.standingAlone(state, seen: device) : nil
            if let words = why ?? said?.match ?? said?.format.map({ "Device: \($0)" }) {
                let text = Text(letters.holding(words)).foregroundColor(said?.match != nil && device?.mark == .differs ? Look.warning : Look.dim)
                (said?.match == nil ? text : device.map { $0.mark.sign + Text("\u{A0}") + text } ?? text).font(font).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func line(_ words: String, amiss: Bool = true) -> some View {
        let said = Text(letters.holding(words)).foregroundColor(amiss ? Look.warning : Look.text)
        return (amiss ? Look.amiss + Text("\u{A0}") + said : said).font(font).fixedSize(horizontal: false, vertical: true).accessibilityLabel(words)
    }
}

/// RateCue's words on a device that does not have the track's format, with the mark that stands at the format. On an iPhone and an iPad
/// they are on a card: a tap puts it away, and so does a finger that slides it out. On the TV there is nothing to click, and they are
/// like what else is noted there.
private struct DeviceNotice: View {
    let word: DeviceMatch
    let words: String
    @EnvironmentObject private var controller: Controller
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var letters
    /// How far a finger has the card aside, or had it when it let go of a card that then goes.
    @State private var aside: CGFloat = 0
    @State private var leaves = false
    /// True while a finger has it. When the system takes the finger's gesture away nothing else is told.
    @GestureState private var held = false

    var body: some View {
        notice
            .font(.footnote)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement()
            .accessibilityLabel(words)
            #if !os(tvOS)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Puts this away.")
            .accessibilityAction { controller.putDeviceNoticeAway() }
            #endif
            .offset(x: aside)
            .onChange(of: held) { if !$0, !leaves { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { aside = 0 } } }
            .transition(.asymmetric(insertion: comes, removal: goes))
    }

    /// Its room opens first. The names are on their way out of it then, and would be seen through it.
    private var comes: AnyTransition { .opacity.animation(.easeOut(duration: 0.2).delay(0.2)) }

    /// It slides out, on to the side a finger had it on.
    private var goes: AnyTransition { still ? .opacity : .move(edge: aside < 0 ? .leading : .trailing).combined(with: .opacity) }

    private var said: Text { Text(letters.holding(words)).foregroundColor(word == .differs ? Look.warning : Look.text) }

    #if os(tvOS)
    private var notice: some View { word.sign + Text("\u{A0}") + said }
    #else
    private var notice: some View {
        HStack(spacing: 10) {
            // The largest letters have the card's whole width.
            if letters.isAccessibilitySize {
                (word.sign + Text("\u{A0}") + said).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                word.sign
                said.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "xmark").foregroundColor(Look.dim)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: Measure.corner, style: .continuous).fill(Look.quiet))
        .contentShape(Rectangle())
        .onTapGesture { controller.putDeviceNoticeAway() }
        .gesture(slide)
        .isFor("notice")
    }

    /// Measured on the screen and not on the card, which goes along with the finger.
    private var slide: some Gesture {
        DragGesture(minimumDistance: 16, coordinateSpace: .global)
            .updating($held) { _, held, _ in held = true }
            .onChanged { drag in if abs(drag.translation.width) > abs(drag.translation.height) { aside = drag.translation.width } }
            .onEnded { drag in
                // Where a quick finger would have come to, and where a slow one is. One on its way back has thought better of it.
                let (across, goes) = (drag.translation.width, drag.predictedEndTranslation.width)
                guard abs(across) > abs(drag.translation.height), abs(goes) > 100, (goes < 0) == (across < 0) else { return }
                leaves = true
                controller.putDeviceNoticeAway()
            }
    }
    #endif
}

private extension DeviceMatch {
    /// What stands for RateCue's word on a device at another format, before the track's own and before its words. For one that differs it
    /// is the mark of something amiss. Where RateCue has it so on purpose nothing is, and it is a quiet one of another shape.
    var sign: Text { self == .differs ? Look.amiss : Text(Image(systemName: "notequal")).foregroundColor(Look.dim) }
}

/// The star and Add to playlist: the two things the app may change in the listener's library.
struct Accessories: View {
    @Binding var questions: Questions
    @EnvironmentObject private var controller: Controller
    #if os(tvOS)
    private static let alignment = VerticalAlignment.center
    private static let room: CGFloat? = nil
    #else
    private static let alignment = VerticalAlignment.top
    private static let room: CGFloat? = .infinity
    #endif

    private var track: RemoteState.Track? { controller.state?.track }

    var body: some View {
        HStack(alignment: Self.alignment, spacing: 24) {
            star.frame(maxWidth: Self.room)
            add.frame(maxWidth: Self.room)
        }
        .barSize()
        .onAppear { controller.accessoriesShown() }
    }

    /// The star is as the helper last said Music has it, and not as it was tapped.
    @ViewBuilder private var star: some View {
        if let on = track?.favorite {
            let asked = controller.starAsked
            function(on ? "star.fill" : "star", on ? Look.accent : Look.dim, asked ? "Asking Music…" : on ? "Favorite" : "Not a favorite") { controller.favorite(!on) }
                .isFor(["star", track?.artwork])
                // The helper is told which track by the name of its picture, so one with no such name cannot be marked.
                .closed(!controller.canAct || track?.artwork == nil, waits: asked)
                .accessibilityLabel(on ? "A favorite in Music" : "Not a favorite")
                .accessibilityHint(on ? "Takes the star off." : "Marks the track as a favorite in Music.")
        } else {
            words("The helper on the Mac did not say whether this track is a favorite.")
        }
    }

    @ViewBuilder private var add: some View {
        let takers = controller.takers
        if let takers, takers.isEmpty {
            words(Says.noPlaylistTakes)
        } else if takers == nil, !controller.playlistsAsking, let said = controller.playlistsSaid {
            words(said)
        } else {
            function("text.badge.plus", Look.accent, controller.addAsked ? "Asking Music…" : "Add to a playlist") {
                guard !controller.addAsked, let track, let ref = track.artwork, let takers else { return }
                questions.adding = .init(track: ref, title: track.title, playlists: takers)
            }
            .isFor(["add", track?.artwork])
            .closed(!controller.canAct || track?.artwork == nil, waits: controller.addAsked || takers == nil)
            .accessibilityLabel("Add this track to a playlist")
        }
    }

    private func words(_ words: String) -> some View {
        Text(words).font(.footnote).foregroundColor(Look.dim).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    private func function(_ mark: String, _ color: Color, _ words: String, _ act: @escaping () -> Void) -> some View {
        #if os(tvOS)
        Button(action: act) {
            HStack(spacing: 14) {
                Image(systemName: mark)
                Text(words).font(.callout).lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(MarkStyle(on: mark == "star.fill", wide: true))
        #else
        Button(action: act) {
            VStack(spacing: 8) {
                Image(systemName: mark).font(.system(size: 30)).foregroundColor(color).frame(height: 40)
                Text(words).font(.footnote).foregroundColor(Look.dim).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .lineStyle()
        #endif
    }
}

/// The playlists that take a track, for the one that plays to be put into one of them.
private struct Takers: View {
    let adding: Questions.Adding
    let done: () -> Void
    @EnvironmentObject private var controller: Controller

    var body: some View {
        NavigationView {
            List {
                Text("Add \"\(adding.title)\" to a playlist").font(.headline).foregroundColor(Look.text).besideTheLines()
                ForEach(Array(adding.playlists.enumerated()), id: \.offset) { _, playlist in
                    Button {
                        controller.add(adding.track, to: playlist)
                        done()
                    } label: {
                        line(playlist)
                    }
                    .lineStyle()
                }
                .lines()
            }
            .remoteList()
            .smallTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: done) } }
        }
        #if os(iOS)
        .navigationViewStyle(.stack)
        #endif
    }

    /// An empty playlist takes a track like any other, so it is not dimmed here as it is where playlists are played.
    private func line(_ playlist: Entry) -> some View {
        HStack(spacing: 12) { NamesAndEnd(title: Says.named(playlist), end: Says.beside(playlist)) }
            .lineRoom()
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Spoken.parts(Says.named(playlist), Says.beside(playlist)))
    }
}

/// How the connection stands, in a line: dim while there is one, and in the warning's color otherwise.
struct LinkWords: View {
    #if os(tvOS)
    private static let bar = false
    #else
    private static let bar = true
    #endif
    @EnvironmentObject private var controller: Controller
    @Environment(\.openURL) private var open

    var body: some View {
        // With no helper the place under this line says so, and in the demo the bar over it, but for a television, which has none.
        if controller.hasHelper, !(controller.isDemo && Self.bar) {
            let words = Text(controller.linkSaid).foregroundColor(controller.link.isConnected ? Look.dim : Look.warning)
            if controller.linkRefused, let settings = URL(string: UIApplication.openSettingsURLString) {
                Button { open(settings) } label: { words.wideOfTheFinger() }.lineStyle().accessibilityHint("Opens Settings.")
            } else {
                words
            }
        }
    }
}

/// What the helper would not do or has done, and what is becoming of a choice. A tap on a choice that has ended puts it away.
struct SaidLines: View {
    /// False where the library is beside this, which says what is becoming of a choice.
    var choice = true
    @EnvironmentObject private var controller: Controller

    var body: some View {
        VStack(alignment: Measure.side, spacing: 8) {
            if let said = controller.said { words(said, controller.saidDone ? Look.text : Look.warning) }
            if choice, let progress = controller.progress {
                let color = progress.failed ? Look.warning : progress.underWay ? Look.text : Look.dim
                #if os(tvOS)
                words("\(progress.title): \(progress.words)", color)
                #else
                Button { controller.putAway() } label: { words("\(progress.title): \(progress.words)", color).wideOfTheFinger() }.lineStyle().isFor("choice")
                #endif
            }
        }
    }

    /// As many lines as they need. After four of them the helper's longest words were cut in larger letters, and with that what to do about
    /// it: where there is no room for all of Now Playing, it moves under a finger. A television has the room, and no finger.
    private func words(_ words: String, _ color: Color) -> some View {
        #if os(tvOS)
        let most: Int? = 4
        #else
        let most: Int? = nil
        #endif
        return Text(words).font(.footnote).foregroundColor(color).multilineTextAlignment(Measure.words).lineLimit(most).fixedSize(horizontal: false, vertical: true)
    }
}
