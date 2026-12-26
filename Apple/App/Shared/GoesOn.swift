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
    /// What was in front as the app was left. It is there only while the app is out of sight. So one that fell on show begins anew,
    /// and cannot fall at the same thing at every start.
    @AppStorage("left") private var left: Data?

    private struct Left: Codable {
        let front: Front
        let library: Controller.Front
    }

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard controller.hasHelper, let was = left.flatMap({ try? JSONDecoder().decode(Left.self, from: $0) }) else { return }
                front = was.front
                controller.goOn(with: was.library)
            }
            .onChange(of: phase) { left = $0 == .active ? nil : try? JSONEncoder().encode(Left(front: front, library: controller.front)) }
            // Whoever puts the app away in the app switcher wants it to begin anew. An app that is asleep by then is not told of it.
            .onReceive(NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification)) { _ in left = nil }
    }
}
