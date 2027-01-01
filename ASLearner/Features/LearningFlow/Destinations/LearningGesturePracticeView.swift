import LearningProgress
import PracticeFeature
import LearningFeature
import LearningDomain
import SwiftUI

private enum GesturePracticeCameraStopAction {
    case advance
    case dismiss
}

struct LearningGesturePracticeView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appViewModel: AppViewModel
    @StateObject private var session = LearningTaskSessionViewModel(pageCount: 3)
    @StateObject private var attempt: PracticeAttempt<LiveGestureRecognitionViewModel>
    @AccessibilityFocusState private var helpButtonFocused: Bool

    let node: LearningNode
    @State private var outcome: CourseOutcome?

    @State private var cameraStopRequest = 0
    @State private var pendingCameraStopAction: GesturePracticeCameraStopAction?
    @State private var isLeaving = false
    @State private var streakUpdate: DayStreakUpdate?
    @State private var canContinueAfterStreak = false
    @State private var didApplyCompletion = false

    init(
        node: LearningNode,
        recognition: @autoclosure @escaping () -> LiveGestureRecognitionViewModel
    ) {
        self.node = node
        _attempt = StateObject(wrappedValue: PracticeAttempt(recognition: recognition()))
    }

    var body: some View {
        let helpID = attempt.helpID

        ZStack {
            LiquidGlassBackground()
            animatedPageContent
        }
        .safeAreaInset(edge: .top) {
            LearningTaskProgressBar(progress: session.progress)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
        }
        .safeAreaInset(edge: .bottom) {
            if streakUpdate != nil {
                LearningTaskResultButton(
                    title: Texts.LearningFlowPage.continueButton,
                    isEnabled: canContinueAfterStreak
                ) {
                    dismiss()
                }
            } else if session.isResultPage, outcome?.skipped == true {
                LearningTaskResultButton(
                    title: didApplyCompletion ? Texts.LearningFlowPage.continueButton : Texts.LearningFlowPage.retrySave,
                    action: completeTask
                )
            } else if session.isResultPage {
                LearningTaskResultButton(
                    isEnabled: session.isShowingResultContent,
                    action: completeTask
                )
            } else {
                LearningTaskBottomControls(
                    referencePageID: session.currentPageIndex == 0 ? session.currentPageID : nil,
                    timeString: session.timeString,
                    elapsedSeconds: session.elapsedSeconds,
                    canMoveForward: canMoveForward && pendingCameraStopAction == nil,
                    close: {
                        requestCameraStop(.dismiss)
                    },
                    moveForward: advanceAfterCameraStops
                )
                .disabled(helpID != nil || pendingCameraStopAction != nil || isLeaving)
            }
        }
        .modifier(ProgressSaveAlert(retry: completeTask, allowsExit: true))
        .navigationTitle(node.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isPracticePage {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    PracticeHelpButton(recognition: attempt.recognition) {
                        guard canInteractWithPractice else { return }
                        attempt.openHelp()
                    }
                    .accessibilityFocused($helpButtonFocused)
                    .disabled(!canInteractWithPractice)

                    if outcome == nil {
                        SkipGestureToolbarButton(recognition: attempt.recognition, fallbackID: attempt.id) { skip in
                            guard canInteractWithPractice, outcome == nil else { return }
                            outcome = skip
                            requestCameraStop(.advance)
                            saveOutcome(skip)
                        }
                        .disabled(!canInteractWithPractice)
                    }
                }
            }
        }
        .sheet(isPresented: helpBinding(id: helpID), onDismiss: {
            guard let helpID, attempt.completeHelpDismissal(id: helpID) else { return }
            helpButtonFocused = canInteractWithPractice
        }) {
            if let helpID {
                PracticeHelpSheet(
                    reference: practiceReference,
                    cameraProvider: attempt.recognition.cameraProvider,
                    onStop: {
                        guard attempt.helpID == helpID, attempt.isPresentingHelp else { return }
                        attempt.recognition.stop()
                    },
                    onReturn: { attempt.requestHelpDismissal(id: helpID) }
                )
            }
        }
        .onAppear {
            session.startTimer()
        }
        .onDisappear {
            session.stopTimer()
        }
    }

    private var canMoveForward: Bool {
        switch session.currentPageIndex {
        case 0:
            true
        case 1:
            outcome != nil
        default:
            true
        }
    }

    private var gesture: GestureModel {
        appViewModel.gesture(for: node.gestureId ?? .hello)
    }

    private var isPracticePage: Bool {
        session.currentPageIndex == 1 && streakUpdate == nil
    }

    private var canInteractWithPractice: Bool {
        isPracticePage && !isLeaving && pendingCameraStopAction == nil && attempt.helpID == nil
    }

    private var practiceReference: LearningTaskReferencePage {
        .practice(node: node, gesture: gesture)
    }

    private func helpBinding(id: UUID?) -> Binding<Bool> {
        Binding(
            get: { attempt.helpID == id && attempt.isPresentingHelp },
            set: { presented in
                if !presented, let id {
                    attempt.requestHelpDismissal(id: id)
                }
            }
        )
    }

    private var animatedPageContent: some View {
        ZStack {
            ForEach([session.currentPageID], id: \.self) { _ in
                pageContent
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        )
                    )
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: session.currentPageID)
    }

    @ViewBuilder
    private var pageContent: some View {
        if isPracticePage {
            practicePage
        } else {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    if let streakUpdate {
                        LearningStreakCelebrationPage(update: streakUpdate) {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                canContinueAfterStreak = true
                            }
                        }
                    } else if session.currentPageIndex == 0 {
                        practiceReference
                    } else if outcome?.skipped == true {
                        SkippedPracticeResult(saved: didApplyCompletion)
                            .padding(.top, 40)
                    } else {
                        LearningTaskResultPage(
                            percent: session.resultPercentCounter,
                            isShowingContent: session.isShowingResultContent,
                            title: "Практика",
                            value: "\(rewardXP) XP",
                            timeString: session.timeString,
                            systemImage: "hand.raised.fill"
                        )
                    }
                }
                .frame(maxWidth: 680)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize, axes: [.vertical])
        }
    }

    private var rewardXP: Int {
        guard outcome?.skipped == false, !appViewModel.progress.completedLearningNodeIDs.contains(node.id) else { return 0 }
        return node.xpReward
    }

    private var practicePage: some View {
        LiveGestureCameraPanel(
            gesture: gesture,
            title: gesture.englishName,
            recognition: attempt.recognition,
            stopRequest: cameraStopRequest
        ) { result in
            guard canInteractWithPractice, outcome == nil, attempt.accepts(result, for: StepID(rawValue: node.id)) else { return }
            outcome = .accepted(result)
        } onStopCompleted: {
            performPendingCameraStopAction()
        }
        .disabled(!canInteractWithPractice)
    }

    private func advanceAfterCameraStops() {
        guard canMoveForward, pendingCameraStopAction == nil, attempt.helpID == nil, !isLeaving else { return }

        if session.currentPageIndex == 1 {
            requestCameraStop(.advance)
        } else {
            session.moveForward(canMoveForward: canMoveForward)
        }
    }

    private func requestCameraStop(_ action: GesturePracticeCameraStopAction) {
        guard pendingCameraStopAction == nil, attempt.helpID == nil, !isLeaving else { return }
        guard session.currentPageIndex == 1 else {
            perform(action)
            return
        }

        pendingCameraStopAction = action
        cameraStopRequest += 1
    }

    private func performPendingCameraStopAction() {
        guard let action = pendingCameraStopAction else { return }
        pendingCameraStopAction = nil
        perform(action)
    }

    private func perform(_ action: GesturePracticeCameraStopAction) {
        switch action {
        case .advance:
            session.moveForward(canMoveForward: canMoveForward)
        case .dismiss:
            isLeaving = true
            dismiss()
        }
    }

    private func completeTask() {
        guard !didApplyCompletion else {
            dismiss()
            return
        }

        guard let outcome else { return }
        saveOutcome(outcome)
    }

    private func saveOutcome(_ outcome: CourseOutcome) {
        let award = appViewModel.finishPractice(node, outcome: outcome)
        guard appViewModel.snapshot.attempts[outcome.id] != nil else { return }
        didApplyCompletion = true
        guard !outcome.skipped else { return }

        if let update = award?.streakUpdate {
            canContinueAfterStreak = false
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                streakUpdate = update
            }
        } else {
            dismiss()
        }
    }
}

private struct PracticeHelpButton: View {
    @ObservedObject var recognition: LiveGestureRecognitionViewModel
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "info.circle")
        }
        .accessibilityLabel(Texts.LearningFlowPage.showPracticeHelp)
        .disabled(recognition.isPreparing)
    }
}
