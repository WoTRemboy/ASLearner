import SwiftUI
import LearningDomain
import LearningFeature

struct LearningNodeDestinationView: View {
    @EnvironmentObject private var app: AppViewModel
    let node: LearningNode
    let onComplete: () -> DayStreakUpdate?

    var body: some View {
        switch app.destination(for: node) {
        case .theory(let blocks):
            LearningTheoryView(node: node, blocks: blocks, onComplete: onComplete)
        case .practice:
            LearningGesturePracticeView(
                node: node,
                recognition: app.container.makeRecognition(
                    node.gestureId ?? .hello, origin: .course(StepID(rawValue: node.id))
                ),
                onComplete: onComplete
            )
        case .quiz:
            LearningQuizStepView(node: node, onComplete: onComplete)
        case .checkpoint(let checkpoint):
            LearningCheckpointView(node: node, onComplete: onComplete, checkpoint: checkpoint)
        }
    }
}
