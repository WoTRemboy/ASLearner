import AVFoundation
import PracticeFeature
import SwiftUI

/// Ungraded self-comparison. Private motion diagnostics never enter learner progress.
struct MayaRehearsal: View {
    let sign: GestureModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var app: AppViewModel
    @StateObject private var camera = CameraFrameProvider()
    private var motion: RehearsalMotion { .shared }
    @State private var requested = false
    @State private var closing = false

    private var cameraAction: PracticeCameraAction {
        let permission = camera.currentAuthorizationStatus
        return PracticeCameraAction(
            active: requested, permission: permission,
            retry: camera.errorMessage != nil && camera.authorizationStatus == permission
        )
    }

    var body: some View {
        let action = cameraAction
        NavigationStack {
            ZStack {
                LiquidGlassBackground()
                PracticeWorkspace(active: requested, referenceFirstWhenStacked: false) { wide in
                    comparison(action, wide: wide)
                } reference: { wide in
                    VStack(spacing: 14) {
                        MayaPlayer(sign: sign)
                            .frame(maxWidth: 300)
                        if requested || !wide { instructions }
                    }
                } controls: {
                    if action != .restricted {
                        LiquidGlassButton(
                            title: action.title, systemImage: action.icon,
                            tint: requested ? .red : Color.SupportColors.blue
                        ) {
                            guard !closing, phase == .active, action == cameraAction else { return }
                            action.perform(on: camera, openURL: openURL, toggle: toggle)
                        }
                        .disabled(closing || phase != .active)
                    }
                }
            }
            .navigationTitle(sign.russianName)
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть", systemImage: "xmark") {
                        closing = true
                        motion.cancel(for: camera)
                        camera.stop { dismiss() }
                    }
                    .disabled(closing)
                }
            }
            .onAppear {
                camera.onFailure = { _ in
                    motion.cancel(for: camera)
                    requested = false
                }
            }
            .onChange(of: sign) { _, _ in stop() }
            .onChange(of: phase, initial: true) { _, next in
                camera.setActive(next == .active)
                if next == .background || (next == .inactive && !camera.isAwaitingPermission) {
                    stop()
                }
            }
            .onDisappear {
                camera.onFailure = nil
                stop()
            }
        }
    }

    private var instructions: some View {
        Text(sign.executionDescription)
            .font(.body)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func comparison(_ action: PracticeCameraAction, wide: Bool) -> some View {
        let showsIntro = wide && !requested
        return VStack(spacing: 12) {
            if showsIntro {
                Image(systemName: action.accessMessage == nil ? "camera.viewfinder" : "video.slash")
                    .font(.largeTitle)
                    .foregroundStyle(Color.SupportColors.blue)
                    .frame(width: 76, height: 76)
                    .background(Color.SupportColors.blue.opacity(0.1), in: Circle())
                    .accessibilityHidden(true)
            }
            Text(Texts.SettingsPage.cameraModeValue)
                .font(showsIntro ? .system(.title2, design: .rounded, weight: .bold) : .headline)
                .accessibilityAddTraits(.isHeader)
            if requested {
                Color.black
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .overlay {
                        CameraPreviewView(camera: camera)
                        if !camera.isRunning { ProgressView().tint(.white) }
                    }
                    .clipShape(.rect(cornerRadius: 22))
                    .frame(maxWidth: 460)
                    .accessibilityLabel("Предпросмотр камеры")
                Label(camera.isRunning ? Texts.CameraPage.cameraRunning : Texts.CameraPage.preparingCamera,
                      systemImage: "video.fill")
                    .font(.subheadline.weight(.medium))
            } else if let message = action.accessMessage ?? (action == .retry ? camera.errorMessage : nil) {
                Label(message, systemImage: "video.slash")
                    .fixedSize(horizontal: false, vertical: true)
            } else if showsIntro {
                Text(Texts.CameraPage.cameraOff)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            if showsIntro {
                Divider().padding(.vertical, 4)
                instructions.multilineTextAlignment(.leading)
            }
        }
        .multilineTextAlignment(.center)
        .padding(showsIntro ? 22 : 0)
        .background {
            if showsIntro {
                RoundedRectangle(cornerRadius: 28)
                    .fill(Color.BackgroundColors.card)
            }
        }
    }

    private func toggle() {
        guard !requested else {
            stop()
            return
        }
        requested = true
        motion.prepare(for: sign, catalogue: app.container.gestures, camera: camera,
                       factory: app.container.makeRehearsalMotion())
        app.container.startCamera(camera)
    }

    private func stop() {
        requested = false
        motion.cancel(for: camera)
        camera.stop()
    }
}
