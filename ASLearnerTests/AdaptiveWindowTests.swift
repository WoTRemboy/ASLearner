import AVFoundation
import LearningDomain
import PracticeFeature
import SwiftUI
import Testing
@testable import ASLearner

@MainActor
struct AdaptiveWindowTests {
    @Test func nativeSingleWindowSupportsRotationAndMultitasking() throws {
        // Bundle.infoDictionary can filter other device idioms at runtime.
        // Check the actual built product, including the iPad-specific key.
        let url = Bundle.main.bundleURL.appendingPathComponent("Info.plist")
        let data = try Data(contentsOf: url)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        let info = try #require(plist as? [String: Any])
        let families = try #require(info["UIDeviceFamily"] as? [Int])
        #expect(Set(families) == [1, 2])
        #expect(info["UIRequiresFullScreen"] as? Bool != true)
        let manifest = try #require(info["UIApplicationSceneManifest"] as? [String: Any])
        #expect(manifest["UIApplicationSupportsMultipleScenes"] as? Bool == false)
        let rotations = try #require(info["UISupportedInterfaceOrientations~ipad"] as? [String])
        #expect(Set(rotations) == ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown",
                                  "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"])
    }

    @Test func frameStepsWrapAndIgnoreOldDecodes() async throws {
        let url = try #require(Bundle.main.url(forResource: "548-a", withExtension: "gif"))
        let decoder = MayaAnimation()
        let first = try await decoder.load(url: url, poster: false)
        var playback = MayaPlayback(first: first)
        let next = try await playback.next(using: decoder)
        let lastIndex = playback.pauseForStep(-1)
        #expect(!playback.playing)
        #expect(lastIndex == first.count - 1)
        let last = try await decoder.frame(at: lastIndex)
        playback.present(next, for: 0)
        #expect(playback.frame.index == 0)
        let previousRevision = playback.revision
        playback.showStill(last, for: previousRevision)
        #expect(playback.frame.index == lastIndex)
        let wrapped = playback.pauseForStep(1)
        #expect(wrapped == 0)
        playback.showStill(first, for: playback.revision)
        playback.showStill(last, for: previousRevision)
        #expect(playback.frame.index == 0)
        playback.restart()
        playback.showStill(last, for: playback.revision)
        #expect(playback.playing && playback.frame.index == 0)
    }

    @Test func studyPairPreservesAnAccessibleSingleCanvas() {
        let compact = CGSize(width: 375, height: 620)
        let short = CGSize(width: 820, height: 360)
        let open = CGSize(width: 680, height: 780)
        for (size, type) in [(compact, DynamicTypeSize.large), (short, .large), (open, .xxLarge)] {
            let layout = StudyPairLayout(size: size, type: type)
            #expect(!layout.paired)
            #expect(layout.first == CGRect(origin: .zero, size: size))
        }
        let pair = StudyPairLayout(size: open, type: .large)
        #expect(pair.paired)
        #expect(pair.first.width >= 284)
        #expect(pair.first.maxX + 24 == pair.second.minX)
        let flat = StudyPairLayout(size: open, type: .large,
                                   division: CGRect(x: -80, y: 0, width: 16, height: 780))
        #expect(flat.first == pair.first)
    }

    @Test func neitherCanvasCrossesTheActualDisplayDivision() {
        let size = CGSize(width: 740, height: 810)
        let vertical = CGRect(x: 323, y: 0, width: 16, height: 810)
        let desk = CGRect(x: 0, y: 336, width: 740, height: 20)
        for fold in [vertical, desk] {
            for type in [DynamicTypeSize.large, .accessibility5] {
                let layout = StudyPairLayout(size: size, type: type, division: fold)
                #expect(layout.paired == (type == .large))
                for canvas in [layout.first, layout.second] {
                    #expect(layout.mediaWidth(stepping: true) + 24 <= canvas.width)
                    #expect(layout.mediaWidth(stepping: false) + 24 <= canvas.width)
                    #expect(CGRect(origin: .zero, size: size).contains(canvas))
                    #expect(!canvas.intersects(fold))
                    #expect(canvas.width >= 284 && canvas.height >= 260)
                }
            }
        }
        let edge = StudyPairLayout(size: size, type: .large, division: vertical.offsetBy(dx: -150, dy: 0))
        #expect(!edge.paired)
        #expect(edge.first.minX > 189)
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
        let mini = layout(1_133, 510)
        #expect(mini.exampleWidth * 380 / 360 + 185 <= mini.size.height)
        #expect(mini.exampleWidth >= 290)
        #expect(layout(820, 370).exampleWidth == 260)
        #expect(layout(1_200, 800).exampleWidth == 380)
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

    /// A mounted stand-in for a camera layer or a player. A second makeUIView
    /// would indicate that a geometry change replaced a stateful surface.
    private struct Surface: UIViewRepresentable {
        let onMount: (UIView) -> Void

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            onMount(view)
            return view
        }

        func updateUIView(_ view: UIView, context: Context) {}

        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? {
            proposal.replacingUnspecifiedDimensions()
        }
    }

    @Test("Resizing a live attempt preserves both surfaces and keeps Stop out of the scrollable content",
          arguments: [false, true])
    func resize(referenceFirst: Bool) async throws {
        let session = PracticeSession(origin: .dictionary, target: .yes, requiredEvidence: .pose, threshold: 0.9)
        let attempt = session.begin()
        session.cameraReady(for: attempt)
        var cameras = [UIView]()
        var references = [UIView]()
        var action: UIView?
        let screen = PracticeWorkspace(
            active: session.activeAttempt != nil,
            referenceFirstWhenStacked: referenceFirst
        ) { _ in
            VStack(spacing: 12) {
                PracticePreview { Surface { cameras.append($0) } }
                Text("Предпросмотр камеры")
            }
        } reference: { _ in
            Surface { references.append($0) }.frame(height: 510)
        } controls: {
            Button {
                session.cancel()
            } label: {
                Text("Остановить").frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.plain)
            .background { Surface { action = $0 } }
        }
        .dynamicTypeSize(.large)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil }
        let viewport = Viewport()
        var coordinateSpace: UIView?
        let host = UIHostingController(rootView: ResizeCanvas(viewport: viewport) {
            screen.background { Surface { coordinateSpace = $0 } }
        })
        host.safeAreaRegions = []
        window.rootViewController = host
        window.isHidden = false

        for size in [CGSize(width: 320, height: 520), CGSize(width: 1194, height: 790),
                     CGSize(width: 500, height: 262), CGSize(width: 768, height: 1024)] {
            viewport.size = size
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(80))
            host.view.layoutIfNeeded()
            let canvas = try #require(coordinateSpace)
            #expect(abs(canvas.bounds.width - size.width) < 1)
            #expect(abs(canvas.bounds.height - size.height) < 1)
            let preview = try #require(cameras.first)
            let reference = try #require(references.first)
            let stop = try #require(action)
            #expect(cameras.count == 1)
            #expect(references.count == 1)
            let cameraFrame = preview.convert(preview.bounds, to: canvas)
            let referenceFrame = reference.convert(reference.bounds, to: canvas)
            let stopFrame = stop.convert(stop.bounds, to: canvas)
            #expect(cameraFrame.width > 0 && cameraFrame.width <= 461)
            #expect(stopFrame.height >= 44)
            #expect(stopFrame.maxY <= size.height + 1)
            #expect(abs(cameraFrame.height - cameraFrame.width * 0.75) < 1)
            #expect(cameraFrame.minY >= -1)
            #expect(stopFrame.minY > cameraFrame.maxY)
            if size.width >= 760 {
                #expect(cameraFrame.maxX < referenceFrame.minX)
            } else {
                #expect(cameraFrame.maxY < referenceFrame.minY)
            }
            #expect(session.phase == .scanning(attempt))
            #expect(session.accepted == nil)
        }
    }

    private struct ResizeCanvas<Content: View>: View {
        let viewport: Viewport
        @ViewBuilder let content: () -> Content

        var body: some View {
            content().frame(width: viewport.size.width, height: viewport.size.height)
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
