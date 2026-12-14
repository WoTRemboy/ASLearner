import LearningDomain
import PracticeFeature
import SwiftUI

/// Host composition for course, dictionary and quiz practice.
struct LiveGestureCameraPanel: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @StateObject private var recognition: LiveGestureRecognitionViewModel

    let gesture: GestureModel
    let title: String
    let stopRequest: Int
    let onRecognized: (PracticeResult) -> Void
    let onStopCompleted: () -> Void

    init(
        gesture: GestureModel,
        title: String,
        origin: ExerciseAttempt.Origin,
        recognitionViewModel: LiveGestureRecognitionViewModel? = nil,
        stopRequest: Int,
        onRecognized: @escaping (PracticeResult) -> Void,
        onStopCompleted: @escaping () -> Void
    ) {
        self.gesture = gesture
        self.title = title
        self.stopRequest = stopRequest
        self.onRecognized = onRecognized
        self.onStopCompleted = onStopCompleted
        _recognition = StateObject(
            wrappedValue: recognitionViewModel ?? LiveGestureRecognitionViewModel(
                targetGesture: gesture.type, origin: origin
            )
        )
    }

    var body: some View {
        PracticeView(
            session: recognition.practice,
            title: title,
            instructions: gesture.executionDescription,
            previewTitle: recognition.errorMessage == nil
                ? Texts.CameraPage.livePreview : Texts.CameraPage.cameraUnavailable,
            statusTitle: statusTitle,
            feedback: recognition.feedback,
            acceptedTitle: Texts.LearningFlowPage.gestureAccepted,
            actionTitle: recognition.actionTitle,
            isScanning: recognition.isScanning,
            isPreparing: recognition.isPreparing,
            accent: LiquidGlassTheme.accent,
            secondaryAccent: LiquidGlassTheme.secondaryAccent,
            warning: LiquidGlassTheme.warning,
            success: LiquidGlassTheme.success,
            foreground: LiquidGlassTheme.foreground,
            mutedForeground: LiquidGlassTheme.mutedForeground,
            toggleScanning: recognition.toggleScanning
        ) {
            CameraPreviewView(session: recognition.cameraSession)
        } illustration: {
            if Image.GestureScheme.assetName(for: gesture.type) != nil {
                GestureSchemeImageView(gesture: gesture.type, widthRatio: 0.62, maxSide: 280)
                    .padding(.vertical, 6)
            }
        }
        .disabled(stopRequest > 0)
        .onAppear {
            recognition.configure(service: appViewModel.container.gestureRecognitionService)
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
