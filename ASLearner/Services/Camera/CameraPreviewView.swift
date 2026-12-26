import AVFoundation
import SwiftUI

/// Only the view hierarchy changes when SwiftUI shows or hides the preview.
/// Connecting a layer to a running or stopping session can wait on AVFoundation.
struct CameraPreviewView: UIViewRepresentable {
    let camera: CameraFrameProvider
    @AppStorage(CameraLandmarks.preference) private var showLandmarks = false

    func makeUIView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.mount(camera.previewLayer, landmarks: showLandmarks ? camera.landmarks : nil)
        return view
    }

    func updateUIView(_ uiView: PreviewContainerView, context: Context) {
        uiView.mount(camera.previewLayer, landmarks: showLandmarks ? camera.landmarks : nil)
    }

    static func dismantleUIView(_ uiView: PreviewContainerView, coordinator: ()) {
        uiView.unmount()
    }
}

final class PreviewContainerView: UIView {
    private weak var preview: AVCaptureVideoPreviewLayer?

    private weak var landmarks: CameraLandmarks?
    private var overlay: LandmarkView?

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
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(view)
            overlay = view
            self.landmarks = landmarks
            landmarks.attach(view)
        }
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
        // A retry may already have moved this layer to a new container.
        if preview?.superlayer === layer {
            preview?.removeFromSuperlayer()
        }
        preview = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let preview, preview.superlayer === layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.frame = bounds
        CATransaction.commit()
    }
}
