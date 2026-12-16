import CoreMedia
import CoreVideo
import Foundation
import SwiftUI
import Testing
import UIKit
@testable import ASLearner

@MainActor
struct AppBundleTests {
    @Test func settingsReflectTheInstalledVersion() throws {
        let version = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        let build = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        #expect(version.wholeMatch(of: #/[0-9]+\.[0-9]+\.[0-9]+/#) != nil)
        #expect((Int(build) ?? 0) > 0)
        #expect(Texts.SettingsPage.appVersionValue == "\(version) (\(build))")
    }

    @Test func recognitionModelIsBundled() {
        let config = GestureRecognitionConfiguration.mediaPipeDefault
        let model = Bundle.main.url(forResource: config.modelResourceName, withExtension: config.modelResourceExtension)
        #expect(model != nil)
    }

    @Test func bundledRecognizerProcessesBlankVideoWithoutCameraAccess() async throws {
        let recognizer = MediaPipeGestureRecognitionService()
        defer { recognizer.stopSession() }
        try await recognizer.startSession(target: .yes)

        // A failed adapter returns nil. A processed empty image returns a result
        // with no detection. Exercise the real video path at two timestamps.
        for milliseconds: Int64 in [1_000, 1_033] {
            let frame = try blankFrame(at: milliseconds)
            let result = await recognizer.recognize(frame: frame, target: .yes)
            let observation = try #require(result)
            #expect(observation.status == .notDetected)
        }
    }

    private func blankFrame(at milliseconds: Int64) throws -> GestureRecognitionFrame {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, 128, 128, kCVPixelFormatType_32BGRA, nil, &buffer)
        try #require(status == kCVReturnSuccess)
        let pixels = try #require(buffer)
        do {
            let lock = CVPixelBufferLockBaseAddress(pixels, [])
            try #require(lock == kCVReturnSuccess)
            defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
            let bytes = try #require(CVPixelBufferGetBaseAddress(pixels))
            memset(bytes, 0, CVPixelBufferGetBytesPerRow(pixels) * CVPixelBufferGetHeight(pixels))
        }
        let format = try CMVideoFormatDescription(imageBuffer: pixels)
        let time = CMTime(value: milliseconds, timescale: 1_000)
        let sample = try CMSampleBuffer(
            imageBuffer: pixels, formatDescription: format,
            sampleTiming: CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: time, decodeTimeStamp: .invalid)
        )
        return GestureRecognitionFrame(sampleBuffer: sample)
    }

    @Test func practiceIllustrationsAndSymbolFallbackAreAvailable() throws {
        let path = LocalLearningFlowService(modules: PrototypeCourse.modules).nodes(in: "basic-gestures")
        let practice = path.filter { $0.type == .gesturePractice }
        try #require(!practice.isEmpty)
        for node in practice {
            let gesture = try #require(node.gestureId)
            let name = try #require(Image.GestureScheme.assetName(for: gesture))
            #expect(UIImage(named: name, in: .main, compatibleWith: nil) != nil)
        }

        // Synthetic input outside the current path. The view uses a symbol for unmapped gestures.
        #expect(Image.GestureScheme.assetName(for: .please) == nil)
        let fallback = PrototypeGestures.gesture(for: .please).symbolName
        #expect(UIImage(systemName: fallback) != nil)
    }
}
