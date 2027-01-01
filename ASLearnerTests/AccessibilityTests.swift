import SwiftUI
import UIKit
import XCTest
@testable import ASLearner

final class AccessibilityTests: XCTestCase {
    private struct CameraChoices: View {
        let model: OnboardingViewModel

        var body: some View {
            OnboardingActionButtonsView(viewModel: model) {
                XCTFail("Layout must not choose a camera permission")
            }
        }
    }

    @MainActor
    private func fit<V: View>(_ view: V, width: CGFloat, type: DynamicTypeSize, scheme: ColorScheme) -> CGSize {
        let host = UIHostingController(rootView: view
            .environment(\.locale, Locale(identifier: "ru_RU"))
            .environment(\.colorScheme, scheme)
            .dynamicTypeSize(type))
        let size = host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        XCTAssertTrue(size.height.isFinite && size.height > 0)
        XCTAssertLessThanOrEqual(size.width, width + 1, "\(width) pt, \(type), \(scheme)")
        return size
    }

    @MainActor
    func testGlassForegroundsStayDistinctOnRepresentativeLightSurfaces() {
        // Values sampled from the light simulator captures. This guards the tokens,
        // while the UI checks cover actual compositing over a changing background.
        func luminance(_ color: Color) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            XCTAssertTrue(UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a))
            XCTAssertEqual(a, 1, accuracy: 0.001)
            func linear(_ c: Double) -> Double {
                c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        func ratio(_ ink: Color, _ red: Int, _ green: Int, _ blue: Int) -> Double {
            let surface = Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
            return (luminance(surface) + 0.05) / (luminance(ink) + 0.05)
        }
        XCTAssertGreaterThanOrEqual(ratio(LiquidGlassTheme.progressInk, 227, 225, 244), 3)
        XCTAssertGreaterThanOrEqual(ratio(LiquidGlassTheme.progressInk, 248, 249, 255), 3)
        XCTAssertGreaterThanOrEqual(ratio(LiquidGlassTheme.markerInk, 182, 164, 210), 3)
        XCTAssertGreaterThanOrEqual(ratio(LiquidGlassTheme.markerInk, 227, 214, 229), 3)
        XCTAssertGreaterThanOrEqual(ratio(LiquidGlassTheme.controlInk, 242, 242, 247), 4.5)
    }

    @MainActor
    func testTimerAndPracticeHeaderGrowInCompactWindows() {
        let controls = LearningTaskBottomControls(referencePageID: nil, timeString: "12:34",
            elapsedSeconds: 754, canMoveForward: true, close: {}, moveForward: {})
        let header = PracticeStepHeader(number: 10, total: 12)
        for width: CGFloat in [320, 402, 466, 728] {
            let regular = fit(controls, width: width, type: .large, scheme: .light)
            let largest = fit(controls, width: width, type: .accessibility5, scheme: .light)
            XCTAssertGreaterThan(largest.height, regular.height)
            let standard = fit(header, width: width - 40, type: .large, scheme: .light)
            let expanded = fit(header, width: width - 40, type: .accessibility5, scheme: .light)
            XCTAssertGreaterThan(expanded.height, standard.height)
        }
    }

    @MainActor
    func testLongStudyCueReflowsInBothAppearances() throws {
        let sign = try XCTUnwrap(GestureRepository.gestures.max {
            $0.executionDescription.count < $1.executionDescription.count
        })
        let card = LiquidGlassCard { MayaStudyCard(sign: sign) }
        for scheme in [ColorScheme.light, .dark] {
            // The dictionary reserves 20 pt per side outside the card.
            let normal = fit(card, width: 280, type: .large, scheme: scheme)
            let larger = fit(card, width: 280, type: .xxxLarge, scheme: scheme)
            let largest = fit(card, width: 280, type: .accessibility5, scheme: scheme)
            let wide = fit(card, width: 728, type: .accessibility5, scheme: scheme)
            XCTAssertGreaterThan(larger.height, normal.height)
            XCTAssertGreaterThan(largest.height, larger.height)
            XCTAssertGreaterThan(largest.height, wide.height)
        }
    }

    @MainActor
    func testLargePermissionChoicesReserveSpaceForDeferral() {
        let denied = OnboardingViewModel(authorization: { .denied })
        let restricted = OnboardingViewModel(authorization: { .restricted })
        for model in [denied, restricted] {
            model.setupCurrentStep(newValue: model.pages.count - 1)
        }
        XCTAssertTrue(denied.showSkipButton)
        XCTAssertFalse(restricted.showSkipButton)
        for scheme in [ColorScheme.light, .dark] {
            let choices = fit(CameraChoices(model: denied), width: 320, type: .accessibility5, scheme: scheme)
            let single = fit(CameraChoices(model: restricted), width: 320, type: .accessibility5, scheme: scheme)
            XCTAssertGreaterThanOrEqual(choices.height, 2 * 44 + 8)
            XCTAssertGreaterThanOrEqual(single.height, 44)
            XCTAssertLessThan(choices.height, 568)
        }
    }

    @MainActor
    func testCameraActionVariantsFitTheFooterWidth() {
        // Measure the shared component without activating the live camera.
        for (title, symbol) in [("Начать", "camera.fill"), ("Остановить", "stop.fill")] {
            let button = LiquidGlassButton(title: title, systemImage: symbol) { XCTFail("Unexpected activation") }
            for scheme in [ColorScheme.light, .dark] {
                for width in [CGFloat(280), 728] {
                    for type in [DynamicTypeSize.large, .xxxLarge, .accessibility5] {
                        let size = fit(button, width: width, type: type, scheme: scheme)
                        XCTAssertGreaterThanOrEqual(size.height, 44)
                        XCTAssertGreaterThanOrEqual(size.width, 44)
                    }
                }
            }
        }
    }

    @MainActor
    func testIdleRehearsalCanScrollAfterResizeWithoutStartingCapture() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        var starts = 0
        var container = AppContainer.demo
        container.startCamera = { _ in starts += 1 }
        let app = AppViewModel(container: container, defaults: fixture.defaults, store: fixture.store)
        let initial = app.snapshot
        let host = UIHostingController(rootView: MayaRehearsal(sign: GestureRepository.gesture(for: .rslBook))
            .environmentObject(app)
            .environment(\.scenePhase, .active)
            .dynamicTypeSize(.accessibility5))
        let parent = UIViewController()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = parent
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        parent.addChild(host)
        parent.view.addSubview(host.view)
        host.didMove(toParent: parent)

        func scrolls(_ view: UIView) -> [UIScrollView] {
            if let scroll = view as? UIScrollView { return [scroll] }
            return view.subviews.flatMap { scrolls($0) }
        }

        let narrow = CGSize(width: 320, height: 568)
        var compactWidth: CGFloat?
        for size in [narrow, CGSize(width: 768, height: 1024), narrow] {
            host.view.frame = CGRect(origin: .zero, size: size)
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            await Task.yield()
            host.view.layoutIfNeeded()
            let page = try XCTUnwrap(scrolls(host.view).max { $0.bounds.height < $1.bounds.height })
            // Navigation can inset the wide scroll viewport independently of the host.
            XCTAssertEqual(host.view.bounds.width, size.width, accuracy: 1)
            XCTAssertLessThanOrEqual(page.bounds.width, size.width + 1)
            XCTAssertLessThanOrEqual(page.contentSize.width, page.bounds.width + 1)
            let visible = page.bounds.height - page.adjustedContentInset.top - page.adjustedContentInset.bottom
            XCTAssertGreaterThan(visible, 0)
            if size == narrow {
                XCTAssertTrue(page.isScrollEnabled)
                XCTAssertGreaterThan(page.contentSize.height, visible)
                XCTAssertEqual(page.bounds.width, compactWidth ?? narrow.width, accuracy: 1)
                compactWidth = page.bounds.width
            } else {
                XCTAssertGreaterThan(page.bounds.width, try XCTUnwrap(compactWidth))
            }
            XCTAssertEqual(starts, 0)
            XCTAssertEqual(app.snapshot, initial)
        }
    }
}
