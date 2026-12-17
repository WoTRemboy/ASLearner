import SwiftUI
import AVFoundation

/// Ungraded self-comparison. Private motion diagnostics never enter learner progress.
struct MayaRehearsal: View {
    let sign: GestureModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var app: AppViewModel
    @StateObject private var camera = CameraFrameProvider()
    private var motion: RehearsalMotion { .shared }
    @State private var requested = false
    @State private var closing = false

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassBackground()
                ScrollView {
                    VStack(spacing: 12) {
                        Text("Самопроверка без оценки")
                            .font(.headline)
                        if requested {
                            Color.black
                                .aspectRatio(4 / 3, contentMode: .fit)
                                .overlay {
                                    CameraPreviewView(previewLayer: camera.previewLayer)
                                    if !camera.isRunning { ProgressView().tint(.white) }
                                }
                                .clipShape(.rect(cornerRadius: 22))
                                .accessibilityLabel("Предпросмотр камеры")
                        } else if let error = camera.errorMessage {
                            Text(error).multilineTextAlignment(.center)
                            if camera.authorizationStatus == .denied,
                               let url = URL(string: UIApplication.openSettingsURLString) {
                                Link(Texts.CameraPage.openSettings, destination: url)
                                    .frame(minHeight: 44)
                            }
                        }
                        MayaPlayer(sign: sign)
                            .frame(maxWidth: requested ? 200 : 300)
                        Text(sign.executionDescription)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                }
            }
            .safeAreaInset(edge: .bottom) {
                LiquidGlassButton(
                    title: requested ? "Остановить" : "Начать",
                    systemImage: requested ? "stop.fill" : "camera.fill",
                    tint: requested ? .red : LiquidGlassTheme.accent
                ) {
                    if requested {
                        stop()
                    } else {
                        requested = true
                        motion.prepare(for: sign, catalogue: app.container.gestures, camera: camera,
                                       factory: app.container.makeRehearsalMotion())
                        app.container.startCamera(camera)
                    }
                }
                .disabled(closing || phase != .active)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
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

    private func stop() {
        requested = false
        motion.cancel(for: camera)
        camera.stop()
    }
}
