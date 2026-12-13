import Testing
@testable import ASLearner

@MainActor
struct GestureRecognitionTests {
    @Test func matchingLabelRespectsBothThresholds() {
        func status(_ confidence: Double) -> RecognitionStatus {
            GestureRecognitionResultMapper.result(label: "Yes", confidence: confidence, target: .yes).status
        }

        #expect(status(0.44) == .notDetected)
        #expect(status(0.45) == .lowConfidence)
        #expect(status(0.74) == .lowConfidence)
        #expect(status(0.75) == .recognized)
    }

    @Test func highConfidenceDoesNotOverrideTheTarget() {
        for label in ["no", "unknown"] {
            let result = GestureRecognitionResultMapper.result(label: label, confidence: 1, target: .yes)
            #expect(result.status != .recognized)
        }
    }

    @Test func absentDetectionCannotCompletePractice() {
        for label in [nil, " NONE "] {
            let result = GestureRecognitionResultMapper.result(label: label, confidence: 1, target: .yes)
            #expect(result.status == .notDetected)
        }
    }
}
