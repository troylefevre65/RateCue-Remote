// SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import RemoteModel
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// The words of the track that plays, over the whole of an iPad's window, and with them what Now Playing has: the picture, the names, the
/// format, the position and the transport. The owner asked for it on Dec 28, 2026, so that an iPad has what an Android tablet has. An
/// iPhone has no such page, as an Android phone has none.
///
/// On its side, what plays stands at the left and the words stand large beside it. Upright, what plays is in a row at the top, the words
/// are under it over the whole width, and the position and the transport are at the foot.
///
/// Words with times go by with the music, and a tap on a row has Music go on from it. A finger moves them like any page, and
/// `LyricsPlace` says when they go back to the music. They stand still while VoiceOver is at one of the rows: with that row gone from
/// sight it would go to another and read it out over the song.
///
/// The words come from the helper, which has them from LRCLIB, a service on the web. That service is told what plays, so the listener is
/// asked once on each device, here, where it first matters. "Not now" leads back to Now Playing, and nothing was sent. Settings has a
/// switch that takes the answer back, or gives it. The rules and the sentences are those of the Apple TV's page, in `LyricsWatch`.
///
/// The screen stays on while this page is open and Music plays, with Presentation Mode or without, and what plays is not shown alone
/// over it: whoever reads along touches nothing. So all of the page moves about by a little, half as far as what plays alone does.
struct PocketLyrics: View {
    let back: () -> Void
    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var options: Options
    @StateObject private var going = Going()
    /// True while the listener is asked whether the Mac may tell LRCLIB what plays.
    @State private var isAsked = false
    /// The question is to be put, and has not come up yet.
    @State private var isDue = false
    /// What stands behind the tap on the format is open.
    @State private var format = false
    /// When the page came. A question that is put while it still comes is not shown.
    @State private var cameAt = Date()
    @State private var id = UUID()
    /// How high what is said under the picture is, where the page is on its side.
    @State private var saidNeeds: CGFloat = 0
    @AccessibilityFocusState private var voice: OnDevice?
    /// The row VoiceOver is at.
    @AccessibilityFocusState private var read: Int?

    /// How long after the page has come a question may be put, in seconds.
    private static let settles = 0.7
    /// How far all of it moves about, as a part of the window.
    private static let drifts: CGFloat = 0.01
    /// The least height the picture is worth showing at beside the words.
    private static let least: CGFloat = 120

    private var sheet: LyricsSheet? { controller.lyrics.sheet }
    /// The services on the web that the listener has said yes to on this iPad.
    private var asks: [String] { options.lyricsFromLRCLIB ? [LyricsWatch.lrclib] : [] }
    private var track: RemoteState.Track? { controller.state?.track }
    /// Why there are no words, where there are none and it is to be said. While the listener is asked, or is about to be, the question
    /// has the words, and they do not stand behind it a second time.
    private var instead: String? {
        guard sheet == nil, !((isAsked || isDue) && controller.lyrics == .leave) else { return nil }
        return controller.lyrics.inPlace ?? controller.noTrack ?? (controller.link.isConnected ? nil : controller.linkSaid)
    }

    var body: some View {
        GeometryReader { room in
            Group {
                if room.size.width > room.size.height, room.size.width >= 640 { onItsSide(room.size) } else { upright }
            }
            .modifier(Drifts(far: CGSize(width: room.size.width * Self.drifts, height: room.size.height * Self.drifts)))
        }
        .background(Ground())
        // The helper says where it would have to ask a service on the web, and the listener is asked then, once on this iPad. The answer
        // that is ready sends nothing, and leads back.
        .background {
            Color.clear.alert(LyricsWatch.leaveTitle, isPresented: $isAsked) {
                WayBack(words: LyricsWatch.leaveAnswers[0])
                Button(LyricsWatch.leaveAnswers[1]) {
                    options.lyricsFromLRCLIB = true
                    controller.lyrics(ask: asks)
                }
            } message: {
                Text(LyricsWatch.ofLRCLIB)
            }
            .asksInSystemColors()
        }
        .onChange(of: controller.lyrics == .leave) {
            if $0 { return ask() }
            // The next track has come, and a row of its words would be where the answers are.
            if isAsked { controller.questionGoes() }
            (isAsked, isDue) = (false, false)
        }
        .onChange(of: isAsked) { asked in if !asked, controller.lyrics == .leave { back() } }
        .onChange(of: options.lyricsFromLRCLIB) { _ in controller.lyrics(ask: asks) }
        .onChange(of: format) { controller.formatOpened($0, by: id) }
        .onChange(of: track?.artwork) { _ in going.place.back() }
        // What stands in the words' place came by itself. That an answer is waited for is said only once it has taken a while.
        .task(id: instead) {
            guard let instead, Aloud.isHeard else { return }
            if controller.lyrics == .asking { try? await Task.sleep(nanoseconds: 2_000_000_000) }
            if !Task.isCancelled { Aloud.say(instead) }
        }
        .onAppear {
            cameAt = Date()
            controller.lyrics(ask: asks)
            controller.lyrics(shown: true)
            controller.nowPlaying(inSight: true, by: id)
            controller.formatOpened(format, by: id)
            Aloud.begin("Lyrics")
        }
        .onDisappear {
            controller.lyrics(shown: false)
            controller.nowPlaying(inSight: false, by: id)
            controller.formatOpened(false, by: id)
        }
    }

    /// Puts the question, once the page has come: one that is put while it still comes is not shown.
    private func ask() {
        isDue = true
        let wait = max(0, Self.settles - Date().timeIntervalSince(cameAt))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            isDue = false
            if controller.lyrics == .leave { isAsked = true }
        }
    }

    // MARK: How it is laid out

    /// What plays at the left, as wide as the transport's places to tap need it, and the words beside it.
    private func onItsSide(_ room: CGSize) -> some View {
        HStack(spacing: 28) {
            VStack(spacing: 8) {
                HStack(spacing: 4) {
                    wayBack
                    ZStack { LinkWords().font(.footnote).lineLimit(3).minimumScaleFactor(0.75).multilineTextAlignment(.center) }.frame(maxWidth: .infinity)
                    // The words of the connection stand in the middle over the picture.
                    Color.clear.frame(width: 44, height: 44)
                }
                .barSize()
                .clearOfTheCorner()
                // The picture gives way to what is said under it, as the rest of what RateCue says behind a tap, down to a small one.
                // Where even that needs more than the height there is, all of it moves under the finger, and the position and the
                // transport stay where they are.
                GeometryReader { high in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 10) {
                            TrackPicture().aspectRatio(1, contentMode: .fit).frame(maxHeight: max(Self.least, high.size.height - saidNeeds - 10))
                            VStack(spacing: 10) {
                                names(.center)
                                formatLines(.center)
                                NoticeList(acts: false, questions: .constant(Questions()), voice: $voice)
                                SaidLines()
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .tellsItsHeight()
                            .onPreferenceChange(High.self) { saidNeeds = $0 }
                        }
                        .frame(maxWidth: .infinity, minHeight: high.size.height)
                    }
                }
                foot
            }
            .frame(width: min(max(room.width * 0.3, 280), 380))
            words
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
    }

    /// What plays in a row at the top, the words under it, and the position and the transport at the foot.
    private var upright: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                wayBack
                TrackPicture().frame(width: 88, height: 88)
                VStack(alignment: .leading, spacing: 4) {
                    LinkWords().font(.footnote).lineLimit(3)
                    names(.leading)
                    formatLines(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .clearOfTheCorner()
            VStack(spacing: 8) {
                NoticeList(acts: false, questions: .constant(Questions()), voice: $voice)
                SaidLines()
            }
            words
            foot.frame(maxWidth: 720)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    /// The way back to Now Playing. Escape on a keyboard takes it too.
    private var wayBack: some View {
        Button(action: back) {
            Image(systemName: "chevron.backward").font(.title3.weight(.semibold)).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel("Back to Now Playing")
    }

    private func names(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 2) {
            if let track {
                Text(Says.named(track)).font(.title3.bold()).foregroundColor(Look.text).lineLimit(2).minimumScaleFactor(0.75)
                if !Says.under(track).isEmpty { Text(Says.under(track)).font(.subheadline).foregroundColor(Look.dim).lineLimit(2) }
            }
        }
        .multilineTextAlignment(side == .center ? .center : .leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHidden(track == nil)
    }

    /// The format, what is called out of the track, and behind a tap the rest of what RateCue says.
    private func formatLines(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 4) {
            FormatPill(opened: $format, voice: $voice)
            FormatRest(opened: $format, side: side)
            if !format, let state = controller.state, state.track != nil {
                CallOut(state: state).contentShape(Rectangle()).onTapGesture { withAnimation(.easeOut(duration: 0.2)) { format = true } }
            }
        }
    }

    /// The position and the transport. They keep their place while there is no connection.
    private var foot: some View {
        VStack(spacing: 6) {
            PositionBar().opacity(track == nil ? 0 : 1)
            Transport(high: 60)
        }
    }

    // MARK: The words

    /// The words, or why there are none, and under them whom they are from.
    private var words: some View {
        VStack(spacing: 4) {
            Group {
                if let sheet {
                    // The rows are drawn anew when another one is sung.
                    TimelineView(WordsSchedule(sheet, at: controller.isPlaying ? controller.positionForWords : nil)) { _ in
                        LyricRows(
                            sheet: sheet, sung: controller.positionForWords.flatMap { sheet.row(at: $0) },
                            goes: !going.place.isMoved && !going.place.isHeld && read == nil, moved: going.place.isMoved, read: $read,
                            top: going.place.top, stands: { going.place.stands(at: $0) }, chosen: choose, felt: felt
                        )
                    }
                    .id(track?.artwork)
                } else {
                    inPlace
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // A tap on a row goes to it in the track. Whoever was about to tap one of the track that has ended means none of this one.
            .isFor(sheet?.isTimed == true ? ["words", track?.artwork] : nil)
            Text(sheet?.credit ?? " ").font(.footnote).foregroundColor(Look.dim).lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityHidden(sheet?.credit == nil)
        }
    }

    /// Why there are no words, in their place. That they are being asked for is not shown at once: as a rule they are there before it is
    /// read. Should the question not have come up, a tap on what it would have said brings it.
    @ViewBuilder private var inPlace: some View {
        let failed = if case .said(_, failed: true) = controller.lyrics { true } else { false }
        if let instead {
            Text(instead)
                .font(.title3)
                .foregroundColor(failed || !controller.link.isConnected ? Look.warning : Look.dim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 440)
                .padding(.horizontal, 24)
                .contentShape(Rectangle())
                .onTapGesture { if controller.lyrics == .leave { isAsked = true } }
                .modifier(ComesLate(late: controller.lyrics == .asking))
                .id(instead)
        } else {
            Color.clear
        }
    }

    private func choose(_ at: Double) {
        // The words go to that row, and have another under the finger.
        controller.tapDid()
        controller.seek(to: at)
        going.place.back()
    }

    private func felt(_ what: Feels.Felt) {
        let isTimed = sheet?.isTimed == true
        switch what {
        case let .held(on): going.place.held(on, isTimed: isTimed)
        case .moved: going.place.moved(isTimed: isTimed)
        }
    }

    /// Whether the words go by with the music, or are where the listener has moved them, for the page to show.
    private final class Going: ObservableObject {
        private(set) lazy var place: LyricsPlace = .init(clock: MainClock()) { [weak self] in self?.objectWillChange.send() }
    }
}

/// The rows, one under the other, large enough to be read along with the music. With times, the one that is sung is bright and stands a
/// little above the middle, and a tap on a row goes to it in the track. Words without times are a page to be read, and nothing on them
/// is tapped.
private struct LyricRows: View {
    let sheet: LyricsSheet
    /// The place of the row that is sung now.
    let sung: Int?
    /// True while the words follow the music.
    let goes: Bool
    /// The listener looks for something in them, and all of them are brighter.
    let moved: Bool
    let read: AccessibilityFocusState<Int?>.Binding
    /// Words without times: the row the listener put at the top, for a page that comes anew, as on an iPad that was turned.
    let top: Int?
    /// They were moved to where this row is at the top.
    let stands: (Int?) -> Void
    /// The listener chose a row. It is told where in the track that is begun, in seconds.
    let chosen: (Double) -> Void
    let felt: (Feels.Felt) -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    /// Where the rows of words without times end. Nothing is drawn by it, so a change of it draws nothing anew.
    @State private var page = Page()

    private final class Page { var ends: [Int: Double] = [:] }

    private struct Ends: PreferenceKey {
        static let defaultValue: [Int: Double] = [:]
        static func reduce(value: inout [Int: Double], nextValue: () -> [Int: Double]) { value.merge(nextValue()) { $1 } }
    }

    /// How far down the row that is sung stands, as a part of the height.
    private static let height = 0.38
    /// How much of the height the words fade away in at the top. What is above the end of that is not read.
    private static let edge = 0.07

    /// The row that is to be in its place. Nil while the words stay where they are. Before the first row is sung, it is the one that is
    /// waited for.
    private var wanted: Int? { goes && sheet.isTimed ? sung ?? 0 : nil }

    var body: some View {
        GeometryReader { room in
            ScrollViewReader { rows in
                ScrollView(.vertical, showsIndicators: !sheet.isTimed) {
                    VStack(alignment: .leading, spacing: sheet.isTimed ? 2 : 0) {
                        ForEach(sheet.rows) { line($0).id($0.id) }
                        // It comes up under the last line, and nothing on it is tapped.
                        if let whose = sheet.whose {
                            Text(whose).font(.footnote).foregroundColor(Look.dim).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true).padding(.top, 24)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, room.size.height * (sheet.isTimed ? Self.height : 0.04))
                    .padding(.bottom, room.size.height * (sheet.isTimed ? 1 - Self.height : 0.08))
                    .coordinateSpace(name: Self.all)
                    .onPreferenceChange(Ends.self) { page.ends = $0 }
                    .background(Feels { what in
                        if case let .moved(to) = what, !sheet.isTimed { stands(LyricsPlace.row(at: to + room.size.height * Self.edge, in: page.ends)) }
                        felt(what)
                    })
                }
                // They begin where the music is, and without times where the listener had put them, on a device that was turned too.
                .onAppear {
                    if sheet.isTimed { rows.scrollTo(sung ?? 0, anchor: Self.place) } else if let top { rows.scrollTo(top, anchor: UnitPoint(x: 0, y: Self.edge)) }
                }
                .onChange(of: wanted) { row in
                    guard let row else { return }
                    withAnimation(still ? nil : .easeInOut(duration: 0.45)) { rows.scrollTo(row, anchor: Self.place) }
                }
            }
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: Self.edge), .init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }

    private static var place: UnitPoint { UnitPoint(x: 0, y: height) }
    /// The name of all the rows together, from the top of the first to the foot of the last.
    private static let all = "all the rows"

    @ViewBuilder private func line(_ row: LyricsSheet.Row) -> some View {
        if sheet.isTimed, let at = row.at {
            let bright = sheet.isSung(row, with: sung)
            Button { chosen(at) } label: {
                Group {
                    // A stretch with no singing has a note, so that it is seen that something comes.
                    if row.text.isEmpty { Image(systemName: "music.note") } else { Text(row.text) }
                }
                .font(.title.bold())
                .foregroundColor(Look.text)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .lineStyle()
            // In the light look a row that is not sung was hard to read at a third: seen in a simulator on Dec 28, 2026.
            .opacity(bright ? 1 : moved ? 0.7 : 0.45)
            .animation(.easeOut(duration: brightensIn), value: bright)
            .animation(.easeOut(duration: 0.3), value: moved)
            .accessibilityFocused(read, equals: row.id)
            .accessibilityLabel(row.text.isEmpty ? "No singing" : row.text)
            .accessibilityHint("Plays from here.")
        } else {
            // Between two verses there is room, and nothing in it.
            Text(row.text.isEmpty ? " " : row.text)
                .font(.title3.weight(.semibold))
                .foregroundColor(Look.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 3)
                .background(GeometryReader { Color.clear.preference(key: Ends.self, value: [row.id: $0.frame(in: .named(Self.all)).maxY]) })
                .accessibilityFocused(read, equals: row.id)
                .accessibilityHidden(row.text.isEmpty)
        }
    }
}

/// Tells what a finger does with the page it lies under: that it has come down or has gone, and that it has moved the page, also while
/// the page still goes on from a swipe. What the page does by itself is not told.
///
/// SwiftUI says none of this before iOS 17, so it looks for the system's own view that moves the page, which is over this one.
private struct Feels: UIViewRepresentable {
    /// `moved` has how much of the page is above its window now, in points.
    enum Felt { case held(Bool), moved(Double) }
    let felt: (Felt) -> Void

    func makeUIView(context _: Context) -> Feeler { Feeler() }
    func updateUIView(_ feeler: Feeler, context _: Context) { feeler.felt = felt }
    static func dismantleUIView(_ feeler: Feeler, coordinator _: ()) { feeler.letGo() }

    final class Feeler: UIView {
        var felt: (Felt) -> Void = { _ in }
        private weak var page: UIScrollView?
        private var finger: Finger?
        private var watching: NSKeyValueObservation?

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return letGo() }
            // It is put under the page a moment before the page has its place.
            DispatchQueue.main.async { [weak self] in self?.find() }
        }

        private func find() {
            guard page == nil, window != nil else { return }
            var next = superview
            while let one = next, !(one is UIScrollView) { next = one.superview }
            guard let found = next as? UIScrollView else { return }
            page = found
            let finger = Finger { [weak self] in self?.felt(.held($0)) }
            found.addGestureRecognizer(finger)
            self.finger = finger
            // Where the page moves by itself none of the three is so.
            watching = found.observe(\.contentOffset) { [weak self] page, _ in
                if page.isTracking || page.isDragging || page.isDecelerating { self?.felt(.moved(page.contentOffset.y + page.adjustedContentInset.top)) }
            }
        }

        func letGo() {
            watching?.invalidate()
            watching = nil
            if let finger {
                page?.removeGestureRecognizer(finger)
                finger.gone()
            }
            finger = nil
            page = nil
        }
    }

    /// Sees a finger come down on a view and go, and takes nothing from anybody: it never has a gesture of its own, holds no other one up
    /// and is held up by none.
    private final class Finger: UIGestureRecognizer {
        private let isDown: (Bool) -> Void
        private var down = 0

        init(_ isDown: @escaping (Bool) -> Void) {
            self.isDown = isDown
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
        }

        override func touchesBegan(_ touches: Set<UITouch>, with _: UIEvent) {
            if down == 0 { isDown(true) }
            down += touches.count
        }

        override func touchesEnded(_ touches: Set<UITouch>, with _: UIEvent) { lifted(touches.count) }
        override func touchesCancelled(_ touches: Set<UITouch>, with _: UIEvent) { lifted(touches.count) }

        private func lifted(_ count: Int) {
            guard down > 0 else { return }
            down = max(0, down - count)
            guard down == 0 else { return }
            isDown(false)
            state = .failed
        }

        /// The system has ended what it was watching, whatever became of the fingers.
        override func reset() {
            super.reset()
            gone()
        }

        func gone() {
            guard down > 0 else { return }
            down = 0
            isDown(false)
        }

        override func canPrevent(_: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by _: UIGestureRecognizer) -> Bool { false }
    }
}
#endif
