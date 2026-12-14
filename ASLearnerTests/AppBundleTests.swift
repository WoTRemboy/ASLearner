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

    @Test func bundledRecognizerStartsWithoutCapturingFrames() async throws {
        let recognizer = MediaPipeGestureRecognitionService()
        defer { recognizer.stopSession() }
        try await recognizer.startSession(target: .yes)
    }

    @Test func practiceIllustrationsAndSymbolFallbackAreAvailable() throws {
        let path = LocalLearningFlowService().nodes(in: "basic-gestures")
        let practice = path.filter { $0.type == .gesturePractice }
        try #require(!practice.isEmpty)
        for node in practice {
            let gesture = try #require(node.gestureId)
            let name = try #require(Image.GestureScheme.assetName(for: gesture))
            #expect(UIImage(named: name, in: .main, compatibleWith: nil) != nil)
        }

        // Synthetic input outside the current path. The view uses a symbol for unmapped gestures.
        #expect(Image.GestureScheme.assetName(for: .please) == nil)
        let fallback = GestureRepository.gesture(for: .please).symbolName
        #expect(UIImage(systemName: fallback) != nil)
    }
}
