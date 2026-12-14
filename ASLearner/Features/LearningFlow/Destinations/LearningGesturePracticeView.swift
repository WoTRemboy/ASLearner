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
    @StateObject private var attempt: PracticeAttempt
    @AccessibilityFocusState private var helpButtonFocused: Bool

    let node: LearningNode
    let onComplete: () -> DayStreakUpdate?

    @State private var didRecognizeGesture = false
    @State private var cameraStopRequest = 0
    @State private var pendingCameraStopAction: GesturePracticeCameraStopAction?
    @State private var isLeaving = false
    @State private var streakUpdate: DayStreakUpdate?
    @State private var canContinueAfterStreak = false
    @State private var didApplyCompletion = false

    init(node: LearningNode, onComplete: @escaping () -> DayStreakUpdate?) {
        self.node = node
        self.onComplete = onComplete
        _attempt = StateObject(wrappedValue: PracticeAttempt(
            recognition: LiveGestureRecognitionViewModel(targetGesture: node.gestureId ?? .hello)
        ))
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

                    if !didRecognizeGesture {
                        SkipGestureToolbarButton {
                            guard canInteractWithPractice else { return }
                            withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                                didRecognizeGesture = true
                            }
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
            didRecognizeGesture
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
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                if let streakUpdate {
                    LearningStreakCelebrationPage(update: streakUpdate) {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                            canContinueAfterStreak = true
                        }
                    }
                } else {
                    switch session.currentPageIndex {
                case 0:
                    practiceReference
                case 1:
                    practicePage
                default:
                    LearningTaskResultPage(
                        percent: session.resultPercentCounter,
                        isShowingContent: session.isShowingResultContent,
                        title: "Практика",
                        value: "\(node.xpReward) XP",
                        timeString: session.timeString,
                        systemImage: "hand.raised.fill"
                    )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize, axes: [.vertical])
    }

    private var practicePage: some View {
        VStack(alignment: .leading, spacing: 22) {
            LiveGestureCameraPanel(
                gesture: gesture,
                recognitionViewModel: attempt.recognition,
                stopRequest: cameraStopRequest
            ) {
                guard canInteractWithPractice else { return }
                didRecognizeGesture = true
            } onStopCompleted: {
                performPendingCameraStopAction()
            }
            .disabled(!canInteractWithPractice)

            VStack(alignment: .leading, spacing: 10) {
                Text(gesture.englishName)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(LiquidGlassTheme.foreground)

                if Image.GestureScheme.assetName(for: gesture.type) != nil {
                    GestureSchemeImageView(gesture: gesture.type, widthRatio: 0.62, maxSide: 280)
                        .padding(.vertical, 6)
                }

                Text(gesture.executionDescription)
                    .font(.title3)
                    .fontWeight(.medium)
                    .lineSpacing(4)
                    .foregroundStyle(LiquidGlassTheme.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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

        didApplyCompletion = true

        if let update = onComplete() {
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
