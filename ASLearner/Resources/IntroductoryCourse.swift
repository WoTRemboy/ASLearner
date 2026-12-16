import LearningDomain
import LearningFeature

nonisolated enum IntroductoryCourse {
    static let module = LearningModule(
        id: "rsl-beginner",
        title: "Начальный курс РЖЯ",
        description: "50 жестов с Майей · 10 уроков",
        nodes: GestureRepository.lessons.enumerated().map { index, lesson in
            LearningNode(
                id: lesson.id, title: lesson.title, subtitle: lesson.subtitle,
                type: .theoreticalLesson, status: index == 0 ? .available : .locked,
                order: index + 1, xpReward: 10
            )
        }
    )

    static let content = LessonContent(
        theory: Dictionary(uniqueKeysWithValues: GestureRepository.topics.map { topic in
            (topic.lesson.id, topic.signs.map { sign in
                TheoryBlock(
                    symbolName: sign.symbolName, title: sign.russianName,
                    text: sign.executionDescription, notes: [], example: sign.type
                )
            })
        }),
        checkpoints: [:], materials: [:]
    )
}
