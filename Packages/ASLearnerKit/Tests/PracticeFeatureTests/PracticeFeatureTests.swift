import LearningDomain
import PracticeFeature
import Testing

@MainActor
struct PracticeFeatureTests {
    private let step = StepID(rawValue: "basic-03-quiz-yes")
    private let match = CameraObservation.Evidence.detected(.yes, method: .pose, confidence: 0.9)

    @Test("Denied access ends the attempt, retry keeps the quiz key and rejects old callbacks")
    func denialAndRetry() {
        let origin = ExerciseAttempt.Origin.quiz(QuizSubmissionID(step: step))
        let session = PracticeSession(origin: origin, target: .yes, requiredEvidence: .pose, threshold: 0.9)
        let first = session.begin()
        var results: [PracticeResult] = []
        let denial = CameraObservation(attemptID: first.id, evidence: .unavailable(.denied))
        session.receive(denial) { results.append($0) }
        #expect(session.failure == .denied)
        #expect(session.activeAttempt == nil)
        #expect(results.isEmpty)

        let retry = session.begin()
        #expect(retry.origin == origin)
        #expect(retry.id != first.id)
        session.receive(denial) { results.append($0) }
        session.receive(CameraObservation(attemptID: first.id, evidence: match)) { results.append($0) }
        #expect(session.failure == nil)
        #expect(session.observation == nil)
        #expect(results.isEmpty)
        session.cameraReady(for: retry)
        let event = CameraObservation(attemptID: retry.id, evidence: match)
        session.receive(event) { results.append($0) }
        #expect(results.count == 1)
        #expect(results.first?.attempt == retry)
        #expect(results.first?.outcome == .assessed(.accepted, event))
    }

    @Test("Cancellation is distinct from skip and blocks later observations")
    func cancellation() {
        let session = PracticeSession(origin: .course(step), target: .yes, requiredEvidence: .pose, threshold: 0.9)
        let attempt = session.begin()
        let cancelled = session.cancel()
        #expect(cancelled?.outcome == .cancelled)
        #expect(cancelled?.attempt == attempt)
        #expect(session.cancel() == nil)
        session.receive(CameraObservation(attemptID: attempt.id, evidence: match)) { _ in
            Issue.record("Cancelled practice received credit")
        }
        #expect(session.accepted == nil)
        #expect(session.observation == nil)
    }

    @Test("Setup is cancellable and only a ready camera for this attempt can provide evidence")
    func pendingCapture() {
        let session = PracticeSession(origin: .course(step), target: .yes, requiredEvidence: .pose, threshold: 0.9)
        #expect(session.phase == .idle)
        let first = session.begin()
        #expect(session.phase == .preparing(first))
        session.receive(CameraObservation(attemptID: first.id, evidence: match)) { _ in
            Issue.record("A frame before camera readiness cannot earn credit")
        }
        #expect(session.observation == nil)
        #expect(session.cancel()?.outcome == .cancelled)
        session.cameraReady(for: first)
        #expect(session.phase == .idle)

        let retry = session.begin()
        session.cameraReady(for: first)
        #expect(session.phase == .preparing(retry))
        session.cameraReady(for: retry)
        #expect(session.phase == .scanning(retry))
        let interruption = CameraObservation(attemptID: retry.id, evidence: .unavailable(.interrupted))
        session.receive(interruption) { _ in Issue.record("Unexpected credit") }
        session.cameraReady(for: retry)
        session.receive(CameraObservation(attemptID: retry.id, evidence: match)) { _ in
            Issue.record("A frame after interruption cannot earn credit")
        }
        #expect(session.phase == .failed(.interrupted))
        #expect(session.observation == nil)
        #expect(session.accepted == nil)
    }

    @Test("Only current, matching evidence at the configured threshold can pass, once per presentation")
    func dictionaryAcceptance() {
        let session = PracticeSession(origin: .dictionary, target: .yes, requiredEvidence: .pose, threshold: 0.9)
        let attempt = session.begin()
        session.cameraReady(for: attempt)
        var results: [PracticeResult] = []
        let rejected: [CameraObservation.Evidence] = [
            .noDetection, .unknownClass(confidence: 1), .uncertain(candidate: .yes, confidence: 0.99),
            .detected(.no, method: .pose, confidence: 0.99),
            .detected(.yes, method: .motion, confidence: 1),
            .detected(.yes, method: .pose, confidence: 0.899),
            .detected(.yes, method: .pose, confidence: 1.1)
        ]
        for evidence in rejected {
            let event = CameraObservation(attemptID: attempt.id, evidence: evidence)
            session.receive(event) { results.append($0) }
            #expect(session.observation == event)
            #expect(session.accepted == nil)
        }
        #expect(results.isEmpty)

        let event = CameraObservation(attemptID: attempt.id, evidence: match)
        session.receive(event) { results.append($0) }
        session.receive(event) { results.append($0) }
        #expect(session.cancel() == nil)
        let retry = session.begin()
        session.cameraReady(for: retry)
        session.receive(CameraObservation(attemptID: retry.id, evidence: match)) { results.append($0) }
        #expect(results.count == 1)
        #expect(results.first?.attempt == attempt)
        #expect(session.accepted == results.first)
    }
}
