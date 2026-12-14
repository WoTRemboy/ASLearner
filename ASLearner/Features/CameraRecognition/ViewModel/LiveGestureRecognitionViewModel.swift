import AVFoundation
import Combine
import Foundation
import LearningDomain
import PracticeFeature

@MainActor
final class LiveGestureRecognitionViewModel: ObservableObject {
    let cameraProvider: CameraFrameProvider
    let practice: PracticeSession

    @Published private(set) var result: GestureRecognitionResult?
    @Published private(set) var feedback = Texts.CameraPage.initialFeedback
    @Published private(set) var isScanning = false
    @Published private(set) var isPreparing = false
    @Published private(set) var errorMessage: String?

    private let targetGesture: GestureType
    private let startCamera: @MainActor (CameraFrameProvider) -> Void
    private var recognitionService: GestureRecognitionServiceProtocol?
    private var isStopping = false
    private var recognitionGeneration = 0
    private var processingFrame: ContinuousClock.Instant?
    private var nextFrameAt: ContinuousClock.Instant?
    private(set) var isRecognitionPaused = false
    private(set) var currentResultID: UUID?

    init(
        targetGesture: GestureType,
        origin: ExerciseAttempt.Origin = .dictionary,
        cameraProvider: CameraFrameProvider? = nil,
        startCamera: @escaping @MainActor (CameraFrameProvider) -> Void = { $0.requestAccessAndStart() }
    ) {
        self.cameraProvider = cameraProvider ?? CameraFrameProvider()
        self.practice = PracticeSession(
            origin: origin,
            target: targetGesture,
            requiredEvidence: .pose,
            threshold: GestureRecognitionConfiguration.mediaPipeDefault.exerciseCompletionThreshold
        )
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
        cameraProvider.onFailure = { [weak self] error in
            guard let self, self.isScanning else { return }
            let failure: CameraObservation.Failure
            switch self.cameraProvider.authorizationStatus {
            case .denied: failure = .denied
            case .restricted: failure = .restricted
            default: failure = .unavailable
            }
            self.fail(error, reason: failure)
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
        guard let recognitionService, !isRecognitionPaused, !isScanning, !isPreparing, !isStopping else { return }

        recognitionGeneration += 1
        let generation = recognitionGeneration
        practice.begin()
        isPreparing = true
        errorMessage = nil
        feedback = Texts.CameraPage.preparingCamera

        Task {
            guard recognitionGeneration == generation else { return }
            do {
                try await recognitionService.startSession(target: targetGesture)
                guard recognitionGeneration == generation else { return }
                isPreparing = false
                isScanning = true
                if generation > 1 { nextFrameAt = .now }
                feedback = Texts.CameraPage.liveAnalyzing
                cameraProvider.frameHandler = makeFrameHandler(generation: generation)
                startCamera(cameraProvider)
            } catch {
                guard recognitionGeneration == generation else { return }
                fail(error, reason: .unavailable)
            }
        }
    }

    private func makeFrameHandler(generation: Int) -> CameraFrameHandler {
        { [weak self] sampleBuffer, receivedAt in
            guard let self, self.recognitionGeneration == generation else { return }
            self.handle(sampleBuffer: sampleBuffer, receivedAt: receivedAt)
        }
    }

    private func fail(_ error: Error, reason: CameraObservation.Failure) {
        guard let attempt = practice.activeAttempt else { return }
        practice.receive(CameraObservation(attemptID: attempt.id, evidence: .unavailable(reason))) { _ in }
        invalidateRecognition()
        errorMessage = error.localizedDescription
        feedback = error.localizedDescription
    }

    private func invalidateRecognition() {
        recognitionGeneration += 1
        processingFrame = nil
        currentResultID = nil
        cameraProvider.frameHandler = nil
        practice.cancel()
        if isPreparing || isScanning { recognitionService?.stopSession() }
        isScanning = false
        isPreparing = false
        feedback = result == nil ? Texts.CameraPage.initialFeedback : feedback
    }

    func stop() {
        isStopping = false
        invalidateRecognition()
        cameraProvider.stop()
    }

    func stopBeforeTransition(completion: @escaping () -> Void) {
        guard !isStopping else { return }
        isStopping = true
        invalidateRecognition()
        let generation = recognitionGeneration
        cameraProvider.stop { [weak self] in
            guard let self, self.isStopping, self.recognitionGeneration == generation else { return }
            self.isStopping = false
            completion()
        }
    }

    // Check the ID at delivery time. SwiftUI may have queued this callback
    // before stop, retry, or the presentation of practice help.
    func submit(_ result: GestureRecognitionResult, onAccepted: (PracticeResult) -> Void) {
        guard isScanning, !isRecognitionPaused, result.id == currentResultID,
              let attempt = practice.activeAttempt else { return }
        let event = CameraObservation(attemptID: attempt.id, evidence: result.cameraEvidence)
        practice.receive(event, onAccepted: onAccepted)
    }

    func runFallbackRecognition() {
        guard let recognitionService, !isPreparing, !isRecognitionPaused, !isStopping else { return }

        isPreparing = true
        feedback = Texts.CameraPage.analyzing

        let generation = recognitionGeneration
        Task {
            let fallbackResult = await recognitionService.recognize(target: targetGesture)
            guard recognitionGeneration == generation else { return }
            isPreparing = false
            apply(fallbackResult)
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

private extension GestureRecognitionResult {
    var cameraEvidence: CameraObservation.Evidence {
        switch status {
        case .recognized:
            guard let candidate = GestureType(rawValue: gestureID) else {
                return .unknownClass(confidence: confidence)
            }
            return .detected(candidate, method: .pose, confidence: confidence)
        case .lowConfidence:
            // The legacy display label can be the requested target when
            // MediaPipe supplied no known class. Do not infer a candidate.
            return .uncertain(candidate: nil, confidence: confidence)
        case .notDetected:
            return .noDetection
        }
    }
}
