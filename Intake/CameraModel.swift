@preconcurrency import AVFoundation
import SwiftUI
import Observation

nonisolated enum PhotoCaptureError: Error { case busy, noCamera, noData }

nonisolated final class PhotoCapture: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let output = AVCapturePhotoOutput()
    private var completion: ((Result<Data, Error>) -> Void)?

    func takePhoto(rotationAngle: CGFloat?, completion: @escaping (Result<Data, Error>) -> Void) {
        guard self.completion == nil else { completion(.failure(PhotoCaptureError.busy)); return }
        guard let connection = output.connection(with: .video), connection.isEnabled, connection.isActive else {
            completion(.failure(PhotoCaptureError.noCamera)); return
        }
        if let rotationAngle, connection.isVideoRotationAngleSupported(rotationAngle) {
            connection.videoRotationAngle = rotationAngle
        }
        self.completion = completion
        output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let done = completion
        completion = nil
        if let error { done?(.failure(error)); return }
        guard let data = photo.fileDataRepresentation() else { done?(.failure(PhotoCaptureError.noData)); return }
        done?(.success(data))
    }
}

@Observable
final class CameraModel {
    enum State: Equatable { case idle, running, denied, unavailable }

    var state: State = .idle
    var isFront = false
    /// The camera in use; the preview builds its own rotation coordinator from it.
    private(set) var device: AVCaptureDevice?
    @ObservationIgnored private var rotation: AVCaptureDevice.RotationCoordinator?

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let photo = PhotoCapture()
    @ObservationIgnored private let queue = DispatchQueue(label: "intake.camera")
    @ObservationIgnored private var wantsRunning = false

    func start(preferFront: Bool) async {
        wantsRunning = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { state = .denied; return }
        default:
            state = .denied; return
        }
        // The screen may have closed while the permission prompt was up; never start a stray session.
        guard wantsRunning, !Task.isCancelled else { return }
        guard let device = Self.bestCamera(preferFront: preferFront) else { state = .unavailable; return }
        isFront = device.position == .front
        let session = session
        let output = photo.output
        let ok: Bool = await withCheckedContinuation { cont in
            queue.async {
                session.beginConfiguration()
                if session.canSetSessionPreset(.photo) {
                    session.sessionPreset = .photo
                } else if session.canSetSessionPreset(.high) {
                    session.sessionPreset = .high
                }
                session.inputs.forEach { session.removeInput($0) }
                guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
                    session.commitConfiguration()
                    cont.resume(returning: false)
                    return
                }
                session.addInput(input)
                if !session.outputs.contains(output), session.canAddOutput(output) {
                    session.addOutput(output)
                }
                session.commitConfiguration()
                if !session.isRunning { session.startRunning() }
                cont.resume(returning: true)
            }
        }
        guard wantsRunning, !Task.isCancelled else { stop(); return }
        print("[Camera] started=\(ok) device=\(device.localizedName) position=\(device.position.rawValue)")
        self.device = device
        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        state = ok ? .running : .unavailable
    }

    func stop() {
        wantsRunning = false
        let session = session
        queue.async { if session.isRunning { session.stopRunning() } }
    }

    func capture() async throws -> Data {
        let photo = photo
        // Upright for the built-in cameras (90° in portrait) and for external cameras (usually 0°).
        let angle = rotation?.videoRotationAngleForHorizonLevelCapture
        return try await withCheckedThrowingContinuation { cont in
            photo.takePhoto(rotationAngle: angle) { result in cont.resume(with: result) }
        }
    }

    nonisolated static func bestCamera(preferFront: Bool) -> AVCaptureDevice? {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera]
        types.append(.external)
        let devices = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .unspecified).devices
        if preferFront, let front = devices.first(where: { $0.position == .front }) { return front }
        if !preferFront, let back = devices.first(where: { $0.position == .back }) { return back }
        return devices.first
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var device: AVCaptureDevice?

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.attach(device: device)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.attach(device: device)
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        private var coordinator: AVCaptureDevice.RotationCoordinator?
        private var observation: NSKeyValueObservation?

        /// Keeps the preview level with the horizon for whichever camera is in use.
        func attach(device: AVCaptureDevice?) {
            guard let device, coordinator?.device != device else { return }
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
            self.coordinator = coordinator
            apply(coordinator.videoRotationAngleForHorizonLevelPreview)
            observation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] coordinator, _ in
                let angle = coordinator.videoRotationAngleForHorizonLevelPreview
                guard let view = self else { return }
                Task { @MainActor [view] in view.apply(angle) }
            }
        }

        private func apply(_ angle: CGFloat) {
            guard let connection = previewLayer.connection, connection.isVideoRotationAngleSupported(angle) else { return }
            connection.videoRotationAngle = angle
        }
    }
}
