import CryptoKit
import Foundation
import LearningDomain
import Testing
@testable import ASLearner

@MainActor
struct AssessmentEvidenceTests {
    private let modelLabels: [(String, GestureType?)] = [
        ("None", nil), ("Closed_Fist", .yes), ("Open_Palm", .hello), ("Pointing_Up", nil),
        ("Thumb_Down", .bad), ("Thumb_Up", .good), ("Victory", nil), ("ILoveYou", .iLoveYou)
    ]

    @Test func auditedModelAndPrototypeAliasesStayInSync() throws {
        let configuration = GestureRecognitionConfiguration.mediaPipeDefault
        let url = try #require(Bundle.main.url(
            forResource: configuration.modelResourceName,
            withExtension: configuration.modelResourceExtension
        ))
        let task = try Data(contentsOf: url, options: .mappedIfSafe)
        let digest = SHA256.hash(data: task).map { String(format: "%02x", $0) }.joined()
        // Re-audit the nested labels.txt in KAN-24 when changing the task.
        #expect(digest == "97952348cf6a6a4915c2ea1496b4b37ebabc50cbbf80571435643c455f2b0482")
        #expect(configuration.numHands == 1)

        for (label, alias) in modelLabels {
            #expect(GestureRecognitionResultMapper.gestureType(for: label) == alias)
        }
    }

    @Test func cannedPosesCannotRecognizeAnyMayaExample() throws {
        let signs = GestureRepository.gestures
        try #require(signs.count == 50)
        #expect(Set(signs.map(\.type)) == Set(GestureType.allCases.filter(\.isSlovo)))
        for sign in signs {
            let labels = modelLabels.map { $0.0 } + [sign.id, sign.russianName]
            for label in labels {
                let result = GestureRecognitionResultMapper.result(label: label, confidence: 1, target: sign.type)
                #expect(result.status != .recognized, "Unexpected match for \(sign.id) from \(label)")
            }
        }
        // With no target the fallback display ID must not turn an unknown class into a detection.
        for label in ["Pointing_Up", "Victory", "slovo-900"] {
            let result = GestureRecognitionResultMapper.result(label: label, confidence: 1, target: nil)
            #expect(result.status != .recognized)
        }
    }

    @Test func noFrameCannotSimulateARecognition() async {
        let services: [any GestureRecognitionServiceProtocol] = [
            MediaPipeGestureRecognitionService(), MockGestureRecognitionService()
        ]
        for sign in GestureType.allCases {
            for service in services {
                let result = await service.recognize(target: sign)
                #expect(result.status == .notDetected)
                #expect(result.confidence == 0)
            }
        }
    }

    @Test func shippedProvidersExposeNoAssessorEvenWithAReportForAnotherMethod() throws {
        let services: [any GestureRecognitionServiceProtocol] = [
            MediaPipeGestureRecognitionService(), MockGestureRecognitionService()
        ]
        for sign in GestureType.allCases {
            // Synthetic approvals isolate runtime availability from reference review.
            let kind = EvidenceKind.motion
            let reference = try #require(SignReview.Reference(
                sign: sign, source: "fixture", revision: "v1", meaning: "fixture meaning",
                movement: "fixture action", acceptedVariants: ["fixture form"],
                approval: "fixture approval", requiredEvidence: kind
            ))
            let other = try #require(SignReview.Assessor(version: "fixture-only-v1", evidence: kind))
            let validation = try #require(SignReview.Validation(
                reference: reference, assessor: other, report: "fixture report"
            ))
            let review = SignReview(decisions: [.approved(reference)], validations: [validation])
            #expect(review.lessons(for: [sign], using: other) == [.assessable(validation)])
            #expect(GestureRepository.review.lessons(for: [sign], using: other).isEmpty)
            for service in services {
                let available = service.assessor(for: sign)
                #expect(available == nil)
                #expect(review.lessons(for: [sign], using: available) == [.rehearsal(reference)])
            }
        }
    }

    @Test func aSequenceOfConfidentPosesCannotSatisfyAMotionAttempt() {
        // Even a hypothetical pose classifier returning the correct Slovo ID lacks motion evidence.
        let attempt = ExerciseAttempt(origin: .dictionary, target: .rslBook, requiredEvidence: .motion)
        for _ in 0..<5 {
            let event = CameraObservation(
                attemptID: attempt.id, evidence: .detected(attempt.target, method: .pose, confidence: 1)
            )
            #expect(PracticeResult(attempt: attempt, outcome: .assessed(.accepted, event)) == nil)
        }
    }

    @Test func syntheticVerticalTrajectoryProbe() {
        // Experiment only. Five samples at 200 ms intervals, up-positive
        // displacement in palm widths. Never emits a sign or a grade.
        func risesAndReturns(_ y: [Double]) -> Bool {
            guard y.count == 5, y.allSatisfy(\.isFinite) else { return false }
            return y[1] - y[0] >= 0.25 && y[2] - y[1] >= 0.25
                && y[2] - y[3] >= 0.25 && y[3] - y[4] >= 0.25
                && abs(y[4] - y[0]) <= 0.1
        }

        #expect(risesAndReturns([0, 0.25, 0.5, 0.25, 0]))
        #expect(!risesAndReturns([0, 0, 0, 0, 0]))
        #expect(!risesAndReturns([0, 0.02, 0.04, -0.03, 0]))
        #expect(!risesAndReturns([0, 0, 1, 0, 0]))
        #expect(!risesAndReturns([0, 0.25, 0.5, 0.75, 1]))
        #expect(!risesAndReturns([0, -0.25, -0.5, -0.25, 0]))
        #expect(!risesAndReturns([0, 0.25, 1, 0.5, 0.25]))
        #expect(!risesAndReturns([0, 0.25, .infinity, 0.25, 0]))
        #expect(!risesAndReturns([0, 0.25, 0.5, 0.25]))

        // Counterexample. A faster rise and return between ticks is invisible.
        let fast = [0.0, 0.5, 0, 0, 0, 0, 0, 0, 0]
        let sampled = stride(from: 0, to: fast.count, by: 2).map { fast[$0] }
        #expect(sampled == [0, 0, 0, 0, 0])
        #expect(!risesAndReturns(sampled))
    }
}
