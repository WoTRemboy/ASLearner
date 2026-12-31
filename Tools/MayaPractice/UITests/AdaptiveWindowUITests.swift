#if SIGNA_WINDOW_CHECKS && targetEnvironment(simulator)
import XCTest

/// A dedicated iPad Pro simulator is required. See Docs/Testing/KAN-79-iPad.md.
/// Exercise the actual window manager without a size override in the product.
@MainActor
final class AdaptiveWindowUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.wotremb.ASLearner")
    private let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    private let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var window: XCUIElement { app.windows.firstMatch }
    private var screen: XCUIElement { system.windows.element(boundBy: 0) }

    private func start() throws {
        continueAfterFailure = false
        let name = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        try XCTSkipUnless(name.hasPrefix("KAN-122 M12 QA PAD79 iPad Pro 13"))
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launch()
        if button("Пропустить").waitForExistence(timeout: 3) {
            button("Пропустить").tap()
            tap("Продолжить без камеры")
        }
        XCTAssertTrue(button("course.step.1").waitForExistence(timeout: 8))
    }

    private func button(_ name: String) -> XCUIElement { app.buttons[name].firstMatch }

    private func tap(_ name: String) {
        let item = button(name)
        XCTAssertTrue(item.waitForExistence(timeout: 5), name)
        XCTAssertTrue(item.isHittable, name)
        item.tap()
    }

    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
        print("KAN-79", name, "window", window.frame)
    }

    private func move(from: CGPoint, to: CGPoint) {
        let origin = screen.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: from.x, dy: from.y))
        let end = origin.withOffset(CGVector(dx: to.x, dy: to.y))
        start.press(forDuration: 0.26, thenDragTo: end, withVelocity: 420, thenHoldForDuration: 0.45)
        // Allow the system snap animation and the compact tab transition to finish.
        RunLoop.current.run(until: .now.addingTimeInterval(1.4))
    }

    private func divider(to fraction: CGFloat) {
        let right = settings.windows.firstMatch
        XCTAssertTrue(right.waitForExistence(timeout: 2), "Pair Signa on the left with Settings on the right")
        let first = window.frame
        let second = right.frame
        XCTAssertLessThan(first.maxX, second.minX)
        let y = first.midY
        move(from: CGPoint(x: (first.maxX + second.minX) / 2, y: y),
             to: CGPoint(x: second.maxX * fraction, y: y))
        XCTAssertGreaterThan(abs(window.frame.width - first.width), 150)
        XCTAssertLessThan(window.frame.maxX, right.frame.minX)
    }

    private func selectStep() {
        let first = button("course.step.1")
        XCTAssertTrue(first.isHittable)
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
        verifyStep()
    }

    private func verifyStep() {
        let action = button("Старт, +10 XP")
        XCTAssertTrue(action.waitForExistence(timeout: 4))
        XCTAssertTrue(button("course.step.1").isSelected)
        XCTAssertTrue(action.isHittable)
        XCTAssertTrue(app.staticTexts["Прогресс модуля"].firstMatch.exists)
        XCTAssertFalse(button("Скорость").exists)
    }

    func testFloatingWindowPreservesCourse() throws {
        try start()
        let frame = window.frame
        XCTAssertGreaterThan(frame.width, 1200, "Start full screen in Windowed Apps mode")
        selectStep()
        capture("FloatingBefore")
        move(from: CGPoint(x: frame.maxX - 9, y: frame.maxY - 9),
             to: CGPoint(x: frame.minX + 649, y: frame.minY + 766))
        XCTAssertLessThan(window.frame.width, 760)
        XCTAssertLessThan(window.frame.height, frame.height)
        verifyStep()
        capture("FloatingCompact")
        let menu = system.buttons["window-controls:com.wotremb.ASLearner"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 3))
        menu.press(forDuration: 1.05)
        let fill = system.buttons["Fill"].firstMatch
        XCTAssertTrue(fill.waitForExistence(timeout: 3))
        fill.tap()
        RunLoop.current.run(until: .now.addingTimeInterval(1.4))
        XCTAssertGreaterThan(window.frame.width, 760)
        verifyStep()
        capture("FloatingExpanded")
    }

    func testPairedWindowsPreserveCourseAndDictionary() throws {
        try start()
        XCTAssertGreaterThan(window.frame.width, 800, "Start with Signa occupying the larger left tile")
        selectStep()
        divider(to: 0.31)
        XCTAssertLessThan(window.frame.width, 600)
        verifyStep()
        capture("CourseCompact")
        divider(to: 0.71)
        XCTAssertGreaterThan(window.frame.width, 800)
        verifyStep()
        capture("CourseExpanded")
        tap("Словарь")
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 4))
        XCTAssertFalse(button("Скорость").exists)
        tap("Привет!")
        tap("Пауза")
        tap("Скорость")
        for proportion in [CGFloat(0.31), 0.71] {
            divider(to: proportion)
            XCTAssertEqual(window.frame.width < 600, proportion < 0.5)
            XCTAssertTrue(app.navigationBars["Привет!"].firstMatch.exists)
            XCTAssertTrue(button("Воспроизвести").isHittable)
            XCTAssertEqual(button("Скорость").value as? String, "Замедленная")
            XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Скорость")).count, 1)
            XCTAssertEqual(app.searchFields.firstMatch.exists, proportion > 0.5)
            capture(proportion < 0.5 ? "DictionaryCompact" : "DictionaryExpanded")
        }
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("404")
        let reset = button("Сбросить поиск")
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertFalse(button("Скорость").exists)
        capture("DictionaryEmpty")
        reset.tap()
        XCTAssertTrue(button("Привет!").waitForExistence(timeout: 5))
        XCTAssertFalse(button("Скорость").exists)
    }
}
#endif
