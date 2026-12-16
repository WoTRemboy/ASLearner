import AVFoundation
import SwiftUI

/// Only the view hierarchy changes when SwiftUI shows or hides the preview.
/// Connecting a layer to a running or stopping session can wait on AVFoundation.
struct CameraPreviewView: UIViewRepresentable {
    let previewLayer: AVCaptureVideoPreviewLayer

    func makeUIView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.mount(previewLayer)
        return view
    }

    func updateUIView(_ uiView: PreviewContainerView, context: Context) {
        uiView.mount(previewLayer)
    }

    static func dismantleUIView(_ uiView: PreviewContainerView, coordinator: ()) {
        uiView.unmount()
    }
}

final class PreviewContainerView: UIView {
    private weak var preview: AVCaptureVideoPreviewLayer?

    func mount(_ layer: AVCaptureVideoPreviewLayer) {
        guard preview !== layer else { return }
        unmount()
        preview = layer
        self.layer.addSublayer(layer)
        setNeedsLayout()
    }

    func unmount() {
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
