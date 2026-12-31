import LearningDomain
import PracticeFeature
import SwiftUI
import UIKit

/// Host composition for course, dictionary and quiz practice.
struct LiveGestureCameraPanel: View {
    @StateObject private var recognition: LiveGestureRecognitionViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    let gesture: GestureModel
    let title: String
    let stopRequest: Int
    let onRecognized: (PracticeResult) -> Void
    let onStopCompleted: () -> Void

    init(
        gesture: GestureModel,
        title: String,
        recognition: @autoclosure @escaping () -> LiveGestureRecognitionViewModel,
        stopRequest: Int,
        onRecognized: @escaping (PracticeResult) -> Void,
        onStopCompleted: @escaping () -> Void
    ) {
        self.gesture = gesture
        self.title = title
        self.stopRequest = stopRequest
        self.onRecognized = onRecognized
        self.onStopCompleted = onStopCompleted
        _recognition = StateObject(wrappedValue: recognition())
    }

    var body: some View {
        let action = recognition.cameraAction
        PracticeView(
            session: recognition.practice,
            title: title,
            instructions: gesture.executionDescription,
            previewTitle: recognition.cameraHeading,
            statusTitle: statusTitle,
            feedback: recognition.cameraHint,
            acceptedTitle: Texts.LearningFlowPage.gestureAccepted,
            actionTitle: action.title,
            actionSymbol: action.icon,
            allowsAction: action != .restricted,
            isScanning: recognition.isScanning,
            isPreparing: recognition.isPreparing,
            accent: Color.SupportColors.blue,
            secondaryAccent: LiquidGlassTheme.secondaryAccent,
            warning: .red,
            success: LiquidGlassTheme.success,
            foreground: LiquidGlassTheme.foreground,
            mutedForeground: LiquidGlassTheme.mutedForeground,
            toggleScanning: {
                guard scenePhase == .active, action == recognition.cameraAction else { return }
                action.perform(on: recognition.cameraProvider, openURL: openURL, toggle: recognition.toggleScanning)
            }
        ) {
            if recognition.isScanning {
                CameraPreviewView(camera: recognition.cameraProvider)
            }
        } illustration: {
            if Image.GestureScheme.assetName(for: gesture.type) != nil {
                GestureSchemeImageView(gesture: gesture.type, widthRatio: 0.62, maxSide: 280)
                    .padding(.vertical, 6)
            }
        }
        .disabled(stopRequest > 0 || scenePhase != .active)
        .onChange(of: scenePhase, initial: true) { _, phase in
            recognition.updateActivity(phase)
        }
        .onDisappear {
            recognition.stop()
        }
        .onChange(of: recognition.result) { _, result in
            guard let result, stopRequest == 0 else { return }
            recognition.submit(result) { outcome in
                withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                    onRecognized(outcome)
                }
            }
        }
        .onChange(of: stopRequest, initial: true) { _, request in
            guard request > 0 else { return }
            recognition.stopBeforeTransition(completion: onStopCompleted)
        }
    }

    private var statusTitle: String {
        guard let result = recognition.result, (0...1).contains(result.confidence) else {
            return Texts.CameraPage.waiting
        }
        return "\(result.gestureName) • \(Int(result.confidence * 100))%"
    }
}
