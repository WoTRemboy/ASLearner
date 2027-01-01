#if SIGNA_AX_CHECKS && targetEnvironment(simulator) && compiler(>=6.4.1)
import XCTest

@MainActor
final class AccessibilityUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.wotremb.ASLearner")

    private func requireSimulator() throws {
        continueAfterFailure = false
        let name = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        try XCTSkipUnless(name.hasPrefix("Signa KAN-79 AX "))
    }

    private func start(large: Bool = false) throws {
        try requireSimulator()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
    }

    private func item(_ name: String) -> XCUIElement {
        let cell = app.cells[name].firstMatch
        if ["Профиль", "Обучение", "Словарь", "Настройки"].contains(name), cell.exists { return cell }
        return app.buttons[name].firstMatch
    }

    private func tap(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = item(name)
        XCTAssertTrue(button.waitForExistence(timeout: 6), name, file: file, line: line)
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 4), name, file: file, line: line)
        button.tap()
    }

    private func observe(_ screen: String) throws {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = screen
        image.lifetime = .keepAlways
        add(image)
        print("AX SCREEN", screen, app.frame)
        // Preserve all findings per screen, including low-confidence contrast and clipping.
        // An audit must not stop the journey before the next screen is inspected.
        var findings: [String] = []
        var failures: [String] = []
        let inspectVisually: XCUIAccessibilityAuditType = [.contrast, .dynamicType, .textClipped]
        try app.performAccessibilityAudit { issue in
            let element = issue.element?.debugDescription.split(separator: "\n").first ?? "unknown"
            let row = "\(issue.auditType.rawValue) \(issue.compactDescription) \(element)"
            print("AX ISSUE", screen, row)
            findings.append(row)
            if !inspectVisually.contains(issue.auditType) { failures.append(row) }
            return true
        }
        let report = XCTAttachment(string: findings.isEmpty ? "No issues" : findings.joined(separator: "\n"))
        report.name = "Audit — \(screen)"
        report.lifetime = .keepAlways
        add(report)
        XCTAssertTrue(failures.isEmpty, failures.joined(separator: "\n"))
    }

    func testInventory() throws {
        try start()
        if item("Пропустить").waitForExistence(timeout: 2) {
            try observe("Welcome")
            tap("Пропустить")
            try observe("Permission")
            let later = item("Продолжить без камеры")
            let allow = item("Разрешить")
            XCTAssertTrue(later.waitForExistence(timeout: 5))
            XCTAssertFalse(later.frame.insetBy(dx: 1, dy: 1).intersects(allow.frame))
            XCTAssertGreaterThanOrEqual(later.frame.height, 44)
            tap("Продолжить без камеры")
        }
        XCTAssertTrue(item("course.step.1").waitForExistence(timeout: 8))
        try observe("Course")
        tap("Профиль")
        try observe("Profile")
        tap("Настройки")
        try observe("Settings")
        tap("Словарь")
        try observe("Dictionary")
        tap("Привет!")
        tap("Пауза")
        let restart = item("Показать сначала")
        XCTAssertGreaterThanOrEqual(restart.frame.height, 44)
        XCTAssertGreaterThanOrEqual(restart.frame.width, 44)
        try observe("Entry")
        reach("maya.card")
        XCTAssertTrue(item("Воспроизвести").waitForExistence(timeout: 5))
        try observe("Card")
    }

    private func reach(_ name: String) {
        let target = item(name)
        XCTAssertTrue(target.waitForExistence(timeout: 6), name)
        for _ in 0..<5 where !target.isHittable {
            if target.frame.midY < app.frame.midY { app.swipeDown() }
            else { app.swipeUp() }
        }
        tap(name)
    }

    private func course(large: Bool) throws {
        try start(large: large)
        if item("Пропустить").waitForExistence(timeout: 2) {
            tap("Пропустить")
            tap("Продолжить без камеры")
        }
        XCTAssertTrue(item("course.step.1").waitForExistence(timeout: 8))
    }

    func testLesson() throws {
        try course(large: false)
        try XCTSkipIf(item("course.step.1").label.contains("Пройдено"), "Use a fresh first lesson")
        tap("course.step.1")
        let action = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Старт")).firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 6))
        try observe("Start")
        action.tap()
        XCTAssertTrue(app.staticTexts["Привет!"].firstMatch.waitForExistence(timeout: 6))
        let duration = try XCTUnwrap(app.staticTexts["Время занятия"].firstMatch.value as? String)
        XCTAssertTrue(duration.contains("секунд") || duration.contains("минут"), duration)
        let progress = app.progressIndicators["Прогресс задания"].firstMatch
        XCTAssertTrue(progress.exists)
        XCTAssertGreaterThanOrEqual(progress.frame.height, 44)
        try observe("Example")
        for _ in 0..<5 { tap("Продолжить") }
        XCTAssertTrue(item("Завершить урок").waitForExistence(timeout: 6))
        try observe("Result")
        tap("Завершить урок")
        let next = item("Продолжить")
        XCTAssertTrue(next.waitForExistence(timeout: 6))
        XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        next.tap()
        XCTAssertTrue(item("course.step.2").waitForExistence(timeout: 8))
        XCTAssertTrue(item("course.step.1").label.contains("Пройдено"))
        XCTAssertTrue(item("course.step.2").label.contains("Следующий шаг"))
    }

    func testLargestText() throws {
        try course(large: true)
        try observe("LargeCourse")
        tap("course.step.1")
        tap("maya.menu")
        reach("maya.lesson")
        reach("format.meaning")
        let play = item("Воспроизвести")
        XCTAssertTrue(play.waitForExistence(timeout: 7))
        XCTAssertTrue(play.wait(for: \.isEnabled, toEqual: true, timeout: 7))
        XCTAssertFalse(item("answer.0").exists)
        try observe("Question")
        reach("Воспроизвести")
        let answer = item("answer.0")
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(answer.frame.height, 44)
        reach("answer.0")
        XCTAssertTrue(item("practice.next").waitForExistence(timeout: 6))
        try observe("Feedback")
        tap("practice.close")
        reach("Прервать раунд")
        XCTAssertTrue(item("practice.guided").waitForExistence(timeout: 6))
    }


    func testRehearsal() throws {
        try course(large: false)
        tap("Словарь")
        tap("Привет!")
        tap("Пауза")
        tap("Скорость")
        reach("Повторить с камерой")
        XCTAssertTrue(app.staticTexts["Самопроверка без оценки"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(item("Остановить").exists)
        XCTAssertTrue(item("Начать").isEnabled)
        try observe("Rehearsal")
        tap("Закрыть")
        XCTAssertTrue(item("Воспроизвести").waitForExistence(timeout: 6))
        XCTAssertEqual(item("Скорость").value as? String, "Замедленная")
    }

    @available(iOS 27.1, *)
    func testFoldingComparison() throws {
        try requireSimulator()
        guard let hinge = XCUIDevice.shared.hinge else { throw XCTSkip("Duo only") }
        let initial = hinge.angle
        addTeardownBlock { @MainActor in XCUIDevice.shared.hinge?.angle = initial }
        hinge.angle = 0
        try course(large: false)
        tap("Словарь")
        tap("Я")
        tap("Пауза")
        reach("study.compare")
        tap("Ты")
        XCTAssertTrue(item("study.first").waitForExistence(timeout: 5))
        XCTAssertTrue(item("study.first").isSelected)
        tap("study.second")
        let second = item("study.second")
        XCTAssertTrue(second.isSelected)
        let width = app.windows.firstMatch.frame.width
        hinge.angle = .pi
        let window = app.windows.firstMatch
        let deadline = Date.now.addingTimeInterval(12)
        while window.frame.width < width + 90 && Date.now < deadline {
            RunLoop.current.run(until: .now.addingTimeInterval(0.25))
        }
        XCTAssertGreaterThan(window.frame.width, width + 80)
        XCTAssertTrue(second.isSelected)
        try observe("PairOpen")
        hinge.angle = 0
        XCTAssertTrue(window.wait(for: \.frame.size.width, toEqual: width, timeout: 12))
        XCTAssertTrue(second.isSelected)
        try observe("PairClosed")
        tap("study.close")
        XCTAssertTrue(item("Воспроизвести").waitForExistence(timeout: 8))
    }

    @available(iOS 27, *)
    private func service() throws -> XCUIVoiceOverService {
        try requireSimulator()
        let voice = XCUIDevice.shared.voiceOverService
        try XCTSkipIf(voice.isEnabled, "Use a fresh simulator with VoiceOver initially off")
        addTeardownBlock { @MainActor in
            let service = XCUIDevice.shared.voiceOverService
            if service.isEnabled { try service.disable() }
        }
        return voice
    }

    func testBlindSpeech() throws {
        guard #available(iOS 27, *) else { throw XCTSkip("iOS 27 required") }
        let voice = try service()
        try course(large: false)
        tap("course.step.1")
        tap("maya.menu")
        reach("maya.lesson")
        reach("format.meaning")
        let play = item("Воспроизвести")
        XCTAssertTrue(play.waitForExistence(timeout: 6))
        XCTAssertTrue(play.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        XCTAssertFalse(item("answer.0").exists)
        try voice.enable()
        play.tap()
        let prompt = try voice.currentSpeech().utterance
        print("AX BLIND", prompt)
        XCTAssertTrue(prompt.contains("Воспроизвести"), prompt)
        XCTAssertFalse(item("answer.0").exists)
        try voice.disable()
        play.tap()
        let answer = item("answer.0")
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        for _ in 0..<4 where !answer.isHittable { app.swipeUp() }
        XCTAssertTrue(answer.isHittable)
        try voice.enable()
        answer.tap()
        let choice = try voice.currentSpeech().utterance
        print("AX ANSWER", choice)
        XCTAssertFalse(answer.label.isEmpty)
        XCTAssertTrue(choice.contains(answer.label))
        try voice.disable()
        answer.tap()
        XCTAssertTrue(item("practice.next").waitForExistence(timeout: 7))
        let feedback = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "Совпало", "Разберём вместе")).firstMatch
        XCTAssertTrue(feedback.waitForExistence(timeout: 6))
        try voice.enable()
        feedback.tap()
        let outcome = try voice.currentSpeech().utterance
        print("AX FEEDBACK", outcome)
        XCTAssertTrue(outcome.contains("Совпало") || outcome.contains("Ответ не совпал"), outcome)
    }

    func testVoice() throws {
        guard #available(iOS 27, *) else { throw XCTSkip("iOS 27 required") }
        let voice = try service()
        // XCTest taps move focus while the service is enabled. Use ordinary taps
        // only between sampling sessions to change screens.
        try start()
        try XCTSkipUnless(item("Пропустить").waitForExistence(timeout: 4), "Use an independent first launch")
        try voice.enable()
        XCTAssertTrue(voice.isEnabled)

        func hear(_ target: XCUIElement, _ phrase: String) throws {
            XCTAssertTrue(target.waitForExistence(timeout: 6))
            target.tap()
            let spoken = try voice.currentSpeech().utterance
            print("AX SPEECH", phrase, "=>", spoken)
            XCTAssertTrue(spoken.contains(phrase), spoken)
        }

        try hear(item("Пропустить"), "Пропустить")
        let heading = try voice.moveForward().utterance
        print("AX FORWARD", heading)
        XCTAssertTrue(heading.contains("Шаг 1 из 4"), heading)
        try voice.disable()
        tap("Пропустить")
        XCTAssertTrue(item("Продолжить без камеры").waitForExistence(timeout: 5))
        try voice.enable()
        try hear(item("Продолжить без камеры"), "Продолжить без камеры")
        let allow = try voice.moveForward().utterance
        print("AX FORWARD", allow)
        XCTAssertTrue(allow.contains("Разрешить"), allow)
        try voice.disable()
        tap("Продолжить без камеры")
        XCTAssertTrue(item("course.step.1").waitForExistence(timeout: 8))
        try voice.enable()
        try hear(item("course.step.1"), "Знакомство")
        try voice.disable()
        tap("Словарь")
        tap("Привет!")
        tap("Пауза")
        tap("Скорость")
        try voice.enable()
        try hear(item("Скорость"), "Замедленная")
        try hear(item("Воспроизвести"), "Воспроизвести")
    }
}
#endif
