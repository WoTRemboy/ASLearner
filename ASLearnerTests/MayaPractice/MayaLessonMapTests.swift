import SwiftUI
import XCTest
@testable import ASLearner

final class MayaLessonMapTests: XCTestCase {
    @MainActor
    func testAllTopicsOpenInBothLayoutsAndNoPhantomProgress() async throws {
        let content = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let file = fixture.directory.appending(path: "MayaPractice/Schedule.json")
        let memory = PracticeMemory(file: file)
        let map = LessonMapModel(content: content, memory: memory, at: .now)
        XCTAssertEqual(map.access, .off)
        XCTAssertNil(map.total)
        XCTAssertEqual(map.next, .daily)
        XCTAssertEqual(map.topics.map(\.id), Array(0..<10))
        XCTAssertEqual(map.topics.map(\.title), content.lessons.map(\.title))
        XCTAssertTrue(map.topics.allSatisfy { $0.count == nil && !$0.suggested && !$0.review })
        XCTAssertEqual(MapLayout.path.effective(for: .accessibility1), .list)
        XCTAssertEqual(MapLayout.path.effective(for: .large), .path)
        XCTAssertEqual(MapLayout.list.effective(for: .large), .list)
        for topic in map.topics {
            let index = topic.id
            XCTAssertNotNil(UIImage(named: "MayaTopic\(index + 1)"))
            XCTAssertFalse(memory.mapLessonNeedsDecision(index))
            memory.revealMapLesson(index)
            let plan = PracticePlan(content: content, lesson: index)
            XCTAssertEqual(plan.guided().count, 10)
            XCTAssertEqual(PracticeKind.allCases.count, 12)
            for kind in PracticeKind.allCases {
                XCTAssertFalse(plan.steps(kind).isEmpty)
            }
            XCTAssertEqual(PracticeKind.order.title(content.lessons[index]),
                           [4, 5, 8].contains(index) ? "По шагам" : "В фокусе")
            let pair = SignPair(CardKey(lesson: index, sign: 1), 2)
            XCTAssertTrue(content.lessons[index].practice.contrasts.contains { $0.members == pair.members })
            XCTAssertEqual(MistakeDrill(.compare(pair)).examples, [1, 2])
        }
        XCTAssertNotNil(UIImage(named: "MayaLessonMap"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    @MainActor
    func testMapProjectsDailyPartialAndFullCoverageWithoutWrites() async throws {
        let content = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let file = fixture.directory.appending(path: "MayaPractice/Schedule.json")
        let memory = PracticeMemory(file: file)
        let now = Date.now
        func map() -> LessonMapModel { LessonMapModel(content: content, memory: memory, at: now) }
        func record(_ keys: Set<CardKey>) throws {
            try memory.commit(RecallBatch(generation: memory.generation, started: now, ended: now,
                                          daily: false, events: [], targets: keys))
        }
        func exportSynthetic(_ name: String) throws {
            let replay = XCTAttachment(data: try Data(contentsOf: file), uniformTypeIdentifier: "public.json")
            replay.name = name
            replay.lifetime = .keepAlways
            add(replay)
        }
        try memory.setEnabled(true)
        XCTAssertEqual(map().total, 0)
        XCTAssertEqual(map().next, .daily)
        let daily = memory.schedule.plan(at: now)
        try memory.commit(RecallBatch(generation: memory.generation, started: now, ended: now, daily: true,
                                      events: daily.map { RecallEvent(key: $0, signal: .study, time: now) }))
        XCTAssertEqual(map().total, 5)
        let counts = [5, 4, 3, 4, 4, 3, 5, 4, 3, 3]
        for (lesson, count) in counts.enumerated() {
            var keys = Set(daily.filter { $0.lesson == lesson })
            for sign in 0..<5 where keys.count < count { keys.insert(CardKey(lesson: lesson, sign: sign)) }
            try record(keys)
        }
        let key = CardKey(lesson: 2, sign: 1)
        try memory.commit(RecallBatch(generation: memory.generation, started: now, ended: now, daily: false,
                                      events: [RecallEvent(key: key, signal: .request, time: now)]))
        let bytes = try Data(contentsOf: file)
        let generation = memory.generation
        let partial = map()
        XCTAssertEqual(partial.total, 38)
        XCTAssertEqual(partial.topics.compactMap(\.count), counts)
        XCTAssertEqual(partial.next, .lesson(2))
        XCTAssertEqual(partial.topics.filter(\.suggested).map(\.id), [2])
        XCTAssertTrue(partial.topics[2].review)
        memory.revealMapLesson(2)
        XCTAssertEqual(memory.generation, generation)
        XCTAssertEqual(try Data(contentsOf: file), bytes)
        try exportSynthetic("SyntheticMapPartial")
        for lesson in counts.indices where lesson != 6 {
            try record(Set((0..<5).map { CardKey(lesson: lesson, sign: $0) }))
        }
        let full = map()
        XCTAssertEqual(full.total, 50)
        XCTAssertEqual(full.next, .lesson(6))
        XCTAssertTrue(full.topics.allSatisfy { $0.count == 5 })
        try exportSynthetic("SyntheticMapFull")
        memory.reload()
        XCTAssertEqual(map().topics, full.topics)
        try memory.setEnabled(false)
        let paused = map()
        XCTAssertNil(paused.total)
        XCTAssertNil(paused.next)
        XCTAssertEqual(paused.access, .paused)
        XCTAssertTrue(paused.topics.allSatisfy { $0.count == nil && !$0.suggested && !$0.review })
        try memory.setEnabled(true)
        XCTAssertEqual(map().total, 50)
    }

    @MainActor
    func testLaterReviewIsGlobalAndDisclosureSurvivesPause() async throws {
        let content = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let file = fixture.directory.appending(path: "MayaPractice/Schedule.json")
        let memory = PracticeMemory(file: file)
        try memory.setEnabled(true)
        try memory.setMistakes(true, generation: memory.generation)
        let now = Date.now
        let first = CardKey(lesson: 9, sign: 1)
        let second = CardKey(lesson: 2, sign: 1)
        for (offset, key) in [first, second].enumerated() {
            let time = now.addingTimeInterval(-MistakeBook.delay - 60 + Double(offset))
            try memory.commit(RecallBatch(generation: memory.generation, started: time, ended: time, daily: false,
                events: [RecallEvent(key: key, signal: .difficulty, time: time)],
                misses: [MissedSign(key: key, other: 2, source: .matching)]))
        }
        let saved = try Data(contentsOf: file)
        XCTAssertFalse(memory.mapLessonNeedsDecision(9, at: now.addingTimeInterval(-61)))
        XCTAssertTrue(memory.mapLessonNeedsDecision(9, at: now))
        XCTAssertTrue(memory.mapLessonNeedsDecision(2, at: now))
        XCTAssertFalse(memory.mapLessonNeedsDecision(0, at: now))
        let model = LessonMapModel(content: content, memory: memory, at: now)
        XCTAssertEqual(model.next, .check)
        XCTAssertTrue(model.topics.allSatisfy { !$0.suggested && !$0.review })
        XCTAssertEqual(memory.memoryQuestion(content: content, at: now)?.key, first)
        memory.revealMapLesson(2, at: now)
        XCTAssertFalse(memory.mapLessonNeedsDecision(2, at: now))
        XCTAssertEqual(memory.memoryQuestion(content: content, at: now)?.key, first)
        XCTAssertEqual(try Data(contentsOf: file), saved)
        try memory.setEnabled(false)
        let paused = try Data(contentsOf: file)
        XCTAssertNil(memory.memoryQuestion(content: content, at: now))
        memory.revealMapLesson(9, at: now)
        XCTAssertEqual(try Data(contentsOf: file), paused)
        try memory.setEnabled(true)
        XCTAssertNil(memory.memoryQuestion(content: content, at: now))
        memory.reload()
        XCTAssertEqual(memory.memoryQuestion(content: content, at: now)?.key, first)
        memory.revealMapLesson(9, at: now)
        XCTAssertEqual(memory.memoryQuestion(content: content, at: now)?.key, second)
    }

    @MainActor
    func testUnreadableProfileStaysUntouchedThroughRetry() async throws {
        let content = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let file = fixture.directory.appending(path: "Unavailable.json")
        let unknown = Data("future version".utf8)
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        try unknown.write(to: file)
        let memory = PracticeMemory(file: file)
        for _ in 0..<2 {
            let map = LessonMapModel(content: content, memory: memory, at: .now)
            XCTAssertEqual(map.access, .unavailable)
            XCTAssertNil(map.next)
            XCTAssertNil(map.total)
            XCTAssertEqual(map.topics.count, 10)
            XCTAssertTrue(map.topics.allSatisfy { $0.count == nil && !$0.review && !$0.suggested })
            memory.revealMapLesson(2)
            XCTAssertThrowsError(try memory.setEnabled(true))
            memory.reload()
            XCTAssertEqual(try Data(contentsOf: file), unknown)
        }
    }
}
