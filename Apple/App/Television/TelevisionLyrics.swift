// SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import RemoteModel
import SwiftUI

/// The words of the track that plays, to read along with across the room. What plays is at the left, smaller, and the words go by beside it.
///
/// Up and down go through the lines, and a click has Music go on from the one that was gone to. Left alone, the page goes on with the music.
///
/// The transport is under what plays, as on both kinds of tablet: the owner asked for it on Dec 28, 2026. Left leads to it, and so does a
/// click that has no line to go to. Up and down lead from there to the lines again, and the Menu button leads back to Now Playing.
struct TelevisionLyrics: View {
    let back: () -> Void
    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var options: Options
    @StateObject private var going = Going()
    /// True while the listener is asked whether the Mac may tell LRCLIB what plays.
    @State private var isAsked = false
    /// The words have had the focus. The transport can have it from then on alone, since the page would begin there otherwise.
    @State private var isOpen = false
    @State private var pad = PadHold()
    @State private var id = UUID()
    /// Where in the transport the focus is. Nil while the words have it.
    @FocusState private var focus: OnTelevision?
    @AccessibilityFocusState private var voice: OnDevice?

    private var sheet: LyricsSheet? { controller.lyrics.sheet }
    /// The services on the web that the listener has said yes to on this Apple TV.
    private var asks: [String] { options.lyricsFromLRCLIB ? [LyricsWatch.lrclib] : [] }
    private var track: RemoteState.Track? { controller.state?.track }
    /// Where the words are, which is a little further on than the music: a television shows a picture some time after it is given it, and
    /// the music does not go through the television here. Sets take from 0.02 s for games to about 0.1 s for films, by what others have
    /// measured of them, and an app is not told which. Words that come a little early are read all the same.
    private var place: Double? { controller.positionForWords.map { $0 + 0.1 } }
    /// The row that is sung now.
    private var sung: Int? { place.flatMap { sheet?.row(at: $0) } }

    var body: some View {
        HStack(alignment: .center, spacing: 90) {
            // The focus comes from the right, and would go to the mark that is the last of the row.
            beside.frame(width: 520).overlay(alignment: .trailing) { WayToPlay(focus: $focus).frame(width: 2).disabled(!isOpen) }
            // It is there whether there are words or not. Of a group each half would have a pad of its own, and the focus would be given anew
            // with every track.
            ZStack {
                if let sheet {
                    // The rows are drawn anew when it is another one.
                    TimelineView(WordsSchedule(sheet, at: controller.isPlaying ? place : nil)) { _ in
                        LyricLines(sheet: sheet, sung: sung, chosen: going.chosen, isLit: going.isLit)
                    }
                    .id(track?.artwork)
                } else {
                    inPlace
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottomTrailing) { credit }
            // It lies over them: what is wholly behind something else is given no focus.
            .overlay(RemotePad(hold: pad, moved: moved, clicked: clicked, aside: toTransport, onFocus: focused, said: { spoken }))
        }
        .modifier(Drifts(far: CGSize(width: 24, height: 16)))
        .overlay(alignment: .bottom) { Becoming() }
        .background(Ground())
        .onPlayPauseCommand { controller.transport(controller.isPlaying ? .pause : .play) }
        // The helper says where it would have to ask a service on the web, and the listener is asked then, once on this Apple TV. The
        // answer that is in focus when the question comes sends nothing, and leads back. Neither button is one that cancels: with one
        // that is, tvOS 27.3 put the focus on the other, so that a second click on the mark that opens this page would have said yes.
        // The Menu button does nothing at the question for that.
        .background {
            Color.clear.alert(LyricsWatch.leaveTitle, isPresented: $isAsked) {
                Button(LyricsWatch.leaveAnswers[0]) {}
                Button(LyricsWatch.leaveAnswers[1]) {
                    options.lyricsFromLRCLIB = true
                    controller.lyrics(ask: asks)
                }
            } message: {
                Text(LyricsWatch.ofLRCLIB)
            }
            .asksInSystemColors()
        }
        .onChange(of: controller.lyrics == .leave) { isAsked = $0 }
        .onChange(of: isAsked) { asked in if !asked, controller.lyrics == .leave { back() } }
        .onChange(of: options.lyricsFromLRCLIB) { _ in controller.lyrics(ask: asks) }
        .onAppear {
            controller.lyrics(ask: asks)
            controller.lyrics(shown: true)
            controller.nowPlaying(inSight: true, by: id)
            controller.formatOpened(true, by: id)
        }
        .onDisappear {
            controller.lyrics(shown: false)
            controller.nowPlaying(inSight: false, by: id)
            controller.formatOpened(false, by: id)
        }
        .onChange(of: track?.artwork) { _ in going.place.back() }
    }

    /// What plays, and the transport. The picture gives way where there is more to say under it, and stays at the edge where the words begin.
    private var beside: some View {
        VStack(alignment: .leading, spacing: 26) {
            TrackPicture().aspectRatio(1, contentMode: .fit).frame(minHeight: 200, maxHeight: 520)
            VStack(alignment: .leading, spacing: 26) {
                if let track {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Says.named(track)).font(.system(size: 42, weight: .bold)).foregroundColor(Look.text).lineLimit(2).minimumScaleFactor(0.7)
                        Text(Says.under(track)).font(.system(size: 28)).foregroundColor(Look.dim).lineLimit(2)
                    }
                }
                FormatPill(opened: .constant(true), voice: $voice, size: 28)
                PositionLine.television.opacity(track == nil ? 0 : 1)
                TelevisionTransport(apart: 15, focus: $focus).disabled(!isOpen)
                    .background(WayToWords(hold: pad, isOpen: sheet != nil).padding(.vertical, -16))
                NoticeList(alone: true, side: .leading, font: .system(size: 24), questions: .constant(Questions()), voice: $voice)
            }
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
        }
    }

    /// Why there are no words, in their place. That they are being asked for is not said at once: as a rule they are there before it is read.
    @ViewBuilder private var inPlace: some View {
        let failed = if case .said(_, failed: true) = controller.lyrics { true } else { false }
        let amiss = failed || !controller.link.isConnected
        // While the listener is asked, the question has the words, and they do not stand behind it a second time.
        if !(isAsked && controller.lyrics == .leave), let words = controller.lyrics.inPlace ?? controller.noTrack ?? (controller.link.isConnected ? nil : controller.linkSaid) {
            Text(words)
                .font(.system(size: 40, weight: .semibold))
                .foregroundColor(amiss ? Look.warning : Look.dim)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(ComesLate(late: controller.lyrics == .asking))
                .id(words)
        }
    }

    @ViewBuilder private var credit: some View {
        if let credit = sheet?.credit { Text(credit).font(.system(size: 22)).foregroundColor(Look.dim).lineLimit(1) }
    }

    private func moved(by rows: Int) {
        guard let sheet else { return }
        // Of words without times several are gone past at once, since they are read and not chosen.
        going.place.moved(by: sheet.isTimed ? rows : rows * 3, from: sung, in: sheet)
        Aloud.say(spoken, atOnce: true)
    }

    private func clicked() {
        // Should the question not have come up, a click brings it.
        guard controller.lyrics != .leave else { return isAsked = true }
        guard let at = sheet?.row(going.chosen)?.at else { return toTransport() }
        // The line is let go of with that, and the next click is for the transport.
        controller.tapDid()
        controller.seek(to: at)
        going.place.back()
    }

    private func toTransport() { if controller.canAct { focus = .play } }

    /// The focus has come to the words, or gone from them. When it comes from the transport the lines are brighter for a while, as on an iPad
    /// after a finger has moved them, so that it is seen where the remote is now. No line is gone to by that: whoever meant to pause, and
    /// whose thumb slipped up or down, comes back to the transport with the next click, and the music does not jump.
    ///
    /// A line that was gone to is let go with the focus, since a click is for something else then. Words without times stay where they were
    /// put, for whoever stops the music to read on.
    private func focused(_ on: Bool) {
        if on, isOpen, sheet?.isTimed == true { going.place.moved(isTimed: true) }
        if on { isOpen = true } else if sheet?.isTimed == true { going.place.back() }
    }

    /// The line that is sung, with any that is begun with it, or the one that was gone to. For VoiceOver.
    private var spoken: String {
        guard let sheet else { return controller.lyrics.inPlace ?? "" }
        // Whose the words are stands under the last of them, and is heard with it.
        if let chosen = going.chosen { return [sheet.row(chosen)?.text, chosen == sheet.rows.last?.id ? sheet.whose : nil].compactMap { $0 }.joined(separator: "\n") }
        return sheet.rows.filter { sheet.isSung($0, with: sung) }.map(\.text).joined(separator: "\n")
    }

    /// Where the listener went, for the page to show.
    private final class Going: ObservableObject {
        private(set) lazy var place: LyricsPlace = .init(clock: MainClock()) { [weak self] in self?.objectWillChange.send() }
        var chosen: Int? { place.chosen }
        /// True while the listener is at the words, rather than the music alone.
        var isLit: Bool { place.chosen != nil || place.isMoved }
    }
}

/// The rows, one under the other. The one that is sung is bright and stands a little above the middle, where the eyes are.
private struct LyricLines: View {
    let sheet: LyricsSheet
    let sung: Int?
    /// The one the listener went to. A click goes there, and it looks like everything here that a click is for.
    let chosen: Int?
    /// Every line is brighter, since the listener is at the words.
    let isLit: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    /// How far down the row stands, as a part of the height.
    private static let height = 0.38

    var body: some View {
        GeometryReader { room in
            ScrollViewReader { rows in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: sheet.isTimed ? 14 : 4) {
                        ForEach(sheet.rows) { line($0).id($0.id) }
                        // It comes up under the last line. No click is for it, and the remote does not stop at it.
                        if let whose = sheet.whose {
                            Text(whose).font(.system(size: 26)).foregroundColor(Look.dim).fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 24).padding(.top, 34)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, room.size.height * (sheet.isTimed ? Self.height : 0.12))
                    .padding(.bottom, room.size.height * (1 - Self.height))
                }
                .onAppear { go(rows, to: chosen ?? sung) }
                .onChange(of: chosen ?? sung) { row in
                    withAnimation(still ? nil : .easeInOut(duration: 0.45)) { go(rows, to: row) }
                }
            }
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .accessibilityHidden(true)
    }

    private func go(_ rows: ScrollViewProxy, to row: Int?) {
        rows.scrollTo(row ?? 0, anchor: UnitPoint(x: 0, y: sheet.isTimed ? Self.height : 0.12))
    }

    private func line(_ row: LyricsSheet.Row) -> some View {
        let isChosen = sheet.isTimed && row.id == chosen
        let bright = !sheet.isTimed || sheet.isSung(row, with: sung)
        return Group {
            if row.text.isEmpty {
                // Between two verses of words without times there is room, and nothing in it.
                if sheet.isTimed { Image(systemName: "music.note") } else { Text(" ") }
            } else {
                Text(row.text)
            }
        }
        .font(.system(size: sheet.isTimed ? 54 : 42, weight: .bold))
        .foregroundColor(isChosen ? Look.background : Look.text)
        .opacity(isChosen || bright ? 1 : isLit ? 0.6 : 0.32)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: Measure.corner, style: .continuous).fill(isChosen ? Look.text : .clear))
        .animation(.easeOut(duration: brightensIn), value: bright)
        // A press is seen at once. That the listener is back with the music, or has come to the words, may take its time.
        .animation(chosen == nil ? .easeOut(duration: 0.3) : nil, value: isLit)
    }
}

/// The view that takes the remote for the words, and what leads the focus to it. Either can come first.
private final class PadHold {
    weak var pad: UIView? { didSet { if pad !== oldValue { tell() } } }
    fileprivate var ways: [UIFocusGuide] = [] { didSet { tell() } }

    private func tell() { for way in ways { way.preferredFocusEnvironments = pad.map { [$0] } ?? [] } }
}

/// Leads the focus from the transport to the words, up as well as down: there is nothing else above it or below it, and with these two the
/// lines are gone through wherever the focus is. It stands behind the transport, and out over it above and below.
private struct WayToWords: UIViewRepresentable {
    let hold: PadHold
    /// False where there are no words to go through.
    let isOpen: Bool

    func makeUIView(context _: Context) -> UIView {
        let view = UIView()
        let ways = [UIFocusGuide(), UIFocusGuide()]
        for way in ways {
            view.addLayoutGuide(way)
            NSLayoutConstraint.activate([
                way.heightAnchor.constraint(equalToConstant: 8), way.leadingAnchor.constraint(equalTo: view.leadingAnchor), way.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])
        }
        ways[0].topAnchor.constraint(equalTo: view.topAnchor).isActive = true
        ways[1].bottomAnchor.constraint(equalTo: view.bottomAnchor).isActive = true
        hold.ways = ways
        return view
    }

    func updateUIView(_: UIView, context _: Context) { for way in hold.ways { way.isEnabled = isOpen } }
}

/// Takes the remote for the words, where there is nothing to choose with the focus: up and down, also of a finger that is drawn over it, and
/// the click. All else goes on to whom it is for: left has the system move the focus, and the Menu button leads back.
///
/// The lines are no buttons. The focus would go from one to the next with the music, and the system is free to sound at each of its steps.
private struct RemotePad: UIViewRepresentable {
    let hold: PadHold
    let moved: (_ rows: Int) -> Void
    let clicked: () -> Void
    /// A finger was drawn to the left.
    let aside: () -> Void
    /// The focus has come to the words, or gone from them.
    let onFocus: (Bool) -> Void
    /// What VoiceOver has to say of it, at the moment it asks.
    let said: () -> String

    func makeUIView(context _: Context) -> Pad { Pad() }
    func updateUIView(_ pad: Pad, context _: Context) {
        (pad.moved, pad.clicked, pad.aside, pad.onFocus, pad.said) = (moved, clicked, aside, onFocus, said)
        hold.pad = pad
    }

    /// What it tells has hold of the page, and the page of it.
    static func dismantleUIView(_ pad: Pad, coordinator _: ()) {
        pad.letGo()
        (pad.moved, pad.clicked, pad.aside, pad.onFocus, pad.said) = ({ _ in }, {}, {}, { _ in }, { "" })
    }

    final class Pad: UIView {
        var moved: (Int) -> Void = { _ in }
        var clicked: () -> Void = {}
        var aside: () -> Void = {}
        var onFocus: (Bool) -> Void = { _ in }
        var said: () -> String = { "" }
        private var again: Timer?
        /// The click has come down here. It counts once it is let go, as a button's does: what is under the page would have the rest of it.
        private var isClicked = false
        /// How far the finger is into the next row, in points.
        private var drawn = 0.0
        /// What the finger that is down does, by the way it began. Once it has left the words it does no more.
        private var draw = Draw.rows
        private var hadFocus = false

        private enum Draw { case rows, aside, spent }

        /// How far a finger is drawn for one row, and to the left for the transport.
        private static let row = 170.0
        private static let leaves = 300.0

        init() {
            super.init(frame: .zero)
            let pan = UIPanGestureRecognizer(target: self, action: #selector(draws))
            pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
            addGestureRecognizer(pan)
            isAccessibilityElement = true
            accessibilityLabel = "Lyrics"
            accessibilityTraits = .updatesFrequently
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { nil }

        override var canBecomeFocused: Bool { true }

        override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
            super.didUpdateFocus(in: context, with: coordinator)
            guard isFocused != hadFocus else { return }
            hadFocus = isFocused
            if !isFocused { letGo() }
            // Told in the next turn: the focus is still being given.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                onFocus(hadFocus)
            }
        }

        override var accessibilityValue: String? {
            get { said() }
            set {}
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            var others: Set<UIPress> = []
            for press in presses {
                switch press.type {
                case .upArrow: holds(-1)
                case .downArrow: holds(1)
                case .select: isClicked = true
                default: others.insert(press)
                }
            }
            if !others.isEmpty { super.pressesBegan(others, with: event) }
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let counts = isClicked && presses.contains { $0.type == .select }
            ended(presses) { super.pressesEnded($0, with: event) }
            if counts { clicked() }
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) { ended(presses) { super.pressesCancelled($0, with: event) } }

        private func ended(_ presses: Set<UIPress>, _ others: (Set<UIPress>) -> Void) {
            var rest: Set<UIPress> = []
            for press in presses {
                switch press.type {
                case .upArrow, .downArrow: letGo()
                case .select: isClicked = false
                default: rest.insert(press)
                }
            }
            if !rest.isEmpty { others(rest) }
        }

        /// One row at once, and more for as long as it is held.
        private func holds(_ way: Int) {
            letGo()
            moved(way)
            again = .scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
                self?.again = .scheduledTimer(withTimeInterval: 0.13, repeats: true) { [weak self] _ in self?.moved(way) }
            }
        }

        func letGo() {
            again?.invalidate()
            again = nil
        }

        @objc private func draws(_ pan: UIPanGestureRecognizer) {
            if pan.state == .began {
                let way = pan.velocity(in: self)
                (drawn, draw) = (0, abs(way.x) > abs(way.y) ? .aside : .rows)
            }
            guard pan.state == .changed else { return }
            // The system may not move the focus by a finger that this follows.
            if draw == .aside, pan.translation(in: self).x < -Self.leaves {
                draw = .spent
                aside()
            }
            guard draw == .rows else { return }
            // The words go with the finger, as a list does: drawn up, what comes later comes into sight.
            drawn -= pan.translation(in: self).y
            pan.setTranslation(.zero, in: self)
            let rows = Int(drawn / Self.row)
            guard rows != 0 else { return }
            drawn -= Double(rows) * Self.row
            moved(rows)
        }
    }
}
#endif
