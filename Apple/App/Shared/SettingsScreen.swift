// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// Which app and which helper these are, what Music and RateCue are doing as the helper has it, what is released, and what
/// the listener may choose.
struct SettingsScreen: View {
    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var options: Options
    @Environment(\.dismiss) private var dismiss
    @State private var pairing = false
    @State private var forgets = false
    /// What the helper last said while this is on show. With no connection it still says which lines there are and how high each is,
    /// and none of it is shown. Out of sight the app has no connection, and a list that is a short one meanwhile comes back further
    /// up than it was left.
    @State private var last: RemoteState?

    private static let unknown = "Not known while not connected"
    private static let none = "\u{2014}"
    #if os(tvOS)
    private static let ofPresentation =
        "With Presentation Mode the screen saver stays away while Music plays, and for five minutes after. Once you have not touched the remote for a while, what plays is shown alone, and any touch brings the rest back. It moves about very slowly, since a screen left on for hours can keep a faint image of what it showed."
    private static let ofTheNotice =
        "The notice comes once it has been so for five seconds, and leaves a mark at the format. With RateCue's option for at least 24 bits, for example, the two are not meant to match. RateCue's words always stand beside the format."
    #else
    private static let ofPresentation =
        "The screen stays on while Music plays, and for five minutes after. Once nobody has touched it for a while, what plays is shown alone, and any touch brings the rest back. It moves about very slowly, since a screen left on for hours can keep a faint image of what it showed."
    private static let ofTheNotice =
        "The notice comes once it has been so for five seconds, and leaves a mark at the format. You can also slide it away with a finger. With RateCue's option for at least 24 bits, for example, the two are not meant to match. A tap on the format always shows RateCue's words."
    #endif

    var body: some View {
        #if os(tvOS)
        page
        #else
        NavigationView {
            page.navigationTitle("Settings").smallTitle()
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .navigationViewStyle(.stack)
        #endif
    }

    private var page: some View {
        List {
            // Which app this is, is what is asked first when something is amiss, and what tells an update that was installed from
            // one that was not.
            part("This remote") {
                Fact("App's version", About.version)
                Fact("App's commit", About.commit)
                Fact("Protocol", String(Wire.version))
            }
            if controller.isDemo {
                part(Demo.mark) {
                    Text(Demo.about).foregroundColor(Look.text)
                    LeavesDemo()
                }
            } else {
                connection
            }
            #if os(tvOS)
            Section {
                // The system's picker opens a page of its own there, and there is no room for one here. A click changes it.
                option("Look", options.light ? "Light" : "Dark") { options.light.toggle() }
                option("Presentation Mode", options.presentation ? "On" : "Off") { options.presentation.toggle() }
            } header: {
                name("Options")
            } footer: {
                Text(Self.ofPresentation).foregroundColor(Look.dim)
            }
            // The page with the lyrics asks for this once. Here it can be taken back, and given. The demo asks nobody.
            if !controller.isDemo {
                Section {
                    option("Lyrics from LRCLIB", options.lyricsFromLRCLIB ? "On" : "Off") { options.lyricsFromLRCLIB.toggle() }
                } header: {
                    name("Lyrics")
                } footer: {
                    Text(LyricsWatch.ofTheSwitch).foregroundColor(Look.dim)
                }
            }
            #else
            part("Options") {
                Picker("Look", selection: $options.light) {
                    Text("Dark").tag(false)
                    Text("Light").tag(true)
                }
                Toggle(isOn: $options.keepScreenOn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keep the screen on")
                        Text("While this app is open. A screen left on for hours can keep a faint image of what it showed.").font(.footnote).foregroundColor(Look.dim)
                    }
                }
                Toggle(isOn: $options.presentation) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Presentation Mode")
                        Text(Self.ofPresentation).font(.footnote).foregroundColor(Look.dim)
                    }
                }
            }
            // The page with the lyrics asks for this once. Here it can be taken back, and given. An iPad has that page, and an iPhone has
            // neither it nor this. The demo asks nobody.
            if LyricsPage.isHere, !controller.isDemo {
                part("Lyrics") {
                    Toggle(isOn: $options.lyricsFromLRCLIB) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Lyrics from LRCLIB")
                            Text(LyricsWatch.ofTheSwitch).font(.footnote).foregroundColor(Look.dim)
                        }
                    }
                }
            }
            #endif
            // The demo has no helper to speak of, and neither a device nor RateCue.
            if !controller.isDemo {
                notices
                part("The helper") { helper }
                updates
            }
            part("Music") { music }
            if !controller.isDemo { part("RateCue") { rateCue } }
            if let state = lines {
                // That Music went on after a track that it did not play is nothing amiss.
                let stands = state.standstill.flatMap { $0.over ? nil : $0.text }
                let noted = [stands].compactMap { $0 } + state.notices.compactMap { Says.notice($0, state) }
                if !noted.isEmpty {
                    part("What the helper notes") {
                        ForEach(noted, id: \.self) { note in
                            let lost = controller.state == nil
                            Line { Words(note, instead: lost ? (note == noted.first ? Self.unknown : Self.none) : nil).foregroundColor(lost ? Look.text : Look.warning) }
                        }
                    }
                }
            }
        }
        .remoteForm()
        #if os(tvOS)
        // A sheet is a narrow card there.
        .fullScreenCover(isPresented: $pairing) { PairScreen(controller: controller).inTheChosenLook() }
        #else
        .sheet(isPresented: $pairing) { PairScreen(controller: controller).inTheChosenLook() }
        #endif
        .onAppear {
            last = controller.state
            controller.settings(shown: true)
        }
        .onChange(of: controller.state) { if let state = $0 { last = state } }
        .onDisappear { controller.settings(shown: false) }
    }

    #if os(tvOS)
    private func option(_ title: String, _ value: String, _ change: @escaping () -> Void) -> some View {
        Button(action: change) {
            HStack {
                Text(title)
                Spacer()
                Text(value).foregroundColor(Look.dim)
            }
        }
    }
    #endif

    private func part<Lines: View>(_ words: String, @ViewBuilder _ lines: () -> Lines) -> some View { Section { lines() } header: { name(words) } }

    /// What a part of the page is called. The system's own color for that is too faint on a TV.
    private func name(_ words: String) -> Text {
        #if os(tvOS)
        Text(words).foregroundColor(Look.dim)
        #else
        Text(words)
        #endif
    }

    private var connection: some View {
        part("The connection") {
            Text(controller.pairing == nil ? "This remote is not paired" : Says.link(controller.link, helper: controller.pairing?.helper)).foregroundColor(Look.text)
            Button(controller.pairing == nil ? "Pair with the helper" : "Pair with another helper") { pairing = true }.foregroundColor(Look.accent)
            if controller.pairing != nil {
                Button(role: .destructive) { forgets = true } label: { Text("Forget this helper").foregroundColor(Look.warning) }
                    .alert("Forget this helper?", isPresented: $forgets) {
                        WayBack()
                        Button("Forget", role: .destructive) { controller.forget() }
                    } message: {
                        Text("This remote will no longer control \(controller.pairing?.helper ?? "the helper"). The Mac lists it until it is removed there: choose RateCue Remote in RateCue's menu, then \u{201C}Remove a Remote\u{201D}.")
                    }
                    .asksInSystemColors()
            }
        }
    }

    private var notices: some View {
        Section {
            Way("When the device and the track do not match", $options.deviceDiffers)
            Way("When RateCue means them not to match", $options.deviceOnPurpose)
        } header: {
            name("Notice on Now Playing")
        } footer: {
            Text(Self.ofTheNotice).foregroundColor(Look.dim)
        }
    }

    /// What there are lines for.
    private var lines: RemoteState? { controller.pairing == nil ? nil : controller.state ?? last }

    /// A line of what the helper says. With no connection something else stands in its room.
    private func told(_ label: String, _ value: String, lost: String = none) -> Fact { Fact(label, value, instead: controller.state == nil ? lost : nil) }

    private var connected: (version: String, commit: String?)? {
        guard case let .connected(version, commit) = controller.link else { return nil }
        return (version, commit)
    }

    @ViewBuilder private var helper: some View {
        if let paired = controller.pairing {
            Fact("Paired with", paired.helper)
            Fact("Helper's version", connected?.version ?? Self.unknown)
            if connected != nil || lines != nil { Fact("Helper's commit", connected.map { $0.commit ?? "Not said by this helper" } ?? Self.none) }
            Fact("Address", controller.address ?? "\(paired.host):\(paired.port)")
            Fact("Certificate", stride(from: 0, to: 16, by: 4).map { String(paired.certificate.id.dropFirst($0).prefix(4)) }.joined(separator: " "))
            Fact("Listed at the Mac as", "\(paired.handsetName) (\(paired.handsetID))")
        } else {
            Fact("Paired with", "No helper")
        }
    }

    @ViewBuilder private var updates: some View {
        // A helper built before the check has no such lines, and no row that looks now.
        if controller.pairing != nil, controller.link.isConnected || lines != nil, !controller.releasesUnknown {
            let waits = controller.releasesAsking || !controller.link.isConnected
            part("Updates") {
                if let releases = controller.releases {
                    Fact("Helper", Says.helperRelease(releases))
                    if let looked = Stamp.millis(releases.lookedAt) {
                        Fact("The Mac last looked", Date(timeIntervalSince1970: Double(looked) / 1_000).formatted(date: .abbreviated, time: .shortened))
                    }
                }
                if let said = controller.releasesSaid ?? (controller.releasesAsking && controller.releases == nil ? Says.asking : nil) { Fact("Check for updates", said) }
                Button("Look for updates now") { controller.wantReleases(fresh: true) }
                    .foregroundColor(Look.accent.opacity(waits ? 0.45 : 1)).notYet(waits)
            }
        }
    }

    @ViewBuilder private var music: some View {
        if let state = lines {
            told("Music", Says.player(state), lost: Self.unknown)
            told("Music's volume", state.music.volume.map { "\($0)%" } ?? Self.none)
            // At 100 too, where Now Playing has nothing of it. With a RateCue or a helper that does not say there is no such line.
            if let level = state.music.soundCheckLevel { told("Sound Check's level", "\(level)%") }
            told("Track", state.track.map { [$0.title, $0.artist].filter { !$0.isEmpty }.joined(separator: " \u{2014} ") } ?? "None")
        } else {
            Fact("Music", Self.unknown)
        }
    }

    @ViewBuilder private var rateCue: some View {
        if let state = lines {
            told("Status", state.format.available ? "Reporting" : "Not running, or its status is more than five seconds old", lost: Self.unknown)
            if state.format.available {
                // RateCue's own words, as they came.
                told("Format", state.format.text ?? Self.none)
                told("Certainty", state.format.certainty ?? Self.none)
                told("Next", state.next.flatMap(FormatWords.upNext) ?? "None")
                told("Device", state.device.map(FormatWords.device) ?? "None")
                // Whether that is the track's. With a RateCue or a helper that does not say there is no such line.
                if let match = state.device?.matchText { told("Match", match) }
                if let device = state.device { told("Switches the device", device.switching ? "Yes" : "No") }
            }
        } else {
            Fact("Status", Self.unknown)
        }
    }

    /// What is seen of a device that does not have the track's format.
    private struct Way: View {
        let title: String
        @Binding var way: DeviceWay

        init(_ title: String, _ way: Binding<DeviceWay>) {
            self.title = title
            _way = way
        }

        var body: some View {
            #if os(tvOS)
            // A click goes on to the next of them, and from the last to the first.
            Button {
                let all = DeviceWay.allCases
                way = all[(all.firstIndex(of: way)! + 1) % all.count]
            } label: {
                HStack {
                    Text(title)
                    Spacer()
                    Text(words(way)).foregroundColor(Look.dim)
                }
            }
            #else
            // The words are too long to stand beside each other, as they do in the system's own row.
            Menu {
                Picker(title, selection: $way) { ForEach(DeviceWay.allCases, id: \.self) { Text(words($0)).tag($0) } }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).foregroundColor(Look.text)
                        Text(words(way)).font(.footnote).foregroundColor(Look.dim)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundColor(Look.dim).barSize()
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel(title)
            .accessibilityValue(words(way))
            #endif
        }

        private func words(_ way: DeviceWay) -> String {
            switch way {
            case .stays: "Stays until they match"
            case .passes: "Slides away after a few seconds"
            case .mark: "Only a mark at the format"
            case .nothing: "Nothing"
            }
        }
    }

    /// A label and what is so, read out as one thing.
    private struct Fact: View {
        let label: String
        let value: String
        let instead: String?

        init(_ label: String, _ value: String, instead: String? = nil) {
            self.label = label
            self.value = value.isEmpty ? "\u{2014}" : value
            self.instead = instead
        }

        var body: some View {
            Line {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(.footnote).foregroundColor(Look.dim)
                    Words(value, instead: instead).foregroundColor(Look.text).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// A line that says something and does nothing.
    private struct Line<Content: View>: View {
        @ViewBuilder let content: Content

        var body: some View {
            #if os(tvOS)
            // A list goes no further down than there is something to go to, so each line is one.
            Button {} label: { content }.accessibilityRemoveTraits(.isButton)
            #else
            content.textSelection(.enabled)
            #endif
        }
    }

    /// Words, or what stands `instead` of them in the room they take. They are neither seen nor read out then. They stay the same
    /// view all the while: where one view takes another's place, the list measures the line anew, and moves at its end.
    private struct Words: View {
        let words: String
        let instead: String?
        @Environment(\.dynamicTypeSize) private var letters

        init(_ words: String, instead: String?) {
            self.words = words
            self.instead = instead
        }

        var body: some View {
            ZStack(alignment: .topLeading) {
                Text(letters.holding(words)).opacity(instead == nil ? 1 : 0).allowsHitTesting(instead == nil)
                if let instead { Text(instead) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(instead ?? words)
            .accessibilityAddTraits(.isStaticText)
        }
    }
}
