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
            Section("This remote") {
                Fact("App's version", About.version)
                Fact("App's commit", About.commit)
                Fact("Protocol", String(Wire.version))
            }
            Section("The connection") {
                Text(controller.pairing == nil ? "This remote is not paired" : Says.link(controller.link, helper: controller.pairing?.helper)).foregroundColor(Look.text)
                Button(controller.pairing == nil ? "Pair with the helper" : "Pair with another helper") { pairing = true }.foregroundColor(Look.accent)
                if controller.pairing != nil {
                    Button(role: .destructive) { forgets = true } label: { Text("Forget this helper").foregroundColor(Look.warning) }
                        .alert("Forget this helper?", isPresented: $forgets) {
                            WayBack()
                            Button("Forget", role: .destructive) { controller.forget() }
                        } message: {
                            Text("This remote will no longer control \(controller.pairing?.helper ?? "the helper"). The Mac lists it until it is removed there: choose RateCue Remote in RateCue's menu, then \u{201C}Remove Handset\u{201D}.")
                        }
                }
            }
            Section("Options") {
                #if os(tvOS)
                // The system's picker opens a page of its own there, and there is no room for one here. A click changes it.
                Button { options.light.toggle() } label: {
                    HStack {
                        Text("Look")
                        Spacer()
                        Text(options.light ? "Light" : "Dark").foregroundColor(Look.dim)
                    }
                }
                #else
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
                #endif
            }
            Section("The helper") { helper }
            updates
            Section("Music") { music }
            Section("RateCue") { rateCue }
            if let state = lines {
                let noted = state.notices.compactMap { Says.notice($0, state) }
                if !noted.isEmpty {
                    Section("What the helper notes") {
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
        .fullScreenCover(isPresented: $pairing) { PairScreen(controller: controller) }
        #else
        .sheet(isPresented: $pairing) { PairScreen(controller: controller) }
        #endif
        .onAppear {
            last = controller.state
            controller.settings(shown: true)
        }
        .onChange(of: controller.state) { if let state = $0 { last = state } }
        .onDisappear { controller.settings(shown: false) }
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
            Section("Updates") {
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
                if let match = state.device?.matchText { told("Match", FormatWords.unbroken(match)) }
                if let device = state.device { told("Switches the device", device.switching ? "Yes" : "No") }
            }
        } else {
            Fact("Status", Self.unknown)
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

        init(_ words: String, instead: String?) {
            self.words = words
            self.instead = instead
        }

        var body: some View {
            ZStack(alignment: .topLeading) {
                Text(words).opacity(instead == nil ? 1 : 0).allowsHitTesting(instead == nil)
                if let instead { Text(instead) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(instead ?? words)
            .accessibilityAddTraits(.isStaticText)
        }
    }
}
