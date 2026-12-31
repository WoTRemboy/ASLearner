import AVFoundation
import LearningDomain
import PracticeFeature
import SwiftUI

/// An explicit Stop always wins over a permission change. Reading the permission
/// again on return from Settings never starts capture or creates an attempt.
enum PracticeCameraAction: Equatable {
    case start, retry, stop, settings, restricted

    init(active: Bool, permission: AVAuthorizationStatus, retry: Bool) {
        if active {
            self = .stop
            return
        }
        switch permission {
        case .authorized, .notDetermined: self = retry ? .retry : .start
        case .denied: self = .settings
        default: self = .restricted
        }
    }

    var title: String {
        switch self {
        case .start: Texts.CameraPage.startLiveRecognition
        case .retry: Texts.CameraPage.retry
        case .stop: Texts.CameraPage.stopRecognition
        case .settings: Texts.CameraPage.openSettings
        case .restricted: Texts.CameraPage.cameraUnavailable
        }
    }

    var icon: String {
        switch self {
        case .start: "camera.fill"
        case .retry: "arrow.clockwise"
        case .stop: "stop.fill"
        case .settings: "gearshape.fill"
        case .restricted: "video.slash"
        }
    }

    var accessMessage: String? {
        switch self {
        case .settings: Texts.CameraPage.permissionDenied
        case .restricted: Texts.CameraPage.restricted
        default: nil
        }
    }

    func perform(on camera: CameraFrameProvider, openURL: OpenURLAction, toggle: () -> Void) {
        switch self {
        case .settings:
            if let url = URL(string: UIApplication.openSettingsURLString) {
                openURL(url)
            }
        case .restricted: break
        case .stop: toggle()
        case .start, .retry:
            // Preserve the entire image, including the edges of both hands.
            camera.previewLayer.videoGravity = .resizeAspect
            toggle()
        }
    }
}

extension LiveGestureRecognitionViewModel {
    var cameraAction: PracticeCameraAction {
        PracticeCameraAction(
            active: practice.activeAttempt != nil,
            permission: cameraProvider.currentAuthorizationStatus,
            retry: practice.failure != nil && practice.failure != .denied && practice.failure != .restricted
        )
    }

    var cameraHeading: String {
        switch cameraAction {
        case .settings, .restricted: Texts.CameraPage.cameraUnavailable
        case .start: Texts.CameraPage.cameraOff
        default: previewTitle
        }
    }

    var cameraHint: String {
        cameraAction.accessMessage ?? (cameraAction == .start ? Texts.CameraPage.initialFeedback : feedback)
    }
}
