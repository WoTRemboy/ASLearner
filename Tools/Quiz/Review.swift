import Foundation
import LearningDomain
import QuizGeneration

// Use the host JSON decoder and the package validator. No model or learner inputs.
private struct Response: LlamaCppRuntimeProtocol {
    let text: String
    func complete(prompt: String, options: LlamaCppGenerationOptions) async throws -> String { text }
}

private enum Fixture: String, CaseIterable, DraftProviding {
    case unavailable, alternate, empty, malformed, changedKey, wrongHint, repeatedChoice, secondKey, negated, editorial

    var expected: PreparedQuestion.Source {
        switch self {
        case .unavailable: .template(.unavailable)
        case .alternate: .draft
        case .empty: .template(.empty)
        case .malformed: .template(.malformed)
        case .changedKey: .template(.answerKey)
        case .wrongHint, .negated, .editorial: .template(.wording)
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
        let candidate: String = switch self {
        case .negated: "Какое движение НЕ показано?"
        case .editorial: ProposedCopy.prompt(for: name)
        default: prompt
        }
        let draft = QuestionDraft(
            prompt: candidate,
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

// Editorial proposals for isolated decoder and validator tests. Never publish a review decision.
private enum ProposedCopy {
    static let hint = "Вспомните положение рук в начале примера и проследите за движением до конца."
    static let cues = [
        "528-b": "Кончики пальцев обеих рук сходятся под углом. После паузы они расходятся.",
        "553-b": "Большой и указательный пальцы опускаются к раскрытой ладони другой руки. Кисть поворачивается, и движение повторяется.",
        "727-b": "Кисть несколько раз поворачивается. Согнутый указательный палец остаётся рядом с большим.",
        "818-b": "Кисть заслоняет кончики пальцев другой руки, затем отходит в сторону и немного вперёд.",
        "856-a": "Ладони поднимаются, разворачиваются и сходятся перед собой. Пальцы остаются рядом.",
        "722-b": "Указательные пальцы сходятся над большими и остаются вытянутыми, когда руки расходятся.",
        "548-a": "Сложенные вместе ладони раскрываются к себе. Это движение повторяется.",
        "695-a": "Пальцы подняты и обращены к лицу. Они несколько раз проходят перед глазом.",
        "682-b": "Верхний кулак скользит по нижней кисти туда и обратно.",
        "509-a": "Направленный вниз указательный палец описывает небольшую дугу, замирает и сгибается при отведении руки.",
        "555-a": "К зрителю обращена тыльная сторона кисти. Указательный палец выпрямляется вверх.",
        "621-b": "Указательный и средний пальцы расходятся под углом. Остальные пальцы остаются согнутыми.",
        "707-b": "Указательный и средний пальцы разведены. К ним добавляется отведённый в сторону большой палец.",
        "737-b": "Пальцы расходятся веером. Большой палец остаётся за ладонью.",
        "602-a": "Кисть раскрывается, все пальцы расходятся в стороны. Перед опусканием рука слегка поворачивается."
    ]

    static func prompt(for label: String) -> String {
        "Какое описание подходит к примеру «\(label)»?"
    }

    static func cue(for sign: GestureModel, lesson: String) throws -> String {
        guard let take = sign.clip, let cue = cues[take], cue != sign.executionDescription
        else { throw Failure.input }
        guard cue.contains(where: \.isLetter), hint.contains(where: \.isLetter)
        else { throw Failure.input }
        let words = (cue + " " + hint).lowercased().split { !$0.isLetter }
        let stems: [String]
        switch lesson {
        case "rsl-beginner-home": stems = ["ключ", "откры", "закры"]
        case "rsl-beginner-school": stems = ["книг", "страниц"]
        case "rsl-beginner-numbers": stems = ["один", "одн", "два", "две", "двух", "три", "трёх", "четыр", "пят"]
        default: throw Failure.input
        }
        guard !words.contains(where: { word in stems.contains { word.hasPrefix($0) } }),
              !cue.contains(where: \.isNumber), !hint.contains(where: \.isNumber)
        else { throw Failure.input }
        return cue
    }
}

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
    private static let auditColumns = ["Lesson", "Sign", "Fixture", "Source", "Validation", "Fallback reason"]
    private var audit = CSV(rows: [auditColumns])
    private var proposalAudit = CSV(rows: [auditColumns])
    private var proposals = CSV(rows: [[
        "Language review", "Quiz review", "Lesson", "Sign", "Label", "Take", "Credited source",
        "Original key", "Proposed prompt", "Neutral hint", "Proposed key", "Alternative 1",
        "Alternative 2", "Alternative 3", "Alternative IDs", "Reviewer notes", "Evidence reference"
    ]])
    private var proposedTakes = Set<String>()

    private mutating func check(_ topic: GestureRepository.Topic, register: String, revised: Bool) async throws {
        let signs = topic.signs
        let lesson = topic.lesson.id
        guard signs.count == 5, GestureRepository.review.lessons(for: topic.lesson.gestureTypes).isEmpty,
              let section = register.components(separatedBy: "\n## ").first(where: { $0.contains("`\(lesson)`") })
        else { throw Failure.input }

        // Omit a different neighbour for every item to get five distinct four-choice sets.
        let alternatives = signs.indices.map { index in (1...3).map { signs[(index + $0) % signs.count] } }
        let options = try signs.indices.map { index in
            try ([signs[index]] + alternatives[index]).map { sign in
                revised ? try ProposedCopy.cue(for: sign, lesson: lesson) : sign.executionDescription
            }
        }
        let hints = signs.map { revised ? ProposedCopy.hint : Self.hint(for: $0.executionDescription) }
        var sources: [String] = []
        let fixtures = try signs.enumerated().map { index, sign -> QuizGesture in
            guard let take = sign.clip, let line = section.components(separatedBy: "\n")
                .first(where: { $0.hasPrefix("| `\(sign.id)` | \(sign.russianName) | [\(take)]") }),
                  line.contains("| \(sign.executionDescription) | Unknown | Pending | None |"),
                  let source = line.components(separatedBy: "[source](").last?.split(separator: ")").first,
                  source.contains(Self.revision),
                  let reference = SignReview.Reference(
                    sign: sign.type, source: take, revision: Self.revision,
                    meaning: sign.russianName, movement: options[index][0],
                    acceptedVariants: [options[index][0]],
                    approval: "Unreviewed test fixture only", requiredEvidence: nil
                  ) else { throw Failure.input }
            sources.append(String(source))
            // In-memory input only. Never create a language decision or a host ReviewedItem.
            return QuizGesture(reference: reference, lessonID: lesson, hint: hints[index],
                               distractors: Array(options[index].dropFirst()))
        }

        for fixture in Fixture.allCases where revised || fixture != .editorial {
            let batch = try await QuizGenerator(references: fixtures, drafts: fixture)
                .prepare(gestures: topic.lesson.gestureTypes, materials: [], mistakes: [])
            guard batch.count == signs.count, Set(batch.map(\.question.prompt)).count == signs.count
            else { throw Failure.mismatch(lesson, fixture) }
            for (index, item) in batch.enumerated() {
                let sign = signs[index]
                let question = item.question
                let original = "Какое движение показано в примере «\(sign.russianName)»?"
                let alternate = "Как выполнить жест «\(sign.russianName)»?"
                let choices = Array(options[index].dropFirst())
                guard item.source == fixture.expected, question.gesture == sign.type,
                      question.sourceNodeID == lesson, question.hint == hints[index],
                      question.prompt == (fixture == .alternate ? alternate : original),
                      question.answers.filter(\.isCorrect).map(\.title) == [options[index][0]],
                      question.answers.filter({ !$0.isCorrect }).map(\.title) == choices,
                      Set(question.answers.map(\.title)).count == 4
                else { throw Failure.mismatch(sign.id, fixture) }

                var row = [lesson, sign.id, fixture.rawValue]
                switch item.source {
                case .draft:
                    row += ["draft", "accepted", ""]
                case .template(let reason):
                    let verdict = fixture == .unavailable ? "bypassed" : "rejected"
                    row += ["template", verdict, String(describing: reason)]
                }
                if revised { proposalAudit.rows.append(row) } else { audit.rows.append(row) }
                guard fixture == .unavailable else { continue }
                let ids = alternatives[index].map(\.id).joined(separator: " ")
                if revised {
                    guard let take = sign.clip, proposedTakes.insert(take).inserted else { throw Failure.input }
                    let normalized = options[index].map { $0.lowercased().filter(\.isLetter) }
                    guard Set(normalized).count == 4 else { throw Failure.input }
                    let proposal = ["Pending", "Pending", lesson, sign.id, sign.russianName, take,
                                    sources[index], sign.executionDescription, ProposedCopy.prompt(for: sign.russianName),
                                    ProposedCopy.hint]
                    proposals.rows.append(proposal + options[index] + [ids, "", ""])
                } else {
                    let prefix = ["Pending", "Pending", lesson, sign.id, sign.russianName, sign.clip ?? "",
                                  original, alternate, question.hint, sign.executionDescription]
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
        for topic in topics {
            try await review.check(topic, register: register, revised: false)
            if !copyCheck(topic.lesson.id).isEmpty {
                try await review.check(topic, register: register, revised: true)
            }
        }
        guard review.proposedTakes.count == 15, review.proposedTakes == Set(ProposedCopy.cues.keys),
              review.audit.rows.count - 1 == 450, review.proposalAudit.rows.count - 1 == 150
        else { throw Failure.input }
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        try review.worksheet.write(directory.appendingPathComponent("Review.csv"))
        try review.audit.write(directory.appendingPathComponent("Fixtures.csv"))
        try review.proposals.write(directory.appendingPathComponent("CopyProposals.csv"))
        try review.proposalAudit.write(directory.appendingPathComponent("ProposalFixtures.csv"))
        print("\(review.proposalAudit.rows.count - 1) isolated proposal checks")
        print("\(review.proposedTakes.count) editorial proposals pending separate review")
        print("\(review.worksheet.rows.count - 1) pending questions, \(review.audit.rows.count - 1) fixture checks")
    }
}
