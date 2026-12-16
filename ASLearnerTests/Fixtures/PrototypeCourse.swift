import LearningDomain
import LearningFeature

@testable import ASLearner

// Retired course used only to exercise legacy progress, quizzes and camera contracts.
@MainActor
enum PrototypeCourse {
    static let content: LessonContent = {
        let topics: [String: QuizKnowledgeArea] = [
            "basic-01-theory-sign-language": .signLanguageBasics,
            "basic-04-theory-camera": .cameraFraming
        ]
        var materials: [String: QuizStudyMaterial] = [:]
        for node in modules.flatMap(\.nodes) {
            if let topic = topics[node.id] {
                materials[node.id] = studyMaterial(for: node, area: topic)
            }
        }
        return LessonContent(
            theory: topics.mapValues { blocks(for: $0) },
            checkpoints: ["basic-10-checkpoint": introductoryChecks],
            materials: materials
        )
    }()

    private static let introductoryChecks = [
        "Объяснить, что такое жестовый язык",
        "Распознать «Да» и «Нет»",
        "Показать «Привет» и «Спасибо»",
        "Пройти мини-тест"
    ]

    private static func blocks(for area: QuizKnowledgeArea) -> [TheoryBlock] {
        if area == .cameraFraming {
            return [
                TheoryBlock(
                    symbolName: "viewfinder",
                    title: "Держите руки в кадре",
                    text: "Перед распознаванием поместите руки в область камеры. Модели нужен чистый вид кистей, ладоней и пальцев.",
                    notes: ["Руки в кадре", "Плечи расслаблены", "Без резких движений"]
                ),
                TheoryBlock(
                    symbolName: "light.max.fill",
                    title: "Добавьте света",
                    text: "Ровное освещение помогает компьютерному зрению точнее находить ключевые точки руки.",
                    notes: ["Свет спереди", "Без контрового света", "Спокойный фон"]
                ),
                TheoryBlock(
                    symbolName: "hand.raised.fill",
                    title: "Двигайтесь плавно",
                    text: "Сначала выполните жест медленно, затем повторите в естественном темпе. Так прототипу проще считать движение.",
                    notes: ["Сначала медленно", "Повторите один раз", "Естественный темп"]
                )
            ]
        }

        return [
            TheoryBlock(
                symbolName: "hand.wave.fill",
                title: "Визуальный язык",
                text: "Жестовый язык передаёт смысл через руки, мимику и положение тела. Мы начнём с простых повседневных жестов.",
                notes: ["Руки", "Мимика", "Положение тела"]
            ),
            TheoryBlock(
                symbolName: "person.2.fill",
                title: "Контекст важен",
                text: "Жест легче запомнить, если связать его с короткой ситуацией и понятным переводом.",
                notes: ["Смысл", "Диалог", "Перевод"]
            ),
            TheoryBlock(
                symbolName: "camera.viewfinder",
                title: "Учитесь через действие",
                text: "Маршрут чередует короткие справки, практику с камерой и проверки, чтобы жест сразу закреплялся.",
                notes: ["Короткая теория", "Практика сразу", "Быстрая проверка"]
            )
        ]
    }

    private static func studyMaterial(for node: LearningNode, area: QuizKnowledgeArea) -> QuizStudyMaterial {
        if area == .cameraFraming {
            return QuizStudyMaterial(
                id: node.id,
                title: node.title,
                summary: "Перед распознаванием руки должны быть в кадре, фон спокойный, освещение ровное, движения плавные.",
                keyFacts: [
                    "Держите руки в области камеры",
                    "Используйте ровное освещение спереди",
                    "Выполняйте жест плавно и без резких движений"
                ],
                area: .cameraFraming
            )
        }

        return QuizStudyMaterial(
            id: node.id,
            title: node.title,
            summary: "Жестовый язык передаёт смысл через руки, мимику и положение тела. Контекст помогает запоминать перевод.",
            keyFacts: [
                "Смысл передаётся руками, мимикой и положением тела",
                "Контекст помогает запомнить жест",
                "Практика сразу после теории закрепляет движение"
            ],
            area: .signLanguageBasics
        )
    }

    static let modules: [LearningModule] = [
        LearningModule(
            id: "basic-gestures",
            title: "Базовые жесты",
            description: "Первые слова и простые жесты для начала общения",
            nodes: [
                LearningNode(
                    id: "basic-01-theory-sign-language",
                    title: "Что такое жестовый язык",
                    subtitle: "Короткое введение в визуальное общение",
                    type: .theoreticalLesson,
                    status: .available,
                    order: 1,
                    xpReward: 10,
                    gestureId: nil,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-02-practice-yes",
                    title: "Жест «Да»",
                    subtitle: "Подтверждение в диалоге",
                    type: .gesturePractice,
                    status: .locked,
                    order: 2,
                    xpReward: 25,
                    gestureId: .yes,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-03-quiz-yes",
                    title: "Проверь: «Да»",
                    subtitle: "Закрепи первый короткий ответ",
                    type: .quiz,
                    status: .locked,
                    order: 3,
                    xpReward: 15,
                    gestureId: .yes,
                    quizId: "quiz-yes"
                ),
                LearningNode(
                    id: "basic-04-theory-camera",
                    title: "Как правильно держать руки в кадре",
                    subtitle: "Поза, свет и границы кадра",
                    type: .theoreticalLesson,
                    status: .locked,
                    order: 4,
                    xpReward: 10,
                    gestureId: nil,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-05-practice-no",
                    title: "Жест «Нет»",
                    subtitle: "Отрицание в диалоге",
                    type: .gesturePractice,
                    status: .locked,
                    order: 5,
                    xpReward: 25,
                    gestureId: .no,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-06-quiz-no",
                    title: "Проверь: «Нет»",
                    subtitle: "Закрепи отрицательный ответ",
                    type: .quiz,
                    status: .locked,
                    order: 6,
                    xpReward: 15,
                    gestureId: .no,
                    quizId: "quiz-no"
                ),
                LearningNode(
                    id: "basic-07-practice-hello",
                    title: "Жест «Привет»",
                    subtitle: "Покажи приветствие перед камерой",
                    type: .gesturePractice,
                    status: .locked,
                    order: 7,
                    xpReward: 25,
                    gestureId: .hello,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-08-practice-thank-you",
                    title: "Жест «Спасибо»",
                    subtitle: "Отработай благодарность",
                    type: .gesturePractice,
                    status: .locked,
                    order: 8,
                    xpReward: 25,
                    gestureId: .thankYou,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-09-mini-quiz",
                    title: "Мини-тест: первые жесты",
                    subtitle: "Да, нет, привет и спасибо",
                    type: .quiz,
                    status: .locked,
                    order: 9,
                    xpReward: 20,
                    gestureId: nil,
                    quizId: "quiz-first-gestures"
                ),
                LearningNode(
                    id: "basic-10-checkpoint",
                    title: "Итог модуля",
                    subtitle: "Финальная проверка базовых жестов",
                    type: .checkpoint,
                    status: .locked,
                    order: 10,
                    xpReward: 40,
                    gestureId: nil,
                    quizId: "checkpoint-basic-gestures"
                )
            ]
        )
    ]
}
