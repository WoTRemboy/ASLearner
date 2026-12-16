import Foundation
import LearningDomain
import LearningProgress
import Testing
@testable import ASLearner

@MainActor
struct OfflineDictionaryTests {
    private let locale = Locale(identifier: "ru_RU")

    @Test func offlineQueryMatchesNamesAndCategoriesInCatalogueOrder() {
        let all = GestureRepository.gestures
        func results(_ query: String) -> [GestureType] {
            GestureRepository.sections(matching: query, in: all, locale: locale).flatMap(\.signs).map(\.type)
        }
        #expect(results("приВЕ") == [.rslHello])
        #expect(results("  отвеТ  ") == GestureRepository.lessons[1].gestureTypes)
        #expect(results("\tОТВЕТЫ \n И  поМ") == results("ответы"))
        #expect(results("рЕбён") == results("РЕБЕН"))
        #expect(results("ь?!").isEmpty)
        #expect(results("") == all.map(\.type))
        #expect(results(" \n ") == results(""))
    }

    @Test func demoKeepsAllMayaExamplesAndNeverGrantsCredit() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = AppViewModel(container: .demo, defaults: fixture.defaults, store: fixture.store)
        let dictionary = app.offlineDictionary
        #expect(dictionary.entries.count == 50)
        #expect(app.gestures == GestureRepository.gestures)
        let before = app.snapshot
        for sign in app.gestures {
            let entry = try #require(dictionary.entry(for: sign.type))
            #expect(entry.assessment == .study)
            let clip = try #require(entry.gesture.clip)
            #expect(Bundle.main.url(forResource: clip, withExtension: "gif") != nil)
            #expect(app.applyGestureAward(for: sign.type, lessonID: nil) == nil)
        }
        #expect(dictionary.entry(for: .hello) == nil)
        #expect(app.snapshot == before)
    }

    private func reference(_ sign: GestureType) throws -> SignReview.Reference {
        try #require(SignReview.Reference(
            sign: sign, source: "test", revision: "1",
            meaning: "Образец", movement: "Инструкция для проверки",
            acceptedVariants: ["fixture"], approval: "test only", requiredEvidence: .motion
        ))
    }

    @Test func clearingSearchAndOpeningDirectlyCannotBypassPublicationRules() throws {
        let decisions: [SignReview.Decision] = [
            .pending(.rslYes), .rejected(.rslGood), .approved(try reference(.rslHelp)),
            .approved(try reference(.rslHello)), .pending(.rslHello)
        ]
        let scoped = OfflineDictionary(
            gestures: GestureRepository.gestures, source: .published(SignReview(decisions: decisions))
        )
        func results(_ text: String) -> [GestureType] {
            GestureRepository.search(text, in: scoped.entries.map(\.gesture), locale: locale).map(\.type)
        }
        #expect(results("знакомство").isEmpty)
        #expect(results("Помочь").isEmpty)
        #expect(results("ОБРА") == [.rslHelp])
        #expect(results("") == [.rslHelp])
        for id in [GestureType.rslYes, .rslGood, .rslHello, .rslBook, .hello] {
            #expect(scoped.entry(for: id) == nil)
        }
        let detail = try #require(scoped.entry(for: .rslHelp))
        #expect(detail.assessment == .rehearsal)
        #expect(detail.gesture.executionDescription == "Инструкция для проверки")
        #expect(detail.gesture.clip == nil)
    }

    @Test func assessmentNeedsEvidenceForThisSignAndTheAvailableVersion() throws {
        let sign = try reference(.rslYes)
        let assessor = try #require(SignReview.Assessor(version: "v1", evidence: .motion))
        let validation = try #require(SignReview.Validation(reference: sign, assessor: assessor, report: "test only"))
        let review = SignReview(decisions: [.approved(sign), .approved(try reference(.rslGood))], validations: [validation])
        let catalogue = OfflineDictionary(
            gestures: GestureRepository.gestures, source: .published(review), assessor: { _ in assessor }
        )
        #expect(catalogue.entry(for: .rslYes)?.assessment == .available)
        #expect(catalogue.entry(for: .rslGood)?.assessment == .rehearsal)
        let other = OfflineDictionary(
            gestures: GestureRepository.gestures,
            source: .published(review), assessor: { _ in SignReview.Assessor(version: "v2", evidence: .motion) }
        )
        #expect(other.entry(for: .rslYes)?.assessment == .rehearsal)
    }

    @Test func hostCannotUseDraftArtworkOrReopenAnExcludedSignByID() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let approved = try reference(.rslYes)
        let other = try #require(SignReview.Assessor(version: "unavailable", evidence: .motion))
        let report = try #require(SignReview.Validation(reference: approved, assessor: other, report: "test only"))
        let review = SignReview(decisions: [.approved(approved), .rejected(.rslHello)], validations: [report])
        var container = AppContainer.demo
        container.dictionarySource = .published(review)
        let app = AppViewModel(container: container, defaults: fixture.defaults, store: fixture.store)
        #expect(app.gestures.map(\.type) == [.rslYes])
        #expect(app.gestures.first?.executionDescription == approved.movement)
        #expect(app.offlineDictionary.entry(for: .rslYes)?.assessment == .rehearsal)
        #expect(app.gesture(for: .rslYes).clip == nil)
        #expect(app.gesture(for: .rslHello).clip == nil)
        #expect(app.gesture(for: .rslHello).executionDescription != GestureRepository.gesture(for: .rslHello).executionDescription)
        container.dictionarySource = .published(GestureRepository.review)
        let empty = AppViewModel(container: container, defaults: fixture.defaults, store: fixture.store)
        #expect(empty.gestures.isEmpty)
        #expect(empty.offlineDictionary.entries.isEmpty)
        #expect(empty.quizGenerationContext.learnedGestures.isEmpty)
        #expect(empty.destination(for: IntroductoryCourse.module.nodes[0]) == nil)
    }

    @Test func publishedCatalogueCannotStartThePrototypeCameraFromCourseHistory() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let course = LocalLearningFlowService(modules: PrototypeCourse.modules).nodes(in: "basic-gestures")
        var saved = ProgressSnapshot()
        saved.progress.completedLearningNodeIDs = Set(course.map(\.id))
        saved.progress.recognizedGestures = [.yes, .no]
        _ = try fixture.store.commit(saved)
        var container = AppContainer.demo
        container.dictionarySource = .published(SignReview(decisions: [.approved(try reference(.rslYes))]))
        let app = AppViewModel(container: container, defaults: fixture.defaults, store: fixture.store)
        let practice = try #require(course.first { $0.type == .gesturePractice })
        let quiz = try #require(course.first { $0.type == .quiz })
        #expect(app.learningFlow.nodes.isEmpty)
        #expect(app.learningSections.isEmpty)
        #expect(app.lessons.isEmpty)
        #expect(app.progress.recognizedGestures.isEmpty)
        #expect(app.snapshot.progress.recognizedGestures == [.yes, .no])
        let late = try fixture.accepted(practice, id: UUID())
        let before = app.snapshot
        #expect(app.finishPractice(practice, outcome: late) == nil)
        #expect(app.applyGestureAward(for: .yes, lessonID: nil) == nil)
        #expect(app.snapshot == before)
        #expect(app.destination(for: practice) == nil)
        #expect(app.destination(for: quiz) == nil)
        #expect(app.quizGenerationContext.learnedGestures.isEmpty)
    }
}
