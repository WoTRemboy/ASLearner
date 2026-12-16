import Foundation
import LearningDomain
import LearningFeature
import Testing
@testable import ASLearner

@MainActor
struct StarterReviewTests {
    @Test func onlyTheFiftySlovoExamplesAppearInTheCourseAndDictionary() throws {
        let signs = GestureRepository.gestures
        let lessons = GestureRepository.lessons
        let all = signs.map(\.type)
        #expect(signs.count == 50)
        #expect(Set(all).count == 50)
        #expect(Set(signs.map(\.russianName)).count == 50)
        #expect(Set(signs.compactMap(\.clip)).count == 50)
        #expect(all.allSatisfy { $0.isSlovo })
        #expect(all == GestureType.allCases.filter(\.isSlovo))
        #expect(Set(all).isDisjoint(with: PrototypeGestures.gestures.map(\.type)))
        #expect(GestureRepository.review.lessons(for: all).isEmpty)
        #expect(lessons.count == 10)
        #expect(lessons.flatMap(\.gestureTypes) == all)
        let course = LocalLearningFlowService()
        try #require(course.modules().count == 1)
        let nodes = course.modules()[0].nodes
        #expect(nodes.map(\.id) == lessons.map(\.id))
        for (lesson, node) in zip(lessons, nodes) {
            let blocks = try #require(IntroductoryCourse.content.theory[node.id])
            #expect(blocks.count == 5)
            #expect(blocks.compactMap(\.example) == lesson.gestureTypes)
            for block in blocks {
                let type = try #require(block.example)
                let sign = GestureRepository.gesture(for: type)
                #expect(sign.category == lesson.title)
                #expect(sign.executionDescription == block.text)
                #expect(!block.text.isEmpty)
                #expect(block.title == sign.russianName)
            }
        }
    }

    @Test func partialSearchPreservesTopicOrderAndHandlesSpelling() {
        let all = GestureRepository.gestures
        func find(_ text: String) -> [GestureType] {
            GestureRepository.search(text, in: all).map(\.type)
        }
        let full = GestureRepository.sections(matching: "", in: all)
        #expect(full.map(\.id) == GestureRepository.lessons.map(\.title))
        #expect(full.flatMap(\.signs) == all)
        let alternate = GestureRepository.sections(matching: "Вежливость", in: PrototypeGestures.gestures)
        #expect(alternate.flatMap(\.signs).map(\.type) == [.please])
        #expect(find("   ") == all.map(\.type))
        #expect(find("рЕБЕН") == [.rslChild])
        #expect(find("  ПРИВЕТ  ") == [.rslHello])
        #expect(find("В ШКОЛЕ") == GestureRepository.lessons[6].gestureTypes)
        #expect(find("СЧЕТ") == GestureRepository.lessons[7].gestureTypes)
        #expect(find("Спасибо").isEmpty)
        #expect(find("нет такого жеста").isEmpty)
        #expect(GestureRepository.gesture(for: .yes).clip == nil)
        #expect(GestureRepository.gesture(for: .rslYes).clip == "900-b")
    }

    @Test func offlineMediaOpensAndSeeksAcrossAllTenTopics() async throws {
        let clips = [
            "476-a 718-a 711-a 592-b 474-b", "900-b 540-a 766-a 693-b 933-b",
            "516-b 901-a 521-b 604-b 630-a", "760-b 733-b 734-b 840-b 566-b",
            "528-b 553-b 727-b 818-b 856-a", "549-a 651-a 662-b 449-a 776-a",
            "722-b 548-a 695-a 682-b 509-a", "555-a 621-b 707-b 737-b 602-a",
            "554-b 653-a 582-b 597-a 715-b", "543-a 911-b 641-a 744-b 503-a"
        ].flatMap { $0.split(separator: " ").map(String.init) }
        #expect(clips == GestureRepository.gestures.compactMap(\.clip))
        let credits = try #require(Bundle.main.url(forResource: "MayaCredits", withExtension: "txt"))
        let sources = try String(contentsOf: credits, encoding: .utf8)
        #expect(Bundle.main.url(forResource: "Slovo-license-ru", withExtension: "pdf") != nil)
        var count = 0
        for clip in clips {
            let url = try #require(Bundle.main.url(forResource: clip, withExtension: "gif"))
            #expect(sources.contains(clip))
            let thumbnail = await MayaAnimation.thumbnail(url: url)
            #expect(thumbnail?.height == 220)
            let movie = MayaAnimation()
            let poster = try await movie.load(url: url, poster: true)
            #expect(poster.index == poster.count / 3)
            #expect(poster.image.width == 720 && poster.image.height == 760)
            let first = try await movie.frame(at: 0)
            let last = try await movie.frame(at: first.count - 1)
            #expect(first.delay == .milliseconds(30))
            // The export rounds each 30 fps boundary to the nearest centisecond.
            let end = (last.count * 100 + 15) / 30
            let previous = (last.index * 100 + 15) / 30
            #expect(last.delay == .milliseconds((end - previous) * 10), "Unexpected hold in \(clip)")
            var playback = MayaPlayback(first: first)
            playback.present(last, for: playback.revision)
            #expect(playback.interval(slow: false) == last.delay)
            #expect(playback.interval(slow: true) == last.delay * 2)
            let loop = try await playback.next(using: movie)
            #expect(loop.index == 0 && loop.image === first.image)
            count += first.count
        }
        #expect(count == 2526)
        let movie = MayaAnimation()
        await #expect(throws: MayaAnimation.Failure.self) { try await movie.load(url: nil, poster: false) }
        await #expect(throws: MayaAnimation.Failure.self) { try await movie.load(url: credits, poster: false) }
    }

    @Test func replayImmediatelyRestoresTheFirstImageAndRejectsLateFrames() async throws {
        let url = try #require(Bundle.main.url(forResource: "548-a", withExtension: "gif"))
        let movie = MayaAnimation()
        let first = try await movie.load(url: url, poster: false)
        let poster = try await movie.frame(at: first.count / 3)
        var playback = MayaPlayback(first: first, poster: poster)
        #expect(!playback.playing && playback.frame.index == poster.index)

        for _ in 0..<3 {
            let previous = playback.revision
            let pending = try await playback.next(using: movie)
            playback.restart()
            #expect(playback.playing && playback.frame.image === first.image)
            playback.present(pending, for: previous)
            #expect(playback.frame.index == 0)
        }

        let second = try await playback.next(using: movie)
        playback.present(second, for: playback.revision)
        #expect(playback.frame.index == 1)
        playback.playing = false
        let pending = try await playback.next(using: movie)
        playback.present(pending, for: playback.revision)
        #expect(playback.frame.index == 1)
        playback.restart()
        #expect(playback.playing && playback.frame.image === first.image)
    }

    @Test func oldProgressSurvivesWithoutCreditingNewLessons() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let legacy = fixture.launch()
        legacy.completeOnboarding()
        legacy.applyLearningNodeAward(legacy.learningFlow.nodes[0])
        legacy.finishPractice(legacy.learningFlow.nodes[1], outcome: .skipped(UUID()))
        legacy.applyGestureAward(for: .yes, lessonID: nil)
        let initial = legacy.snapshot

        func launch() -> AppViewModel {
            AppViewModel(defaults: fixture.defaults, store: fixture.store)
        }
        let app = launch()
        #expect(app.hasCompletedOnboarding)
        #expect(app.snapshot == initial)
        #expect(app.learningFlow.module?.id == "rsl-beginner")
        #expect(app.completedLearningStepCount == 0)
        #expect(app.learningFlow.skippedCount == 0)
        #expect(app.quizGenerationContext.learnedGestures.isEmpty)
        #expect(app.applyGestureAward(for: .rslYes, lessonID: nil) == nil)
        #expect(app.snapshot == initial)
        let nodes = app.learningFlow.nodes
        try #require(nodes.count == 10)
        #expect(app.destination(for: nodes[1]) == nil)
        #expect(app.applyLearningNodeAward(nodes[1]) == nil)
        for (index, node) in nodes.enumerated() {
            #expect(app.learningFlow.currentAvailableNodeID == node.id)
            guard case let .theory(blocks) = app.destination(for: node) else {
                Issue.record("Lesson has no sign pages")
                return
            }
            #expect(blocks.count == 5)
            #expect(app.applyLearningNodeAward(node)?.gainedXP == 10)
            #expect(app.applyLearningNodeAward(node)?.gainedXP == 0)
            #expect(app.completedLearningStepCount == index + 1)
        }
        let restored = launch()
        #expect(restored.learningFlow.moduleProgress == 1)
        #expect(restored.progress.xp == initial.progress.xp + 100)
        #expect(restored.progress.recognizedGestures == initial.progress.recognizedGestures)
        #expect(restored.progress.quizScores == initial.progress.quizScores)
        #expect(restored.snapshot.pendingSkips == initial.pendingSkips)
        #expect(restored.completedLearningStepCount == 10)
    }
}
