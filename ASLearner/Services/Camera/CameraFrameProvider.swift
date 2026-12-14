import AVFoundation
import Combine
import Foundation

enum CameraFrameProviderError: LocalizedError {
    case permissionDenied
    case noCamera
    case cannotAddInput
    case cannotAddOutput

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            "Для live-распознавания нужен доступ к камере."
        case .noCamera:
            "На устройстве не найдена доступная камера."
        case .cannotAddInput:
            "Не удалось добавить камеру в сессию захвата."
        case .cannotAddOutput:
            "Не удалось добавить видеовыход в сессию захвата."
        }
    }
}

typealias CameraFrameHandler = @MainActor (CMSampleBuffer, ContinuousClock.Instant) -> Void

final class CameraFrameProvider: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published private(set) var authorizationStatus: AVAuthorizationStatus
    @Published private(set) var isRunning = false
    @Published private(set) var errorMessage: String?

    var frameHandler: CameraFrameHandler?

    var onFailure: ((Error) -> Void)?

    private let authorization: () -> AVAuthorizationStatus
    private let requestPermission: (@escaping @Sendable (Bool) -> Void) -> Void
    private var requestID: UUID?
    private let sessionQueue = DispatchQueue(label: "com.signa.camera.session", qos: .userInitiated)
    // Retain the delegate only for the lifetime of its capture, on sessionQueue.
    private var receiver: CameraFrameReceiver?
    private let videoOutput = AVCaptureVideoDataOutput()
    private var isConfigured = false

    init(
        authorization: @escaping () -> AVAuthorizationStatus = { AVCaptureDevice.authorizationStatus(for: .video) },
        requestPermission: @escaping (@escaping @Sendable (Bool) -> Void) -> Void = {
            AVCaptureDevice.requestAccess(for: .video, completionHandler: $0)
        }
    ) {
        self.authorization = authorization
        self.requestPermission = requestPermission
        self.authorizationStatus = authorization()
        super.init()
    }

    func requestAccessAndStart() {
        let id = UUID()
        requestID = id
        authorizationStatus = authorization()
        errorMessage = nil
        switch authorizationStatus {
        case .authorized:
            start(request: id)
        case .notDetermined:
            requestPermission { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.requestID == id else { return }
                    self.authorizationStatus = self.authorization()
                    if granted {
                        self.start(request: id)
                    } else {
                        self.fail(CameraFrameProviderError.permissionDenied, request: id)
                    }
                }
            }
        default:
            fail(CameraFrameProviderError.permissionDenied, request: id)
        }
    }

    func stop(completion: (() -> Void)? = nil) {
        // Revoke any outstanding permission callback before enqueueing shutdown.
        requestID = nil
        sessionQueue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
            self.videoOutput.setSampleBufferDelegate(nil, queue: nil)
            self.receiver = nil

            DispatchQueue.main.async {
                self.isRunning = false
                completion?()
            }
        }
    }

    private func start(request id: UUID) {
        let receiver = CameraFrameReceiver { [frameHandler] sample, time in
            frameHandler?(sample, time)
        }
        sessionQueue.async { [weak self] in
            guard let self else { return }

            do {
                try self.configureSessionIfNeeded()
                self.receiver = receiver
                // Deliver directly to the actor that filters and throttles frames.
                // AVFoundation can discard late frames instead of queuing a Task per buffer.
                self.videoOutput.setSampleBufferDelegate(receiver, queue: .main)

                if !self.session.isRunning {
                    self.session.startRunning()
                }

                DispatchQueue.main.async {
                    guard self.requestID == id else { return }
                    self.isRunning = self.session.isRunning
                    if !self.isRunning {
                        self.fail(CameraFrameProviderError.noCamera, request: id)
                    }
                }
            } catch {
                DispatchQueue.main.async { self.fail(error, request: id) }
            }
        }
    }

    private func fail(_ error: Error, request id: UUID) {
        guard requestID == id else { return }
        requestID = nil
        isRunning = false
        errorMessage = error.localizedDescription
        onFailure?(error)
    }

    private func configureSessionIfNeeded() throws {
        guard !isConfigured else { return }

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .high

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        else {
            throw CameraFrameProviderError.noCamera
        }

        let input = try AVCaptureDeviceInput(device: camera)

        guard session.canAddInput(input) else {
            throw CameraFrameProviderError.cannotAddInput
        }

        session.addInput(input)

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]

        guard session.canAddOutput(videoOutput) else {
            session.removeInput(input)
            throw CameraFrameProviderError.cannotAddOutput
        }

        session.addOutput(videoOutput)

        if let connection = videoOutput.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }

            if connection.isVideoMirroringSupported, camera.position == .front {
                connection.isVideoMirrored = true
            }
        }

        isConfigured = true
    }
}

// A queued callback keeps the handler that was installed for that attempt.
// Looking up the current handler at delivery time could credit a later retry.
@MainActor
private final class CameraFrameReceiver: NSObject, @preconcurrency AVCaptureVideoDataOutputSampleBufferDelegate {
    private let frameHandler: CameraFrameHandler

    init(handler: @escaping CameraFrameHandler) {
        frameHandler = handler
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        frameHandler(sampleBuffer, .now)
    }
}
