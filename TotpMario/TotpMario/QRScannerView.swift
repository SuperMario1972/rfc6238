import AVFoundation
import SwiftUI
import UIKit

/// A live camera view that reports the text of each QR code it sees.
struct QRScannerView: View {
    let onCode: @MainActor (String) -> Void

    private enum Access { case unknown, granted, denied }
    @State private var access = Access.unknown

    var body: some View {
        Group {
            switch access {
            case .unknown:
                Color.black
            case .granted where AVCaptureDevice.default(for: .video) != nil:
                CameraView(onCode: onCode)
            case .granted:
                PlaceholderView(
                    "No camera",
                    systemImage: "camera",
                    message: "Read the QR code from a photo or enter the key manually."
                )
            case .denied:
                VStack {
                    PlaceholderView(
                        "Camera access is off",
                        systemImage: "camera",
                        message: "Allow camera access in Settings to scan QR codes."
                    )
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            access = await AVCaptureDevice.requestAccess(for: .video) ? .granted : .denied
        }
    }
}

private struct CameraView: UIViewControllerRepresentable {
    let onCode: @MainActor (String) -> Void

    func makeUIViewController(context: Context) -> CameraViewController {
        CameraViewController()
    }

    func updateUIViewController(_ controller: CameraViewController, context: Context) {
        controller.onCode = onCode
    }
}

private final class CameraViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: (@MainActor (String) -> Void)?

    private let session = AVCaptureSession()
    // Starting and stopping a session blocks, so it happens off the main thread.
    private let sessionQueue = DispatchQueue(label: "TotpMario.camera")
    private var lastCode: String?
    private lazy var previewLayer = AVCaptureVideoPreviewLayer(session: session)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        previewLayer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(previewLayer)
        configureSession()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        lastCode = nil
        sessionQueue.async { [session] in session.startRunning() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        sessionQueue.async { [session] in session.stopRunning() }
    }

    private func configureSession() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        let output = AVCaptureMetadataOutput()
        guard let camera = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input), session.canAddOutput(output) else { return }
        session.addInput(input)
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        // The available types are only known once the output belongs to a session with a camera.
        if output.availableMetadataObjectTypes.contains(.qr) {
            output.metadataObjectTypes = [.qr]
        }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        // The camera reports a visible code many times a second. Pass each one on once.
        guard let code = (metadataObjects.first as? AVMetadataMachineReadableCodeObject)?.stringValue,
              code != lastCode else { return }
        lastCode = code
        onCode?(code)
    }
}
