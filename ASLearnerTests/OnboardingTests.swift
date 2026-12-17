import AVFoundation
import Foundation
import LearningDomain
import LearningFeature
import Testing
@testable import ASLearner

@MainActor
struct OnboardingTests {
    @MainActor
    private final class Permission {
        var status: AVAuthorizationStatus = .notDetermined
        var requests: [@MainActor @Sendable () -> Void] = []

        func makeModel() -> OnboardingViewModel {
            OnboardingViewModel(
                authorization: { self.status },
                requestAccess: { self.requests.append($0) }
            )
        }
    }

    @Test("US03 · The first pages and the shortcut only lead to the explanation")
    func introduction() throws {
        let permission = Permission()
        let model = permission.makeModel()
        #expect(model.pages == [0, 1, 2, 3])
        for index in 0..<3 {
            #expect(model.currentStep == index)
            #expect(model.progressLabel == "Шаг \(index + 1) из 4")
            #expect(model.buttonType == .nextPage)
            #expect(!model.showSkipButton)
            model.handleSkipButtonTap { Issue.record("Unexpected deferral before the camera page") }
            model.handleActionButtonTap { model.setupCurrentStep(newValue: index + 1) }
        }
        let shortcut = permission.makeModel()
        shortcut.setupCurrentStep(newValue: try #require(shortcut.pages.last))
        #expect(shortcut.isLastPage)
        #expect(shortcut.progressLabel == "Шаг 4 из 4")
        #expect(shortcut.buttonType == .requestPermission)
        #expect(model.buttonType == shortcut.buttonType)
        #expect(model.showSkipButton)
        #expect(model.buttonType.title == "Разрешить")
        #expect(model.steps[model.currentStep].description.contains("Камера необязательна"))
        #expect(permission.requests.isEmpty)
    }

    @Test("US03 · Both choices preserve study, local search and progress across relaunch", arguments: [true, false])
    func freshProfileAndRelaunch(grant: Bool) throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        var starts = 0
        var container = AppContainer.demo
        container.startCamera = { _ in starts += 1 }
        func launch() -> AppViewModel {
            AppViewModel(container: container, defaults: fixture.defaults, store: fixture.store)
        }
        let app = launch()
        let initial = app.snapshot
        #expect(!app.hasCompletedOnboarding)
        #expect(initial.revision == nil)
        let permission = Permission()
        let model = permission.makeModel()
        model.setupCurrentStep(newValue: 3)
        model.refreshCameraAuthorization()
        if grant {
            model.handleActionButtonTap(externalAction: app.completeOnboarding)
            model.handleActionButtonTap(externalAction: app.completeOnboarding)
            model.handleSkipButtonTap(externalAction: app.completeOnboarding)
            #expect(model.isRequesting)
            #expect(app.snapshot == initial)
            try #require(permission.requests.count == 1)
            permission.status = .authorized
            permission.requests[0]()
            #expect(!model.isRequesting)
            #expect(model.buttonType.title == "Начать")
            #expect(!model.showSkipButton)
            #expect(app.snapshot == initial)
            model.handleActionButtonTap(externalAction: app.completeOnboarding)
        } else {
            model.handleSkipButtonTap(externalAction: app.completeOnboarding)
        }
        let loaded = try fixture.store.load()
        let saved = try #require(loaded)
        var expected = initial
        expected.onboarding = true
        #expect(saved.revision != nil)
        expected.revision = saved.revision
        #expect(saved == expected)
        // Permission may change independently between launches.
        permission.status = grant ? .denied : .authorized
        for current in [app, launch()] {
            #expect(current.hasCompletedOnboarding)
            let first = try #require(current.learningFlow.nodes.first)
            guard case let .theory(blocks) = current.destination(for: first) else {
                Issue.record("The first lesson must open after onboarding")
                return
            }
            #expect(blocks.count == 5)
            let matches = GestureRepository.search(
                "приВЕ", in: current.offlineDictionary.entries.map(\.gesture), locale: Locale(identifier: "ru_RU")
            )
            #expect(matches.map(\.type) == [.rslHello])
            let clip = try #require(matches.first?.clip)
            #expect(Bundle.main.url(forResource: clip, withExtension: "gif") != nil)
            #expect(current.snapshot == saved)
        }
        #expect(try fixture.store.load() == saved)
        #expect(permission.requests.count == (grant ? 1 : 0))
        #expect(starts == 0)
    }

    @Test("US03 · Denial permits deferral and restrictions never route to Settings")
    func deniedAndRestricted() throws {
        let permission = Permission()
        let model = permission.makeModel()
        model.setupCurrentStep(newValue: 3)
        var finishes = 0
        model.handleActionButtonTap { finishes += 1 }
        permission.status = .denied
        let response = try #require(permission.requests.first)
        response()
        #expect(model.buttonType.title == "Настройки")
        #expect(model.showSkipButton)
        #expect(!model.showCameraPermissionAlert)
        model.handleActionButtonTap { finishes += 1 }
        #expect(model.showCameraPermissionAlert)
        #expect(finishes == 0)
        model.showCameraPermissionAlert = false
        model.handleSkipButtonTap { finishes += 1 }
        #expect(finishes == 1)

        permission.status = .restricted
        let restricted = permission.makeModel()
        restricted.setupCurrentStep(newValue: 3)
        #expect(restricted.buttonType.title == "Продолжить без камеры")
        #expect(!restricted.showSkipButton)
        restricted.handleActionButtonTap { finishes += 1 }
        #expect(!restricted.showCameraPermissionAlert)
        #expect(finishes == 2)
        #expect(permission.requests.count == 1)
    }

    @Test("US03 · Returning from Settings invalidates stale responses and actions")
    func staleCallbacks() throws {
        let permission = Permission()
        let model = permission.makeModel()
        model.setupCurrentStep(newValue: 3)
        func tap() { model.handleActionButtonTap { Issue.record("Unexpected navigation") } }
        tap()
        let old = try #require(permission.requests.first)
        permission.status = .denied
        model.refreshCameraAuthorization()
        tap()
        #expect(model.showCameraPermissionAlert)
        permission.status = .authorized
        model.refreshCameraAuthorization()
        #expect(!model.showCameraPermissionAlert)
        #expect(model.buttonType == .begin)
        permission.status = .notDetermined
        tap()
        #expect(permission.requests.count == 1)
        tap()
        try #require(permission.requests.count == 2)
        old()
        #expect(model.isRequesting)
        permission.status = .denied
        permission.requests[1]()
        #expect(!model.isRequesting)
        #expect(model.buttonType == .settings)
    }

    @Test("US03 · A failed save keeps the learner on onboarding and retry only writes progress")
    func retrySave() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = AppViewModel(defaults: fixture.defaults, store: fixture.store)
        let permission = Permission()
        let model = permission.makeModel()
        model.setupCurrentStep(newValue: 3)
        model.handleActionButtonTap(externalAction: app.completeOnboarding)
        permission.status = .authorized
        let grant = try #require(permission.requests.first)
        grant()
        // Block the snapshot directory in this test's private temporary location.
        try Data().write(to: fixture.directory)
        model.handleActionButtonTap(externalAction: app.completeOnboarding)
        #expect(!app.hasCompletedOnboarding)
        #expect(app.storageFailure != nil)
        #expect(!app.needsRecovery)
        try FileManager.default.removeItem(at: fixture.directory)
        app.clearSaveError()
        app.completeOnboarding()
        #expect(app.hasCompletedOnboarding)
        #expect(app.storageFailure == nil)
        #expect(try fixture.store.load() == app.snapshot)
        #expect(permission.requests.count == 1)
    }
}
