import LearningDomain
@testable import PracticeFeature
import SwiftUI
import Testing
import UIKit

@MainActor
struct AdaptivePracticeTests {
    @Test("The actual content proposal chooses one column or two, including an accessibility fallback")
    func adaptiveContent() {
        func measure(_ width: CGFloat, accessible: Bool = false) -> CGSize {
            let content = PracticePanels(accessible: accessible, referenceFirstWhenStacked: true) {
                Color.black.frame(height: 218)
                Color.orange.frame(height: 320)
            }
            return UIHostingController(rootView: content)
                .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        }

        for width in [CGFloat(280), 460, 719] {
            let stacked = measure(width)
            #expect(stacked.width <= width + 1)
            #expect(stacked.height >= 218 + 320)
        }
        for width in [CGFloat(720), 728, 1326] {
            #expect(abs(measure(width).height - 320) < 1)
            #expect(measure(width, accessible: true).height >= 218 + 320)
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

    @Test("Resizing a live attempt preserves both surfaces and keeps Stop out of the scrollable content")
    func resize() async throws {
        let session = PracticeSession(origin: .dictionary, target: .yes, requiredEvidence: .pose, threshold: 0.9)
        let attempt = session.begin()
        session.cameraReady(for: attempt)
        var cameras = [UIView]()
        var references = [UIView]()
        var action: UIView?
        let screen = PracticeWorkspace(active: session.activeAttempt != nil, referenceFirstWhenStacked: false) { _ in
            Surface { cameras.append($0) }.frame(height: 120)
        } reference: { _ in
            Surface { references.append($0) }.frame(height: 180)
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
        let host = UIHostingController(rootView: screen)
        host.safeAreaRegions = []
        let parent = UIViewController()
        parent.addChild(host)
        parent.view.addSubview(host.view)
        host.didMove(toParent: parent)

        for size in [CGSize(width: 320, height: 520), CGSize(width: 1194, height: 790),
                     CGSize(width: 500, height: 262), CGSize(width: 768, height: 1024)] {
            host.view.frame = CGRect(origin: .zero, size: size)
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            await Task.yield()
            host.view.layoutIfNeeded()
            let preview = try #require(cameras.first)
            let reference = try #require(references.first)
            let stop = try #require(action)
            #expect(cameras.count == 1)
            #expect(references.count == 1)
            let cameraFrame = preview.convert(preview.bounds, to: host.view)
            let referenceFrame = reference.convert(reference.bounds, to: host.view)
            let stopFrame = stop.convert(stop.bounds, to: host.view)
            #expect(cameraFrame.width > 0 && cameraFrame.width <= 461)
            #expect(stopFrame.height >= 44)
            #expect(stopFrame.maxY <= size.height + 1)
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
}
