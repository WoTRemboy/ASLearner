import Foundation
import LearningDomain

struct QuestionTemplate {
    let question: QuizQuestion
    let material: QuizStudyMaterial?
    let subject: String

    static func select(
        gestures: [QuizGesture], materials: [QuizStudyMaterial], mistakes: [QuizMistakeRecord], now: Date
    ) -> [QuestionTemplate] {
        let names = Dictionary(grouping: gestures, by: { key($0.name) })
        let gestures = gestures.filter { item in
            !key(item.name).isEmpty && !key(item.executionDescription).isEmpty &&
                names[key(item.name)]?.allSatisfy { $0.type == item.type } == true
        }
        let byID = Dictionary(grouping: materials, by: \.id)
        let materials = materials.filter { item in
            guard byID[item.id]?.count == 1, !key(item.id).isEmpty, !key(item.title).isEmpty,
                  !key(item.summary).isEmpty, let fact = item.keyFacts.first, !key(fact).isEmpty else { return false }
            let supported = Set((item.keyFacts + [item.summary]).map(key))
            return supported.isDisjoint(with: theoryDistractors(for: item).map(key))
        }
        let target = min(5, max(3, gestures.count + materials.count + min(2, mistakes.count)))
        var selected: [QuestionTemplate] = []

        func append(_ candidate: QuestionTemplate?) {
            guard let candidate else { return }
            let question = candidate.question
            let titles = Set(question.answers.map { key($0.title) })
            guard selected.count < target, !titles.contains(""), titles.count == question.answers.count,
                  let correct = question.correctAnswer, !selected.contains(where: { item in
                      key(item.question.prompt) == key(question.prompt) ||
                      key(item.question.correctAnswer?.title ?? "") == key(correct.title) ||
                      Set(item.question.answers.map { key($0.title) }) == titles
                  }) else { return }
            selected.append(candidate)
        }

        func priority(_ mistake: QuizMistakeRecord) -> Double {
            Double(mistake.attempts) + max(0, 1 - now.timeIntervalSince(mistake.lastMistakeDate) / 86_400)
        }

        for mistake in mistakes.sorted(by: { priority($0) > priority($1) }) {
            guard selected.count < 2 else { break }
            if let type = mistake.gesture {
                guard let gesture = gestures.first(where: { $0.type == type }) else { continue }
                append(gestureTemplate(gesture, area: mistake.knowledgeArea, review: mistake))
            } else if let material = materials.first(where: {
                $0.area == mistake.knowledgeArea && (mistake.sourceNodeID == nil || mistake.sourceNodeID == $0.id)
            }) {
                append(theoryTemplate(material, review: true))
            }
        }
        for material in materials where selected.count < target {
            append(theoryTemplate(material, review: false))
        }
        for area in [QuizKnowledgeArea.gestureExecution, .gestureMeaning, .cameraFraming] {
            for gesture in gestures where selected.count < target {
                append(gestureTemplate(gesture, area: area))
            }
        }
        return selected
    }

    private init(
        subject: String,
        type: QuizType,
        prompt: String,
        correct: String,
        distractors: [String],
        hint: String,
        gesture: GestureType?,
        material: QuizStudyMaterial? = nil,
        area: QuizKnowledgeArea,
        sourceNodeID: String?
    ) {
        self.subject = subject
        self.material = material
        question = QuizQuestion(
            type: type, prompt: prompt, gesture: gesture,
            answers: [QuizAnswer(title: correct, isCorrect: true)] +
                distractors.map { QuizAnswer(title: $0, isCorrect: false) },
            hint: hint, knowledgeArea: area, sourceNodeID: sourceNodeID
        )
    }

    private static func theoryTemplate(_ material: QuizStudyMaterial, review: Bool) -> QuestionTemplate {
        QuestionTemplate(
            subject: material.title, type: .theory,
            prompt: review ? "Как исправить ошибку по теме «\(material.title)»?"
                : "Какое утверждение верно по теме «\(material.title)»?",
            correct: material.keyFacts.first ?? material.summary,
            distractors: theoryDistractors(for: material),
            hint: material.summary,
            gesture: nil, material: material, area: material.area, sourceNodeID: material.id
        )
    }

    private static let meanings: [(type: GestureType, text: String)] = [
        (.yes, "Чтобы подтвердить согласие или ответить утвердительно."),
        (.no, "Чтобы вежливо показать отрицательный ответ или отказ."),
        (.hello, "Чтобы начать общение и поприветствовать собеседника."),
        (.thankYou, "Чтобы выразить благодарность после помощи или ответа.")
    ]

    private static func gestureTemplate(
        _ gesture: QuizGesture, area: QuizKnowledgeArea, review: QuizMistakeRecord? = nil
    ) -> QuestionTemplate? {
        if gesture.type.isSlovo {
            // Never reuse the legacy meanings, one-handed camera guidance or generic distractors.
            guard let item = gesture.reviewedExecution, area == .gestureExecution,
                  !key(item.lessonID).isEmpty, !key(item.hint).isEmpty, item.distractors.count == 3,
                  review == nil || review?.sourceNodeID == item.lessonID else { return nil }
            return QuestionTemplate(
                subject: gesture.name, type: .chooseGesture,
                prompt: "Какое движение показано в примере «\(gesture.name)»?",
                correct: gesture.executionDescription, distractors: item.distractors, hint: item.hint,
                gesture: gesture.type, area: .gestureExecution, sourceNodeID: item.lessonID
            )
        }

        let prefix = review == nil ? "" : "В прошлый раз здесь была ошибка. "
        switch area {
        case .gestureExecution, .signLanguageBasics:
            return QuestionTemplate(
                subject: gesture.name, type: .chooseGesture,
                prompt: prefix + "Что лучше всего описывает механику жеста «\(gesture.name)»?",
                correct: gesture.executionDescription,
                distractors: executionDistractors(for: gesture),
                hint: "Вспомните форму ладони и направление движения.",
                gesture: gesture.type, area: .gestureExecution, sourceNodeID: review?.sourceNodeID
            )
        case .gestureMeaning:
            return QuestionTemplate(
                subject: gesture.name, type: .chooseTranslation,
                prompt: prefix + "В какой ситуации уместно использовать жест «\(gesture.name)»?",
                correct: meanings.first { $0.type == gesture.type }?.text
                    ?? "Чтобы передать значение «\(gesture.name)» в коротком сообщении.",
                distractors: meanings.filter { $0.type != gesture.type }.prefix(3).map { $0.text },
                hint: "Подумайте о коммуникативной задаче жеста.",
                gesture: gesture.type, area: .gestureMeaning, sourceNodeID: review?.sourceNodeID
            )
        case .cameraFraming:
            return QuestionTemplate(
                subject: gesture.name, type: .theory,
                prompt: prefix + "Что важно для распознавания жеста «\(gesture.name)» камерой?",
                correct: "Держать руку в кадре и выполнять движение плавно.",
                distractors: [
                    "Убрать руку из кадра во время движения.",
                    "Делать жест рывками как можно быстрее.",
                    "Закрыть ладонь второй рукой."
                ],
                hint: "Камере нужны видимая ладонь, спокойный темп и ровное освещение.",
                gesture: gesture.type, area: .cameraFraming, sourceNodeID: review?.sourceNodeID
            )
        }
    }

    private static func executionDistractors(for gesture: QuizGesture) -> [String] {
        switch gesture.type {
        case .yes:
            [
                "Раскрыть ладонь и отвести её от лба наружу.",
                "Свести два пальца с большим пальцем несколько раз.",
                "Коснуться подбородка пальцами и отвести руку вперёд."
            ]
        case .no:
            [
                "Сжать кулак и качнуть им вверх-вниз.",
                "Положить ладонь на грудь и сделать круг.",
                "Поднять большой, указательный и мизинец."
            ]
        case .hello:
            [
                "Сжать кулак и качнуть им как кивок.",
                "Коснуться подбородка и отвести руку вперёд.",
                "Провести ладонью от губ вниз к другой ладони."
            ]
        case .thankYou:
            [
                "Открыть ладонь у лба и отвести её наружу.",
                "Дважды свести указательный и средний пальцы с большим.",
                "Как будто перенести информацию с ладони ко лбу."
            ]
        default:
            [
                "Спрятать ладонь за корпусом во время движения.",
                "Выполнить жест другой формой руки без нужного движения.",
                "Сделать случайный взмах без фиксированной формы ладони."
            ]
        }
    }

    private static func theoryDistractors(for material: QuizStudyMaterial) -> [String] {
        switch material.area {
        case .cameraFraming:
            [
                "Руки можно держать за пределами кадра.",
                "Контровой свет всегда повышает точность.",
                "Резкие движения помогают камере лучше распознавать жест."
            ]
        case .signLanguageBasics:
            [
                "Жестовый язык передаёт смысл только пальцами.",
                "Контекст не влияет на запоминание жеста.",
                "Практику лучше откладывать до конца всего курса."
            ]
        case .gestureMeaning, .gestureExecution:
            [
                "Движение жеста не связано со смыслом.",
                "Описание выполнения можно игнорировать.",
                "Все жесты выполняются одинаковой формой ладони."
            ]
        }
    }
}
