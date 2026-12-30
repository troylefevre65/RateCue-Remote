// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// The remote for iPhone, iPad and Apple TV. It holds the one controller, which every screen shows and none
/// owns.
@main
struct RemoteApp: App {
    @StateObject private var controller = Controller(.device(app: About.version, screen: Int(min(UIScreen.main.nativeBounds.width, UIScreen.main.nativeBounds.height))))
    @StateObject private var options = Options()
    @UIApplicationDelegateAdaptor(Windows.self) private var windows
    @Environment(\.scenePhase) private var phase

    #if os(iOS)
    init() { Keyboard.prepare() }
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(controller)
                .environmentObject(options)
                .preferredColorScheme(options.light ? .light : .dark)
                .tint(Look.accent)
                .onAppear { controller.showDevice(options.deviceWays) }
                .onChange(of: options.deviceWays) { controller.showDevice($0) }
        }
        .onChange(of: phase) { phase in
            // The connection is held only while the app is looked at. A call that comes in, or the control center
            // drawn down, is no reason to let it go.
            switch phase {
            case .active: controller.shown()
            case .inactive: controller.arrives()
            case .background: controller.hidden()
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
