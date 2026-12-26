// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// Pairing with the helper: by its QR code where there is a camera, or by the code typed, with the check number compared.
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
    private let link: String?

    init(controller: Controller, opened link: String? = nil) {
        self.link = link
        _flow = StateObject(wrappedValue: PairingFlow(controller, name: UIDevice.current.name))
    }

    var body: some View {
        NavigationView {
            Group {
                switch flow.stage {
                case .choosing: choosing
                case .scanning: scanning
                case .working: message { ProgressView("Pairing…") }
                case let .asking(link): asking(link)
                case let .comparing(number): comparing(number)
                case .done: message { Label("Paired", systemImage: "checkmark.circle.fill").font(.title2).foregroundColor(Look.confirmed) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Look.background.ignoresSafeArea())
            .navigationTitle("Pair with the helper")
            .smallTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .navigationViewStyle(.stack)
        .onAppear { if let link { flow.opened(link) } }
        .onDisappear { flow.cancel() }
        .onChange(of: flow.stage) { if $0 == .done { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { dismiss() } } }
        // A pairing left half made is not finished behind the listener's back.
        .onChange(of: phase) { if $0 == .background { flow.hidden() } }
    }

    private var choosing: some View {
        List {
            Section {
                if let said = flow.said { Reason(words: said, failed: true) }
                Reason(words: PairingFlow.step)
            }
            .listRowBackground(Color.clear)
            Section("This remote is called") { TextField("Name", text: $flow.name) }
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
                    TextField("Address, such as 192.168.1.20", text: $host).digits(.numbersAndPunctuation)
                    TextField("Port", text: $port).digits(.numberPad)
                }
                TextField("Six-digit code", text: $code).digits(.numberPad).textContentType(.oneTimeCode).font(.title3.monospacedDigit())
            } header: {
                #if os(iOS)
                Text("Or type the code")
                #else
                Text("The helper, and its code")
                #endif
            }
            Section {
                Button("Pair") { if byHand, !host.isEmpty { flow.pair(code: code, host: host, port: port) } else { flow.pair(code: code) } }
                    .buttonStyle(RemoteButton(main: true))
            }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        }
        .remoteForm()
    }

    @ViewBuilder private var scanning: some View {
        #if os(iOS)
        VStack(spacing: 16) {
            ScannerView(read: { flow.scanned($0) }, failed: { flow.cannotScan() })
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(flow.said ?? "Point the camera at the QR code on the Mac.").foregroundColor(flow.said == nil ? Look.dim : Look.warning).multilineTextAlignment(.center)
            Button("Stop scanning") { flow.stopScanning() }.buttonStyle(RemoteButton())
        }
        .padding(16)
        #endif
    }

    private func asking(_ link: PairingLink) -> some View {
        message {
            Text("Pair with this helper?").font(.title2.bold()).foregroundColor(Look.text)
            Text("A pairing link was opened. It names the helper at \(link.host), port \(String(link.port)). \(PairingFlow.confirmLink)").foregroundColor(Look.dim).multilineTextAlignment(.center)
            Button("Pair") { flow.pairWithLink() }.buttonStyle(RemoteButton(main: true))
            Button("Cancel") { flow.cancel() }.buttonStyle(RemoteButton())
        }
    }

    private func comparing(_ number: String) -> some View {
        message {
            Text("Compare the check number").font(.title2.bold()).foregroundColor(Look.text)
            Text(PairingFlow.compare).foregroundColor(Look.dim).multilineTextAlignment(.center)
            Text(number).font(.system(size: 52, weight: .semibold, design: .rounded).monospacedDigit()).foregroundColor(Look.accent)
                .accessibilityLabel(number.map(String.init).joined(separator: " "))
            Button("It is the same") { flow.compared(same: true) }.buttonStyle(RemoteButton(main: true))
            Button("It is different") { flow.compared(same: false) }.buttonStyle(RemoteButton())
        }
    }

    private func message(@ViewBuilder _ content: () -> some View) -> some View {
        #if os(tvOS)
        VStack(spacing: 32, content: content).padding(24).frame(maxWidth: 900)
        #else
        VStack(spacing: 18, content: content).padding(24).frame(maxWidth: 480)
        #endif
    }
}

private extension View {
    func digits(_ type: UIKeyboardType) -> some View { keyboardType(type).autocorrectionDisabled().textInputAutocapitalization(.never) }
}
