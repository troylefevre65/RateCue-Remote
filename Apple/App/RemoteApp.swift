// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// The remote for iPhone, iPad and Apple TV. It holds the one controller, which every screen shows and none
/// owns. In the demo that is the demo's.
@main
struct RemoteApp: App {
    @StateObject private var stand = Stand()
    @StateObject private var options = Options()
    @UIApplicationDelegateAdaptor(Windows.self) private var windows
    @Environment(\.scenePhase) private var phase

    #if os(iOS)
    init() { Keyboard.prepare() }
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(stand.shown)
                .environmentObject(stand)
                .environmentObject(options)
                .preferredColorScheme(options.light ? .light : .dark)
                .tint(Look.accent)
                .onAppear { stand.shown.showDevice(options.deviceWays) }
                .onChange(of: options.deviceWays) { stand.shown.showDevice($0) }
                // Every page begins anew where the one gives way to the other. It is the last here, so that a page that goes away says so
                // to the controller it began with: otherwise the demo counts a page less than it has, and asks for nothing to fill it.
                .id(stand.demo != nil)
        }
        .onChange(of: phase) { phase in
            // The connection is held only while the app is looked at. A call that comes in, or the control center
            // drawn down, is no reason to let it go.
            switch phase {
            case .active: stand.shown.shown()
            case .inactive: stand.shown.arrives()
            case .background: stand.shown.hidden()
            default: break
            }
        }
    }
}

/// Which app this is.
enum About {
    private static func info(_ key: String) -> String? { (Bundle.main.object(forInfoDictionaryKey: key) as? String).flatMap { $0.isEmpty ? nil : $0 } }

    static let version = "\(info("CFBundleShortVersionString") ?? "0") (\(info("CFBundleVersion") ?? "0"))"
    /// The commit the build was made from: it tells two builds of one version apart.
    static let commit = info("RemoteCommit") ?? "Not known for this build"
}
