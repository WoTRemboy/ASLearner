#if SIGNA_WINDOW_CHECKS && targetEnvironment(simulator)
import XCTest
import XCUIAutomation

/// A dedicated iPad Pro simulator is required. See Docs/Testing/KAN-79-iPad.md.
/// Exercise the actual window manager without a size override in the product.
@MainActor
final class AdaptiveWindowUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.wotremb.ASLearner")
    private let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    private let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var window: XCUIElement { app.windows.firstMatch }
    private var screen: XCUIElement { system.windows.element(boundBy: 0) }

    private func start(onMini: Bool = false) throws {
        continueAfterFailure = false
        let name = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        let model = onMini ? "iPad mini" : "iPad Pro 13"
        try XCTSkipUnless(name.hasPrefix("KAN-122 M12 QA PAD79 " + model))
        XCUIDevice.shared.orientation = onMini ? .portrait : .landscapeLeft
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
        // The same native tab is a cell while the iPad sidebar is expanded.
        let sidebar = app.cells[name].firstMatch
        let item = name == "Словарь" && sidebar.exists ? sidebar : button(name)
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

    /// This profile has completed only the first lesson. A checkmark must
    /// never make every completed lesson report itself as currently selected.
    func testCompletedStepIsIndependentOfSelection() throws {
        try start(onMini: true)
        let first = button("course.step.1")
        let second = button("course.step.2")
        let third = button("course.step.3")
        XCTAssertTrue(first.label.contains("Пройдено"))
        XCTAssertTrue(second.label.contains("Следующий шаг"))
        XCTAssertTrue(third.label.contains("Закрыто"))

        func selected(_ id: String?) {
            let matches = [first, second, third].filter { $0.isSelected }.map(\.identifier)
            XCTAssertEqual(matches, id.map { [$0] } ?? [])
        }
        selected(nil)
        first.tap()
        XCTAssertTrue(button("Повторить").waitForExistence(timeout: 4))
        selected("course.step.1")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(button("Повторить").wait(for: \.isHittable, toEqual: true, timeout: 6))
        selected("course.step.1")
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
        XCTAssertTrue(button("Старт, +10 XP").waitForExistence(timeout: 4))
        selected("course.step.2")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(third.wait(for: \.isHittable, toEqual: true, timeout: 6))
        // Wait for the scroll position to settle after both columns have folded.
        RunLoop.current.run(until: .now.addingTimeInterval(0.65))
        selected("course.step.2")
        capture("BeforeLocked")
        third.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
        XCTAssertTrue(app.staticTexts["Сначала пройдите предыдущие шаги"].firstMatch.waitForExistence(timeout: 4))
        selected("course.step.3")
        XCTAssertFalse(button("Старт, +10 XP").exists)
        XCTAssertFalse(button("Повторить").exists)
        capture("LockedAfterReplay")
    }

    private func fillWindow() {
        let menu = system.buttons["window-controls:com.wotremb.ASLearner"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 3))
        menu.press(forDuration: 1.05)
        let fill = system.buttons["Fill"].firstMatch
        XCTAssertTrue(fill.waitForExistence(timeout: 3))
        fill.tap()
        RunLoop.current.run(until: .now.addingTimeInterval(2.8))
    }

    func testDictionaryPracticeRetainsCompletedPlayback() throws {
        try start()
        if window.frame.width < 1200 { fillWindow() }
        let frame = window.frame
        XCTAssertGreaterThan(frame.width, 1200)
        tap("Словарь")
        tap("Привет!")
        tap("Пауза")
        tap("Скорость")
        tap("maya.card")
        let play = button("Воспроизвести")
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        XCTAssertTrue(play.wait(for: \.isEnabled, toEqual: true, timeout: 6))
        play.tap()
        let repeatAction = button("practice.repeat")
        XCTAssertTrue(repeatAction.waitForExistence(timeout: 5))
        XCTAssertTrue(repeatAction.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        move(from: CGPoint(x: frame.maxX - 9, y: frame.maxY - 9),
             to: CGPoint(x: frame.minX + 649, y: frame.minY + 766))
        XCTAssertLessThan(window.frame.width, 600)
        XCTAssertTrue(repeatAction.isEnabled)
        capture("WatchedCompact")
        fillWindow()
        XCTAssertGreaterThan(window.frame.width, 760)
        XCTAssertTrue(repeatAction.isEnabled)
        capture("WatchedWide")
        tap("practice.close")
        tap("Прервать раунд")
        XCTAssertTrue(app.navigationBars["Привет!"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(button("Скорость").value as? String, "Замедленная")
    }

    func testFloatingWindowPreservesCourse() throws {
        try start()
        if window.frame.width < 1200 { fillWindow() }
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
        fillWindow()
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
        XCTAssertTrue(button("Привет!").isSelected)
        for proportion in [CGFloat(0.31), 0.71] {
            divider(to: proportion)
            XCTAssertEqual(window.frame.width < 600, proportion < 0.5)
            XCTAssertTrue(app.navigationBars["Привет!"].firstMatch.exists)
            XCTAssertTrue(button("Воспроизвести").isHittable)
            XCTAssertEqual(button("Скорость").value as? String, "Замедленная")
            XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Скорость")).count, 1)
            XCTAssertEqual(app.searchFields.firstMatch.exists, proportion > 0.5)
            if proportion > 0.5 { XCTAssertTrue(button("Привет!").isSelected) }
            capture(proportion < 0.5 ? "DictionaryCompact" : "DictionaryExpanded")
        }
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("404")
        let reset = button("Сбросить поиск")
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertFalse(button("Скорость").exists)
        XCTAssertTrue(app.staticTexts["Измените запрос"].firstMatch.waitForExistence(timeout: 4))
        capture("DictionaryEmpty")
        reset.tap()
        XCTAssertTrue(button("Привет!").waitForExistence(timeout: 5))
        XCTAssertFalse(button("Привет!").isSelected)
        XCTAssertFalse(button("Скорость").exists)
    }
}

#if compiler(>=6.4.1)
@available(iOS 27.1, *)
extension AdaptiveWindowUITests {
    /// Real XCUI hinge transitions. Only run on a dedicated simulator after
    /// onboarding. No launching with fake dimensions or hidden app routes.
    func testDuoStudyTools() throws {
        continueAfterFailure = false
        let name = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]
        try XCTSkipUnless(name == "KAN-122 M12 QA PAD79 iPhone Duo")
        let hinge = try XCTUnwrap(XCUIDevice.shared.hinge)
        let oldAngle = hinge.angle
        defer {
            app.terminate()
            hinge.angle = oldAngle
        }
        hinge.angle = 0
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launch()
        XCTAssertTrue(button("maya.menu").waitForExistence(timeout: 10))
        let cover = window.frame.size
        func fold(_ angle: CGFloat, _ name: String) {
            hinge.angle = angle
            let deadline = Date.now.addingTimeInterval(15)
            var last = CGSize.zero
            var stable = 0
            repeat {
                RunLoop.current.run(until: .now.addingTimeInterval(0.25))
                let size = window.frame.size
                let short = min(size.width, size.height)
                let long = max(size.width, size.height)
                let closed = abs(short - min(cover.width, cover.height)) < 3 &&
                    abs(long - max(cover.width, cover.height)) < 3
                let expanded = short > min(cover.width, cover.height) + 90 &&
                    long > max(cover.width, cover.height) + 120
                let ready = abs(hinge.angle - angle) < 0.05 && (angle == 0 ? closed : expanded)
                stable = ready && size == last ? stable + 1 : 0
                last = size
            } while stable < 3 && Date.now < deadline
            print("Duo", name, hinge.angle, app.windows.allElementsBoundByIndex.map(\.frame))
            capture(name)
            XCTAssertEqual(stable, 3, "The requested display never stabilised")
        }
        tap("Словарь")
        tap("Я")
        tap("Пауза")
        tap("Скорость")
        tap("study.pin")
        XCTAssertTrue(button("study.second").waitForExistence(timeout: 5))
        capture("Movement")
        let still = app.staticTexts["study.still"].firstMatch
        let current = app.staticTexts["study.position"].firstMatch
        let original = current.label
        tap("study.second")
        XCTAssertEqual(still.label, original)
        fold(.pi, "FrozenOpen")
        XCTAssertEqual(still.label, original)
        XCTAssertEqual(button("Скорость").value as? String, "Замедленная")
        tap("Следующий кадр")
        let advanced = current.label
        XCTAssertNotEqual(advanced, original)
        tap("study.pin")
        XCTAssertEqual(still.label, advanced)
        fold(.pi / 2, "FrozenHalf")
        XCTAssertEqual(still.label, advanced)
        fold(0, "FrozenClosed")
        XCTAssertTrue(button("study.second").isSelected)
        XCTAssertEqual(still.label, advanced)
        tap("study.close")
        XCTAssertTrue(button("Воспроизвести").waitForExistence(timeout: 5))
        XCTAssertEqual(button("Скорость").value as? String, "Замедленная")
        for _ in 0..<4 where !button("study.compare").isHittable { app.swipeUp() }
        capture("Dictionary")
        tap("study.compare")
        capture("Choose")
        XCTAssertFalse(button("Я").exists)
        tap("Ты")
        XCTAssertTrue(button("study.first").waitForExistence(timeout: 5))
        XCTAssertTrue(button("study.first").isSelected)
        fold(.pi, "PairOpen")
        tap("study.second")
        tap("Пауза")
        tap("Скорость")
        fold(.pi / 2, "PairHalf")
        XCTAssertTrue(button("study.second").isSelected)
        fold(0, "PairClosed")
        XCTAssertTrue(button("study.second").isSelected)
        XCTAssertEqual(button("Скорость").value as? String, "Замедленная")
        tap("study.first")
        XCTAssertEqual(button("Скорость").value as? String, "Обычная")
        tap("study.close")
        XCTAssertTrue(app.navigationBars["Я"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(button("Скорость").value as? String, "Замедленная")
        capture("Original")
    }
}
#endif
#endif
