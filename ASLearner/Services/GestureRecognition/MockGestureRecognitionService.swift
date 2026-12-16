import LearningDomain

struct MockGestureRecognitionService: GestureRecognitionServiceProtocol {
    func recognize(target: GestureType?) async -> GestureRecognitionResult {
        // Without a frame the fallback has no observation to report.
        GestureRecognitionResultMapper.result(label: nil, confidence: 0, target: target)
    }
}
