import LearningDomain
import LearningFeature
import Testing

@MainActor
struct QuizSessionTests {
    private let node = LearningNode(
        id: "fixture-review", title: "Review", subtitle: "", type: .quiz, status: .available,
        order: 11, xpReward: 15, gestureId: .yes, quizId: "fixture-quiz"
    )

    private func question(_ prompt: String) -> QuizQuestion {
        QuizQuestion(
            type: .chooseTranslation,
            prompt: prompt,
            gesture: .yes,
            answers: [QuizAnswer(title: "A", isCorrect: true), QuizAnswer(title: "B", isCorrect: false)],
            hint: "Hint"
        )
    }

    @Test func injectedQuestionsDriveSelectionPracticeAndResult() async {
        let session = LearningQuizSessionViewModel(node: node)
        let first = question("First")
        let second = question("Second")
        #expect(session.currentPage == .generating)
        #expect(!session.canMoveForward)
        await session.generateQuestions { requested in
            #expect(requested.id == node.id)
            return [first, second]
        }
        await session.generateQuestions { _ in
            Issue.record("A loaded quiz requested a second set of questions")
            return []
        }
        session.completePractice()
        session.moveForward()
        #expect(session.currentPage == .question(first))
        #expect(!session.didPractice)

        session.select(second.answers[0], for: first)
        session.select(second.answers[0], for: second)
        #expect(session.selectedAnswers.isEmpty)
        session.select(first.answers[1], for: first)
        session.select(first.answers[0], for: first)
        #expect(session.selectedAnswers[first.id] == first.answers[1])
        #expect(session.showExplanation(for: first.answers[0], question: first))
        session.moveForward()
        #expect(session.currentPage == .question(second))
        session.select(second.answers[0], for: second)
        session.moveForward()
        #expect(session.currentPage == .practice)
        #expect(!session.canMoveForward)
        session.completePractice()
        session.moveForward()
        #expect(session.isResultPage)
        #expect(session.progress == 1)
        #expect(session.correctAnswersCount == 1)
        #expect(session.quizScore == 10)
        #expect(session.resultPercent == 50)
    }

    @Test func cancelledGenerationCannotStartPracticeOrReplaceRetry() async {
        let session = LearningQuizSessionViewModel(node: node)
        let stale = question("Stale")
        let retry = question("Retry")
        let cancelled = Task { @MainActor in
            await session.generateQuestions { _ in
                withUnsafeCurrentTask { $0?.cancel() }
                return [stale]
            }
        }
        await cancelled.value
        #expect(session.questions.isEmpty)
        #expect(session.currentPage == .generating)
        await session.generateQuestions { _ in [retry] }
        #expect(session.currentPage == .question(retry))
    }
}
