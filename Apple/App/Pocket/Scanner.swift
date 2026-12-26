// SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import AVFoundation
import SwiftUI

/// The camera, looking for a QR code. It is on only while this is on show. `read` says whether the code was the one that is
/// wanted, and until it is the camera goes on looking.
struct ScannerView: UIViewControllerRepresentable {
    let read: (String) -> Bool
    let failed: () -> Void

    func makeUIViewController(context: Context) -> Eye { Eye(read: read, failed: failed) }
    func updateUIViewController(_ eye: Eye, context: Context) {}

    final class Eye: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        private let read: (String) -> Bool
        private let failed: () -> Void
        private let session = AVCaptureSession()
        /// Starting and stopping the camera takes its time, and is kept off the screen's queue.
        private let queue = DispatchQueue(label: "org.ratecue.remote.camera")
        private lazy var preview = AVCaptureVideoPreviewLayer(session: session)
        private var last: String?

        init(read: @escaping (String) -> Bool, failed: @escaping () -> Void) {
            self.read = read
            self.failed = failed
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("It is made in code alone.") }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            preview.videoGravity = .resizeAspectFill
            view.layer.addSublayer(preview)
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
            }
            queue.async { [session] in session.startRunning() }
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
