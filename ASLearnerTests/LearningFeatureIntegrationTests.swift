import Foundation
import LearningDomain
import LearningFeature
import LearningProgress
import PracticeFeature
import SwiftUI
import Testing
import UIKit
@testable import ASLearner

@MainActor
struct LearningFeatureIntegrationTests {
    @Test func courseDictionaryAndProfileUseTheSameInjectedCatalogue() async throws {
        let suite = "LearningFeature-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let next = LearningNode(id: "extension-intro", title: "Next", subtitle: "New theory",
                                type: .theoreticalLesson, status: .available, order: 11, xpReward: 10)
        let module = LearningModule(id: "section-3", title: "Second", description: "", nodes: [next])
        let modules = PrototypeCourse.modules + [module]
        var content = PrototypeCourse.content
        let page = TheoryBlock(symbolName: "book", title: next.title, text: next.subtitle, notes: [])
        content.theory[next.id] = [page]
        content.materials[next.id] = QuizStudyMaterial(
            id: next.id, title: next.title, summary: next.subtitle, keyFacts: [], area: .signLanguageBasics
        )
        let rules = ProgressService { Date(timeIntervalSince1970: 1_800_000_000) }
        let llm = MockLocalLLMService()
        var starts = 0
        let container = AppContainer(
            gestureRecognitionService: MockGestureRecognitionService(),
            quizGenerationService: AdaptiveQuizGenerationService(localLLMService: llm, source: .prototype),
            gamificationService: GamificationService(progressService: rules),
            localLLMService: llm,
            makeCourse: { LocalLearningFlowService(modules: modules, progressService: rules) },
            lessonContent: content,
            gestures: PrototypeGestures.gestures,
            startCamera: { camera in
                starts += 1
                camera.onReady?()
            }
        )
        let folder = URL.temporaryDirectory.appending(path: suite)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ProgressStore(url: folder.appending(path: "snapshot"))
        let app = AppViewModel(container: container, defaults: defaults, store: store)
        let flow = app.learningFlow
        let originalIDs = flow.nodes.map(\.id)
        #expect(flow.sections.map(\.totalCount) == [10, 1])
        #expect(flow.module?.id == "basic-gestures")
        #expect(app.learningSections.filter { $0.id == module.id }.count == 1)
        #expect(app.learningSections[1].totalCount == 1)
        #expect(flow.complete(next) == nil)
        #expect(app.destination(for: next) == nil)
        var kinds: [StepKind] = []
        for id in originalIDs {
            #expect(flow.currentAvailableNodeID == id)
            let node = try #require(flow.nodes.first { $0.id == id })
            kinds.append(node.type)
            switch try #require(app.destination(for: node)) {
            case .theory(let pages):
                #expect(pages.count == 3)
                let session = LearningTaskSessionViewModel(pageCount: pages.count + 1)
                for _ in pages { session.moveForward(canMoveForward: true) }
                #expect(session.isResultPage)
                app.applyLearningNodeAward(node)
            case .practice:
                let target = try #require(node.gestureId)
                let step = StepID(rawValue: id)
                let recognition = container.makeRecognition(target, origin: .course(step))
                let practice = PracticeAttempt(recognition: recognition)
                let result = try await accepted(recognition, target: target)
                #expect(practice.accepts(result, for: step))
                #expect(!practice.accepts(result, for: StepID(rawValue: next.id)))
                app.finishPractice(node, outcome: .accepted(result))
            case .quiz:
                let quiz = LearningQuizSessionViewModel(node: node)
                await quiz.generateQuestions(
                    service: container.quizGenerationService, gestures: app.gestures, context: app.quizGenerationContext
                )
                try #require(quiz.questions.count >= 3)
                #expect(Set(quiz.questions.map(\.prompt)).count == quiz.questions.count)
                if let target = node.gestureId {
                    #expect(quiz.questions.allSatisfy { $0.gesture == target })
                }
                for question in quiz.questions {
                    let answer = try #require(question.correctAnswer)
                    quiz.select(answer, for: question)
                    quiz.moveForward()
                }
                #expect(quiz.currentPage == .practice)
                let submission = QuizSubmissionID(step: StepID(rawValue: id))
                let target = node.gestureId ?? .hello
                let recognition = container.makeRecognition(target, origin: .quiz(submission))
                let result = try await accepted(recognition, target: target)
                #expect(result.attempt.origin == .quiz(submission))
                quiz.completePractice()
                quiz.moveForward()
                #expect(quiz.isResultPage)
                #expect(quiz.correctAnswersCount == quiz.questions.count)
                app.finishQuiz(node, submissionID: submission.id, questions: quiz.questions,
                               selectedAnswers: quiz.selectedAnswers, outcome: .accepted(result))
            case .checkpoint(var checkpoint):
                #expect(checkpoint.checks.count == 4)
                #expect(checkpoint.moduleTitle == flow.module?.title)
                #expect(!checkpoint.isComplete)
                for check in checkpoint.checks { checkpoint.confirm(check) }
                #expect(checkpoint.isComplete)
                app.applyLearningNodeAward(node)
            }
        }

        #expect(Set(kinds) == Set(StepKind.allCases))
        #expect(kinds.last == .checkpoint)
        #expect(app.progress.xp == 210)
        #expect(app.completedLearningStepCount == 10)
        #expect(flow.sections.map(\.completedCount) == [10, 0])
        #expect(app.quizGenerationContext.studyMaterials.map(\.area) == [.signLanguageBasics, .cameraFraming])

        let lookup = try #require(app.gestures.first { $0.type == .please })
        let dictionary = container.makeRecognition(lookup.type, origin: .dictionary)
        var credit = DictionaryPracticeCredit()
        let result = try await accepted(dictionary, target: lookup.type)
        #expect(starts == 8)
        credit.apply(result, for: .yes, to: app)
        #expect(app.progress.xp == 210)
        credit.apply(result, for: lookup.type, to: app)
        credit.apply(result, for: lookup.type, to: app)
        #expect(app.progress.xp == 210)
        #expect(app.progress.recognizedGestures.contains(lookup.type))
        #expect(app.completedLearningStepCount == 10)

        flow.showSections()
        app.selectModule(module.id)
        #expect(flow.currentAvailableNodeID == next.id)
        #expect(app.destination(for: next) == .theory([page]))
        app.applyLearningNodeAward(next)
        let restored = AppViewModel(container: container, defaults: defaults, store: store)
        #expect(restored.learningFlow.module?.id == module.id)
        #expect(restored.learningFlow.moduleProgress == 1)
        #expect(restored.progress == app.progress)
        app.progress.completedLearningNodeIDs.insert("unknown-legacy-step")
        #expect(app.completedLearningStepCount == 11)
        #expect(flow.sections.map(\.completedCount) == [10, 1])
        #expect(app.quizGenerationContext.studyMaterials.last?.id == next.id)
        app.selectModule("basic-gestures")
        #expect(flow.nodes.map(\.id) == originalIDs)
        #expect(flow.moduleProgress == 1)
        let resumed = AppViewModel(container: container, defaults: defaults, store: store)
        #expect(resumed.learningFlow.module?.id == "basic-gestures")
        #expect(resumed.learningFlow.moduleProgress == 1)

        // Exercise the host's SwiftUI composition with the same dependencies, without camera access.
        let host = UIHostingController(rootView: AppTabView().environmentObject(app))
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        for page in [AnyView(DictionaryView()), AnyView(ProfileView())] {
            let view = UIHostingController(rootView: page.environmentObject(app))
            let size = view.sizeThatFits(in: CGSize(width: 390, height: 844))
            #expect(size.height > 0)
        }
    }

    private func accepted(
        _ recognition: LiveGestureRecognitionViewModel, target: GestureType
    ) async throws -> PracticeResult {
        recognition.start()
        let deadline = ContinuousClock.now + .seconds(3)
        while !recognition.isScanning && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(recognition.isScanning)
        let practice = recognition.practice
        let capture = try #require(practice.activeAttempt)
        let pose = CameraObservation(attemptID: capture.id, evidence: .detected(target, method: .pose, confidence: 0.92))
        var delivery: PracticeResult?
        practice.receive(pose) { delivery = $0 }
        recognition.stop()
        return try #require(delivery)
    }
}
