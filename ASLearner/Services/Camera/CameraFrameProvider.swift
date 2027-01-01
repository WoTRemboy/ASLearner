import AVFoundation
import Combine
import Foundation
import Synchronization

enum CameraFrameProviderError: LocalizedError {
    case permissionDenied
    case restricted
    case interrupted
    case multitaskingUnavailable
    case noCamera
    case cannotAddInput
    case cannotAddOutput

    static func interruption(_ notification: Notification) -> Self {
        let reason = notification.userInfo?[AVCaptureSessionInterruptionReasonKey] as? NSNumber
        if reason?.intValue == AVCaptureSession.InterruptionReason.videoDeviceNotAvailableWithMultipleForegroundApps.rawValue {
            return .multitaskingUnavailable
        }
        return .interrupted
    }

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            Texts.CameraPage.permissionDenied
        case .restricted:
            Texts.CameraPage.restricted
        case .interrupted:
            Texts.CameraPage.interrupted
        case .multitaskingUnavailable:
            Texts.CameraPage.multitaskingUnavailable
        case .noCamera:
            Texts.CameraPage.noCamera
        case .cannotAddInput:
            "Не удалось добавить камеру в сессию захвата."
        case .cannotAddOutput:
            "Не удалось добавить видеовыход в сессию захвата."
        }
    }
}

typealias CameraFrameHandler = @MainActor (CMSampleBuffer, ContinuousClock.Instant) -> Void

// Stop must be visible to the serial capture queue even while setup is running.
// Waiting for the queued shutdown alone could start a cancelled capture.
nonisolated private final class CaptureRequest: Sendable {
    private let cancelled = Mutex(false)
    var isCancelled: Bool { cancelled.withLock { $0 } }
    func cancel() { cancelled.withLock { $0 = true } }
}

final class CameraFrameProvider: NSObject, ObservableObject {
    let landmarks = CameraLandmarks()
    let session: AVCaptureSession
    let previewLayer: AVCaptureVideoPreviewLayer

    @Published private(set) var authorizationStatus: AVAuthorizationStatus
    @Published private(set) var isRunning = false
    @Published private(set) var errorMessage: String?

    /// Read after returning from Settings without creating a capture request.
    var currentAuthorizationStatus: AVAuthorizationStatus { authorization() }

    var frameHandler: CameraFrameHandler?
    var motionFrame: (@MainActor (CMSampleBuffer, Bool, CGFloat) -> Void)?
    var motionStopped: (() -> Void)?

    var onReady: (() -> Void)?
    var onFailure: ((Error) -> Void)?
    private(set) var isAwaitingPermission = false
    private(set) var isActive = true

    private let authorization: () -> AVAuthorizationStatus
    private let requestPermission: (@escaping @Sendable (Bool) -> Void) -> Void
    private var request: CaptureRequest?
    private var pendingPermission: Bool?
    private var interruptions: AnyCancellable?
    private let sessionQueue: DispatchQueue
    // Retain the delegate only for the lifetime of its capture, on sessionQueue.
    private var receiver: CameraFrameReceiver?
    private let videoOutput = AVCaptureVideoDataOutput()
    private var isConfigured = false

    init(
        sessionQueue: DispatchQueue = DispatchQueue(label: "com.signa.camera.session", qos: .userInitiated),
        authorization: @escaping () -> AVAuthorizationStatus = { AVCaptureDevice.authorizationStatus(for: .video) },
        requestPermission: @escaping (@escaping @Sendable (Bool) -> Void) -> Void = {
            AVCaptureDevice.requestAccess(for: .video, completionHandler: $0)
        }
    ) {
        // Bind once, while the session is empty. No input, permission request
        // or capture is created until the learner explicitly starts.
        let session = AVCaptureSession()
        self.session = session
        self.previewLayer = AVCaptureVideoPreviewLayer(session: session)
        self.previewLayer.videoGravity = .resizeAspectFill
        self.previewLayer.isHidden = true
        self.sessionQueue = sessionQueue
        self.authorization = authorization
        self.requestPermission = requestPermission
        self.authorizationStatus = authorization()
        super.init()
    }

    func requestAccessAndStart() {
        guard isActive, request == nil else { return }
        let id = CaptureRequest()
        request = id
        authorizationStatus = authorization()
        errorMessage = nil
        switch authorizationStatus {
        case .authorized:
            start(request: id)
        case .notDetermined:
            isAwaitingPermission = true
            requestPermission { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.request === id else { return }
                    self.pendingPermission = granted
                    self.resolvePermission()
                }
            }
        case .restricted:
            fail(CameraFrameProviderError.restricted, request: id)
        default:
            fail(CameraFrameProviderError.permissionDenied, request: id)
        }
    }

    // The system permission alert can temporarily make a scene inactive.
    // Never touch hardware under the alert. Background or Stop clears the request.
    func setActive(_ active: Bool) {
        if !active { landmarks.reset() }
        isActive = active
        if active { resolvePermission() }
        else if !isAwaitingPermission { motionStopped?() }
    }

    private func resolvePermission() {
        guard isActive, isAwaitingPermission, let granted = pendingPermission, let request else { return }
        pendingPermission = nil
        isAwaitingPermission = false
        authorizationStatus = authorization()
        if granted && authorizationStatus == .authorized {
            start(request: request)
        } else {
            let reason: CameraFrameProviderError = authorizationStatus == .restricted ? .restricted : .permissionDenied
            fail(reason, request: request)
        }
    }

    func stop(completion: (() -> Void)? = nil) {
        landmarks.reset()
        motionStopped?()
        guard request != nil || completion != nil else { return }
        request?.cancel()
        request = nil
        isAwaitingPermission = false
        pendingPermission = nil
        interruptions = nil
        previewLayer.isHidden = true
        isRunning = false
        sessionQueue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
            self.videoOutput.setSampleBufferDelegate(nil, queue: nil)
            self.receiver = nil

            DispatchQueue.main.async {
                completion?()
            }
        }
    }

    private func start(request id: CaptureRequest) {
        let receiver = CameraFrameReceiver { [weak self, frameHandler, motionFrame] sample, time, connection in
            guard let self, self.request === id, self.isRunning else { return }
            // Keep the previous attempt hidden until the new receiver gets a frame.
            if self.previewLayer.isHidden { self.previewLayer.isHidden = false }
            if self.isActive, self.motionFrame == nil {
                self.landmarks.consume(sample, mirrored: connection.isVideoMirrored, rotation: connection.videoRotationAngle)
            }
            motionFrame?(sample, connection.isVideoMirrored, connection.videoRotationAngle)
            frameHandler?(sample, time)
        }
        sessionQueue.async { [weak self] in
            guard let self, !id.isCancelled else { return }

            do {
                try self.configureSessionIfNeeded()
                guard !id.isCancelled else { return }
                self.receiver = receiver
                // Deliver directly to the actor that filters and throttles frames.
                // AVFoundation can discard late frames instead of queuing a Task per buffer.
                self.videoOutput.setSampleBufferDelegate(receiver, queue: .main)

                DispatchQueue.main.async {
                    guard self.request === id else { return }
                    // The previous Stop has drained on the serial queue. Capture
                    // can be interrupted inside startRunning in a tiled window.
                    self.observeInterruptions(request: id)
                    self.startAndCheckReadiness(request: id)
                }
            } catch {
                DispatchQueue.main.async { self.fail(error, request: id) }
            }
        }
    }

    private func startAndCheckReadiness(request id: CaptureRequest) {
        sessionQueue.async {
            guard !id.isCancelled else { return }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            guard !id.isCancelled else { return }
            let ready = self.session.isRunning && !self.session.isInterrupted
            DispatchQueue.main.async {
                guard self.request === id else { return }
                guard ready else {
                    self.fail(CameraFrameProviderError.noCamera, request: id)
                    return
                }
                if let connection = self.previewLayer.connection, connection.isVideoRotationAngleSupported(90),
                   connection.videoRotationAngle != 90 {
                    connection.videoRotationAngle = 90
                }
                self.isRunning = true
                self.onReady?()
            }
        }
    }

    private func observeInterruptions(request id: CaptureRequest) {
        let center = NotificationCenter.default
        interruptions = center.publisher(for: AVCaptureSession.wasInterruptedNotification, object: session)
            .merge(with: center.publisher(for: AVCaptureSession.runtimeErrorNotification, object: session),
                   center.publisher(for: AVCaptureSession.didStopRunningNotification, object: session))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                self?.fail(CameraFrameProviderError.interruption(notification), request: id)
            }
    }

    private func fail(_ error: Error, request id: CaptureRequest) {
        guard request === id else { return }
        stop()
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
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
        }

        // Enable side-by-side use only for devices that advertise support.
        // The scene still stops capture on inactivity, backgrounding or Stop.
        if session.isMultitaskingCameraAccessSupported {
            session.isMultitaskingCameraAccessEnabled = true
        }
        isConfigured = true
    }
}

// A queued callback keeps the handler that was installed for that attempt.
// Looking up the current handler at delivery time could credit a later retry.
@MainActor
private final class CameraFrameReceiver: NSObject, @preconcurrency AVCaptureVideoDataOutputSampleBufferDelegate {
    typealias Delivery = @MainActor (CMSampleBuffer, ContinuousClock.Instant, AVCaptureConnection) -> Void
    private let frameHandler: Delivery

    init(handler: @escaping Delivery) {
        frameHandler = handler
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        frameHandler(sampleBuffer, .now, connection)
    }
}
