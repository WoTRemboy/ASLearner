import AVFoundation
import Combine
import Foundation
import LearningDomain
import PracticeFeature
import SwiftUI

@MainActor
final class LiveGestureRecognitionViewModel: ObservableObject {
    let cameraProvider: CameraFrameProvider
    let practice: PracticeSession

    @Published private(set) var result: GestureRecognitionResult?
    @Published private(set) var feedback = Texts.CameraPage.initialFeedback
    @Published private(set) var errorMessage: String?

    private let targetGesture: GestureType
    private let startCamera: @MainActor (CameraFrameProvider) -> Void
    private var recognitionService: GestureRecognitionServiceProtocol?
    private var practiceUpdates: AnyCancellable?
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
        self.practiceUpdates = practice.objectWillChange.sink { [weak self] in
            self?.objectWillChange.send()
        }
    }

    var cameraSession: AVCaptureSession {
        cameraProvider.session
    }

    var isScanning: Bool {
        if case .scanning = practice.phase { return true }
        return false
    }

    var isPreparing: Bool {
        if case .preparing = practice.phase { return true }
        return false
    }

    var actionTitle: String {
        switch practice.phase {
        case .idle: Texts.CameraPage.startLiveRecognition
        case .preparing, .scanning: Texts.CameraPage.stopRecognition
        case .failed: Texts.CameraPage.retry
        }
    }

    var previewTitle: String {
        switch practice.phase {
        case .idle: Texts.CameraPage.cameraOff
        case .preparing: Texts.CameraPage.preparingCamera
        case .scanning: Texts.CameraPage.cameraRunning
        case .failed: Texts.CameraPage.cameraUnavailable
        }
    }

    func configure(service: GestureRecognitionServiceProtocol) {
        guard recognitionService == nil else { return }

        recognitionService = service
    }

    func updateActivity(_ phase: ScenePhase) {
        cameraProvider.setActive(phase == .active)
        guard phase != .active, practice.activeAttempt != nil else { return }
        // The permission prompt itself can take focus. No camera can start
        // underneath it, and entering the background cancels even this request.
        if phase == .inactive && cameraProvider.isAwaitingPermission { return }
        fail(CameraFrameProviderError.interrupted)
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
        practice.activeAttempt == nil ? start() : stop()
    }

    func start() {
        guard let recognitionService, cameraProvider.isActive, !isRecognitionPaused,
              practice.activeAttempt == nil, !isStopping else { return }

        recognitionGeneration += 1
        let generation = recognitionGeneration
        let attempt = practice.begin()
        result = nil
        errorMessage = nil
        feedback = Texts.CameraPage.preparingCamera

        Task { [weak self] in
            guard let self, recognitionGeneration == generation else { return }
            do {
                try await recognitionService.startSession(target: targetGesture)
                guard recognitionGeneration == generation else { return }
                cameraProvider.onReady = { [weak self] in
                    guard let self, self.recognitionGeneration == generation,
                          self.isPreparing, self.cameraProvider.isActive else { return }
                    self.practice.cameraReady(for: attempt)
                    if generation > 1 { self.nextFrameAt = .now }
                    self.feedback = Texts.CameraPage.liveAnalyzing
                }
                cameraProvider.onFailure = { [weak self] error in
                    guard let self, self.recognitionGeneration == generation else { return }
                    self.fail(error)
                }
                cameraProvider.frameHandler = makeFrameHandler(generation: generation)
                startCamera(cameraProvider)
            } catch {
                guard recognitionGeneration == generation else { return }
                fail(error)
            }
        }
    }

    private func makeFrameHandler(generation: Int) -> CameraFrameHandler {
        { [weak self] sampleBuffer, receivedAt in
            guard let self, self.recognitionGeneration == generation else { return }
            self.handle(sampleBuffer: sampleBuffer, receivedAt: receivedAt)
        }
    }

    private func fail(_ error: Error) {
        guard practice.activeAttempt != nil else { return }
        let reason: CameraObservation.Failure
        switch error as? CameraFrameProviderError {
        case .permissionDenied: reason = .denied
        case .restricted: reason = .restricted
        case .interrupted, .multitaskingUnavailable: reason = .interrupted
        default: reason = .unavailable
        }
        invalidateRecognition(failure: reason)
        cameraProvider.stop()
        errorMessage = error.localizedDescription
        feedback = error.localizedDescription
    }

    private func invalidateRecognition(failure: CameraObservation.Failure? = nil) {
        recognitionGeneration += 1
        processingFrame = nil
        nextFrameAt = nil
        currentResultID = nil
        result = nil
        cameraProvider.frameHandler = nil
        cameraProvider.onReady = nil
        cameraProvider.onFailure = nil
        guard let attempt = practice.activeAttempt else { return }
        if let failure {
            practice.receive(CameraObservation(attemptID: attempt.id, evidence: .unavailable(failure))) { _ in }
        } else {
            practice.cancel()
        }
        recognitionService?.stopSession()
        feedback = Texts.CameraPage.initialFeedback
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
