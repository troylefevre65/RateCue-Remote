// SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import AVFoundation
import RemoteModel
import SwiftUI

/// The camera, looking for a QR code. It is on only while this is on show. `read` says whether the code was the one that is
/// wanted, and until it is the camera goes on looking.
struct ScannerView: UIViewControllerRepresentable {
    let read: (String) -> Bool
    let failed: () -> Void
    /// The system has taken the camera away, and this is why. With nil it is back.
    let away: (String?) -> Void

    func makeUIViewController(context: Context) -> Eye { Eye(read: read, failed: failed, away: away) }
    func updateUIViewController(_ eye: Eye, context: Context) {}

    final class Eye: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        private let read: (String) -> Bool
        private let failed: () -> Void
        private let away: (String?) -> Void
        private var watches: [any NSObjectProtocol] = []
        private let session = AVCaptureSession()
        /// Starting and stopping the camera takes its time, and is kept off the screen's queue.
        private let queue = DispatchQueue(label: "org.ratecue.remote.camera")
        private lazy var preview = AVCaptureVideoPreviewLayer(session: session)
        private var last: String?

        init(read: @escaping (String) -> Bool, failed: @escaping () -> Void, away: @escaping (String?) -> Void) {
            self.read = read
            self.failed = failed
            self.away = away
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("It is made in code alone.") }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            preview.videoGravity = .resizeAspectFill
            view.layer.addSublayer(preview)
            watch(AVCaptureSession.wasInterruptedNotification, of: session) { [weak self] in self?.away(Self.why($0)) }
            watch(AVCaptureSession.interruptionEndedNotification, of: session) { [weak self] _ in self?.away(nil) }
            // A turn from one side to the other leaves the view as large as it was, and nothing is laid out anew. The screen follows the
            // device a moment later.
            watch(UIDevice.orientationDidChangeNotification, of: nil) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.view.setNeedsLayout() }
            }
        }

        private func watch(_ name: Notification.Name, of object: Any?, _ act: @escaping (Notification) -> Void) {
            watches.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main, using: act))
        }

        deinit { watches.forEach(NotificationCenter.default.removeObserver) }

        /// Why there is no picture for now. Nil for an app that has gone from sight, where nobody asks.
        private static func why(_ told: Notification) -> String? {
            switch (told.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int).flatMap(AVCaptureSession.InterruptionReason.init) {
            case .videoDeviceNotAvailableInBackground: nil
            case .videoDeviceNotAvailableWithMultipleForegroundApps: PairingFlow.cameraWantsTheScreen
            default: PairingFlow.cameraIsAway
            }
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            preview.frame = view.bounds
            if let connection = preview.connection, connection.isVideoOrientationSupported {
                switch view.window?.windowScene?.interfaceOrientation {
                case .landscapeLeft: connection.videoOrientation = .landscapeLeft
                case .landscapeRight: connection.videoOrientation = .landscapeRight
                case .portraitUpsideDown: connection.videoOrientation = .portraitUpsideDown
                default: connection.videoOrientation = .portrait
                }
            }
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            AVCaptureDevice.requestAccess(for: .video) { [weak self] allowed in
                DispatchQueue.main.async { allowed ? self?.begin() : self?.failed() }
            }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            queue.async { [session] in session.stopRunning() }
        }

        private func begin() {
            if session.inputs.isEmpty {
                guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else { return failed() }
                let output = AVCaptureMetadataOutput()
                guard session.canAddOutput(output) else { return failed() }
                session.addInput(input)
                session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                guard output.availableMetadataObjectTypes.contains(.qr) else { return failed() }
                output.metadataObjectTypes = [.qr]
                // Beside another app an iPad gives no camera, but for some of them where this is asked for.
                if #available(iOS 16, *), session.isMultitaskingCameraAccessSupported { session.isMultitaskingCameraAccessEnabled = true }
                // The session has chosen the picture by now, and what it takes in across decides the zoom.
                let picture = camera.activeFormat
                let zoom = Scanning.zoom(sharpFrom: camera.minimumFocusDistance, across: Double(picture.videoFieldOfView), most: picture.videoMaxZoomFactor)
                if zoom > 1, (try? camera.lockForConfiguration()) != nil {
                    camera.videoZoomFactor = zoom
                    camera.unlockForConfiguration()
                }
            }
            queue.async { [session] in session.startRunning() }
            // Only now is there something to be turned the way the device is held.
            view.setNeedsLayout()
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard let text = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue, text != last else { return }
            // A code that is not the one wanted is said so once, and not thirty times in a second.
            last = text
            if read(text) { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
    }
}
#endif
