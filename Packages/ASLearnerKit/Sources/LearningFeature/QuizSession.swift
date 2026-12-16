import Combine
import Foundation
import LearningDomain
import SwiftUI

public enum LearningQuizPage: Identifiable, Equatable {
    case generating
    case unavailable
    case question(QuizQuestion)
    case practice
    case result

    public var id: String {
        switch self {
        case .generating: "generating"
        case .unavailable: "unavailable"
        case .question(let question): "question-\(question.id.uuidString)"
        case .practice: "practice"
        case .result: "result"
        }
    }
}

@MainActor
public final class LearningQuizSessionViewModel: ObservableObject {
    public let node: LearningNode

    @Published private var currentPageIndex = 0
    @Published public private(set) var questions: [QuizQuestion] = []
    @Published public private(set) var isGeneratingQuestions = true
    @Published public private(set) var generationProgress = 0.0
    @Published public private(set) var currentGenerationStep = 0
    @Published public private(set) var selectedAnswers: [UUID: QuizAnswer] = [:]
    @Published public private(set) var didPractice = false
    @Published public private(set) var elapsedSeconds = 0
    @Published public private(set) var resultPercentCounter = 0
    @Published public private(set) var isShowingResultContent = false

    private var elapsedTask: Task<Void, Never>?
    private var resultCounterTask: Task<Void, Never>?

    public init(node: LearningNode) {
        self.node = node
    }

    deinit {
        elapsedTask?.cancel()
        resultCounterTask?.cancel()
    }

    public var currentPage: LearningQuizPage {
        if isGeneratingQuestions { return .generating }
        if questions.isEmpty { return .unavailable }
        if questions.indices.contains(currentPageIndex) {
            return .question(questions[currentPageIndex])
        }
        return currentPageIndex == questions.count ? .practice : .result
    }

    public var isResultPage: Bool { currentPage == .result }

    public var progress: Double {
        // The question pages are followed by practice and the result.
        Double(currentPageIndex) / Double(questions.count + 1)
    }

    public var quizScore: Int { correctAnswersCount * 10 }

    public var correctAnswersCount: Int {
        selectedAnswers.values.filter(\.isCorrect).count
    }

    public var resultPercent: Int {
        guard !questions.isEmpty else { return 0 }
        return Int((Double(correctAnswersCount) / Double(questions.count)) * 100)
    }

    public var timeString: String {
        String(format: "%02d:%02d", elapsedSeconds / 60, elapsedSeconds % 60)
    }

    public var canMoveForward: Bool {
        switch currentPage {
        case .practice: return didPractice
        case .question(let question): return selectedAnswers[question.id] != nil
        case .generating, .unavailable, .result: return false
        }
    }

    /// Reject partial batches and ambiguous identifiers from any injected provider.
    public static func canPlay(_ questions: [QuizQuestion]) -> Bool {
        func normalized(_ text: String) -> String {
            text.lowercased().replacingOccurrences(of: "ё", with: "е")
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
                .trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines))
        }

        let prompts = Set(questions.map { normalized($0.prompt) })
        guard questions.count >= 3, prompts.count == questions.count, !prompts.contains(""),
              Set(questions.map(\.id)).count == questions.count else { return false }
        return questions.allSatisfy { question in
            let options = Set(question.answers.map { normalized($0.title) })
            return options.count >= 2 && !options.contains("") && options.count == question.answers.count &&
                Set(question.answers.map(\.id)).count == options.count &&
                question.answers.filter(\.isCorrect).count == 1 && !normalized(question.hint).isEmpty
        }
    }

    /// The host supplies references and chooses the pacing of its progress indicator.
    public func generateQuestions(
        stepDelay: Duration = .zero,
        using provider: @MainActor (LearningNode) async -> [QuizQuestion]
    ) async {
        guard questions.isEmpty, !Task.isCancelled else { return }
        isGeneratingQuestions = true
        for (index, progress) in [0.16, 0.34, 0.58].enumerated() {
            guard !Task.isCancelled else { return }
            await updateGenerationProgress(step: index, progress: progress, delay: stepDelay)
        }

        guard !Task.isCancelled else { return }
        let generatedQuestions = await provider(node)
        guard !Task.isCancelled, isGeneratingQuestions else { return }
        await updateGenerationProgress(step: 3, progress: 0.92, delay: stepDelay)
        guard !Task.isCancelled, isGeneratingQuestions else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            questions = Self.canPlay(generatedQuestions) ? generatedQuestions : []
            generationProgress = questions.isEmpty ? 0 : 1
            isGeneratingQuestions = false
        }
    }

    public func startTimer() {
        guard !questions.isEmpty, !isResultPage, elapsedTask == nil else { return }
        elapsedTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                self?.elapsedSeconds += 1
            }
        }
    }

    public func stopTimer() {
        elapsedTask?.cancel()
        elapsedTask = nil
    }

    /// Unlocks navigation only. The host owns rewards and any assessment evidence.
    public func completePractice() {
        guard currentPage == .practice else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            didPractice = true
        }
    }

    public func select(_ answer: QuizAnswer, for question: QuizQuestion) {
        guard currentPage == .question(question), question.answers.contains(answer),
              selectedAnswers[question.id] == nil else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            selectedAnswers[question.id] = answer
        }
    }

    public func showExplanation(for answer: QuizAnswer, question: QuizQuestion) -> Bool {
        selectedAnswers[question.id] != nil && answer.isCorrect
    }

    public func moveForward() {
        guard canMoveForward else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            currentPageIndex += 1
        }

        if isResultPage {
            stopTimer()
            startResultCounter()
        }
    }

    private func startResultCounter() {
        resultCounterTask?.cancel()
        resultPercentCounter = 0
        isShowingResultContent = false

        resultCounterTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)

            while !Task.isCancelled {
                guard let self else { return }

                if self.resultPercentCounter < self.resultPercent {
                    withAnimation(.linear(duration: 0.006)) {
                        self.resultPercentCounter += 1
                    }
                    try? await Task.sleep(nanoseconds: 6_000_000)
                } else {
                    self.resultCounterTask = nil
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                        self.isShowingResultContent = true
                    }
                    return
                }
            }
        }
    }

    private func updateGenerationProgress(step: Int, progress: Double, delay: Duration) async {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
            currentGenerationStep = step
            generationProgress = progress
        }
        if delay > .zero {
            try? await Task.sleep(for: delay)
        }
    }
}
