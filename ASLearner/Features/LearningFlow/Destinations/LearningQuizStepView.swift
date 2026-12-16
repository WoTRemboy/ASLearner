import LearningDomain
import LearningFeature
import SwiftUI

private enum QuizCameraStopAction {
    case advance
    case dismiss
}

struct LearningQuizStepView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appViewModel: AppViewModel
    @StateObject private var viewModel: LearningQuizSessionViewModel
    @State private var generation = 0
    @State private var cameraStopRequest = 0
    @State private var pendingCameraStopAction: QuizCameraStopAction?
    @State private var streakUpdate: DayStreakUpdate?
    @State private var canContinueAfterStreak = false
    @State private var didApplyCompletion = false
    @State private var submissionID = UUID()
    @State private var outcome: CourseOutcome?

    let node: LearningNode

    init(node: LearningNode) {
        self.node = node
        self._viewModel = StateObject(wrappedValue: LearningQuizSessionViewModel(node: node))
    }

    var body: some View {
        ZStack {
            LiquidGlassBackground()

            animatedPageContent
        }
        .safeAreaInset(edge: .top) {
            if !viewModel.questions.isEmpty {
                LearningTaskProgressBar(progress: viewModel.progress)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if viewModel.questions.isEmpty {
                EmptyView()
            } else if streakUpdate != nil {
                LearningTaskResultButton(
                    title: Texts.LearningFlowPage.continueButton,
                    isEnabled: canContinueAfterStreak
                ) {
                    dismiss()
                }
            } else if viewModel.isResultPage {
                LearningTaskResultButton(
                    isEnabled: viewModel.isShowingResultContent,
                    action: completeTask
                )
            } else {
                LearningTaskBottomControls(
                    referencePageID: nil,
                    timeString: viewModel.timeString,
                    elapsedSeconds: viewModel.elapsedSeconds,
                    canMoveForward: viewModel.canMoveForward && pendingCameraStopAction == nil,
                    close: {
                        requestCameraStop(.dismiss)
                    },
                    moveForward: advanceAfterCameraStops
                )
            }
        }
        .toolbar {
            if viewModel.isGeneratingQuestions {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Texts.LearningFlowPage.close)
                }
            }
            if shouldShowSkipButton {
                ToolbarItem(placement: .topBarTrailing) {
                    SkipGestureToolbarButton {
                        guard outcome == nil, pendingCameraStopAction == nil else { return }
                        outcome = .skipped(submissionID)
                        viewModel.completePractice()
                        requestCameraStop(.advance)
                    }
                }
            }

            if !viewModel.questions.isEmpty {
                ToolbarItem {
                    LearningQuizScoreView(score: viewModel.quizScore)
                }
            }
        }
        .modifier(ProgressSaveAlert(retry: completeTask, allowsExit: true))
        .navigationTitle(node.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: generation) {
            await viewModel.generateQuestions(
                service: appViewModel.container.quizGenerationService,
                gestures: appViewModel.gestures,
                context: appViewModel.quizGenerationContext
            )
            guard !Task.isCancelled else { return }
            viewModel.startTimer()
        }
        .onDisappear {
            viewModel.stopTimer()
        }
    }

    private var shouldShowSkipButton: Bool {
        viewModel.currentPage == .practice && !viewModel.didPractice && streakUpdate == nil
    }

    @ViewBuilder
    private var animatedPageContent: some View {
        ZStack {
            if viewModel.isGeneratingQuestions {
                ScrollView(showsIndicators: false) {
                    QuizGenerationProgressView(
                        progress: viewModel.generationProgress,
                        currentStep: viewModel.currentGenerationStep,
                        steps: QuizGenerationProgressView.defaultSteps
                    )
                    .padding(.horizontal, 20)
                }
                .scrollBounceBehavior(.basedOnSize)
                .transition(.blurReplace.combined(with: .opacity))
            } else {
                ForEach([viewModel.currentPage], id: \.id) { page in
                    pageContent(for: page)
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .leading).combined(with: .opacity)
                            )
                        )
                }
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: viewModel.currentPage.id)
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: viewModel.isGeneratingQuestions)
    }

    @ViewBuilder
    private func pageContent(for page: LearningQuizPage) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                if let streakUpdate {
                    LearningStreakCelebrationPage(update: streakUpdate) {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                            canContinueAfterStreak = true
                        }
                    }
                } else {
                    switch page {
                    case .generating:
                        EmptyView()
                    case .unavailable:
                        QuizUnavailableView { generation += 1 }
                    case .practice:
                        LearningQuizPracticePage(
                            node: node,
                            gesture: appViewModel.gesture(for: node.gestureId ?? .hello),
                            stopRequest: cameraStopRequest,
                            submissionID: submissionID,
                            onAccepted: { result in
                                guard outcome == nil else { return }
                                outcome = .accepted(result)
                                viewModel.completePractice()
                            }
                        ) {
                            performPendingCameraStopAction()
                        }
                    case .question(let question):
                        LearningQuizQuestionPage(question: question, viewModel: viewModel)
                    case .result:
                        LearningQuizResultPage(viewModel: viewModel, node: node)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize, axes: [.vertical])
    }

    private func advanceAfterCameraStops() {
        guard viewModel.canMoveForward, pendingCameraStopAction == nil else { return }

        if viewModel.currentPage == .practice {
            requestCameraStop(.advance)
        } else {
            viewModel.moveForward()
        }
    }

    private func requestCameraStop(_ action: QuizCameraStopAction) {
        guard pendingCameraStopAction == nil else { return }
        guard viewModel.currentPage == .practice else {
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

    private func perform(_ action: QuizCameraStopAction) {
        switch action {
        case .advance:
            viewModel.moveForward()
        case .dismiss:
            dismiss()
        }
    }

    private func completeTask() {
        guard !didApplyCompletion else {
            dismiss()
            return
        }

        guard viewModel.isResultPage, let outcome else { return }
        let reward = appViewModel.finishQuiz(
            node, submissionID: submissionID, questions: viewModel.questions,
            selectedAnswers: viewModel.selectedAnswers, outcome: outcome
        )
        guard appViewModel.snapshot.attempts[outcome.id] != nil else { return }
        didApplyCompletion = true
        if let update = reward?.streakUpdate {
            canContinueAfterStreak = false
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                streakUpdate = update
            }
        } else {
            dismiss()
        }
    }
}

private struct LearningQuizScoreView: View {
    let score: Int

    var body: some View {
        Text("Счёт: \(score)")
            .font(.headline)
            .contentTransition(.numericText(value: Double(score)))
            .frame(minWidth: 92)
    }
}

private struct LearningQuizPracticePage: View {
    @EnvironmentObject private var app: AppViewModel
    let node: LearningNode
    let gesture: GestureModel
    let stopRequest: Int
    let submissionID: UUID
    let onAccepted: (PracticeResult) -> Void
    let onStopCompleted: () -> Void

    var body: some View {
        LiveGestureCameraPanel(
            gesture: gesture,
            title: "Выполните «\(gesture.englishName)»",
            recognition: app.container.makeRecognition(
                gesture.type, origin: .quiz(QuizSubmissionID(step: StepID(rawValue: node.id), id: submissionID))
            ),
            stopRequest: stopRequest
        ) { result in
            onAccepted(result)
        } onStopCompleted: {
            onStopCompleted()
        }
    }
}

private struct LearningQuizQuestionPage: View {
    let question: QuizQuestion
    @ObservedObject var viewModel: LearningQuizSessionViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 40) {
            LearningQuizQuestionTitle(question: question)

            GlassEffectContainer {
                LazyVStack(spacing: 16) {
                    ForEach(question.answers) { answer in
                        LearningQuizOptionView(question: question, answer: answer, viewModel: viewModel)
                    }
                }
            }
        }
    }
}

private struct LearningQuizQuestionTitle: View {
    let question: QuizQuestion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(question.type.title)
                .font(.title)
                .fontWeight(.semibold)
                .foregroundStyle(LiquidGlassTheme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(question.prompt)
                .font(.title2)
                .foregroundStyle(LiquidGlassTheme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

        }
    }
}

private struct LearningQuizOptionView: View {
    let question: QuizQuestion
    let answer: QuizAnswer
    @ObservedObject var viewModel: LearningQuizSessionViewModel
    @Namespace private var namespace

    var body: some View {
        GlassEffectContainer {
            VStack(spacing: 5) {
                optionButton

                if viewModel.showExplanation(for: answer, question: question) {
                    explanationView
                }
            }
        }
    }

    private var optionButton: some View {
        Text(answer.title)
            .font(.title3)
            .padding()
            .frame(maxWidth: .infinity)
            .contentShape(.capsule)
            .multilineTextAlignment(.center)
            .glassEffect(.regular.interactive().tint(viewModel.answerTint(answer, for: question)))
            .glassEffectID("learning-quiz-option", in: namespace)
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: viewModel.selectedAnswers[question.id])
            .onTapGesture {
                viewModel.select(answer, for: question)
            }
            .sensoryFeedback(answer.isCorrect ? .impact : .warning, trigger: viewModel.selectedAnswers[question.id] == answer)
    }

    private var explanationView: some View {
        Text(question.hint)
            .font(.body)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .foregroundStyle(LiquidGlassTheme.foreground)
            .glassEffect(.regular.tint(LiquidGlassTheme.secondaryAccent.opacity(0.24)), in: .rect(cornerRadius: 16))
            .glassEffectID("learning-quiz-explanation", in: namespace)
            .padding(.horizontal)
            .transition(.blurReplace)
    }
}

private struct LearningQuizResultPage: View {
    @ObservedObject var viewModel: LearningQuizSessionViewModel
    let node: LearningNode
    @Namespace private var namespace

    var body: some View {
        VStack(spacing: 40) {
            Spacer(minLength: 12)

            Text("\(viewModel.resultPercentCounter)\(viewModel.isShowingResultContent ? "%" : "")")
                .font(.system(size: 132, weight: .heavy, design: .rounded))
                .minimumScaleFactor(0.62)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .foregroundStyle(LiquidGlassTheme.mutedForeground.opacity(0.48))
                .contentTransition(.numericText(value: Double(viewModel.resultPercentCounter)))

            if viewModel.isShowingResultContent {
                resultDetails
                    .transition(.blurReplace)
            }

            Spacer(minLength: 12)
        }
        .frame(maxWidth: .infinity, minHeight: 540)
    }

    private var resultDetails: some View {
        GlassEffectContainer {
            HStack(spacing: 12) {
                resultPill(
                    title: "Счёт",
                    value: "\(viewModel.quizScore)",
                    systemImage: "bolt.fill",
                    tint: LiquidGlassTheme.warning,
                    glassID: "learning-quiz-result-score"
                )

                resultPill(
                    title: "Время",
                    value: viewModel.timeString,
                    systemImage: "timer",
                    tint: LiquidGlassTheme.accent,
                    glassID: "learning-quiz-result-time"
                )
            }
        }
    }

    private func resultPill(title: String, value: String, systemImage: String, tint: Color, glassID: String) -> some View {
        VStack(spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(Font.caption(.semibold))
                .foregroundStyle(tint)

            Text(value)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(LiquidGlassTheme.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .padding()
        .glassEffect(.regular.interactive().tint(tint.opacity(0.18)), in: .rect(cornerRadius: 24))
        .glassEffectID(glassID, in: namespace)
    }
}
