import Foundation
import LearningDomain
import QuizGeneration

// Use the host JSON decoder and the package validator. No model or learner inputs.
private struct Response: LlamaCppRuntimeProtocol {
    let text: String
    func complete(prompt: String, options: LlamaCppGenerationOptions) async throws -> String { text }
}

private enum Fixture: String, CaseIterable, DraftProviding {
    case unavailable, alternate, empty, malformed, changedKey, wrongHint, repeatedChoice, secondKey, negated

    var expected: PreparedQuestion.Source {
        switch self {
        case .unavailable: .template(.unavailable)
        case .alternate: .draft
        case .empty: .template(.empty)
        case .malformed: .template(.malformed)
        case .changedKey: .template(.answerKey)
        case .wrongHint, .negated: .template(.wording)
        case .repeatedChoice, .secondKey: .template(.choices)
        }
    }

    func draft(for template: QuizQuestion, material: QuizStudyMaterial?) async throws -> QuestionDraft? {
        guard let sign = template.gesture, let key = template.correctAnswer?.title else { throw Failure.input }
        let name = GestureRepository.gesture(for: sign).russianName
        let prompt = QuizGenerator.alternativePrompt(for: template, subject: name)
        let choices = template.answers.filter { !$0.isCorrect }.map(\.title)
        guard choices.count == 3 else { throw Failure.input }
        let request = LocalLLMQuizRequest(
            prompt: template.prompt, alternatePrompt: prompt, hint: template.hint,
            correctAnswer: key, wrongAnswers: choices
        )
        if self == .unavailable {
            return try await LlamaCppLocalLLMService().generateQuizQuestionDraft(for: request)
        }
        var wrong = Array(choices.reversed())
        if self == .repeatedChoice { wrong[0] = wrong[1] }
        if self == .secondKey { wrong[0] = key }
        let draft = QuestionDraft(
            prompt: self == .negated ? "Какое движение НЕ показано?" : prompt,
            correctAnswer: self == .changedKey ? choices[0] : key, wrongAnswers: wrong,
            hint: self == .wrongHint ? "Выберите противоположное движение." : template.hint
        )
        var text = String(decoding: try JSONEncoder().encode(draft), as: UTF8.self)
        if self == .empty { text = "  " }
        if self == .malformed { text = "{" }
        return try await LlamaCppLocalLLMService(runtime: Response(text: text))
            .generateQuizQuestionDraft(for: request)
    }
}

private enum Failure: Error { case input, mismatch(String, Fixture) }

private struct CSV {
    var rows: [[String]]

    func write(_ file: URL) throws {
        let lines = rows.map { fields in
            fields.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(separator: ",")
        }
        let csv = "\u{feff}" + lines.joined(separator: "\r\n") + "\r\n"
        try Data(csv.utf8).write(to: file, options: .withoutOverwriting)
    }
}

@main
private struct Review {
    private static let revision = "e915a16042ebe9df86f5b5ec5fe90a63213fb9bf"
    // Ask for a comparison. Keep the observation itself out of the hint.
    private static func hint(for cue: String) -> String {
        if cue.contains("несколько раз") || cue.contains("дважды") {
            return "Вспомните, какие части движения повторяются."
        }
        if cue.contains("поворачива") || cue.contains("разворачива") {
            return "Сравните положение кисти в начале и в конце примера."
        }
        if cue.contains("паль") {
            return "Вспомните положение пальцев в начале движения."
        }
        return "Вспомните, где начинается и заканчивается движение."
    }

    // Literal analogies and counts can reveal an answer even from another item's choices.
    private static func copyCheck(_ lesson: String) -> String {
        switch lesson {
        case "rsl-beginner-home": "Check the key analogy and open/close wording."
        case "rsl-beginner-school": "Check the book analogy."
        case "rsl-beginner-numbers": "Check whether written counts reveal the answer."
        default: ""
        }
    }

    private var worksheet = CSV(rows: [[
        "Language review", "Quiz review", "Lesson", "Sign", "Label", "Take", "Template", "Alternate",
        "Hint", "Proposed key", "Alternative 1", "Alternative 2", "Alternative 3", "Alternative IDs",
        "Credited source", "Copy check", "Variants and ambiguity", "Reviewer notes", "Evidence reference"
    ]])
    private var audit = CSV(rows: [["Lesson", "Sign", "Fixture", "Source", "Validation", "Fallback reason"]])

    private mutating func check(_ topic: GestureRepository.Topic, register: String) async throws {
        let signs = topic.signs
        let lesson = topic.lesson.id
        guard signs.count == 5, GestureRepository.review.lessons(for: topic.lesson.gestureTypes).isEmpty,
              let section = register.components(separatedBy: "\n## ").first(where: { $0.contains("`\(lesson)`") })
        else { throw Failure.input }

        // Omit a different neighbour for every item to get five distinct four-choice sets.
        let alternatives = signs.indices.map { index in (1...3).map { signs[(index + $0) % signs.count] } }
        var sources: [String] = []
        let fixtures = try signs.enumerated().map { index, sign -> QuizGesture in
            guard let take = sign.clip, let line = section.components(separatedBy: "\n")
                .first(where: { $0.hasPrefix("| `\(sign.id)` | \(sign.russianName) | [\(take)]") }),
                  line.contains("| \(sign.executionDescription) | Unknown | Pending | None |"),
                  let source = line.components(separatedBy: "[source](").last?.split(separator: ")").first,
                  source.contains(Self.revision),
                  let reference = SignReview.Reference(
                    sign: sign.type, source: take, revision: Self.revision,
                    meaning: sign.russianName, movement: sign.executionDescription,
                    acceptedVariants: [sign.executionDescription],
                    approval: "Unreviewed test fixture only", requiredEvidence: nil
                  ) else { throw Failure.input }
            sources.append(String(source))
            // In-memory input only. Never create a language decision or a host ReviewedItem.
            return QuizGesture(reference: reference, lessonID: lesson, hint: Self.hint(for: sign.executionDescription),
                               distractors: alternatives[index].map(\.executionDescription))
        }

        for fixture in Fixture.allCases {
            let batch = try await QuizGenerator(references: fixtures, drafts: fixture)
                .prepare(gestures: topic.lesson.gestureTypes, materials: [], mistakes: [])
            guard batch.count == signs.count, Set(batch.map(\.question.prompt)).count == signs.count
            else { throw Failure.mismatch(lesson, fixture) }
            for (index, item) in batch.enumerated() {
                let sign = signs[index]
                let question = item.question
                let original = "Какое движение показано в примере «\(sign.russianName)»?"
                let alternate = "Как выполнить жест «\(sign.russianName)»?"
                let choices = alternatives[index].map(\.executionDescription)
                guard item.source == fixture.expected, question.gesture == sign.type,
                      question.sourceNodeID == lesson, question.hint == Self.hint(for: sign.executionDescription),
                      question.prompt == (fixture == .alternate ? alternate : original),
                      question.answers.filter(\.isCorrect).map(\.title) == [sign.executionDescription],
                      question.answers.filter({ !$0.isCorrect }).map(\.title) == choices,
                      Set(question.answers.map(\.title)).count == 4
                else { throw Failure.mismatch(sign.id, fixture) }

                let row = [lesson, sign.id, fixture.rawValue]
                switch item.source {
                case .draft:
                    audit.rows.append(row + ["draft", "accepted", ""])
                case .template(let reason):
                    let verdict = fixture == .unavailable ? "bypassed" : "rejected"
                    audit.rows.append(row + ["template", verdict, String(describing: reason)])
                }
                if fixture == .unavailable {
                    let prefix = ["Pending", "Pending", lesson, sign.id, sign.russianName, sign.clip ?? "",
                                  original, alternate, question.hint, sign.executionDescription]
                    let ids = alternatives[index].map(\.id).joined(separator: " ")
                    worksheet.rows.append(prefix + choices + [ids, sources[index], Self.copyCheck(lesson), "", "", ""])
                }
            }
        }
    }

    static func main() async {
        do {
            try await run()
        } catch {
            print("Quiz review failed (\(error)). Check course inputs, expected outcomes and output path.")
            exit(1)
        }
    }

    private static func run() async throws {
        let topics = GestureRepository.topics
        guard topics.count == 10, Set(topics.map(\.lesson.id)).count == 10,
              Set(GestureRepository.gestures.map(\.id)).count == 50 else { throw Failure.input }
        let register = try String(contentsOfFile: "Docs/Content/SlovoRegister.md", encoding: .utf8)
        var review = Review()
        for topic in topics { try await review.check(topic, register: register) }
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        try review.worksheet.write(directory.appendingPathComponent("Review.csv"))
        try review.audit.write(directory.appendingPathComponent("Fixtures.csv"))
        print("\(review.worksheet.rows.count - 1) pending questions, \(review.audit.rows.count - 1) fixture checks")
    }
}
