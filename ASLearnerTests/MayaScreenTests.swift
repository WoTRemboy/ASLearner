import SwiftUI
import UIKit
import XCTest
@testable import ASLearner

final class MayaScreenTests: XCTestCase {
    @MainActor
    func testReadingAndComparingLeaveProgressAndCameraIdle() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        var starts = 0
        var container = AppContainer.demo
        container.startCamera = { _ in starts += 1 }
        let app = AppViewModel(container: container, defaults: fixture.defaults, store: fixture.store)
        let before = app.snapshot
        let first = try XCTUnwrap(app.learningFlow.nodes.first)
        let sign = GestureRepository.gesture(for: .rslBook)
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        func inspect<V: View>(_ name: String, _ content: V, largeText: Bool = false) async throws {
            let host = UIHostingController(rootView: NavigationStack { content }
                .environmentObject(app)
                .environment(\.locale, Locale(identifier: "ru_RU"))
                .environment(\.scenePhase, .active)
                .environment(\.dynamicTypeSize, largeText ? .accessibility2 : .large)
                .preferredColorScheme(.light))
            window.rootViewController = host
            window.isHidden = false
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(480))
            XCTAssertNotNil(host.view.window)
            let snapshot = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let image = XCTAttachment(image: snapshot)
            image.name = name
            image.lifetime = .keepAlways
            add(image)
            XCTAssertEqual(starts, 0)
            XCTAssertEqual(app.snapshot, before)
            window.rootViewController = nil
            await Task.yield()
        }

        try await inspect("Dictionary", DictionaryView())
        try await inspect("Book", DictionaryDetailView(id: sign.type))
        try await inspect("Archived", DictionaryDetailView(id: .yes))
        try await inspect("Lesson", LearningNodeDestinationView(node: first) {
            XCTFail("Unexpected completion")
            return nil
        })
        try await inspect("Rehearsal", MayaRehearsal(sign: sign))
        try await inspect("Roadmap", LearningFlowView(viewModel: app.learningFlow))
        try await inspect("LargerText", DictionaryDetailView(id: sign.type), largeText: true)
    }
}
