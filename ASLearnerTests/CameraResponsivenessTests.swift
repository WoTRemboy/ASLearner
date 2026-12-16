import AVFoundation
import Testing
import UIKit
@testable import ASLearner

@MainActor
struct CameraResponsivenessTests {
    @Test("Refreshing or replacing the preview never reconnects the capture session")
    func previewLifetime() {
        let provider = CameraFrameProvider(authorization: { .notDetermined })
        let preview = provider.previewLayer
        let first = PreviewContainerView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        let second = PreviewContainerView(frame: CGRect(x: 0, y: 0, width: 220, height: 260))

        #expect(preview.session === provider.session)
        #expect(preview.isHidden)
        #expect(provider.session.inputs.isEmpty)
        #expect(!provider.session.isRunning)
        first.mount(preview)
        first.mount(preview)
        first.layoutIfNeeded()
        #expect(first.layer.sublayers?.count == 1)
        #expect(preview.frame == first.bounds)
        #expect(preview.videoGravity == .resizeAspectFill)

        // SwiftUI may dispose the first surface after displaying a retry.
        second.mount(preview)
        second.layoutIfNeeded()
        first.unmount()
        #expect(preview.superlayer === second.layer)
        #expect(preview.frame == second.bounds)
        second.unmount()
        #expect(preview.superlayer == nil)
        #expect(preview.session === provider.session)
        #expect(provider.session.inputs.isEmpty)
        #expect(!provider.isAwaitingPermission)
    }

    @Test("Stop and rapid retry return control before the capture queue drains")
    func stopWhileBusy() async throws {
        let queue = DispatchQueue(label: "tests.camera.blocked-session")
        let provider = CameraFrameProvider(sessionQueue: queue, authorization: { .authorized })
        var ready = 0
        var failures = 0
        var completions = 0
        provider.onReady = { ready += 1 }
        provider.onFailure = { _ in failures += 1 }

        // A synchronous hop to a busy capture queue must fail this test, not hang it.
        let release = DispatchSemaphore(value: 0)
        queue.async {
            let outcome = release.wait(timeout: .now() + 2)
            #expect(outcome == .success)
        }

        let start = ContinuousClock.now
        provider.requestAccessAndStart()
        // Simulate an already visible preview without opening the camera.
        provider.previewLayer.isHidden = false
        provider.stop { completions += 1 }
        #expect(provider.previewLayer.isHidden)
        provider.requestAccessAndStart()
        #expect(provider.previewLayer.isHidden)
        provider.stop { completions += 1 }
        let elapsed = start.duration(to: .now)
        release.signal()
        #expect(elapsed < .seconds(2))
        #expect(completions == 0)
        #expect(!provider.isRunning)

        let deadline = ContinuousClock.now + .seconds(3)
        while completions < 2 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(completions == 2)
        #expect(ready == 0)
        #expect(failures == 0)
        #expect(!provider.isRunning)
        #expect(provider.session.inputs.isEmpty)
        #expect(provider.previewLayer.session === provider.session)
    }
}
