import Foundation
import LearningDomain
import QuizGeneration

struct AdaptiveQuizGenerationService: QuizGenerationServiceProtocol {
    /// The teaching clip, language review and quiz review are separate inputs.
    struct ReviewedItem {
        let reference: SignReview.Reference
        let clip: String
        let hint: String
        let distractors: [String]
        let quizApproval: String
    }

    enum Source {
        case reviewed(SignReview, [ReviewedItem])
        case legacyFixture(miniQuiz: [GestureType])
    }

    let localLLMService: any LocalLLMServiceProtocol
    var source: Source = .reviewed(GestureRepository.review, [])

    func generateQuiz(topic: String, gestures: [GestureModel], context: QuizGenerationContext) async -> [QuizQuestion] {
        let prepared = try? await prepare(topic: topic, gestures: gestures, context: context)
        return (prepared ?? []).map { item in
            let question = item.question
            return QuizQuestion(
                id: question.id, type: question.type, prompt: question.prompt, gesture: question.gesture,
                answers: question.answers.shuffled(), hint: question.hint,
                knowledgeArea: question.knowledgeArea, sourceNodeID: question.sourceNodeID
            )
        }
    }

    func prepare(
        topic: String, gestures: [GestureModel], context: QuizGenerationContext
    ) async throws -> [PreparedQuestion] {
        switch source {
        case let .reviewed(review, items):
            guard context.completedLearningNodeIDs.contains(topic),
                  let lesson = GestureRepository.topics.first(where: { $0.lesson.id == topic })
            else { return [] }

            let catalogue = Dictionary(grouping: gestures, by: \.type)
            let facts = Dictionary(grouping: items, by: \.reference.sign)
            var names: [GestureType: String] = [:]
            var references: [QuizGesture] = []
            for sign in lesson.signs {
                guard catalogue[sign.type] == [sign],
                      let entries = facts[sign.type], entries.count == 1, let item = entries.first,
                      sign.clip == item.clip, !item.quizApproval.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      review.lessons(for: [sign.type]) == [.rehearsal(item.reference)]
                else { continue }
                names[sign.type] = item.reference.meaning
                references.append(QuizGesture(
                    reference: item.reference, lessonID: topic, hint: item.hint, distractors: item.distractors
                ))
            }
            let mistakes = context.mistakes.filter { $0.sourceNodeID == topic && $0.knowledgeArea == .gestureExecution }
            return try await QuizGenerator(
                references: references, drafts: LocalDraftProvider(service: localLLMService, names: names)
            ).prepare(gestures: lesson.lesson.gestureTypes, materials: [], mistakes: mistakes)

        case let .legacyFixture(miniQuiz):
            // Only regression tests inject the retired catalogue. Never mix it with Slovo.
            guard gestures.allSatisfy({ !$0.type.isSlovo }) else { return [] }
            let mini = topic == "quiz-first-gestures"
            let types = Set(mini ? miniQuiz : context.learnedGestures.map(\.type))
            let learned = types.isEmpty ? gestures : gestures.filter { types.contains($0.type) }
            let mistakes = types.isEmpty ? context.mistakes.filter { $0.gesture == nil } : context.mistakes
            let names = learned.reduce(into: [GestureType: String]()) { $0[$1.type] = $1.russianName }
            let generator = QuizGenerator(
                references: learned.map {
                    QuizGesture(type: $0.type, name: $0.russianName, executionDescription: $0.executionDescription)
                },
                drafts: LocalDraftProvider(service: localLLMService, names: names)
            )
            return try await generator.prepare(
                gestures: learned.map(\.type), materials: mini ? [] : context.studyMaterials, mistakes: mistakes
            )
        }
    }
}

@MainActor
private struct LocalDraftProvider: DraftProviding {
    let service: any LocalLLMServiceProtocol
    let names: [GestureType: String]

    func draft(for template: QuizQuestion, material: QuizStudyMaterial?) async throws -> QuestionDraft? {
        guard let correct = template.correctAnswer,
              let subject = material?.title ?? template.gesture.flatMap({ names[$0] })
        else { return nil }
        let request = LocalLLMQuizRequest(
            prompt: template.prompt,
            alternatePrompt: QuizGenerator.alternativePrompt(for: template, subject: subject),
            hint: template.hint,
            correctAnswer: correct.title,
            wrongAnswers: template.answers.filter { !$0.isCorrect }.map(\.title)
        )
        return try await service.generateQuizQuestionDraft(for: request)
    }
}
