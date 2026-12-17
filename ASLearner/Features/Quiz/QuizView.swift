import LearningDomain
import LearningFeature
import SwiftUI

struct QuizView: View {
    @EnvironmentObject private var app: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @StateObject private var host = QuizAttemptHost()
    @AccessibilityFocusState private var focusedFeedback: QuizAttempt.Prompt.ID?

    var body: some View {
        ZStack {
            LiquidGlassBackground()
            ScrollView {
                VStack(spacing: 18) {
                    content
                }
                .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .id(host.screen)
        }
        .safeAreaInset(edge: .bottom) {
            if case .answering(let id) = host.screen {
                Button {
                    host.submit(id, in: app)
                } label: {
                    Text(Texts.QuizPage.submit)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
                .tint(LiquidGlassTheme.accent)
                .disabled(!host.canSubmit)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(.regularMaterial)
            }
        }
        .navigationTitle(Texts.QuizPage.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Закрыть", systemImage: "xmark", action: close)
            }
        }
        .onChange(of: scene, initial: true) { _, phase in
            if phase == .active, host.screen == .idle { prepare() }
            if phase == .background { host.interrupt() }
        }
        .onDisappear { host.close() }
    }

    @ViewBuilder private var content: some View {
        switch host.screen {
        case .idle, .preparing:
            LiquidGlassCard {
                VStack(spacing: 14) {
                    ProgressView()
                    Text(Texts.QuizPage.generationTitle).font(.title2.bold())
                    Text("Подбираем вопросы по пройденному материалу. Всё работает без интернета.")
                    Text("Тест можно закрыть в любой момент.").font(.callout)
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            }
            LiquidGlassButton(title: "Закрыть", systemImage: "xmark", action: close)
        case .unavailable:
            QuizUnavailableView(action: prepare)
        case .interrupted:
            message("Тест прерван", "Оценка не выставлена. Попробуйте ещё раз, когда будете готовы.")
            LiquidGlassButton(title: "Повторить", systemImage: "arrow.clockwise", action: prepare)
            returnButton
        case .answering:
            Text("Ответов \(host.answered) из \(host.prompts.count)")
                .font(.headline)
            LiquidGlassProgressView(value: Double(host.answered) / Double(host.prompts.count))
                .accessibilityHidden(true)
            ForEach(Array(host.prompts.enumerated()), id: \.element.id) { index, prompt in
                questionCard(prompt, index: index)
            }
        case .saveFailed(let id):
            message("Не удалось сохранить результат", "Повторите сохранение. Отвечать заново не нужно.")
            LiquidGlassButton(title: "Повторить сохранение", systemImage: "arrow.clockwise") {
                host.retrySave(id, in: app)
            }
            Button("Выйти без сохранения", role: .destructive, action: close)
                .frame(minHeight: 44)
        case let .result(correct, total):
            message("Тест завершён", "Правильных ответов — \(correct) из \(total)")
            LiquidGlassButton(title: Texts.QuizPage.newQuiz, systemImage: "arrow.clockwise", action: prepare)
            returnButton
        }
    }

    private func prepare() {
        focusedFeedback = nil
        host.prepare(in: app)
    }

    private func close() {
        host.close()
        dismiss()
    }

    private var returnButton: some View {
        Button("Вернуться к урокам", action: close)
            .frame(minHeight: 44)
    }

    private func message(_ title: String, _ detail: String) -> some View {
        LiquidGlassCard {
            VStack(spacing: 12) {
                Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text(detail)
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
        }
    }

    private func questionCard(_ prompt: QuizAttempt.Prompt, index: Int) -> some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Вопрос \(index + 1) из \(host.prompts.count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(prompt.text)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                ForEach(prompt.choices) { choice in
                    let selected = prompt.feedback?.selectedID == choice.id
                    Button {
                        if host.choose(choice.id, for: prompt.id) {
                            focusedFeedback = prompt.id
                        }
                    } label: {
                        HStack {
                            Text(choice.title)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            if selected { Image(systemName: "circle.inset.filled").accessibilityHidden(true) }
                        }
                        .frame(minHeight: 44)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(selected ? LiquidGlassTheme.accent.opacity(0.22) : Color.secondary.opacity(0.1),
                                    in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .disabled(prompt.feedback != nil)
                }
                if let feedback = prompt.feedback,
                   let selected = prompt.choices.first(where: { $0.id == feedback.selectedID }),
                   let correct = prompt.choices.first(where: { $0.id == feedback.correctID }) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ваш ответ — \(selected.title)")
                        Text(feedback.isCorrect ? "Верно" : "Неверно").bold()
                        if !feedback.isCorrect { Text("Правильный ответ — \(correct.title)") }
                        Text(feedback.explanation)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityFocused($focusedFeedback, equals: prompt.id)
                }
            }
        }
    }
}

struct QuizUnavailableView: View {
    @Environment(\.dismiss) private var dismiss
    let action: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Недостаточно материала для теста", systemImage: "questionmark.circle")
        } description: {
            Text("Не удалось подготовить три разных вопроса. Оценка не выставлена.")
        } actions: {
            VStack(spacing: 12) {
                Button("Повторить", action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                Button("Вернуться к урокам") { dismiss() }
                    .frame(minHeight: 44)
            }
            .tint(Color.SupportColors.blue)
        }
    }
}

struct QuizGenerationStep: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let systemImage: String
}

struct QuizGenerationProgressView: View {
    let progress: Double
    let currentStep: Int
    let steps: [QuizGenerationStep]

    static let defaultSteps = [
        QuizGenerationStep(title: "Материалы", subtitle: "Выбираем пройденные жесты и теорию", systemImage: "book.pages.fill"),
        QuizGenerationStep(title: "Ошибки", subtitle: "Ищем темы для закрепления", systemImage: "exclamationmark.circle"),
        QuizGenerationStep(title: "Вопросы", subtitle: "Формулируем вопросы и подсказки локально", systemImage: "cpu.fill"),
        QuizGenerationStep(title: "Проверка", subtitle: "Валидируем ответы и собираем тест", systemImage: "checkmark.seal.fill")
    ]

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 20)

            LiquidGlassCard(cornerRadius: 28, padding: 22) {
                VStack(alignment: .leading, spacing: 22) {
                    header

                    LiquidGlassProgressView(value: progress, height: 14, tint: Color.SupportColors.blue)

                    VStack(spacing: 12) {
                        ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                            generationStepRow(step, index: index)
                        }
                    }
                }
            }

            Spacer(minLength: 20)
        }
        .frame(maxWidth: .infinity, minHeight: 560)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "wand.and.sparkles")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Color.SupportColors.blue, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(Texts.QuizPage.generationTitle)
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(LiquidGlassTheme.foreground)

                    Text("\(Int(progress * 100))%")
                        .font(.headline)
                        .foregroundStyle(Color.SupportColors.blue)
                        .contentTransition(.numericText(value: progress))
                }
            }

            Text(progress >= 1 ? Texts.QuizPage.generationCompleted : Texts.QuizPage.generationSubtitle)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(LiquidGlassTheme.mutedForeground)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func generationStepRow(_ step: QuizGenerationStep, index: Int) -> some View {
        let isCompleted = index < currentStep || progress >= 1
        let isCurrent = index == currentStep && progress < 1

        return HStack(spacing: 12) {
            Image(systemName: isCompleted ? "checkmark.circle.fill" : step.systemImage)
                .font(.headline)
                .foregroundStyle(isCompleted ? LiquidGlassTheme.success : isCurrent ? Color.SupportColors.blue : LiquidGlassTheme.mutedForeground)
                .frame(width: 34, height: 34)
                .background((isCurrent ? Color.SupportColors.blue : LiquidGlassTheme.mutedForeground).opacity(0.12), in: Circle())
                .symbolEffect(.pulse, value: isCurrent)

            VStack(alignment: .leading, spacing: 2) {
                Text(step.title)
                    .font(.headline)
                    .foregroundStyle(LiquidGlassTheme.foreground)

                Text(step.subtitle)
                    .font(.caption)
                    .foregroundStyle(LiquidGlassTheme.mutedForeground)
            }

            Spacer()

            if isCurrent {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.SupportColors.blue)
            }
        }
        .padding(12)
        .background(Color.white.opacity(isCurrent ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: currentStep)
    }
}
