import AVFoundation
import SwiftUI

struct OnboardingStep: Identifiable {
    let id = UUID()
    let name: String
    let description: String
    let image: Image
    var drawOn = false
}

extension OnboardingStep {
    static func stepsSetup() -> [OnboardingStep] {
        [
            OnboardingStep(
                name: Texts.OnboardingPage.FirstPage.title,
                description: Texts.OnboardingPage.FirstPage.description,
                image: .OnboardingPage.first
            ),
            OnboardingStep(
                name: Texts.OnboardingPage.SecondPage.title,
                description: Texts.OnboardingPage.SecondPage.description,
                image: .OnboardingPage.second
            ),
            OnboardingStep(
                name: Texts.OnboardingPage.ThirdPage.title,
                description: Texts.OnboardingPage.ThirdPage.description,
                image: .OnboardingPage.third
            ),
            OnboardingStep(
                name: Texts.OnboardingPage.FourthPage.title,
                description: Texts.OnboardingPage.FourthPage.description,
                image: .OnboardingPage.fourth
            )
        ]
    }
}

enum OnboardingButtonType: Equatable {
    case nextPage, requestPermission, begin, settings, continueWithoutCamera

    init(access: AVAuthorizationStatus) {
        switch access {
        case .notDetermined: self = .requestPermission
        case .authorized: self = .begin
        case .denied: self = .settings
        case .restricted: self = .continueWithoutCamera
        @unknown default: self = .continueWithoutCamera
        }
    }

    var title: String {
        switch self {
        case .nextPage: Texts.OnboardingPage.next
        case .requestPermission: Texts.OnboardingPage.permission
        case .begin: Texts.OnboardingPage.begin
        case .settings: Texts.OnboardingPage.CameraAlert.settings
        case .continueWithoutCamera: Texts.OnboardingPage.continueWithoutCamera
        }
    }
}
