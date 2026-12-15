import SwiftUI
import LearningDomain
import LearningFeature

struct LearningNodeDestinationView: View {
    @EnvironmentObject private var app: AppViewModel
    @Environment(\.dismiss) private var dismiss
    let node: LearningNode
    let onComplete: () -> GamificationUpdate?

    var body: some View {
        switch app.destination(for: node) {
        case nil:
            ContentUnavailableView {
                Label(Texts.LearningFlowPage.locked, systemImage: "lock.fill")
            } description: {
                Text(Texts.LearningFlowPage.lockedNode)
            } actions: {
                Button(Texts.LearningFlowPage.close) { dismiss() }
            }
        case .theory(let blocks):
            LearningTheoryView(node: node, blocks: blocks, onComplete: onComplete)
        case .practice:
            LearningGesturePracticeView(
                node: node,
                recognition: app.container.makeRecognition(
                    node.gestureId ?? .hello, origin: .course(StepID(rawValue: node.id))
                )
            )
        case .quiz:
            LearningQuizStepView(node: node)
        case .checkpoint(let checkpoint):
            LearningCheckpointView(node: node, onComplete: onComplete, checkpoint: checkpoint)
        }
    }
}
