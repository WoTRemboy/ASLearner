import AVFoundation
import Foundation
import LearningDomain
import Testing
@testable import ASLearner

@MainActor
struct OfflinePrivacyTests {
    @Test("QA-03 · A deferred profile survives each lesson without extra files or duplicate awards")
    func localCourse() async throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        var container = AppContainer.demo
        container.startCamera = { _ in Issue.record("Study attempted to start capture") }
        let service = AdaptiveQuizGenerationService(
            localLLMService: LlamaCppLocalLLMService(runtime: UnavailableLlamaCppRuntime())
        )
        func launch() -> AppViewModel {
            AppViewModel(container: container, defaults: fixture.defaults, store: fixture.store)
        }
        let initial = launch()
        initial.completeOnboarding()
        let nodes = initial.learningFlow.nodes
        try #require(nodes.count == 10)
        for (index, node) in nodes.enumerated() {
            let app = launch()
            let attempt = UUID()
            try #require(app.applyLearningNodeAward(node, attemptID: attempt)?.gainedXP == 10)
            let record = try Data(contentsOf: fixture.store.url)
            let restored = launch()
            #expect(restored.snapshot == app.snapshot)
            #expect(restored.hasCompletedOnboarding)
            #expect(restored.progress.xp == (index + 1) * 10)
            #expect(restored.applyLearningNodeAward(node, attemptID: attempt) == nil)
            let questions = await service.generateQuiz(
                topic: node.id, gestures: restored.gestures, context: restored.quizGenerationContext
            )
            #expect(questions.isEmpty)
            #expect(restored.progress.quizScores.isEmpty)
            #expect(restored.progress.recognizedGestures.isEmpty)
            #expect(try Data(contentsOf: fixture.store.url) == record)
        }
        let entries = try FileManager.default.contentsOfDirectory(atPath: fixture.directory.path)
        #expect(entries == ["snapshot"])
        let metadata = try fixture.directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(metadata.isExcludedFromBackup == true)
    }

    @Test("QA-03 · A revoked reply cannot replace a new request or start capture",
          arguments: [false, true])
    func stopBeforePermission(lateGrant: Bool) async throws {
        var pending: ((Bool) -> Void)?
        let camera = CameraFrameProvider(
            authorization: { .notDetermined },
            requestPermission: { pending = $0 }
        )
        camera.onReady = { Issue.record("Unexpected camera start") }
        camera.onFailure = { _ in Issue.record("Cancelled request changed the UI") }
        camera.frameHandler = { _, _ in Issue.record("Unexpected frame") }
        camera.requestAccessAndStart()
        let old = try #require(pending)
        camera.setActive(false)
        await withCheckedContinuation { continuation in
            camera.stop { continuation.resume() }
        }
        camera.setActive(true)
        pending = nil
        camera.requestAccessAndStart()
        let current = try #require(pending)
        old(lateGrant)
        await drainPermissionReplies()
        #expect(camera.isAwaitingPermission)
        #expect(camera.errorMessage == nil)
        #expect(camera.session.inputs.isEmpty && camera.session.outputs.isEmpty)

        // A current denial must still reach the caller.
        var denied = 0
        camera.onFailure = { _ in denied += 1 }
        current(false)
        await drainPermissionReplies()
        #expect(denied == 1)
        #expect(!camera.isAwaitingPermission)
        #expect(camera.previewLayer.isHidden)
        #expect(!camera.session.isRunning && !camera.isRunning)
        #expect(camera.session.inputs.isEmpty && camera.session.outputs.isEmpty)
    }

    private func drainPermissionReplies() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}
