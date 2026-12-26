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
                            Text("This remote will no longer control \(controller.pairing?.helper ?? "the helper"). The Mac lists it until it is removed there, with \"ratecue-remote-helper forget \(controller.pairing?.handsetID ?? "")\".")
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
            if let state = controller.state {
                let noted = state.notices.compactMap { Says.notice($0, state) }
                if !noted.isEmpty { Section("What the helper notes") { ForEach(noted, id: \.self) { Text($0).foregroundColor(Look.warning) } } }
            }
        }
        .remoteForm()
        #if os(tvOS)
        // A sheet is a narrow card there.
        .fullScreenCover(isPresented: $pairing) { PairScreen(controller: controller) }
        #else
        .sheet(isPresented: $pairing) { PairScreen(controller: controller) }
        #endif
        .onAppear { controller.settings(shown: true) }
        .onDisappear { controller.settings(shown: false) }
    }

    @ViewBuilder private var helper: some View {
        if let paired = controller.pairing {
            Fact("Paired with", paired.helper)
            if case let .connected(version, commit) = controller.link {
                Fact("Helper's version", version)
                Fact("Helper's commit", commit ?? "Not said by this helper")
            } else {
                Fact("Helper's version", Self.unknown)
            }
            Fact("Address", controller.address ?? "\(paired.host):\(paired.port)")
            Fact("Certificate", stride(from: 0, to: 16, by: 4).map { String(paired.certificate.id.dropFirst($0).prefix(4)) }.joined(separator: " "))
            Fact("Listed at the Mac as", "\(paired.handsetName) (\(paired.handsetID))")
        } else {
            Fact("Paired with", "No helper")
        }
    }

    @ViewBuilder private var updates: some View {
        // A helper built before the check has no such lines, and no row that looks now.
        if controller.pairing != nil, controller.link.isConnected, !controller.releasesUnknown {
            Section("Updates") {
                if let releases = controller.releases {
                    Fact("Helper", Says.helperRelease(releases))
                    if let looked = Stamp.millis(releases.lookedAt) {
                        Fact("The Mac last looked", Date(timeIntervalSince1970: Double(looked) / 1_000).formatted(date: .abbreviated, time: .shortened))
                    }
                }
                if let said = controller.releasesSaid ?? (controller.releasesAsking && controller.releases == nil ? Says.asking : nil) { Fact("Check for updates", said) }
                Button("Look for updates now") { controller.wantReleases(fresh: true) }
                    .foregroundColor(Look.accent.opacity(controller.releasesAsking ? 0.45 : 1)).disabled(controller.releasesAsking)
            }
        }
    }

    @ViewBuilder private var music: some View {
        if let state = controller.state {
            Fact("Music", Says.player(state))
            Fact("Music's volume", state.music.volume.map { "\($0)%" } ?? Self.none)
            Fact("Track", state.track.map { [$0.title, $0.artist].filter { !$0.isEmpty }.joined(separator: " \u{2014} ") } ?? "None")
        } else {
            Fact("Music", Self.unknown)
        }
    }

    @ViewBuilder private var rateCue: some View {
        if let state = controller.state {
            if state.format.available {
                Fact("Status", "Reporting")
                // RateCue's own words, as they came.
                Fact("Format", state.format.text ?? Self.none)
                Fact("Certainty", state.format.certainty ?? Self.none)
                Fact("Next", state.next.flatMap(FormatWords.upNext) ?? "None")
                Fact("Device", state.device.map(FormatWords.device) ?? "None")
                if let device = state.device { Fact("Switches the device", device.switching ? "Yes" : "No") }
            } else {
                Fact("Status", "Not running, or its status is more than five seconds old")
            }
        } else {
            Fact("Status", Self.unknown)
        }
    }

    /// A label and what is so, read out as one thing.
    private struct Fact: View {
        let label: String
        let value: String

        init(_ label: String, _ value: String) {
            self.label = label
            self.value = value.isEmpty ? "\u{2014}" : value
        }

        var body: some View {
            #if os(tvOS)
            // A list goes no further down than there is something to go to, so each line is one. A click does nothing.
            Button {} label: { words }.accessibilityRemoveTraits(.isButton)
            #else
            words.textSelection(.enabled)
            #endif
        }

        private var words: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.footnote).foregroundColor(Look.dim)
                Text(value).foregroundColor(Look.text).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
