import LearningDomain
import LearningFeature

enum IntroductoryCourse {
    static let content: LessonContent = {
        let topics: [String: QuizKnowledgeArea] = [
            "basic-01-theory-sign-language": .signLanguageBasics,
            "basic-04-theory-camera": .cameraFraming
        ]
        var materials: [String: QuizStudyMaterial] = [:]
        for node in LocalLearningFlowService.defaultModules.flatMap(\.nodes) {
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

    // Preview rows have no backing steps. Real modules replace them in order.
    static func previews(after count: Int) -> [LearningSection] {
        let previews = [
            ("Диалоги и вежливость", 12),
            ("Помощь и бытовые фразы", 14),
            ("Эмоции и оценка", 10),
            ("Скоро...", 0)
        ]
        return previews.enumerated().compactMap { index, preview in
            let number = index + 2
            guard number > count, count > 0 else { return nil }
            return LearningSection(
                id: "section-\(number)", title: "Раздел \(number)", subtitle: preview.0,
                completedCount: 0, totalCount: preview.1,
                isLocked: preview.1 > 0, isComingSoon: preview.1 == 0
            )
        }
    }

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
}
