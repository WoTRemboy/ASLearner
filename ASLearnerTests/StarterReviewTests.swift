import LearningDomain
import Testing
@testable import ASLearner

@MainActor
struct StarterReviewTests {
    @Test func provisionalInventoryIsAvailableWithoutAssumingPublicationApproval() {
        let inventory: [GestureType] = [
            .yes, .no, .hello, .thankYou, .please, .help, .good, .bad, .iLoveYou, .learn
        ]
        #expect(GestureRepository.gestures.map(\.id) == inventory.map(\.id))
        let review = SignReview(decisions: inventory.map(SignReview.Decision.pending))
        for lesson in GestureRepository.lessons {
            #expect(!lesson.gestureTypes.isEmpty)
            #expect(Set(lesson.gestureTypes).isSubset(of: Set(inventory)))
            #expect(review.lessons(for: lesson.gestureTypes).isEmpty)
        }
    }
}
