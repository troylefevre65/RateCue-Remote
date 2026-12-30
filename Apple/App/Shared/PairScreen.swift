// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// Pairing with the helper: by its QR code where there is a camera, or by the digits typed that the Mac shows. By six digits, which
/// is all that an older helper shows, a check number is compared after that.
struct PairScreen: View {
    @StateObject private var flow: PairingFlow
    @EnvironmentObject private var controller: Controller
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var open
    @Environment(\.scenePhase) private var phase
    @State private var code = ""
    @State private var byHand = false
    @State private var host = ""
    @State private var port = "47826"
    /// The line of the form that is typed in.
    @FocusState private var typing: Line?
    /// Why the camera shows nothing for now.
    @State private var cameraAway: String?
    private let link: String?

    fileprivate enum Line { case name, address, port, code }

    /// What is on show, and why it is again.
    private struct Step: Equatable { let stage: PairingFlow.Stage, said: String? }

    init(controller: Controller, opened link: String? = nil) {
        self.link = link
        #if os(iOS)
        let scans = true
        #else
        let scans = false
        #endif
        _flow = StateObject(wrappedValue: PairingFlow(controller, name: UIDevice.current.name, scans: scans))
    }

    var body: some View {
        NavigationView {
            Group {
                switch flow.stage {
                case .choosing: choosing
                case .scanning: scanning
                case .working: message { ProgressView(Self.working) }
                case let .asking(link): asking(link)
                case let .comparing(number): comparing(number)
                case .done: message { Label(Self.done, systemImage: "checkmark.circle.fill").font(.title2).foregroundColor(Look.confirmed) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Look.background.ignoresSafeArea())
            .navigationTitle("Pair with the helper")
            .smallTitle()
            // The word has its color itself: an Apple TV wrote it in white on a light ground, whatever color the button was given.
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Text("Cancel").foregroundColor(Look.accent) } } }
        }
        .navigationViewStyle(.stack)
        .onChange(of: Step(stage: flow.stage, said: flow.said)) { [was = flow.stage] in $0.stage == was ? Aloud.say($0.said) : tell($0) }
        .onAppear { if let link { flow.opened(link) } }
        .onDisappear { flow.cancel() }
        .onChange(of: flow.stage) {
            if $0 == .done { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { dismiss() } }
            // Digits that were taken are used up. Of those that were not one may be mistyped, which is corrected alone.
            if case .comparing = $0 { code = "" }
        }
        // A pairing left half made is not finished behind the listener's back.
        .onChange(of: phase) { if $0 == .background { flow.hidden() } }
    }

    /// Has VoiceOver say what has come. What was tapped went with what was there before.
    private func tell(_ step: Step) {
        switch step.stage {
        case .choosing: Aloud.begin(step.said)
        case .scanning: Aloud.begin(Self.point)
        case .working: Aloud.begin(Self.working)
        case .asking: Aloud.begin(Self.ask)
        case let .comparing(number): Aloud.begin(Spoken.parts(Self.compare, PairingFlow.compare, Spoken.digits(number)))
        case .done: Aloud.begin(Self.done)
        }
    }

    private static let point = "Point the camera at the QR code on the Mac.", working = "Pairing…", ask = "Pair with this helper?"
    private static let compare = "Compare the check number", done = "Paired"

    private var choosing: some View {
        ScrollViewReader { reader in
            form { reader.scrollTo(Self.top, anchor: .top) }
                // The line that is typed in would go in behind the keyboard as that grows. In the next turn it has.
                .onChange(of: found) { _ in DispatchQueue.main.async { if let typing { withAnimation { reader.scrollTo(typing) } } } }
        }
    }

    /// What stands over the lines to type in, and changes by itself: the helpers that were found, or the words in their place.
    private var found: [String] { flow.helpers.isEmpty ? [flow.noHelpers] : flow.helpers.map(\.name) }

    private static let top = "What went wrong, and what to do"

    /// `toTheTop` brings what is said at the form's top back in sight, for one that is longer than the screen.
    private func form(_ toTheTop: @escaping () -> Void) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    if let said = flow.said { Reason(words: said, failed: true) }
                    Reason(words: PairingFlow.step)
                }
                .id(Self.top)
            }
            .listRowBackground(Color.clear)
            Section("This remote is called") { Field(line: .name, typing: $typing, spoken: "This remote's name", hint: "Name", text: $flow.name) }
            #if os(iOS)
            Section { Button { flow.scan() } label: { Label("Scan the QR code", systemImage: "qrcode.viewfinder") }.buttonStyle(RemoteButton(main: true)) }
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            #endif
            Section {
                ForEach(flow.helpers, id: \.name) { helper in
                    Button { flow.chosen = helper.name } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(helper.name).foregroundColor(Look.text)
                                Text(helper.host).font(.footnote).foregroundColor(Look.dim)
                            }
                            Spacer()
                            if helper.name == flow.picked?.name { Image(systemName: "checkmark").foregroundColor(Look.accent) }
                        }
                    }
                }
                if flow.helpers.isEmpty {
                    Reason(words: flow.noHelpers, failed: controller.networkRefused)
                    if controller.networkRefused, let settings = URL(string: UIApplication.openSettingsURLString) { Button("Open Settings") { open(settings) } }
                }
                Toggle("Give the address by hand", isOn: $byHand)
                if byHand {
                    // The port stands there already, and the code is what is still to be typed. The keyboard lies over both until then.
                    Field(line: .address, typing: $typing, next: port.isEmpty ? .port : .code, name: "Address", spoken: "Address", hint: "such as 192.168.1.20", text: $host, keyboard: .numbersAndPunctuation)
                    // Not the keyboard of digits alone, which has no key that goes on.
                    Field(line: .port, typing: $typing, next: .code, name: "Port", spoken: "Port", hint: "such as 47826", text: $port, keyboard: .numbersAndPunctuation)
                }
                Field(line: .code, typing: $typing, spoken: "The digits on the Mac", hint: "The digits on the Mac", text: $code, keyboard: .numberPad)
                    // All of them are to be seen at once, on a small phone with the largest letters too.
                    .font(.title3.monospacedDigit()).minimumScaleFactor(0.4)
                    .accessibilityValue(Spoken.digits(code))
                    .onChange(of: code, perform: typed)
            } header: {
                #if os(iOS)
                Text("Or type the digits")
                #else
                Text("The helper, and its digits")
                #endif
            }
            Section {
                Button("Pair") {
                    if byHand, !host.isEmpty { flow.pair(code: code, host: host, port: port) } else { flow.pair(code: code) }
                    if flow.stage == .choosing, flow.said != nil { withAnimation { toTheTop() } }
                }
                .buttonStyle(RemoteButton(main: true))
            }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        }
        // The keyboard of digits has no key to put it away with. It goes with the last digit, and when the form is moved. A bar with
        // "Done" over it did more harm than good: with one there iOS 27.3 counts the room wrong, and the field typed in lay behind the keys.
        .remoteForm()
    }

    /// Twelve digits and no more, in groups of three as the Mac shows them, and the keyboard goes with the last.
    private func typed(_ text: String) {
        let spaced = TypedCode.spaced(text)
        if spaced != text { code = spaced }
        #if os(iOS)
        if spaced == text, TypedCode(typed: text)?.namesTheHelper == true { Keyboard.hide() }
        #endif
    }

    @ViewBuilder private var scanning: some View {
        #if os(iOS)
        let said = cameraAway ?? flow.said
        VStack(spacing: 16) {
            ScannerView(read: { flow.scanned($0) }, failed: { flow.cannotScan() }, away: { cameraAway = $0 })
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(said ?? Self.point).foregroundColor(said == nil ? Look.dim : Look.warning).multilineTextAlignment(.center)
            Button("Stop scanning") { flow.stopScanning() }.buttonStyle(RemoteButton())
        }
        .padding(16)
        .saysAloud(cameraAway)
        .onDisappear { cameraAway = nil }
        #endif
    }

    private func asking(_ link: PairingLink) -> some View {
        message {
            Text(Self.ask).font(.title2.bold()).foregroundColor(Look.text).accessibilityAddTraits(.isHeader)
            Text("A pairing link was opened. It names the helper at \(link.host), port \(String(link.port)). \(PairingFlow.confirmLink)").foregroundColor(Look.dim).multilineTextAlignment(.center)
            if let replaced = flow.replaced(by: link) { Text(replaced).foregroundColor(Look.dim).multilineTextAlignment(.center) }
            Button("Pair") { flow.pairWithLink() }.buttonStyle(RemoteButton(main: true))
            Button("Cancel") { flow.cancel() }.buttonStyle(RemoteButton())
        }
    }

    private func comparing(_ number: String) -> some View {
        message {
            Text(Self.compare).font(.title2.bold()).foregroundColor(Look.text).accessibilityAddTraits(.isHeader)
            Text(PairingFlow.compare).foregroundColor(Look.dim).multilineTextAlignment(.center)
            Text(number).font(.system(size: Measure.mark.map { $0 * 2 } ?? 52, weight: .semibold, design: .rounded).monospacedDigit()).foregroundColor(Look.accent)
                .accessibilityLabel(Spoken.digits(number))
            Button("It is the same") { flow.compared(same: true) }.buttonStyle(RemoteButton(main: true))
            Button("It is different") { flow.compared(same: false) }.buttonStyle(RemoteButton())
        }
    }

    /// What is asked or said in the middle of the screen. Where it is higher than the screen, on a phone on its side or with large
    /// letters, it can be moved, and none of it is cut.
    private func message(@ViewBuilder _ content: () -> some View) -> some View {
        #if os(tvOS)
        VStack(spacing: 32, content: content).padding(24).frame(maxWidth: 900)
        #else
        let content = VStack(spacing: 18, content: content).padding(24).frame(maxWidth: 480)
        return GeometryReader { room in ScrollView { content.frame(maxWidth: .infinity, minHeight: room.size.height) } }
        #endif
    }
}

/// A line of the form that is typed in, with its name before it where it is filled in already. A tap anywhere on the line
/// begins it, and not only one on its letters.
private struct Field: View {
    let line: PairScreen.Line
    let typing: FocusState<PairScreen.Line?>.Binding
    /// The line that the keyboard's return key goes on to, which the system then brings in sight. With none it puts the keyboard away, and
    /// so it does where that line is too far out of sight to be made, as with the largest letters on a phone on its side.
    var next: PairScreen.Line?
    var name: String?
    let spoken: String
    let hint: String
    @Binding var text: String
    /// None for words.
    var keyboard: UIKeyboardType?
    @Environment(\.dynamicTypeSize) private var letters
    @Environment(\.font) private var font

    /// The TV types on a page of its own, which has this for its heading and shows no name beside it.
    private var prompt: String {
        #if os(tvOS)
        return name.map { "\($0), \(hint)" } ?? hint
        #else
        return hint
        #endif
    }

    var body: some View {
        // With very large letters the name is over what is typed, which then has the width of the line.
        Group { if letters.isAccessibilitySize { VStack(alignment: .leading, spacing: 4) { parts } } else { HStack(spacing: 12) { parts } } }
            #if os(iOS)
            .wideOfTheFinger()
            .onTapGesture { typing.wrappedValue = line }
            #endif
            .id(line)
    }

    @ViewBuilder private var parts: some View {
        if let name { Text(name).foregroundColor(Look.dim).accessibilityHidden(true) }
        // The system's own gray for a hint is hard to read on a dark ground, and the hint is all that names the field of the code.
        TextField(text: $text, prompt: Text(prompt).foregroundColor(Look.dim)) { Text(prompt) }
            .keyboardType(keyboard ?? .default)
            .autocorrectionDisabled(keyboard != nil)
            .textInputAutocapitalization(keyboard == nil ? nil : .never)
            // Said even where it is the common one: a field with none is left in tiny letters by tvOS 27.3 after its keyboard's "next".
            .font(font ?? .body)
            .focused(typing, equals: line)
            #if os(iOS)
            .submitLabel(next == nil ? .done : .next)
            .onSubmit { if let next { typing.wrappedValue = next } }
            #endif
            .accessibilityLabel(spoken)
    }
}
