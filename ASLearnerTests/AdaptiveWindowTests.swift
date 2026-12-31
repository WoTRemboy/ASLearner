import AVFoundation
import SwiftUI
import Testing
@testable import ASLearner

@MainActor
struct AdaptiveWindowTests {
    @Test func nativeSingleWindowSupportsRotationAndMultitasking() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let families = try #require(info["UIDeviceFamily"] as? [Int])
        #expect(Set(families) == [1, 2])
        #expect(info["UIRequiresFullScreen"] as? Bool != true)
        let manifest = try #require(info["UIApplicationSceneManifest"] as? [String: Any])
        #expect(manifest["UIApplicationSupportsMultipleScenes"] as? Bool == false)
        let rotations = try #require(info["UISupportedInterfaceOrientations~ipad"] as? [String])
        #expect(Set(rotations) == ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown",
                                  "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"])
    }

    @Test func courseFitsAfterTheSystemSidebarAndWindowControls() {
        func layout(_ width: CGFloat, _ height: CGFloat, _ type: DynamicTypeSize = .large) -> StudyLayout {
            StudyLayout(size: CGSize(width: width, height: height), type: type)
        }
        #expect(layout(320, 480).roadmap == .inline)
        #expect(layout(375, 552).roadmap == .stacked)
        #expect(layout(759, 800).roadmap == .stacked)
        #expect(layout(760, 519).roadmap == .stacked)
        #expect(layout(760, 520).roadmap == .columns)
        #expect(layout(1376, 480).roadmap == .inline)
        #expect(layout(1376, 1024, .accessibility5).roadmap == .inline)
        #expect(!layout(799, 500).sideBySideExample)
        #expect(layout(800, 500).sideBySideExample)
        #expect(!layout(1024, 720, .xxLarge).sideBySideExample)
        for width in stride(from: 760, through: 1600, by: 8) {
            let viewport = layout(CGFloat(width), 640)
            let available = min(viewport.size.width, StudyLayout.contentWidth)
            #expect(available - viewport.companionWidth >= 380)
            if viewport.sideBySideExample {
                #expect(available - viewport.exampleWidth - 76 - 28 >= 360)
            }
        }
    }

    @Test func practiceColumnsLeaveRoomForTheTask() {
        func layout(_ width: CGFloat, _ height: CGFloat, _ type: DynamicTypeSize = .large,
                    split: Bool = true) -> MayaPageLayout {
            MayaPageLayout(available: CGSize(width: width, height: height), type: type, allowsSplit: split)
        }
        #expect(!layout(799, 650).split)
        #expect(!layout(1024, 519).split)
        #expect(!layout(1024, 740, .xxLarge).split)
        #expect(!layout(1376, 940, split: false).split)
        #expect(layout(800, 520, .xLarge).rail == 320)
        #expect(layout(800, 520).movieWidth == 240)
        #expect(layout(800, 520).width == 752)
        #expect(layout(1376, 940).width == StudyLayout.contentWidth)
        #expect(layout(1376, 940).rail == 368)
        for width in stride(from: 320, through: 1600, by: 8) {
            let page = layout(CGFloat(width), 620)
            #expect(page.width + 2 * page.margin <= CGFloat(width))
            if let rail = page.rail {
                #expect(page.width - rail - MayaPageLayout.gap >= 400)
            }
        }
    }

    @Test func stoppingTakesPriorityOverDisabledOrChangedCameraPermission() {
        for status in [AVAuthorizationStatus.authorized, .notDetermined, .restricted, .denied] {
            for retry in [true, false] {
                #expect(PracticeCameraAction(active: true, permission: status, retry: retry) == .stop)
                let idle = PracticeCameraAction(active: false, permission: status, retry: retry)
                switch status {
                case .denied: #expect(idle == .settings)
                case .restricted: #expect(idle == .restricted)
                default: #expect(idle == (retry ? .retry : .start))
                }
            }
        }
    }

    @Test func selectionSurvivesNarrowingAndExpandingWithoutStartingTheLesson() async throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        var starts = 0
        var container = AppContainer.demo
        container.startCamera = { _ in starts += 1 }
        let app = AppViewModel(container: container, defaults: fixture.defaults, store: fixture.store)
        let course = app.learningFlow
        let before = app.snapshot
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil }
        let viewport = Viewport()
        let host = UIHostingController(rootView: Canvas(viewport: viewport, app: app))
        window.rootViewController = host
        window.isHidden = false
        let first = try #require(course.nodes.first)
        let locked = try #require(course.nodes.first { $0.status == .locked })
        for node in [first, locked] {
            course.select(node)
            for size in [CGSize(width: 1024, height: 720), CGSize(width: 460, height: 620),
                         CGSize(width: 320, height: 420), CGSize(width: 800, height: 650)] {
                viewport.size = size
                host.view.setNeedsLayout()
                window.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(80))
                #expect(course.detailNode?.id == node.id)
                #expect(course.selectedNode?.id == (node.status.canStart ? node.id : nil))
                #expect(course.activeNode == nil)
                #expect(starts == 0)
                #expect(app.snapshot == before)
            }
        }
    }

    @Observable fileprivate final class Viewport {
        var size = CGSize(width: 1024, height: 720)
    }

    private struct Canvas: View {
        let viewport: Viewport
        let app: AppViewModel

        var body: some View {
            NavigationStack {
                LearningFlowView(viewModel: app.learningFlow)
            }
            .environmentObject(app)
            .frame(width: viewport.size.width, height: viewport.size.height)
        }
    }
}
