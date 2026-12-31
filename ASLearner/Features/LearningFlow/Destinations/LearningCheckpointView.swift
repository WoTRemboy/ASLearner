import LearningFeature
import LearningDomain
import SwiftUI

struct LearningCheckpointView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var session = LearningTaskSessionViewModel(pageCount: 3)

    let node: LearningNode
    let onComplete: () -> GamificationUpdate?

    @State var checkpoint: Checkpoint
    @State private var streakUpdate: DayStreakUpdate?
    @State private var canContinueAfterStreak = false
    @State private var didApplyCompletion = false

    var body: some View {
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
                    title: Texts.LearningFlowPage.completeCheckpoint,
                    isEnabled: session.isShowingResultContent,
                    action: completeTask
                )
            } else {
                LearningTaskBottomControls(
                    referencePageID: session.currentPageIndex == 0 ? session.currentPageID : nil,
                    timeString: session.timeString,
                    elapsedSeconds: session.elapsedSeconds,
                    canMoveForward: canMoveForward,
                    close: { dismiss() },
                    moveForward: { session.moveForward(canMoveForward: canMoveForward) }
                )
            }
        }
        .modifier(ProgressSaveAlert(retry: completeTask, allowsExit: true))
        .navigationTitle(node.title)
        .navigationBarTitleDisplayMode(.inline)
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
            checkpoint.isComplete
        default:
            true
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
                    LearningTaskReferencePage(
                        node: node,
                        symbolName: "flag.checkered",
                        title: "Итог модуля",
                        text: "Завершите раздел: подтвердите теорию, практику с камерой и короткие проверки распознавания.",
                        notes: ["Проверки · \(checkpoint.checks.count)", checkpoint.moduleTitle, "Обновление прогресса"]
                    )
                case 1:
                    checklistPage
                default:
                    LearningTaskResultPage(
                        percent: session.resultPercentCounter,
                        isShowingContent: session.isShowingResultContent,
                        title: "Итог",
                        value: "\(node.xpReward) XP",
                        timeString: session.timeString,
                        systemImage: "flag.checkered"
                    )
                    }
                }
            }
            .frame(maxWidth: StudyLayout.readingWidth)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize, axes: [.vertical])
    }

    private var checklistPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Самооценка по модулю")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(LiquidGlassTheme.foreground)

                Text("Отметьте пункты после проверки навыка.")
                    .font(.title3)
                    .fontWeight(.medium)
                    .foregroundStyle(LiquidGlassTheme.mutedForeground)
            }

            VStack(spacing: 12) {
                ForEach(checkpoint.checks, id: \.self) { check in
                    checkButton(check)
                }
            }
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

    private func checkButton(_ check: String) -> some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                checkpoint.confirm(check)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: checkpoint.completed.contains(check) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(checkpoint.completed.contains(check) ? LiquidGlassTheme.success : LiquidGlassTheme.mutedForeground)
                    .font(.title3)

                Text(check)
                    .font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(LiquidGlassTheme.foreground)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .glassEffect(.regular.interactive().tint(rowTint(for: check)), in: .rect(cornerRadius: 18))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checkpoint.completed.contains(check) ? .isSelected : [])
    }

    private func rowTint(for check: String) -> Color {
        checkpoint.completed.contains(check) ? LiquidGlassTheme.success.opacity(0.16) : LiquidGlassTheme.glassTint
    }
}
