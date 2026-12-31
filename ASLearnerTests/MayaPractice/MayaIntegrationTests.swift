import Foundation
import LearningDomain
import LearningProgress
import Testing
@testable import ASLearner

@MainActor
struct MayaIntegrationTests {
    @Test func hostShipsLearnerMaterialsWithoutEditor() throws {
        let bundle = Bundle.main
        #expect(bundle.bundleIdentifier == "com.wotremb.ASLearner")
        let root = try #require(bundle.resourceURL)
        let resources = root.appending(path: "MayaPractice111.bundle")
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "Editor.json").path))
        #expect(!FileManager.default.fileExists(atPath: resources.path))
        #expect(bundle.url(forResource: "MayaPractice", withExtension: "json") != nil)
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        #expect(names.filter { $0.hasPrefix("MayaPractice-") && $0.hasSuffix(".mp4") }.count == 50)
    }

    private func host(_ fixture: ProgressFixture, container: AppContainer? = nil) -> AppViewModel {
        AppViewModel(container: container ?? .demo, defaults: fixture.defaults, store: fixture.store)
    }

    @Test func bindingUsesIdentityAndRecordingEvenWhenHostOrderChanges() async throws {
        let topics = GestureRepository.topics
        let gestures = GestureRepository.gestures
        let index = try #require(MayaCourseIndex(topics: topics.reversed(), gestures: gestures.reversed()))
        let content = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        #expect(index.matches(content))
        var seen: Set<CardKey> = []
        for topic in topics {
            let lesson = try #require(content.lessons.firstIndex { $0.id == topic.lesson.id })
            for sign in topic.signs {
                let key = try #require(index.key(for: sign))
                #expect(seen.insert(key).inserted)
                #expect(key.lesson == lesson)
                let practice = content.lessons[key.lesson].signs[key.sign]
                #expect(practice.label == sign.russianName.trimmingCharacters(in: .punctuationCharacters))
                #expect(practice.cue == sign.executionDescription)
                var room = MayaPracticeSession(plan: PracticePlan(content: content, lesson: lesson))
                room.send(.start(.card(key.sign)), from: room.token)
                #expect(room.steps.count == 1)
                #expect(room.step?.target == key.sign)
                #expect(room.takeSubmission() == nil)
            }
        }
        #expect(seen.count == 50)
        let first = try #require(gestures.first)
        let otherTake = GestureModel(id: first.id, type: first.type, englishName: first.englishName,
                                     russianName: first.russianName, executionDescription: first.executionDescription,
                                     difficulty: first.difficulty, category: first.category,
                                     symbolName: first.symbolName, clip: "476-b")
        #expect(index.key(for: otherTake) == nil)
        #expect(MayaCourseIndex(topics: topics, gestures: [otherTake] + gestures.dropFirst()) == nil)
        #expect(MayaCourseIndex(topics: topics, gestures: [first] + gestures.dropLast()) == nil)
        #expect(MayaCourseIndex(topics: topics, gestures: Array(gestures.dropLast())) == nil)
        #expect(MayaCourseIndex(topics: [topics[0]] + topics.dropLast(), gestures: gestures) == nil)
    }

    @Test func onboardingFailuresAndPublishedDictionaryStayOutsidePractice() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = host(fixture)
        #expect(app.mayaHost == nil)
        #expect(app.roadmapVisit(.map) == nil)
        #expect(app.roadmapVisit(.today) == nil)
        app.completeOnboarding()
        #expect(app.mayaHost != nil)
        var other = AppContainer.demo
        other.dictionarySource = .published(GestureRepository.review)
        let published = host(fixture, container: other)
        #expect(published.hasCompletedOnboarding)
        #expect(published.mayaHost == nil)
        #expect(published.roadmapVisit(.mistakes) == nil)
        #expect(published.roadmapVisit(.map) == nil)
        try Data("broken".utf8).write(to: fixture.directory.appending(path: "snapshot"))
        let recovery = host(fixture)
        #expect(recovery.needsRecovery)
        #expect(recovery.mayaHost == nil)
        #expect(recovery.roadmapVisit(.lesson(0)) == nil)
    }

    @Test func onlyTheCurrentAccessibleTheoryCanOpenAndReturn() async throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = host(fixture)
        app.completeOnboarding()
        let before = app.snapshot
        let course = app.learningFlow
        let first = try #require(course.nodes.first)
        let second = course.nodes[1]
        let index = try #require(app.mayaHost?.index)
        course.select(second)
        #expect(index.labels(for: course.detailNode).isEmpty)
        #expect(app.roadmapVisit(.lesson(1)) == nil)
        #expect(app.roadmapVisit(.lesson(0)) == nil)
        #expect(app.roadmapVisit(.today) != nil)
        #expect(app.roadmapVisit(.map)?.destination == .map)
        #expect(course.detailNode == second)
        course.select(first)
        #expect(index.labels(for: course.detailNode).count == 5)
        #expect(app.roadmapVisit(.lesson(1)) == nil)
        #expect(app.roadmapVisit(.progress) == nil)
        #expect(app.roadmapVisit(.card(CardKey(lesson: 0, sign: 2))) == nil)
        let selected = try #require(app.roadmapVisit(.lesson(0)))
        #expect(selected.destination == .lesson(0))
        #expect(selected.id != app.roadmapVisit(.lesson(0))?.id)
        #expect(course.detailNode == first)
        course.startSelectedNodeAfterDetailDismissal()
        #expect(app.roadmapVisit(.mistakes)?.destination == .mistakes)
        try await Task.sleep(for: .milliseconds(300))
        #expect(course.activeNode == nil)
        #expect(course.startNode(id: first.id))
        #expect(app.roadmapVisit(.today) == nil)
        #expect(app.roadmapVisit(.map) == nil)
        course.dismissActiveNode()
        course.showSections()
        #expect(app.roadmapVisit(.map) == nil)
        #expect(app.roadmapVisit(.today) == nil)
        #expect(app.snapshot == before)
        #expect(try fixture.store.load() == before)
    }

    @Test func committedPracticeIsSeparateAndLabelsSuppressOnlyAssistedReview() async throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        var container = AppContainer.demo
        var capture = 0
        container.startCamera = { _ in capture += 1 }
        let app = host(fixture, container: container)
        app.completeOnboarding()
        let before = app.snapshot
        let courseFile = fixture.directory.appending(path: "snapshot")
        let bytes = try Data(contentsOf: courseFile)
        let file = fixture.directory.appending(path: "MayaPractice/Schedule.json")
        let memory = PracticeMemory(file: file)
        let practice = try #require(MayaPracticeHost(gestures: app.gestures, memory: memory))
        let content = try await practice.load()
        #expect(!memory.enabled && memory.mistakes == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        try memory.setEnabled(true)
        #expect(memory.mistakes == nil)
        try memory.setMistakes(true, generation: memory.generation)
        let time = Date(timeIntervalSince1970: 1_800_000_000)
        let key = CardKey(lesson: 0, sign: 1)
        let batch = RecallBatch(generation: memory.generation, started: time, ended: time, daily: false,
                                events: [RecallEvent(key: key, signal: .miss, time: time)], zone: .gmt,
                                misses: [MissedSign(key: key, other: 2, source: .meaning)])
        try memory.commit(batch)
        #expect(throws: (any Error).self) { try memory.commit(batch) }
        #expect(practice.summary == "В работе · 1 из 50 жестов")
        let due = time.addingTimeInterval(MistakeBook.delay)
        #expect(memory.memoryQuestion(content: content, at: due)?.key == key)
        let stored = try Data(contentsOf: file)
        let labels = practice.index.labels(for: app.learningFlow.nodes.first)
        memory.markAssisted(labels, at: due.addingTimeInterval(-1))
        #expect(memory.memoryQuestion(content: content, at: due) == nil)
        #expect(memory.reviewCandidate(in: 0, at: due) == nil)
        #expect(try Data(contentsOf: file) == stored)
        let generation = memory.generation
        practice.enteredBackground()
        #expect(memory.generation != generation)
        #expect(memory.mistakes?[key]?.pending == true)
        try memory.setEnabled(false)
        #expect(practice.summary == "Память практики на паузе")
        #expect(memory.mistakes == nil)
        try memory.erase()
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(practice.summary == "Память практики выключена")
        #expect(try Data(contentsOf: courseFile) == bytes)
        #expect(try fixture.store.load() == before)
        #expect(app.snapshot == before)
        #expect(capture == 0)
    }
}
