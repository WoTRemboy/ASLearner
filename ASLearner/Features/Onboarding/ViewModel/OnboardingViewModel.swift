import AVFoundation
import Combine
import Foundation

@MainActor
final class OnboardingViewModel: ObservableObject {
    typealias PermissionRequest = (@escaping @MainActor @Sendable () -> Void) -> Void

    private let authorization: () -> AVAuthorizationStatus
    private let requestAccess: PermissionRequest
    @Published private var pendingRequest: UUID?
    @Published private(set) var steps = OnboardingStep.stepsSetup()
    @Published private(set) var currentStep = 0
    @Published private(set) var cameraAuthorizationStatus: AVAuthorizationStatus
    @Published var showCameraPermissionAlert = false

    init(
        authorization: @escaping () -> AVAuthorizationStatus = { AVCaptureDevice.authorizationStatus(for: .video) },
        requestAccess: @escaping PermissionRequest = { completion in
            AVCaptureDevice.requestAccess(for: .video) { _ in
                Task { @MainActor in completion() }
            }
        }
    ) {
        self.authorization = authorization
        self.requestAccess = requestAccess
        cameraAuthorizationStatus = authorization()
    }

    var isRequesting: Bool { pendingRequest != nil }

    var pages: [Int] {
        Array(0..<steps.count)
    }

    var progressLabel: String {
        Texts.OnboardingPage.progress(currentStep + 1, total: steps.count)
    }

    var isLastPage: Bool {
        currentStep == steps.count - 1
    }

    var buttonType: OnboardingButtonType {
        isLastPage ? OnboardingButtonType(access: cameraAuthorizationStatus) : .nextPage
    }

    var showSkipButton: Bool {
        buttonType == .requestPermission || buttonType == .settings
    }

    func setupCurrentStep(newValue: Int) {
        currentStep = newValue
    }

    func refreshCameraAuthorization() {
        cameraAuthorizationStatus = authorization()
        if cameraAuthorizationStatus != .notDetermined { pendingRequest = nil }
        if cameraAuthorizationStatus != .denied { showCameraPermissionAlert = false }
    }

    func drawOnSymbol(_ index: Int) async {
        try? await Task.sleep(for: .seconds(0.2))
        guard steps.indices.contains(index) else { return }
        guard !steps[index].drawOn else { return }
        steps[index].drawOn = true
    }

    func triggerDrawOnSymbol(_ index: Int) {
        Task {
            await drawOnSymbol(index)
        }
    }

    func handleActionButtonTap(externalAction: () -> Void) {
        guard !isRequesting else { return }
        let action = buttonType
        if isLastPage {
            // A return from Settings can change the action while the old label is visible.
            refreshCameraAuthorization()
            guard action == buttonType else { return }
        }
        switch action {
        case .nextPage, .begin, .continueWithoutCamera:
            externalAction()
        case .settings:
            showCameraPermissionAlert = true
        case .requestPermission:
            let id = UUID()
            pendingRequest = id
            requestAccess { [weak self] in
                guard let self, self.pendingRequest == id else { return }
                self.pendingRequest = nil
                self.refreshCameraAuthorization()
            }
        }
    }

    func handleSkipButtonTap(externalAction: () -> Void) {
        guard showSkipButton, !isRequesting else { return }
        externalAction()
    }
}
