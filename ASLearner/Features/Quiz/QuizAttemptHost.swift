import Combine
import Foundation
import LearningDomain
import LearningFeature

/// Binds the standalone screen to a single generation, answer set and save payload.
@MainActor
final class QuizAttemptHost: ObservableObject {
    enum Screen: Hashable {
        case idle, preparing, unavailable, interrupted
        case answering(UUID), saveFailed(UUID)
        case result(correct: Int, total: Int)
    }

    @Published private(set) var screen = Screen.idle
    @Published private(set) var prompts: [QuizAttempt.Prompt] = []

    private let attempt = QuizAttempt()
    private var requestID: UUID?
    private var producer: Task<Void, Never>?
    private var pending: QuizAttempt.Submission?
    private(set) var startedAt: ContinuousClock.Instant?
    private(set) var answerDuration: Duration?

    var canSubmit: Bool { attempt.canSubmit }
    var answered: Int { prompts.filter { $0.feedback != nil }.count }

    deinit { producer?.cancel() }

    @discardableResult
    func prepare(in app: AppViewModel) -> Task<Void, Never> {
        let context = app.quizGenerationContext
        let gestures = app.gestures
        let service = app.container.quizGenerationService
        return prepare {
            guard let lesson = GestureRepository.lessons.last(where: {
                context.completedLearningNodeIDs.contains($0.id)
            }) else { return [] }
            return await service.generateQuiz(topic: lesson.id, gestures: gestures, context: context)
        }
    }

    @discardableResult
    func prepare(using generate: @escaping @MainActor () async -> [QuizQuestion]) -> Task<Void, Never> {
        close()
        let id = attempt.begin()
        requestID = id
        screen = .preparing
        let work = Task { @MainActor [weak self] in
            guard !Task.isCancelled else { return }
            let batch = await generate()
            guard let self, requestID == id, !Task.isCancelled else { return }
            producer = nil
            // A self-reported performance or a pending gesture cannot be scored as a choice.
            let eligible = batch.allSatisfy { question in
                guard question.type != .performGesture else { return false }
                guard let sign = question.gesture else { return true }
                return !GestureRepository.review.lessons(for: [sign]).isEmpty
            }
            guard attempt.receive(eligible ? batch : [], for: id) else {
                screen = .unavailable
                return
            }
            prompts = attempt.prompts
            startedAt = .now
            screen = .answering(id)
        }
        producer = work
        return work
    }

    func interrupt() {
        switch screen {
        case .preparing, .answering:
            close()
            screen = .interrupted
        default:
            // Returning to a result or failed save never restarts generation.
            break
        }
    }

    func close() {
        if let requestID { attempt.cancel(requestID) }
        requestID = nil
        producer?.cancel()
        producer = nil
        pending = nil
        startedAt = nil
        answerDuration = nil
        prompts = []
        screen = .idle
    }

    @discardableResult
    func choose(_ answer: UUID, for prompt: QuizAttempt.Prompt.ID) -> Bool {
        guard attempt.select(answer, for: prompt) else { return false }
        prompts = attempt.prompts
        return true
    }

    func submit(_ id: UUID, in app: AppViewModel) {
        guard screen == .answering(id), let payload = attempt.submit(id) else { return }
        answerDuration = startedAt?.duration(to: .now)
        startedAt = nil
        save(payload, in: app)
    }

    func retrySave(_ id: UUID, in app: AppViewModel) {
        guard screen == .saveFailed(id), let pending, pending.attemptID == id else { return }
        save(pending, in: app)
    }

    private func save(_ payload: QuizAttempt.Submission, in app: AppViewModel) {
        guard app.submitQuiz(questions: payload.questions, selectedAnswerIDs: payload.selectedAnswerIDs,
                             attemptID: payload.attemptID) != nil else {
            pending = payload
            screen = .saveFailed(payload.attemptID)
            return
        }
        pending = nil
        let correct = prompts.filter { $0.feedback?.isCorrect == true }.count
        screen = .result(correct: correct, total: prompts.count)
    }
}
