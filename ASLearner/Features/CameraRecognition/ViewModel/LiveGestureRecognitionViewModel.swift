import AVFoundation
import Combine
import Foundation
import LearningDomain

@MainActor
final class LiveGestureRecognitionViewModel: ObservableObject {
    let cameraProvider = CameraFrameProvider()

    @Published private(set) var result: GestureRecognitionResult?
    @Published private(set) var feedback = Texts.CameraPage.initialFeedback
    @Published private(set) var isScanning = false
    @Published private(set) var isPreparing = false
    @Published private(set) var errorMessage: String?

    private let targetGesture: GestureType
    private let startCamera: @MainActor (CameraFrameProvider) -> Void
    private var recognitionService: GestureRecognitionServiceProtocol?
    private var recognitionGeneration = 0
    private var processingFrame: ContinuousClock.Instant?
    private var nextFrameAt: ContinuousClock.Instant?
    private(set) var isRecognitionPaused = false
    private(set) var currentResultID: UUID?

    init(
        targetGesture: GestureType,
        startCamera: @escaping @MainActor (CameraFrameProvider) -> Void = { $0.requestAccessAndStart() }
    ) {
        self.targetGesture = targetGesture
        self.startCamera = startCamera
    }

    var cameraSession: AVCaptureSession {
        cameraProvider.session
    }

    var actionTitle: String {
        if isPreparing {
            return Texts.CameraPage.preparingCamera
        }

        return isScanning ? Texts.CameraPage.stopRecognition : Texts.CameraPage.startLiveRecognition
    }

    func configure(service: GestureRecognitionServiceProtocol) {
        guard recognitionService == nil else { return }

        recognitionService = service
        cameraProvider.frameHandler = { [weak self] sampleBuffer in
            let receivedAt = ContinuousClock.now
            Task { @MainActor [weak self] in
                self?.handle(sampleBuffer: sampleBuffer, receivedAt: receivedAt)
            }
        }
    }

    // Keep capture and the last visible feedback intact. Invalidate both an
    // in-flight prediction and any result still waiting for SwiftUI's onChange.
    func setRecognitionPaused(_ paused: Bool) {
        guard paused != isRecognitionPaused else { return }
        isRecognitionPaused = paused
        if paused {
            processingFrame = nil
            currentResultID = nil
        } else {
            // A frame queued on the main actor before dismissal is stale too.
            nextFrameAt = .now
        }
    }

    func toggleScanning() {
        guard !isRecognitionPaused else { return }
        isScanning ? stop() : start()
    }

    func start() {
        guard let recognitionService, !isRecognitionPaused else { return }

        recognitionGeneration += 1
        isPreparing = true
        errorMessage = nil
        feedback = Texts.CameraPage.preparingCamera
        let generation = recognitionGeneration

        Task {
            do {
                try await recognitionService.startSession(target: targetGesture)

                await MainActor.run {
                    guard self.recognitionGeneration == generation else { return }
                    self.isPreparing = false
                    self.isScanning = true
                    self.feedback = Texts.CameraPage.liveAnalyzing
                    self.startCamera(self.cameraProvider)
                }
            } catch {
                await MainActor.run {
                    guard self.recognitionGeneration == generation else { return }
                    self.isPreparing = false
                    self.isScanning = false
                    self.errorMessage = error.localizedDescription
                    self.feedback = error.localizedDescription
                }
            }
        }
    }

    func stop() {
        recognitionGeneration += 1
        isScanning = false
        isPreparing = false
        processingFrame = nil
        feedback = result == nil ? Texts.CameraPage.initialFeedback : feedback
        cameraProvider.stop()
        recognitionService?.stopSession()
    }

    func stopBeforeTransition(completion: @escaping () -> Void) {
        recognitionGeneration += 1
        isScanning = false
        isPreparing = false
        processingFrame = nil
        feedback = result == nil ? Texts.CameraPage.initialFeedback : feedback

        cameraProvider.stop { [weak self] in
            self?.recognitionService?.stopSession()
            completion()
        }
    }

    func runFallbackRecognition() {
        guard let recognitionService, !isPreparing, !isRecognitionPaused else { return }

        isPreparing = true
        feedback = Texts.CameraPage.analyzing

        Task {
            let fallbackResult = await recognitionService.recognize(target: targetGesture)

            await MainActor.run {
                self.isPreparing = false
                self.apply(fallbackResult)
            }
        }
    }

    func handle(sampleBuffer: CMSampleBuffer, receivedAt: ContinuousClock.Instant) {
        guard isScanning, !isRecognitionPaused, processingFrame == nil else { return }
        if let nextFrameAt, receivedAt < nextFrameAt { return }

        processingFrame = receivedAt
        nextFrameAt = receivedAt.advanced(by: .milliseconds(200))

        let frame = GestureRecognitionFrame(sampleBuffer: sampleBuffer)
        let target = targetGesture
        let generation = recognitionGeneration

        Task {
            guard processingFrame == receivedAt, recognitionGeneration == generation else { return }
            let frameResult = await recognitionService?.recognize(frame: frame, target: target)

            guard processingFrame == receivedAt, recognitionGeneration == generation else { return }
            processingFrame = nil
            if let frameResult {
                apply(frameResult)
            }
        }
    }

    private func apply(_ recognitionResult: GestureRecognitionResult) {
        currentResultID = recognitionResult.id
        result = recognitionResult

        switch recognitionResult.status {
        case .recognized:
            feedback = Texts.CameraPage.accepted
        case .lowConfidence:
            feedback = Texts.CameraPage.lowConfidence
        case .notDetected:
            feedback = Texts.CameraPage.notDetected
        }
    }
}
