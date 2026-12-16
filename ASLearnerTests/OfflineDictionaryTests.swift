import Foundation
import LearningDomain
import LearningProgress
import Testing
@testable import ASLearner

@MainActor
struct OfflineDictionaryTests {
    private let locale = Locale(identifier: "ru_RU")

    @Test func offlineQueryMatchesNamesAndCategoriesInCatalogueOrder() {
        let dictionary = OfflineDictionary(gestures: GestureRepository.gestures, source: .prototype)
        func results(_ query: String) -> [GestureType] {
            dictionary.results(for: query, locale: locale).map(\.id)
        }
        #expect(results("приВЕ") == [.hello])
        #expect(results("  отвеТ  ") == [.yes, .no])
        #expect(results("\tЛюБлЮ \n те") == [.iLoveYou])
        #expect(results("ь?!").isEmpty)
        #expect(results("") == GestureRepository.gestures.map(\.type))
        #expect(results(" \n ") == results(""))
    }

    @Test func demoUsesTenExperimentalEntriesAndFourBundledImages() throws {
        let container = AppContainer.demo
        let dictionary = OfflineDictionary(gestures: container.gestures, source: container.dictionarySource)
        #expect(dictionary.entries.count == 10)
        #expect(dictionary.entries.allSatisfy { $0.assessment == .experimental })
        #expect(dictionary.entries.filter(\.hasDiagram).map(\.id) == [.yes, .no, .hello, .thankYou])
        let thanks = try #require(dictionary.entry(for: .thankYou))
        #expect(thanks.gesture.russianName == "Спасибо")
        #expect(thanks.gesture.category == "База")
        #expect(!thanks.gesture.difficulty.rawValue.isEmpty)
        #expect(!thanks.gesture.executionDescription.isEmpty)
        #expect(dictionary.entry(for: .please)?.hasDiagram == false)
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
            .pending(.yes), .rejected(.no), .approved(try reference(.help)),
            .approved(try reference(.hello)), .pending(.hello)
        ]
        let scoped = OfflineDictionary(
            gestures: GestureRepository.gestures, source: .published(SignReview(decisions: decisions))
        )
        #expect(scoped.results(for: "ответы", locale: locale).isEmpty)
        #expect(scoped.results(for: "Помощь", locale: locale).isEmpty)
        #expect(scoped.results(for: "ОБРА", locale: locale).map(\.id) == [.help])
        #expect(scoped.results(for: "", locale: locale).map(\.id) == [.help])
        for id in [GestureType.yes, .no, .hello, .good] {
            #expect(scoped.entry(for: id) == nil)
        }
        let detail = try #require(scoped.entry(for: .help))
        #expect(detail.assessment == .rehearsal)
        #expect(detail.gesture.executionDescription == "Инструкция для проверки")
        #expect(!detail.hasDiagram)

        let empty = OfflineDictionary(gestures: GestureRepository.gestures, source: .published(SignReview(decisions: [])))
        #expect(empty.results(for: "", locale: locale).isEmpty)
        #expect(empty.entry(for: .help) == nil)
    }

    @Test func assessmentNeedsEvidenceForThisSignAndTheAvailableVersion() throws {
        let sign = try reference(.yes)
        let assessor = try #require(SignReview.Assessor(version: "v1", evidence: .motion))
        let validation = try #require(SignReview.Validation(reference: sign, assessor: assessor, report: "test only"))
        let review = SignReview(decisions: [.approved(sign), .approved(try reference(.no))], validations: [validation])
        let catalogue = OfflineDictionary(
            gestures: GestureRepository.gestures, source: .published(review), assessor: { _ in assessor }
        )
        #expect(catalogue.entry(for: .yes)?.assessment == .available)
        #expect(catalogue.entry(for: .no)?.assessment == .rehearsal)
        let other = OfflineDictionary(
            gestures: GestureRepository.gestures,
            source: .published(review), assessor: { _ in SignReview.Assessor(version: "v2", evidence: .motion) }
        )
        #expect(other.entry(for: .yes)?.assessment == .rehearsal)
    }

    @Test func hostCannotUseThePrototypeServiceOrArtworkForAnUnrelatedReport() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let approved = try reference(.yes)
        let other = try #require(SignReview.Assessor(version: "unavailable", evidence: .motion))
        let report = try #require(SignReview.Validation(reference: approved, assessor: other, report: "test only"))
        let review = SignReview(decisions: [.approved(approved), .rejected(.no)], validations: [report])
        var container = AppContainer.demo
        container.dictionarySource = .published(review)
        let app = AppViewModel(container: container, defaults: fixture.defaults, store: fixture.store)
        #expect(app.gestures.map(\.type) == [.yes])
        #expect(app.gestures.first?.executionDescription == approved.movement)
        let entry = try #require(app.offlineDictionary.entry(for: .yes))
        #expect(entry.assessment == .rehearsal)
        #expect(!entry.hasDiagram)
        let approvedDiagram = OfflineDictionary(
            gestures: container.gestures, source: .published(review, diagrams: [approved])
        )
        #expect(approvedDiagram.entry(for: .yes)?.hasDiagram == true)
        container.dictionarySource = .published(SignReview(decisions: []))
        let empty = AppViewModel(container: container, defaults: fixture.defaults, store: fixture.store)
        #expect(empty.gestures.isEmpty)
        #expect(empty.offlineDictionary.entries.isEmpty)
        #expect(empty.quizGenerationContext.learnedGestures.isEmpty)
    }

    @Test func publishedCatalogueCannotStartThePrototypeCameraFromCourseHistory() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let course = LocalLearningFlowService().nodes(in: "basic-gestures")
        var saved = ProgressSnapshot()
        saved.progress.completedLearningNodeIDs = Set(course.map(\.id))
        saved.progress.recognizedGestures = [.yes, .no]
        _ = try fixture.store.commit(saved)
        var container = AppContainer.demo
        container.dictionarySource = .published(SignReview(decisions: [.approved(try reference(.yes))]))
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
