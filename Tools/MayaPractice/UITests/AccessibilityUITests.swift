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

    func testLargeLibrary() throws {
        try course(large: true)
        tap("Профиль")
        try observe("LargeProfile")
        let lessons = element("Уроки")
        for _ in 0..<5 where !lessons.exists { app.swipeUp(velocity: .slow) }
        visible(lessons)
        try observe("LargeStats")
        tap("Настройки")
        try observe("LargeSettings")
        tap("Словарь")
        tap("Привет!")
        press("Пауза")
        press("Скорость")
        XCTAssertEqual(item("Скорость").value as? String, "Замедленная")
        XCTAssertGreaterThanOrEqual(item("Скорость").frame.height, 44)
        try observe("LargeSpeed")
        press("maya.card")
        XCTAssertTrue(item("Воспроизвести").waitForExistence(timeout: 7))
    }

    func testLargeTimer() throws {
        try course(large: true)
        tap("course.step.1")
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Старт")).firstMatch
        visible(start)
        start.tap()
        let timer = app.staticTexts["Время занятия"].firstMatch
        XCTAssertTrue(timer.waitForExistence(timeout: 8))
        let next = item("Продолжить")
        let close = item("Закрыть")
        for control in [next, close] {
            XCTAssertTrue(control.isHittable)
            XCTAssertGreaterThanOrEqual(control.frame.height, 44)
            XCTAssertFalse(control.frame.intersects(timer.frame))
        }
        try observe("LargeTimer")
        next.tap()
        XCTAssertTrue(app.staticTexts["Жест 2 из 5"].waitForExistence(timeout: 6))
    }

    func testClipSwitchVoice() throws {
        guard #available(iOS 27, *) else { throw XCTSkip("VoiceOver service requires iOS 27") }
        let voice = try service()
        try course(large: false)
        tap("course.step.1")
        tap("maya.menu")
        reach("maya.lesson")
        press("format.reverse")
        selectClip(0)
        let first = item("clip.0")
        let second = item("clip.1")
        visible(first)
        try voice.enable()
        first.tap()
        let initial = try voice.currentSpeech().utterance
        print("AX SWITCH initial", initial)
        XCTAssertTrue(initial.contains("Ролик 1") && initial.contains("Просмотрен"), initial)
        let following = try voice.moveForward().utterance
        print("AX SWITCH forward", following)
        XCTAssertTrue(following.contains("Ролик 2") && following.contains("Не просмотрен"), following)
        second.doubleTap()
        XCTAssertTrue(second.wait(for: \.isSelected, toEqual: true, timeout: 6))
        let selected = try voice.currentSpeech().utterance
        print("AX SWITCH selected", selected)
        XCTAssertTrue(selected.contains("Ролик 2") && selected.contains("Не просмотрен"), selected)
        let previous = try voice.moveBackward().utterance
        print("AX SWITCH back", previous)
        XCTAssertTrue(previous.contains("Ролик 1") && previous.contains("Просмотрен"), previous)
        XCTAssertFalse(first.isSelected)
        hiddenAnswers()
    }

    // One public entry point per format so each result and its screenshots stand alone.
    // The runner is opt-in and only operates on our disposable simulators.
    private enum Format: String {
        case study, notice, contrast, order, meaning, reverse, pairs, description, album, recall, produce, check
    }

    func testFormatStudy() throws { try exercise(.study) }
    func testFormatNotice() throws { try exercise(.notice) }
    func testFormatContrast() throws { try exercise(.contrast) }
    func testFormatOrder() throws { try exercise(.order) }
    func testFormatOrderInteractive() throws { try exercise(.order, interactive: true) }
    func testFormatMeaning() throws { try exercise(.meaning) }
    func testFormatReverse() throws { try exercise(.reverse) }
    func testFormatPairs() throws { try exercise(.pairs) }
    func testFormatDescription() throws { try exercise(.description) }
    func testFormatAlbum() throws { try exercise(.album) }
    func testFormatRecall() throws { try exercise(.recall) }
    func testFormatProduce() throws { try exercise(.produce) }
    func testFormatCheck() throws { try exercise(.check) }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func visible(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(target.exists || target.waitForExistence(timeout: 7), file: file, line: line)
        for _ in 0..<18 {
            let rect = target.frame
            let screen = app.frame
            if target.isHittable && rect.midY < screen.maxY - 48 && rect.midY > screen.minY + 74 { return }
            if target.isHittable && (rect.height > screen.height * 0.6 || rect.minY >= screen.minY + 70 && rect.maxY <= screen.maxY - 20) { return }
            let far = rect.maxY < screen.minY || rect.minY > screen.maxY
            let speed: XCUIGestureVelocity = far ? .default : .slow
            if rect.midY < screen.midY { app.swipeDown(velocity: speed) }
            else { app.swipeUp(velocity: speed) }
        }
        XCTAssertTrue(target.isHittable, target.label, file: file, line: line)
    }

    private func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = item(id)
        visible(button, file: file, line: line)
        XCTAssertTrue(button.isEnabled || button.wait(for: \.isEnabled, toEqual: true, timeout: 8), id, file: file, line: line)
        button.tap()
    }

    @available(iOS 27, *)
    private func speech(_ voice: XCUIVoiceOverService, _ target: XCUIElement, phase: String,
                        containing expected: String? = nil) throws {
        visible(target)
        let label = expected ?? target.label
        XCTAssertFalse(label.isEmpty)
        try voice.enable()
        if phase == "watched" {
            print("AX START", try voice.currentSpeech().utterance, target.frame)
        }
        target.tap()
        let spoken = try voice.currentSpeech().utterance
        if !spoken.contains(label) {
            print("AX UNEXPECTED", spoken, target.frame)
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = "UnexpectedFocus"
            image.lifetime = .keepAlways
            add(image)
            print("AX ADJACENT", try voice.moveForward().utterance, try voice.moveBackward().utterance)
        }
        try voice.disable()
        print("AX READ", phase, "=>", spoken)
        XCTAssertTrue(spoken.contains(label), "\(phase) · \(label) · \(spoken)")
    }

    private func visiblePlayer(_ player: XCUIElement, above next: XCUIElement) {
        visible(player)
        for _ in 0..<3 {
            if !next.frame.intersects(player.frame) && app.frame.contains(player.frame) { break }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(player.isHittable)
        XCTAssertTrue(app.frame.contains(player.frame))
        XCTAssertFalse(next.frame.intersects(player.frame))
    }

    private func selectClip(_ index: Int) {
        let id = "clip.\(index)"
        if index > 0 {
            press(id)
            hiddenAnswers()
        }
        let clip = item(id)
        XCTAssertTrue(clip.isSelected)
        XCTAssertEqual(clip.value as? String, "Не просмотрен")
        press("Воспроизвести")
        let watched = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Просмотрен"), object: clip)
        wait(for: [watched], timeout: 12)
    }

    private func hiddenAnswers() {
        XCTAssertFalse(item("answer.0").exists)
        XCTAssertFalse(item("practice.chooseClip").exists)
        XCTAssertFalse(element("practice.outcome").exists)
        XCTAssertFalse(element("practice.checkResult").exists)
    }

    private func anonymousMovie() {
        XCTAssertTrue(app.images["Видео с жестом"].waitForExistence(timeout: 7))
        XCTAssertFalse(item("study.pin").exists)
        let words = ["Привет", "Пока", "Я", "Ты", "Имя"]
        let leaks = app.descendants(matching: .any).matching(NSPredicate(
            format: "label IN %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@", words, "Показ жеста", "В этом примере"))
        XCTAssertEqual(leaks.count, 0)
    }

    @available(iOS 27, *)
    private func exerciseCheck(_ voice: XCUIVoiceOverService) throws {
        for index in 0..<3 {
            hiddenAnswers()
            anonymousMovie()
            press("Воспроизвести")
            press("Есть сомнения")
            let receipt = element("practice.outcome")
            XCTAssertTrue(receipt.waitForExistence(timeout: 6))
            XCTAssertEqual(receipt.label, "Ответ принят")
            XCTAssertTrue((receipt.value as? String ?? "").isEmpty)
            XCTAssertFalse(element("practice.checkResult").exists)
            XCTAssertFalse(item("answer.0").exists)
            if index == 0 {
                try speech(voice, receipt, phase: "receipt")
                try observe("check-receipt")
            }
            press(index == 2 ? "Перейти к разбору" : "Следующий жест")
        }
        let summary = element("practice.checkResult")
        try speech(voice, summary, phase: "summary", containing: "Были сомнения")
        XCTAssertTrue(summary.label.contains("Были сомнения · 3"))
        try observe("check-summary")
        press("Посмотреть жест 1")
        XCTAssertTrue(item("Воспроизвести").waitForExistence(timeout: 6))
        press("К разбору")
        XCTAssertTrue(summary.waitForExistence(timeout: 6))
    }

    private func exercise(_ format: Format, interactive: Bool = false) throws {
        guard #available(iOS 27, *) else { throw XCTSkip("VoiceOver service requires iOS 27") }
        let voice = try service()
        let name = interactive ? "interactive-order" : format.rawValue
        let large = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasSuffix(" duo") == true
        print("AX FORMAT", name, large ? "AX5" : "default")
        try course(large: large)
        if interactive {
            tap("maya.menu")
            reach("maya.map")
            press("map.lesson.4")
            press("map.practice")
        } else {
            tap("course.step.1")
            tap("maya.menu")
            reach("maya.lesson")
        }
        press("format." + format.rawValue)
        let prompt = element("practice.prompt")
        try speech(voice, prompt, phase: "prompt")
        try observe(name + "-task")
        if format != .description { hiddenAnswers() }
        switch format {
        case .order where interactive:
            press("Воспроизвести")
            press("answer.0")
            XCTAssertTrue(item("answer.0").isSelected)
            XCTAssertFalse(item("answer.0").isEnabled)
            XCTAssertFalse(item("Проверить порядок").isEnabled)
            press("Отменить шаг")
            XCTAssertFalse(item("answer.0").isSelected)
            for i in 0..<3 {
                press("answer.\(i)")
                XCTAssertTrue(item("answer.\(i)").label.hasPrefix("\(i + 1). "))
            }
            try observe(name + "-ordered")
            press("Проверить порядок")
        case .study, .order:
            if format == .order && large {
                let bullets = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "•"))
                XCTAssertGreaterThan(bullets.count, 0)
                for index in 0..<bullets.count {
                    let bullet = bullets.element(boundBy: index)
                    try speech(voice, bullet, phase: "detail-\(index)", containing: String(bullet.label.dropFirst(3)))
                    try observe(name + "-detail-\(index)")
                }
            }
            XCTAssertFalse(item("practice.next").exists)
            press("Воспроизвести")
            let next = item("practice.next")
            try speech(voice, next, phase: "advance")
            try observe(name + "-ready")
            if format == .study {
                press("practice.repeat")
                XCTAssertTrue(app.staticTexts["Шаг 2 из 5"].waitForExistence(timeout: 6))
                hiddenAnswers()
            } else {
                press("practice.next")
                XCTAssertTrue(item("К выбору заданий").waitForExistence(timeout: 7))
            }
            return
        case .notice, .description, .meaning, .album:
            if format == .album {
                XCTAssertEqual(element("album.page.0").value as? String, "Сейчас")
                XCTAssertEqual(element("album.page.1").value as? String, "Дальше")
                XCTAssertGreaterThanOrEqual(element("album.page.0").frame.height, 44)
            }
            if format == .description {
                XCTAssertFalse(item("Воспроизвести").exists)
            } else {
                if format == .meaning {
                    anonymousMovie()
                    press("practice.trouble")
                    press("Повторить просмотр")
                    hiddenAnswers()
                    tap("practice.close")
                    press("Продолжить")
                    hiddenAnswers()
                }
                press("Воспроизвести")
            }
            let answer = item("answer.0")
            try speech(voice, answer, phase: "choice")
            let count = format == .description || format == .notice ? 3 : 4
            for i in 0..<count {
                let choice = item("answer.\(i)")
                XCTAssertFalse(choice.label.isEmpty)
                XCTAssertGreaterThanOrEqual(choice.frame.height, 44)
            }
            try observe(name + "-choices")
            press("answer.0")
        case .contrast, .reverse, .pairs:
            let count = format == .contrast ? 2 : format == .pairs ? 3 : 4
            for i in 0..<count {
                XCTAssertFalse(item("practice.reveal").exists)
                XCTAssertFalse(item("practice.chooseClip").exists)
                selectClip(i)
                if i == 0 {
                    let clip = item("clip.0")
                    try speech(voice, clip, phase: "watched", containing: "Просмотрен")
                    XCTAssertTrue(clip.isSelected)
                }
                if format == .pairs {
                    let id = "answer.\(i)"
                    press(id)
                    XCTAssertTrue(item(id).isSelected)
                    if i == 0 {
                        press(id)
                        XCTAssertFalse(item(id).isSelected)
                        press(id)
                    }
                    XCTAssertTrue(item(id).label.contains("Ролик \(i + 1)"))
                    XCTAssertEqual(item("Сверить пары").isEnabled, i == 2)
                }
            }
            try observe(name + "-watched")
            if format == .reverse {
                press("clip.0")
                XCTAssertTrue(item("clip.0").isSelected)
                XCTAssertEqual(item("practice.chooseClip").label, "Выбрать ролик 1")
                press("practice.chooseClip")
            } else {
                press(format == .contrast ? "practice.reveal" : "Сверить пары")
            }
        case .recall, .produce:
            if format == .recall {
                anonymousMovie()
                XCTAssertFalse(item("practice.reveal").exists)
                press("Воспроизвести")
            } else {
                XCTAssertFalse(item("Воспроизвести").exists)
                XCTAssertFalse(item("Вспомнилось").exists)
            }
            press("practice.reveal")
        case .check:
            try exerciseCheck(voice)
            return
        }

        let outcome = element("practice.outcome")
        XCTAssertTrue(outcome.waitForExistence(timeout: 6))
        let neutral = [.contrast, .produce, .recall].contains(format)
        let wrong = outcome.label == "Разберём вместе"
        if neutral { XCTAssertEqual(outcome.label, "Сверьтесь с Майей") }
        else { XCTAssertTrue(wrong || outcome.label == "Совпало") }
        if interactive { XCTAssertTrue(wrong) }
        try speech(voice, outcome, phase: "feedback", containing: wrong ? "Ответ не совпал" : outcome.label)
        try observe(name + "-feedback")
        if interactive {
            // The pinned action can overlap a partially scrolled movie. The player
            // controls must be fully reachable without advancing to the summary.
            let play = item("Воспроизвести")
            let next = item("practice.next")
            let speed = item("Скорость")
            visiblePlayer(play, above: next)
            XCTAssertFalse(next.frame.intersects(speed.frame))
            try speech(voice, play, phase: "replay")
            try observe(name + "-replay")
            visiblePlayer(speed, above: next)
            XCTAssertFalse(next.frame.intersects(play.frame))
            press("Скорость")
            XCTAssertTrue(outcome.exists)
            XCTAssertEqual(speed.value as? String, "0,5×, замедленная")
            visiblePlayer(play, above: next)
            press("Воспроизвести")
            // Short signs can finish before waitForExistence makes its first poll.
            let pause = item("Пауза")
            XCTAssertTrue(pause.exists || pause.waitForExistence(timeout: 3))
            XCTAssertTrue(play.waitForExistence(timeout: 10))
            XCTAssertTrue(outcome.exists)
            XCTAssertTrue(next.exists)
            press("practice.next")
            XCTAssertTrue(item("К выбору заданий").waitForExistence(timeout: 7))
            return
        }
        if format == .album {
            let revealed = try XCTUnwrap(element("album.page.0").value as? String)
            XCTAssertFalse(revealed.isEmpty || ["Сейчас", "Дальше"].contains(revealed))
            XCTAssertEqual(element("album.page.1").value as? String, "Дальше")
        }
        if format == .produce {
            XCTAssertFalse(item("Вспомнилось").exists)
            press("Воспроизвести")
        }
        if format == .produce || format == .recall {
            press("Вспомнилось")
            XCTAssertTrue(prompt.waitForExistence(timeout: 6))
        } else {
            XCTAssertTrue(item("practice.next").waitForExistence(timeout: 6))
        }
    }
}
#endif
