import Foundation
import LearningDomain
import LearningFeature
import Testing
@testable import ASLearner

@MainActor
struct QuizAttemptHostTests {
    private let batch = (1...3).map { number in
        QuizQuestion(type: .theory, prompt: "Question \(number)", gesture: nil,
                     answers: [QuizAnswer(title: "A", isCorrect: true), QuizAnswer(title: "B", isCorrect: false)],
                     hint: "Explanation \(number)")
    }

    @Test("US12 · Closing or backgrounding prevents late delivery, timing and stale taps", arguments: [true, false])
    func interrupted(close: Bool) async throws {
        let host = QuizAttemptHost()
        let questions = batch
        // A continuation can return even after the producer has been cancelled.
        let (started, signal) = AsyncStream.makeStream(of: Void.self)
        var release: CheckedContinuation<[QuizQuestion], Never>?
        let old = host.prepare {
            await withCheckedContinuation { delivery in
                release = delivery
                signal.yield(())
                signal.finish()
            }
        }
        for await _ in started {}
        #expect(host.screen == .preparing)
        #expect(host.startedAt == nil)
        if close { host.close() } else { host.interrupt() }
        #expect(host.screen == (close ? .idle : .interrupted))
        #expect(old.isCancelled)
        let retry = host.prepare { questions }
        await retry.value
        let current = host.screen
        let start = try #require(host.startedAt)
        let prompt = try #require(host.prompts.first)
        release?.resume(returning: [])
        await old.value
        #expect(host.screen == current)
        #expect(host.startedAt == start)
        #expect(host.prompts.first?.id == prompt.id)
        host.interrupt()
        #expect(host.startedAt == nil)
        #expect(host.prompts.isEmpty)
        #expect(!host.choose(prompt.choices[0].id, for: prompt.id))
        #expect(!host.canSubmit)
    }

    @Test("US12 · Empty and short batches never open the quiz or start timing")
    func unavailable() async throws {
        let host = QuizAttemptHost()
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = AppViewModel(defaults: fixture.defaults, store: fixture.store)
        let first = try #require(app.learningFlow.nodes.first)
        try #require(app.applyLearningNodeAward(first) != nil)
        let initial = app.snapshot
        await host.prepare(in: app).value
        #expect(host.screen == .unavailable)
        let short = Array(batch.prefix(2))
        await host.prepare { short }.value
        #expect(host.screen == .unavailable)
        #expect(host.startedAt == nil)
        #expect(!host.canSubmit)
        #expect(app.snapshot == initial)
    }

    @Test("US12 · Reject a playable batch with an unreviewed sign or self-report")
    func ineligible() async {
        let host = QuizAttemptHost()
        for type in [QuizType.chooseGesture, .performGesture] {
            let questions = batch.map {
                QuizQuestion(type: type, prompt: $0.prompt, gesture: type == .chooseGesture ? .rslHello : nil,
                             answers: $0.answers, hint: $0.hint)
            }
            #expect(LearningQuizSessionViewModel.canPlay(questions))
            await host.prepare { questions }.value
            #expect(host.screen == .unavailable)
            #expect(host.startedAt == nil)
            #expect(host.prompts.isEmpty)
        }
    }

    @Test("US12 · Lock each first answer and retry one failed save with the same ID")
    func savedOnce() async throws {
        let host = QuizAttemptHost()
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        let questions = batch
        await host.prepare { questions }.value
        guard case .answering(let id) = host.screen else {
            Issue.record("Playable fixture rejected")
            return
        }
        #expect(host.prompts.allSatisfy { $0.feedback == nil })
        let first = try #require(host.prompts.first)
        #expect(host.choose(first.choices[1].id, for: first.id))
        #expect(!host.choose(first.choices[0].id, for: first.id))
        #expect(host.answered == 1)
        let feedback = try #require(host.prompts.first?.feedback)
        #expect(!feedback.isCorrect)
        #expect(feedback.explanation == questions[0].hint)
        #expect(host.prompts.dropFirst().allSatisfy { $0.feedback == nil })
        host.submit(id, in: app)
        #expect(app.snapshot.attempts.isEmpty)
        #expect(host.startedAt != nil)
        for prompt in host.prompts.dropFirst() {
            host.choose(prompt.choices[0].id, for: prompt.id)
        }
        #expect(host.canSubmit)

        // A regular file at the directory path blocks the write in this private fixture.
        try Data().write(to: fixture.directory)
        host.submit(id, in: app)
        #expect(host.screen == .saveFailed(id))
        #expect(app.snapshot.attempts.isEmpty)
        #expect(host.startedAt == nil)
        let duration = try #require(host.answerDuration)
        host.interrupt()
        try FileManager.default.removeItem(at: fixture.directory)
        host.retrySave(UUID(), in: app)
        host.submit(id, in: app)
        #expect(app.snapshot.attempts.isEmpty)
        host.retrySave(id, in: app)
        #expect(host.screen == .result(correct: 2, total: 3))
        #expect(host.answerDuration == duration)
        #expect(app.snapshot.attempts == [id: .completed])
        #expect(app.progress.quizScores.map(\.correctAnswers) == [2])
        let saved = app.snapshot
        host.submit(id, in: app)
        host.retrySave(id, in: app)
        #expect(fixture.launch().snapshot == saved)
    }
}
