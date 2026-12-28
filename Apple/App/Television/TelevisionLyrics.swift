// SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import RemoteModel
import SwiftUI

/// The words of the track that plays, to read along with across the room. What plays is at the left, smaller, and the words go by beside it.
///
/// Up and down go through the lines, and a click has Music go on from the one that was gone to. Left alone, the page goes on with the music.
/// A click that has no line to go to leads back to Now Playing, as the Menu button does.
struct TelevisionLyrics: View {
    let back: () -> Void
    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var options: Options
    @StateObject private var going = Going()
    /// True while the listener is asked whether the Mac may tell LRCLIB what plays.
    @State private var isAsked = false
    @State private var id = UUID()
    @AccessibilityFocusState private var voice: OnDevice?

    private var sheet: LyricsSheet? { controller.lyrics.sheet }
    /// The services on the web that the listener has said yes to on this Apple TV.
    private var asks: [String] { options.lyricsFromLRCLIB ? [LyricsWatch.lrclib] : [] }
    private var track: RemoteState.Track? { controller.state?.track }
    /// The row that is sung now.
    private var sung: Int? { controller.positionForWords.flatMap { sheet?.row(at: $0) } }

    var body: some View {
        HStack(alignment: .center, spacing: 90) {
            beside.frame(width: 520)
            Group {
                if let sheet {
                    // It is looked at ten times a second, and the rows are drawn anew when it is another one.
                    TimelineView(.animation(minimumInterval: 0.1, paused: !controller.isPlaying)) { _ in
                        LyricLines(sheet: sheet, sung: sung, chosen: going.chosen)
                    }
                    .id(track?.artwork)
                } else {
                    inPlace
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottomTrailing) { credit }
        }
        .modifier(Drifts(far: CGSize(width: 24, height: 16)))
        .overlay(alignment: .bottom) { Becoming() }
        .background(RemotePad(moved: moved, clicked: clicked, said: { spoken }))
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

    /// What plays. The picture gives way where there is more to say under it.
    private var beside: some View {
        VStack(alignment: .leading, spacing: 26) {
            TrackPicture().frame(minHeight: 200, maxHeight: 520)
            VStack(alignment: .leading, spacing: 26) {
                if let track {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Says.named(track)).font(.system(size: 42, weight: .bold)).foregroundColor(Look.text).lineLimit(2).minimumScaleFactor(0.7)
                        Text(Says.under(track)).font(.system(size: 28)).foregroundColor(Look.dim).lineLimit(2)
                    }
                }
                FormatPill(opened: .constant(true), voice: $voice, size: 28)
                PositionLine.television.opacity(track == nil ? 0 : 1)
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
        } else {
            // Something has to be there. With nothing in it this half has no width, what plays moves to the middle, and the page
            // under this one shows at both sides: seen in a simulator on Dec 28, 2026, behind the question.
            Color.clear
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
        guard let at = sheet?.row(going.chosen)?.at else { return back() }
        controller.seek(to: at)
        going.place.back()
    }

    /// The line that is sung, with any that is begun with it, or the one that was gone to. For VoiceOver.
    private var spoken: String {
        guard let sheet else { return controller.lyrics.inPlace ?? "" }
        if let chosen = going.chosen { return sheet.row(chosen)?.text ?? "" }
        return sheet.rows.filter { sheet.isSung($0, with: sung) }.map(\.text).joined(separator: "\n")
    }

    /// Where the listener went, for the page to show.
    private final class Going: ObservableObject {
        private(set) lazy var place: LyricsPlace = .init(clock: MainClock()) { [weak self] in self?.objectWillChange.send() }
        var chosen: Int? { place.chosen }
    }
}

/// The rows, one under the other. The one that is sung is bright and stands a little above the middle, where the eyes are.
private struct LyricLines: View {
    let sheet: LyricsSheet
    let sung: Int?
    /// The one the listener went to. A click goes there, and it looks like everything here that a click is for.
    let chosen: Int?
    @Environment(\.accessibilityReduceMotion) private var still

    /// How far down the row stands, as a part of the height.
    private static let height = 0.38

    var body: some View {
        GeometryReader { room in
            ScrollViewReader { rows in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: sheet.isTimed ? 14 : 4) {
                        ForEach(sheet.rows) { line($0).id($0.id) }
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
        .opacity(isChosen || bright ? 1 : chosen == nil ? 0.32 : 0.6)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: Measure.corner, style: .continuous).fill(isChosen ? Look.text : .clear))
        .animation(.easeOut(duration: 0.3), value: bright)
    }
}

/// Words that are not seen for the first moments. What they say has passed by then as a rule.
private struct ComesLate: ViewModifier {
    let late: Bool
    @State private var isThere = false

    func body(content: Content) -> some View {
        content.opacity(late && !isThere ? 0 : 1).onAppear { withAnimation(.easeIn(duration: 0.4).delay(2)) { isThere = true } }
    }
}

/// Takes the remote for a page that has nothing to choose with the focus: up and down, also of a finger that is drawn over it, and the
/// click. All else goes on to whom it is for, so that the Menu button leads back.
///
/// The lines are no buttons. The focus would go from one to the next with the music, and the system is free to sound at each of its steps.
private struct RemotePad: UIViewRepresentable {
    let moved: (_ rows: Int) -> Void
    let clicked: () -> Void
    /// What VoiceOver has to say of it, at the moment it asks.
    let said: () -> String

    func makeUIView(context _: Context) -> Pad { Pad() }
    func updateUIView(_ pad: Pad, context _: Context) { (pad.moved, pad.clicked, pad.said) = (moved, clicked, said) }

    static func dismantleUIView(_ pad: Pad, coordinator _: ()) { pad.letGo() }

    final class Pad: UIView {
        var moved: (Int) -> Void = { _ in }
        var clicked: () -> Void = {}
        var said: () -> String = { "" }
        private var again: Timer?
        /// The click has come down here. It counts once it is let go, as a button's does: what is under the page would have the rest of it.
        private var isClicked = false
        /// How far the finger is into the next row, in points.
        private var drawn = 0.0

        /// How far a finger is drawn for one row.
        private static let row = 170.0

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
            if pan.state == .began { drawn = 0 }
            guard pan.state == .changed else { return }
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
