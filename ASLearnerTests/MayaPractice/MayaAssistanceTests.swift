import SwiftUI
import UIKit
import XCTest
@testable import ASLearner

final class MayaAssistanceTests: XCTestCase {
    @MainActor
    func testVisibleSampleAndDictionaryRowsSuppressOnlyNamedTargets() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let file = fixture.directory.appending(path: "MayaPractice/Schedule.json")
        let memory = PracticeMemory(file: file)
        let host = try XCTUnwrap(MayaPracticeHost(gestures: GestureRepository.gestures, memory: memory))
        let content = try await host.load()
        try memory.setEnabled(true)
        try memory.setMistakes(true, generation: memory.generation)
        let start = Date.now.addingTimeInterval(-MistakeBook.delay - 60)
        let pair = SignPair(CardKey(lesson: 0, sign: 1), 2)
        let hidden = SignPair(CardKey(lesson: 9, sign: 1), 2)
        for examples in [pair, hidden] {
            let events = examples.keys.map { RecallEvent(key: $0, signal: .difficulty, time: start) }
            let misses = examples.keys.map { key in
                MissedSign(key: key, other: key.sign == 1 ? 2 : 1, source: .matching)
            }
            try memory.commit(RecallBatch(generation: memory.generation, started: start, ended: start,
                                          daily: false, events: events, misses: misses))
        }
        let saved = try Data(contentsOf: file)
        // Only the isolated synthetic fixture is exported for the delayed UI check.
        let replay = XCTAttachment(data: saved, uniformTypeIdentifier: "public.json")
        replay.name = "SyntheticMayaRecall"
        replay.lifetime = .keepAlways
        add(replay)
        XCTAssertTrue(memory.assisted(at: .now).isEmpty)
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        func show<V: View>(_ items: V) async throws {
            let view = ScrollView { items }.frame(width: 300, height: 220)
                .environment(\.scenePhase, .active)
                .environment(\.mayaPracticeHost, host)
            let controller = UIHostingController(rootView: view)
            window.rootViewController = controller
            window.isHidden = false
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(500))
        }

        // SwiftUI can lay out the previous navigation destination behind Memory.
        // Neither that destination nor an inactive scene is evidence of seeing names.
        let namedRow = MistakePairLink(content: content, memory: memory, pair: pair, count: 0) { _ in XCTFail() }
        try await show(namedRow.environment(\.mayaHubCovered, true))
        XCTAssertTrue(memory.assisted(at: .now).isEmpty)
        try await show(namedRow.environment(\.scenePhase, .inactive))
        XCTAssertTrue(memory.assisted(at: .now).isEmpty)
        try await show(VStack {
            MistakePairLink(content: content, memory: memory, pair: pair, count: 0) { _ in XCTFail() }
            Color.clear.frame(height: 1200)
            MistakePairLink(content: content, memory: memory, pair: hidden, count: 1) { _ in XCTFail() }
        })
        XCTAssertEqual(memory.assisted(at: .now), Set(pair.keys))
        XCTAssertTrue(hidden.keys.contains(try XCTUnwrap(memory.memoryQuestion(content: content)?.key)))
        window.rootViewController = nil
        memory.reload()
        try await show(VStack {
            Text("Я").modifier(MayaDictionaryExposure(sign: GestureRepository.topics[0].signs[1]))
            Color.clear.frame(height: 1200)
            Text("Ты").modifier(MayaDictionaryExposure(sign: GestureRepository.topics[0].signs[2]))
        })
        XCTAssertEqual(memory.assisted(at: .now), Set([pair.keys[0]]))
        window.rootViewController = nil
        memory.reload()
        XCTAssertTrue(memory.assisted(at: .now).isEmpty)
        memory.revealMapLesson(pair.lesson)
        XCTAssertEqual(memory.assisted(at: .now), Set(pair.keys))
        XCTAssertEqual(try Data(contentsOf: file), saved)
    }

    @MainActor
    func testOnlyUnlockedVisibleChoicesCanHelpAFutureRound() async throws {
        let host = try XCTUnwrap(MayaPracticeHost(gestures: GestureRepository.gestures,
                                                   memory: PracticeMemory(file: nil)))
        let content = try await host.load()
        var session = MayaPracticeSession(plan: PracticePlan(content: content, lesson: 0))
        session.send(.start(.activity(.check)), from: session.token)
        let first = try XCTUnwrap(session.step)
        let word = try XCTUnwrap(first.options.first { $0 != first.target })
        let original = session.token
        session.send(.visibleWord(word), from: original)
        XCTAssertTrue(session.revealed.isEmpty)
        session.send(.watched, from: original)
        session.send(.visibleWord(-1), from: original)
        session.send(.visibleWord(first.target), from: UUID())
        XCTAssertTrue(session.revealed.isEmpty)
        session.send(.visibleWord(word), from: original)
        session.send(.visibleWord(word), from: original)
        session.send(.pick(first.target), from: original)
        session.send(.visibleWord(first.target), from: original)
        XCTAssertEqual(session.revealed, Set([CardKey(lesson: 0, sign: word)]))
        XCTAssertEqual(session.responses.first?.choice, first.target)
        session.send(.close, from: session.token)
        session.send(.discard, from: session.token)
        XCTAssertTrue(session.revealed.isEmpty)
    }

    @MainActor
    func testAnOptionCanOnlyHelpALaterQuestionInTheSameRound() async throws {
        let host = try XCTUnwrap(MayaPracticeHost(gestures: GestureRepository.gestures,
                                                   memory: PracticeMemory(file: nil)))
        let content = try await host.load()
        for kind in [PracticeKind.meaning, .check] {
            var session = MayaPracticeSession(plan: PracticePlan(content: content, lesson: 0))
            let generation = UUID()
            session.send(.start(.activity(kind)), from: session.token, generation: generation)
            let first = try XCTUnwrap(session.steps.first)
            // Four of five words are offered. At least one other target is among them.
            let hinted = try XCTUnwrap(session.steps.dropFirst().first { first.options.contains($0.target) })
            let keys = [first, hinted].map { CardKey(lesson: 0, sign: $0.target) }
            let old = Date.now.addingTimeInterval(-MistakeBook.delay - 60)
            var book = MistakeBook()
            let previous = RecallBatch(generation: generation, started: old, ended: old, daily: false,
                                       events: keys.map { RecallEvent(key: $0, signal: .difficulty, time: old) },
                                       misses: keys.map {
                MissedSign(key: $0, other: $0 == keys[0] ? keys[1].sign : keys[0].sign, source: .matching)
            })
            try book.record(previous, excluding: [])
            for step in session.steps {
                session.send(.watched, from: session.token)
                for id in step.options { session.send(.visibleWord(id), from: session.token) }
                session.send(.pick(step.target), from: session.token)
                session.send(.next, from: session.token)
            }
            let batch = try XCTUnwrap(session.takeSubmission())
            XCTAssertEqual(batch.events.count, 3)
            XCTAssertTrue(batch.events.allSatisfy { $0.signal == .match })
            try book.record(batch, excluding: [])
            XCTAssertEqual(book.recovered, [keys[0]])
            XCTAssertEqual(book.pending, [keys[1]])
        }
    }
}
