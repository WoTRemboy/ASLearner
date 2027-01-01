import LearningDomain
import LearningFeature
import SwiftUI

struct LearningTheoryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @EnvironmentObject private var app: AppViewModel
    @StateObject private var session: LearningTaskSessionViewModel
    @State private var streakUpdate: DayStreakUpdate?
    @State private var canContinueAfterStreak = false
    @State private var didApplyCompletion = false
    @State private var showingMaya = false

    let node: LearningNode
    let onComplete: () -> GamificationUpdate?

    private let infoBlocks: [TheoryBlock]

    init(node: LearningNode, blocks: [TheoryBlock], onComplete: @escaping () -> GamificationUpdate?) {
        self.node = node
        self.onComplete = onComplete
        self.infoBlocks = blocks
        self._session = StateObject(wrappedValue: LearningTaskSessionViewModel(pageCount: blocks.count + 1))
    }

    var body: some View {
        ZStack {
            LiquidGlassBackground()
            VStack(spacing: 0) {
                LearningTaskProgressBar(progress: session.progress)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                animatedPageContent
                    .frame(maxHeight: .infinity)
                    .clipped()
                bottomControls.padding(.top, 6)
            }
        }
        .modifier(ProgressSaveAlert(retry: completeTask, allowsExit: true))
        .navigationTitle(node.title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityHidden(showingMaya)
        .environment(\.mayaPracticeVisibility, $showingMaya)
        .onChange(of: showingMaya) {
            if showingMaya { session.stopTimer() }
            else if !session.isResultPage { session.startTimer() }
        }
        .onAppear { if !showingMaya && !session.isResultPage { session.startTimer() } }
        .onDisappear { session.stopTimer() }
    }

    @ViewBuilder
    private var bottomControls: some View {
        if streakUpdate != nil {
            LearningTaskResultButton(
                title: Texts.LearningFlowPage.continueButton,
                isEnabled: canContinueAfterStreak
            ) {
                dismiss()
            }
        } else if session.isResultPage {
            LearningTaskResultButton(
                title: Texts.LearningFlowPage.completeLesson,
                isEnabled: session.isShowingResultContent,
                action: completeTask
            )
        } else {
            LearningTaskBottomControls(
                referencePageID: session.currentPageID,
                timeString: session.timeString,
                elapsedSeconds: session.elapsedSeconds,
                canMoveForward: true,
                close: { dismiss() },
                moveForward: { session.moveForward(canMoveForward: true) }
            )
        }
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
        GeometryReader { bounds in
            let layout = StudyLayout(size: bounds.size, type: type)
            ScrollView {
                VStack(spacing: 22) {
                    if let streakUpdate {
                        LearningStreakCelebrationPage(update: streakUpdate) {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                canContinueAfterStreak = true
                            }
                        }
                    } else if session.isResultPage {
                        LearningTaskResultPage(
                            percent: session.resultPercentCounter,
                            isShowingContent: session.isShowingResultContent,
                            title: "Урок",
                            value: "\(node.status == .completed ? 0 : node.xpReward) XP",
                            timeString: session.timeString,
                            systemImage: "book.pages.fill"
                        )
                    } else {
                        let block = infoBlocks[min(session.currentPageIndex, infoBlocks.count - 1)]
                        if let example = block.example, let sign = app.gestures.first(where: { $0.type == example }) {
                            MayaStudyCard(sign: sign, position: session.currentPageIndex + 1,
                                          total: infoBlocks.count, layout: layout)
                                .id(sign.id)
                        } else {
                            LearningTaskReferencePage(
                                node: node, symbolName: block.symbolName, title: block.title,
                                text: block.text, notes: block.notes
                            )
                        }
                    }
                }
                .frame(maxWidth: layout.sideBySideExample && !session.isResultPage ? StudyLayout.contentWidth : 620)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity)
                .padding(.top, layout.sideBySideExample && !layout.shortExample ? 28 : 8)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize, axes: [.vertical])
        }
    }

    private func completeTask() {
        guard !didApplyCompletion else {
            dismiss()
            return
        }

        guard let award = onComplete() else { return }
        didApplyCompletion = true
        if let update = award.streakUpdate {
            canContinueAfterStreak = false
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                streakUpdate = update
            }
        } else {
            dismiss()
        }
    }
}
