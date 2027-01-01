import PracticeFeature
import LearningDomain
import SwiftUI
import UIKit

struct CameraRecognitionView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var appViewModel: AppViewModel
    let targetGesture: GestureType
    let lessonID: String?

    @StateObject private var recognitionViewModel: LiveGestureRecognitionViewModel
    @State private var didAward = false

    init(targetGesture: GestureType, lessonID: String?) {
        self.targetGesture = targetGesture
        self.lessonID = lessonID
        _recognitionViewModel = StateObject(wrappedValue: LiveGestureRecognitionViewModel(targetGesture: targetGesture))
    }

    private var target: GestureModel {
        appViewModel.gesture(for: targetGesture)
    }

    var body: some View {
        let action = recognitionViewModel.cameraAction
        ZStack {
            LiquidGlassBackground()
            PracticeWorkspace(active: action == .stop, referenceFirstWhenStacked: false) { _ in
                cameraPreview
            } reference: { _ in
                recognitionPanel
            } controls: {
                if action != .restricted {
                    LiquidGlassButton(
                        title: action.title,
                        systemImage: action.icon,
                        tint: action == .stop ? .red : Color.SupportColors.blue
                    ) {
                        guard scenePhase == .active, action == recognitionViewModel.cameraAction else { return }
                        action.perform(on: recognitionViewModel.cameraProvider, openURL: openURL, toggle: recognitionViewModel.toggleScanning)
                    }
                    .disabled(scenePhase != .active)
                }
            }
        }
        .navigationTitle(Texts.CameraPage.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            recognitionViewModel.configure(service: appViewModel.container.gestureRecognitionService)
        }
        .onDisappear {
            recognitionViewModel.stop()
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            recognitionViewModel.updateActivity(phase)
        }
        .onChange(of: recognitionViewModel.result) { _, newValue in
            handleRecognitionResult(newValue)
        }
    }

    private var cameraPreview: some View {
        VStack(spacing: 12) {
            Label(recognitionViewModel.cameraHeading, systemImage: "camera.metering.center.weighted")
                .font(.headline)
            Color.black
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay {
                    if recognitionViewModel.isScanning {
                        CameraPreviewView(camera: recognitionViewModel.cameraProvider)
                    } else if recognitionViewModel.isPreparing {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "video.slash")
                            .font(.largeTitle)
                            .foregroundStyle(.white)
                    }
                }
                .clipShape(.rect(cornerRadius: 28))
                .frame(maxWidth: 460)
                .accessibilityHidden(true)
            if !recognitionViewModel.isPreparing {
                Text(recognitionViewModel.cameraHint)
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var recognitionPanel: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 16) {
                let heading = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout())
                heading {
                    Text(Texts.CameraPage.result)
                        .font(.headline)
                        .foregroundStyle(LiquidGlassTheme.foreground)
                    if !typeSize.isAccessibilitySize { Spacer() }
                    Text(recognitionViewModel.result?.status.title ?? Texts.CameraPage.waiting)
                        .font(.caption.bold())
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(statusColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(statusColor.opacity(0.14), in: .rect(cornerRadius: 14))
                }

                let metrics = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 12))
                    : AnyLayout(HStackLayout(spacing: 12))
                metrics {
                    RecognitionMetric(title: Texts.CameraPage.gesture, value: recognitionViewModel.result?.gestureName ?? target.englishName, systemImage: target.symbolName, tint: LiquidGlassTheme.accent)
                    RecognitionMetric(title: Texts.CameraPage.confidence, value: confidenceText, systemImage: "gauge.with.dots.needle.67percent", tint: statusColor)
                }

                if let update = appViewModel.latestUpdate, didAward {
                    Text("+\(update.gainedXP) XP • \(update.message)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LiquidGlassTheme.success)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var confidenceText: String {
        guard let confidence = recognitionViewModel.result?.confidence, (0...1).contains(confidence) else { return "--" }
        return "\(Int(confidence * 100))%"
    }

    private var statusColor: Color {
        switch recognitionViewModel.result?.status {
        case .recognized:
            LiquidGlassTheme.success
        case .lowConfidence:
            LiquidGlassTheme.warning
        case .notDetected:
            LiquidGlassTheme.secondaryAccent
        case nil:
            LiquidGlassTheme.mutedForeground
        }
    }

    private func handleRecognitionResult(_ recognitionResult: GestureRecognitionResult?) {
        guard let recognitionResult, !didAward else { return }
        recognitionViewModel.submit(recognitionResult) { result in
            guard appViewModel.applyGestureAward(
                for: targetGesture, lessonID: lessonID, attemptID: result.attempt.id
            ) != nil else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                didAward = true
            }
        }
    }
}

private struct RecognitionMetric: View {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: systemImage)
                .font(.headline)
                .foregroundStyle(tint)
            Text(value)
                .font(.headline.bold())
                .foregroundStyle(LiquidGlassTheme.foreground)
                .fixedSize(horizontal: false, vertical: true)
            Text(title)
                .font(.caption)
                .foregroundStyle(LiquidGlassTheme.mutedForeground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
