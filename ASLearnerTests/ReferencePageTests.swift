import LearningFeature
import LearningDomain
import SwiftUI
import Testing
import UIKit
@testable import ASLearner

@MainActor
struct ReferencePageTests {
    @Test("A disabled choice can be retried, and a stale choice cannot advance a second page")
    func forwardOnce() {
        let session = LearningTaskSessionViewModel(pageCount: 4)
        let first = LearningReferenceActions()
        var dismissals = 0
        func forward(_ enabled: Bool) {
            first.send(.forward, canMoveForward: enabled, close: { dismissals += 1 }) {
                session.moveForward(canMoveForward: true)
            }
        }

        forward(false)
        #expect(session.currentPageIndex == 0)
        forward(true)
        forward(true)
        first.send(.close, canMoveForward: true, close: { dismissals += 1 }, moveForward: {})
        #expect(session.currentPageIndex == 1)
        #expect(dismissals == 0)

        let second = LearningReferenceActions()
        second.send(.forward, canMoveForward: true, close: { dismissals += 1 }) {
            session.moveForward(canMoveForward: true)
        }
        forward(true)
        #expect(session.currentPageIndex == 2)
        #expect(dismissals == 0)
    }

    @Test("Closing an instruction dismisses once without advancing")
    func closeOnce() {
        let session = LearningTaskSessionViewModel(pageCount: 3)
        let actions = LearningReferenceActions()
        var dismissals = 0
        for choice in [LearningReferenceActions.Action.close, .close, .forward] {
            actions.send(choice, canMoveForward: true, close: { dismissals += 1 }) {
                session.moveForward(canMoveForward: true)
            }
        }
        #expect(dismissals == 1)
        #expect(session.currentPageIndex == 0)
    }

    @Test("Rendering and removing an instruction leaves the lesson and recognition idle")
    func referenceLifecycle() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let recognition = RecognitionSpy()
        let llm = LlamaCppLocalLLMService(runtime: UnavailableLlamaCppRuntime())
        // Render two replayable references and the unlocked checkpoint on an isolated profile.
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let course = LocalLearningFlowService(modules: PrototypeCourse.modules).nodes(in: "basic-gestures")
        var saved = ProgressSnapshot()
        saved.progress.completedLearningNodeIDs = Set(course.dropLast().map(\.id))
        saved.progress.xp = 33
        saved.progress.recognizedGestures = [.hello]
        _ = try fixture.store.commit(saved)
        let model = AppViewModel(container: AppContainer(
            gestureRecognitionService: recognition,
            quizGenerationService: AdaptiveQuizGenerationService(localLLMService: llm),
            gamificationService: GamificationService(progressService: .init()),
            localLLMService: llm,
            makeCourse: { LocalLearningFlowService(modules: PrototypeCourse.modules) },
            lessonContent: PrototypeCourse.content,
            gestures: PrototypeGestures.gestures
        ), defaults: fixture.defaults, store: fixture.store)
        let initial = model.progress
        var completions = 0
        let nodes = model.learningFlow.nodes
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        for id in ["basic-01-theory-sign-language", "basic-02-practice-yes", "basic-10-checkpoint"] {
            let node = try #require(nodes.first { $0.id == id })
            try #require(model.destination(for: node) != nil)
            let destination = NavigationStack {
                LearningNodeDestinationView(node: node) {
                    completions += 1
                    return nil
                }
            }
            .environmentObject(model)
            let host = UIHostingController(rootView: destination)
            window.rootViewController = host
            window.isHidden = false
            window.layoutIfNeeded()
            await Task.yield()
            try #require(host.view.window === window)
            let bars = descendants(of: host.view, matching: UINavigationBar.self)
            try #require(bars.count == 1)
            #expect(bars.first?.topItem?.title == node.title)
            let pages = descendants(of: host.view, matching: UIScrollView.self).filter {
                $0.bounds.height > host.view.bounds.height / 2
            }
            try #require(pages.count == 1)
            #expect(pages[0].contentSize.height > 0)
            #expect(model.progress == initial)
            window.rootViewController = nil
            await Task.yield()
            #expect(completions == 0)
            #expect(model.progress == initial)
            #expect(model.latestUpdate == nil)
            #expect(recognition.calls == 0)
        }
    }

    private func descendants<T: UIView>(of root: UIView, matching type: T.Type) -> [T] {
        root.subviews.flatMap { view -> [T] in
            let matches = (view as? T).map { [$0] } ?? []
            return matches + descendants(of: view, matching: type)
        }
    }
}

private final class RecognitionSpy: GestureRecognitionServiceProtocol {
    private(set) var calls = 0

    func startSession(target: GestureType?) async throws {
        calls += 1
        throw CancellationError()
    }

    func stopSession() {
        calls += 1
    }

    func recognize(frame: GestureRecognitionFrame, target: GestureType?) async -> GestureRecognitionResult? {
        calls += 1
        return nil
    }

    func recognize(target: GestureType?) async -> GestureRecognitionResult {
        calls += 1
        return await MockGestureRecognitionService().recognize(target: target)
    }
}
