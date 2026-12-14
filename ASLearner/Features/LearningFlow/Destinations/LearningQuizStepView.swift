import LearningDomain
import SwiftUI

private enum QuizCameraStopAction {
    case advance
    case dismiss
}

struct LearningQuizStepView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appViewModel: AppViewModel
    @StateObject private var viewModel: LearningQuizSessionViewModel
    @State private var cameraStopRequest = 0
    @State private var pendingCameraStopAction: QuizCameraStopAction?
    @State private var streakUpdate: DayStreakUpdate?
    @State private var canContinueAfterStreak = false
    @State private var didApplyCompletion = false

    let node: LearningNode
    let onComplete: () -> DayStreakUpdate?

    init(node: LearningNode, onComplete: @escaping () -> DayStreakUpdate?) {
        self.node = node
        self.onComplete = onComplete
        self._viewModel = StateObject(wrappedValue: LearningQuizSessionViewModel(node: node))
    }

    var body: some View {
        ZStack {
            LiquidGlassBackground()

            animatedPageContent
        }
        .safeAreaInset(edge: .top) {
            if !viewModel.isGeneratingQuestions {
                LearningTaskProgressBar(progress: viewModel.progress)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if viewModel.isGeneratingQuestions {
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
                    referencePageID: referencePageID,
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
            if shouldShowSkipButton {
                ToolbarItem(placement: .topBarTrailing) {
                    SkipGestureToolbarButton {
                        viewModel.simulatePractice()
                    }
                }
            }

            if !viewModel.isGeneratingQuestions {
                ToolbarItem {
                    LearningQuizScoreView(score: viewModel.quizScore)
                }
            }
        }
        .navigationTitle(node.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Task {
                await viewModel.generateQuestions(
                    service: appViewModel.container.quizGenerationService,
                    gestures: appViewModel.gestures,
                    context: appViewModel.quizGenerationContext
                )
                viewModel.startTimer()
            }
        }
        .onDisappear {
            viewModel.stopTimer()
        }
    }

    private var referencePageID: String? {
        guard case .theory = viewModel.currentPage else { return nil }
        return viewModel.currentPage.id
    }

    private var shouldShowSkipButton: Bool {
        viewModel.currentPage == .practice && !viewModel.didPractice && streakUpdate == nil
    }

    @ViewBuilder
    private var animatedPageContent: some View {
        ZStack {
            if viewModel.isGeneratingQuestions {
                QuizGenerationProgressView(
                    progress: viewModel.generationProgress,
                    currentStep: viewModel.currentGenerationStep,
                    steps: QuizGenerationProgressView.defaultSteps
                )
                .padding(.horizontal, 20)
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
                case .theory(let card):
                    LearningQuizTheoryPage(card: card, node: node)
                case .practice:
                    LearningQuizPracticePage(
                        viewModel: viewModel,
                        node: node,
                        stopRequest: cameraStopRequest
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

        didApplyCompletion = true
        appViewModel.recordQuizAttempt(questions: viewModel.questions, selectedAnswers: viewModel.selectedAnswers)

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

private struct LearningQuizScoreView: View {
    let score: Int

    var body: some View {
        Text("Счёт: \(score)")
            .font(.headline)
            .contentTransition(.numericText(value: Double(score)))
            .frame(minWidth: 92)
    }
}

private struct LearningQuizTheoryPage: View {
    let card: LearningQuizTheoryCard
    let node: LearningNode

    var body: some View {
        LearningTaskReferencePage(
            node: node,
            symbolName: card.symbolName,
            title: card.title,
            text: card.text,
            notes: card.notes
        )
    }
}

private struct LearningQuizPracticePage: View {
    @ObservedObject var viewModel: LearningQuizSessionViewModel
    let node: LearningNode
    let stopRequest: Int
    let onStopCompleted: () -> Void

    private var gesture: GestureModel {
        node.gestureId.map { GestureRepository.gesture(for: $0) } ?? GestureRepository.gesture(for: .hello)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            LiveGestureCameraPanel(
                gesture: gesture,
                stopRequest: stopRequest
            ) {
                viewModel.simulatePractice()
            } onStopCompleted: {
                onStopCompleted()
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Выполните «\(gesture.englishName)»")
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
