import AVFoundation
import SwiftUI

/// Only the view hierarchy changes when SwiftUI shows or hides the preview.
/// Connecting a layer to a running or stopping session can wait on AVFoundation.
struct CameraPreviewView: UIViewRepresentable {
    @ObservedObject var camera: CameraFrameProvider
    @AppStorage(CameraLandmarks.preference) private var showLandmarks = false

    func makeUIView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.mount(camera.previewLayer, landmarks: showLandmarks ? camera.landmarks : nil)
        return view
    }

    func updateUIView(_ uiView: PreviewContainerView, context: Context) {
        uiView.mount(camera.previewLayer, landmarks: showLandmarks ? camera.landmarks : nil)
        uiView.updateRotation(isRunning: camera.isRunning)
    }

    static func dismantleUIView(_ uiView: PreviewContainerView, coordinator: ()) {
        uiView.unmount()
    }
}

final class PreviewContainerView: UIView {
    private weak var preview: AVCaptureVideoPreviewLayer?

    private weak var landmarks: CameraLandmarks?
    private var overlay: LandmarkView?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var previewObservation: NSKeyValueObservation?
    private var captureObservation: NSKeyValueObservation?
    private var captureAngle: CGFloat = 0
    private var mirror = false

    func mount(_ layer: AVCaptureVideoPreviewLayer, landmarks: CameraLandmarks? = nil) {
        if preview !== layer {
            unmount()
            preview = layer
            self.layer.addSublayer(layer)
            setNeedsLayout()
        }
        guard self.landmarks !== landmarks else { return }
        removeOverlay()
        if let landmarks {
            let view = LandmarkView(frame: bounds)
            view.preview = layer
            addSubview(view)
            overlay = view
            self.landmarks = landmarks
            landmarks.attach(view)
            setNeedsLayout()
        }
    }

    /// Preview rotation follows the display layer. Vision uses the capture
    /// angle instead because interface rotation may be locked. Window size
    /// alone cannot determine either angle.
    func updateRotation(isRunning: Bool) {
        guard isRunning else {
            clearRotation()
            return
        }
        guard rotation == nil, let connection = preview?.connection,
              let input = connection.inputPorts.first?.input as? AVCaptureDeviceInput else { return }
        captureAngle = connection.videoRotationAngle
        mirror = connection.isVideoMirrored
        let coordinator = AVCaptureDevice.RotationCoordinator(device: input.device, previewLayer: layer)
        rotation = coordinator
        previewObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.setNeedsLayout() }
        }
        captureObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelCapture) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.setNeedsLayout() }
        }
        setNeedsLayout()
    }

    private func clearRotation() {
        previewObservation = nil
        captureObservation = nil
        rotation = nil
    }

    private func removeOverlay() {
        guard let overlay else { return }
        landmarks?.detach(overlay)
        overlay.removeFromSuperview()
        self.overlay = nil
        landmarks = nil
    }

    func unmount() {
        removeOverlay()
        clearRotation()
        // A retry may already have moved this layer to a new container.
        if preview?.superlayer === layer {
            preview?.removeFromSuperlayer()
            preview?.setAffineTransform(.identity)
        }
        preview = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let preview, preview.superlayer === layer else { return }
        let target = rotation?.videoRotationAngleForHorizonLevelPreview ?? captureAngle
        if let overlay, let rotation {
            landmarks?.orient(overlay, horizon: rotation.videoRotationAngleForHorizonLevelCapture)
        }
        // Mirroring has already been applied to the rendered image.
        let turns = ((target - captureAngle) / 90).rounded() * (mirror ? -1 : 1)
        let transform = CGAffineTransform(rotationAngle: turns * .pi / 2)
        let size = turns.truncatingRemainder(dividingBy: 2) == 0
            ? bounds.size : CGSize(width: bounds.height, height: bounds.width)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.bounds = CGRect(origin: .zero, size: size)
        preview.position = center
        preview.setAffineTransform(transform)
        overlay?.bounds = preview.bounds
        overlay?.center = center
        overlay?.transform = transform
        CATransaction.commit()
    }
}
