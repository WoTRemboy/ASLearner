import Foundation
import Testing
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
}
