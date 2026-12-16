import Foundation
import LearningDomain
import QuizGeneration

struct LlamaCppLocalLLMService: LocalLLMServiceProtocol {
    private let runtime: LlamaCppRuntimeProtocol
    private let fallbackService: LocalLLMServiceProtocol

    init(
        runtime: LlamaCppRuntimeProtocol = UnavailableLlamaCppRuntime(),
        fallbackService: LocalLLMServiceProtocol = MockLocalLLMService()
    ) {
        self.runtime = runtime
        self.fallbackService = fallbackService
    }

    func generateHint(for gesture: GestureType) async -> String {
        let model = GestureRepository.gesture(for: gesture)
        let prompt = """
        You are an offline iOS tutor for sign language learners.
        Write one short Russian hint for practicing the gesture.
        Gesture: \(model.englishName)
        Execution: \(model.executionDescription)
        Requirements:
        - Russian only.
        - One sentence.
        - No markdown.
        """

        guard let response = try? await runtime.complete(
            prompt: prompt,
            options: LlamaCppGenerationOptions(maxTokens: 80, temperature: 0.25)
        ) else {
            return await fallbackService.generateHint(for: gesture)
        }

        let cleaned = clean(response)
        return cleaned.isEmpty ? await fallbackService.generateHint(for: gesture) : cleaned
    }

    func generateQuiz(topic: String) async -> String {
        let prompt = """
        You are an offline iOS quiz generator.
        Summarize a short Russian quiz plan for the topic "\(topic)".
        Requirements:
        - Russian only.
        - One sentence.
        - No markdown.
        """

        guard let response = try? await runtime.complete(
            prompt: prompt,
            options: LlamaCppGenerationOptions(maxTokens: 90, temperature: 0.3)
        ) else {
            return await fallbackService.generateQuiz(topic: topic)
        }

        let cleaned = clean(response)
        return cleaned.isEmpty ? await fallbackService.generateQuiz(topic: topic) : cleaned
    }

    func generateQuizQuestionDraft(for request: LocalLLMQuizRequest) async throws -> QuestionDraft? {
        let prompt = """
        Select one Russian question from these two options for a beginner.
        Option 1: \(request.prompt)
        Option 2: \(request.alternatePrompt)
        Hint: \(request.hint)
        Correct answer: \(request.correctAnswer)
        Wrong answers: \(request.wrongAnswers.joined(separator: " | "))
        Return only a compact JSON object with keys prompt, hint, correctAnswer, wrongAnswers.
        Copy the chosen prompt, hint and correct answer verbatim. Copy all three wrong answers as an array.
        """
        let response: String
        do {
            response = try await runtime.complete(
                prompt: prompt, options: LlamaCppGenerationOptions(maxTokens: 360, temperature: 0.28)
            )
        } catch LlamaCppRuntimeError.emptyResponse {
            throw QuizDraftFailure.empty
        }
        guard !response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw QuizDraftFailure.empty
        }
        guard let draft = try? JSONDecoder().decode(QuestionDraft.self, from: Data(response.utf8)) else {
            throw QuizDraftFailure.malformed
        }
        return draft
    }

    private func clean(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
