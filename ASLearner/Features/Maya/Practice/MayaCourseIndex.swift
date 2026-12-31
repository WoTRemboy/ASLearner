import Foundation
import LearningDomain
import LearningFeature

/// The order here belongs to the pinned 1.11 export. Host order, punctuation and cues may change.
/// Each entry was joined to the source family by its movie digest, then checked against its Slovo ID.
nonisolated struct MayaCourseIndex {
    struct Lesson {
        let id: String
        let takes: [String]
        init(_ id: String, _ takes: [String]) {
            self.id = id
            self.takes = takes
        }
    }

    private static let catalogue = [
        Lesson("rsl-beginner-introductions", ["476-a", "718-a", "711-a", "592-b", "474-b"]),
        Lesson("rsl-beginner-responses", ["900-b", "540-a", "766-a", "693-b", "933-b"]),
        Lesson("rsl-beginner-family", ["516-b", "901-a", "521-b", "604-b", "630-a"]),
        Lesson("rsl-beginner-questions", ["760-b", "733-b", "734-b", "840-b", "566-b"]),
        Lesson("rsl-beginner-home", ["528-b", "553-b", "727-b", "818-b", "856-a"]),
        Lesson("rsl-beginner-food", ["549-a", "651-a", "662-b", "449-a", "776-a"]),
        Lesson("rsl-beginner-school", ["722-b", "548-a", "695-a", "682-b", "509-a"]),
        Lesson("rsl-beginner-numbers", ["555-a", "621-b", "707-b", "737-b", "602-a"]),
        Lesson("rsl-beginner-time", ["554-b", "653-a", "582-b", "597-a", "715-b"]),
        Lesson("rsl-beginner-shopping", ["543-a", "911-b", "641-a", "744-b", "503-a"]),
    ]

    private let byLesson: [String: Int]
    private let bySign: [String: CardKey]

    init?(topics: [GestureRepository.Topic], gestures: [GestureModel]) {
        guard topics.count == Self.catalogue.count, gestures.count == 50,
              Set(gestures.map(\.id)).count == gestures.count else { return nil }
        var lessons = [String: Int]()
        var cards = [String: CardKey]()
        for topic in topics {
            let id = topic.lesson.id
            guard let lesson = Self.catalogue.firstIndex(where: { $0.id == id }),
                  lessons[id] == nil, topic.signs.count == 5 else { return nil }
            lessons[id] = lesson
            for sign in topic.signs {
                guard let clip = sign.clip, let stem = clip.split(separator: "-").first,
                      sign.id == "slovo-" + stem, sign.id == sign.type.id,
                      let index = Self.catalogue[lesson].takes.firstIndex(of: clip),
                      cards[sign.id] == nil, gestures.contains(sign) else { return nil }
                cards[sign.id] = CardKey(lesson: lesson, sign: index)
            }
        }
        guard Set(cards.values).count == 50 else { return nil }
        byLesson = lessons
        bySign = cards
    }

    func matches(_ content: PracticeContent) -> Bool {
        content.lessons.map(\.id) == Self.catalogue.map(\.id)
    }

    func key(for sign: GestureModel) -> CardKey? {
        guard let key = bySign[sign.id], sign.type.id == sign.id,
              Self.catalogue[key.lesson].takes[key.sign] == sign.clip else { return nil }
        return key
    }

    func lesson(for node: LearningNode?) -> Int? {
        guard let node, node.type == .theoreticalLesson, node.status.canStart else { return nil }
        return byLesson[node.id]
    }

    func labels(for node: LearningNode?) -> [CardKey] {
        guard let lesson = lesson(for: node) else { return [] }
        return Self.catalogue[lesson].takes.indices.map { CardKey(lesson: lesson, sign: $0) }
    }
}

/// A visit never receives a course completion callback, a camera or the host progress store.
struct MayaHostVisit: Identifiable {
    enum Destination: Equatable {
        case map, today, mistakes, progress, lesson(Int), card(CardKey)
    }

    enum Source: String {
        case roadmap = "К курсу"
        case profile = "К профилю"
        case theory = "К уроку"
        case dictionary = "К словарю"
    }

    let id = UUID()
    let destination: Destination
    let source: Source
}

@MainActor
extension AppViewModel {
    var mayaHost: MayaPracticeHost? {
        guard hasCompletedOnboarding, !needsRecovery, storageFailure == nil,
              case .prototype = container.dictionarySource else { return nil }
        return mayaPractice
    }

    func roadmapVisit(_ destination: MayaHostVisit.Destination) -> MayaHostVisit? {
        guard let host = mayaHost, learningFlow.module?.id == IntroductoryCourse.module.id,
              learningFlow.activeNode == nil, !learningFlow.isShowingSections else { return nil }
        let detail = learningFlow.detailNode
        switch destination {
        case .map, .today, .mistakes: break
        case .lesson(let index):
            guard host.index.lesson(for: detail) == index else { return nil }
        case .progress, .card: return nil
        }
        // The course waits for its detail card to animate out before presenting a lesson.
        // Cancel that pending presentation without clearing a visible selection.
        if detail == nil { learningFlow.dismissSelectedNode() }
        host.memory.markAssisted(host.index.labels(for: detail))
        return MayaHostVisit(destination: destination, source: .roadmap)
    }
}

@MainActor
final class MayaPracticeHost {
    let index: MayaCourseIndex
    let memory: PracticeMemory
    private var content: PracticeContent?

    init?(gestures: [GestureModel], memory: PracticeMemory? = nil) {
        guard let index = MayaCourseIndex(topics: GestureRepository.topics, gestures: gestures) else { return nil }
        self.index = index
        self.memory = memory ?? PracticeMemory.open()
    }

    func load() async throws -> PracticeContent {
        if let content { return content }
        let result = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        try Task.checkCancellation()
        guard index.matches(result) else { throw PracticeContent.Invalid.content }
        content = result
        return result
    }

    func enteredBackground() {
        content = nil
        memory.reload()
    }

    var summary: String {
        if memory.broken { return "Память практики недоступна" }
        if memory.paused { return "Память практики на паузе" }
        guard memory.enabled else { return "Память практики выключена" }
        // A completed comparison can add coverage without scheduling a recall.
        let progress = ProgressModel(schedule: memory.schedule, history: memory.history, now: .now)
        return "В работе · \(progress.total) из 50 жестов"
    }
}
