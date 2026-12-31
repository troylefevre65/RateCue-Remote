// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

extension View {
    /// Has the app go on where it was left. The system ends an app that is out of sight for a while, and it then starts from
    /// nothing. `front` is what the app's root has in front, and the library's part of it is the controller's.
    func goesOn(_ front: Binding<some Codable>) -> some View { modifier(GoesOn(front: front)) }
}

/// `SceneStorage` is the system's own way, and is not to be relied on for this. tvOS gives back what it keeps when SwiftUI no longer
/// looks for it. iOS gave nothing back any more once the app had been put away in the app switcher, until the device was started
/// again. Both were seen with 27.3.
private struct GoesOn<Front: Codable>: ViewModifier {
    @Binding var front: Front
    @EnvironmentObject private var controller: Controller
    @Environment(\.scenePhase) private var phase
    @AppStorage("left") private var left: Data?
    /// The window what was left was in. It is there only while the app is out of sight. So one that fell on show begins anew, and
    /// cannot fall at the same thing at every start.
    @AppStorage(Windows.left) private var window: String?

    private struct Left: Codable {
        let front: Front
        let library: Controller.Front
    }

    func body(content: Content) -> some View {
        content
            .onAppear {
                // The demo begins anew each time, and leaves alone what a real helper's was left at.
                guard !controller.isDemo, controller.hasHelper, let window, window == Windows.current,
                      let was = left.flatMap({ try? JSONDecoder().decode(Left.self, from: $0) }) else { return }
                front = was.front
                controller.goOn(with: was.library)
            }
            .onChange(of: phase) {
                guard !controller.isDemo else { return }
                left = try? JSONEncoder().encode(Left(front: front, library: controller.front))
                window = $0 == .active ? nil : Windows.current
            }
    }
}

/// The app's window, as the system counts them. Whoever puts the app away in the app switcher wants it to begin anew. An app that
/// still runs is told that it ends, and one the system ends out of sight is not. One that was asleep as it was put away is told
/// nothing either. An iPhone gives it another window at its next start. An iPad and an Apple TV can give it the one it had, and then
/// it goes on.
///
/// What else the system says of a window is no sign of it. It disconnects one by itself, to have the memory. And once the app was put
/// away from the front, iOS 27.3 says at every start that the window it is about to open was discarded.
final class Windows: NSObject, UIApplicationDelegate {
    static let left = "leftIn"

    static var current: String? {
        UIApplication.shared.connectedScenes.first { $0.session.role == .windowApplication }?.session.persistentIdentifier
    }

    func applicationWillTerminate(_: UIApplication) { UserDefaults.standard.removeObject(forKey: Self.left) }
}
