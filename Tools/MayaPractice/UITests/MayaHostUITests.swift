#if !SIGNA_AX_CHECKS
import XCTest

/// Requires the corresponding ASLearner product on a disposable simulator.
/// No launch arguments skip onboarding or select a practice destination.
@MainActor
final class MayaHostUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.wotremb.ASLearner")

    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    @discardableResult private func ready(_ element: XCUIElement, _ msg: String,
                                          file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        if !element.exists && !element.waitForExistence(timeout: 7) {
            capture("Unexpected")
            print(app.debugDescription)
            XCTFail(msg, file: file, line: line)
        }
        return element
    }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = ready(app.buttons[id].firstMatch, id, file: file, line: line)
        if id.hasPrefix("format.") {
            // XCTest can tap the visible sliver of a row under the home indicator.
            // Bring the centre above it before tapping and verify a real transition.
            let screen = app.frame
            for _ in 0..<5 {
                let middle = button.frame.midY
                if middle > screen.maxY - 66 {
                    app.swipeUp(velocity: .slow)
                } else if middle < screen.minY + 125 {
                    app.swipeDown(velocity: .slow)
                } else { break }
            }
            let position = button.frame
            print("UI-CHECK lesson row", id, position)
            XCTAssertTrue(button.isHittable, "Visible lesson row \(id)", file: file, line: line)
            XCTAssertLessThan(position.midY, screen.maxY - 40, file: file, line: line)
        }
        button.tap()
        if id.hasPrefix("format.") {
            let menu = app.buttons["practice.guided"].firstMatch
            if !menu.waitForNonExistence(timeout: 4) {
                capture("LessonRow")
                XCTFail("The selected format should replace the lesson menu", file: file, line: line)
            }
        }
    }

    private func text(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        ready(app.staticTexts[title].firstMatch, title, file: file, line: line)
    }

    private func button(prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", prefix)).firstMatch
    }

    /// The course card slides up. The accessibility tree can expose the destination
    /// frame before hit testing reaches it, particularly on a busy simulator.
    @discardableResult private func lessonAction(_ prefix: String) -> XCUIElement {
        let action = button(prefix: prefix)
        XCTAssertTrue(action.waitForExistence(timeout: 7), prefix)
        let deadline = Date.now.addingTimeInterval(5)
        var previous = CGRect.null
        repeat {
            let frame = action.frame
            if !frame.isEmpty, frame == previous, action.isHittable { return action }
            previous = frame
            RunLoop.current.run(until: .now.addingTimeInterval(0.2))
        } while Date.now < deadline
        capture("CourseAction")
        XCTFail("The course action did not settle")
        return action
    }

    private func launch(large: Bool = false) {
        continueAfterFailure = false
        let simulator = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        XCTAssertTrue(simulator.hasPrefix("KAN-122 M12 QA "), "Use a new, dedicated KAN-122 M12 QA simulator")
        app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
        app.launch()
        if app.buttons["Пропустить"].waitForExistence(timeout: 2.8) {
            tap("Пропустить")
            tap("Продолжить без камеры")
        }
        ready(app.navigationBars["Обучение"], "Learning roadmap")
    }

    #if MAYA_SYNTHETIC_MAP
    func testSyntheticCoverageRestoresSuggestedTopic() {
        launch()
        tap("maya.menu")
        tap("maya.map")
        let amount = ready(app.descendants(matching: .any)["map.coverage"].firstMatch, "Synthetic coverage")
        let complete = amount.label.contains("50 из 50")
        XCTAssertTrue(complete || amount.label.contains("38 из 50"), amount.label)
        let topic = complete ? "В школе" : "Семья и друзья"
        let index = complete ? 6 : 2
        let lesson = ready(app.buttons["map.lesson.\(index)"], "Suggested topic")
        XCTAssertTrue(lesson.label.contains(topic))
        XCTAssertTrue(lesson.label.contains(complete ? "5 из 5" : "3 из 5"))
        XCTAssertTrue(lesson.label.contains(complete ? "Совет Майи" : "К повторению"))
        capture(complete ? "MapFull" : "MapPartial")
        tap("map.next")
        ready(app.buttons["map.practice"], "Lesson \(topic)")
        XCTAssertTrue(app.navigationBars[topic].exists)
        capture(complete ? "MapSchool" : "MapPartialFamily")
        tap("map.back")
        XCTAssertTrue(ready(app.buttons["map.next"], "Return to the suggestion").isHittable)
        XCTAssertTrue(lesson.exists)
        capture(complete ? "MapRestoredFull" : "MapRestoredPartial")
        tap("map.back")
        tap("Профиль")
        tap("maya.profile")
        tap("progress.map")
        ready(lesson, "Progress uses the same projection")
        tap("map.back")
        ready(app.buttons["progress.map"], "Return to progress")
        tap("progress.back")
        ready(app.buttons["maya.profile"], "Return to profile")
    }
    #elseif MAYA_UPGRADE
    /// Run on a clone of a synthetic 1.11 simulator, without modifying either record.
    func testUpdateKeepsCourseAndPersonalPractice() {
        launch()
        XCTAssertTrue(ready(button(prefix: "Шаг 1, Теория, Знакомство,"), "Existing lesson").label.contains("Пройдено"))
        tap("maya.menu")
        tap("maya.map")
        let total = ready(app.descendants(matching: .any)["map.coverage"].firstMatch, "Retained practice")
        XCTAssertTrue(total.label.contains("4 из 50"), total.label)
        capture("MapUpdate")
        tap("map.back")
        tap("Профиль")
        ready(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "• 10 XP")).firstMatch, "Course XP")
        XCTAssertTrue(ready(app.buttons["maya.profile"], "Profile summary").label.contains("4 из 50"))
        capture("MapUpdatedProfile")
        tap("maya.profile")
        tap("Ошибки")
        let pending = ready(app.buttons["mistake.group.errors"], "Previous history")
        XCTAssertTrue(pending.label.contains("3 жеста"), pending.label)
        tap("mistake.group.later")
        ready(app.buttons["mistake.sign.9.1"], "Retained delayed review")
        capture("MapUpdatedHistory")
    }
    #elseif MAYA_COURSE_CREDIT
    func testRealLessonHasOneAwardAcrossPracticeAndReplay() {
        launch()
        let first = button(prefix: "Шаг 1, Теория, Знакомство,")
        let second = button(prefix: "Шаг 2, Теория, Ответы и помощь,")
        func profile(_ amount: Int) {
            tap("Профиль")
            let total = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "• \(amount) XP")).firstMatch
            ready(total, "Expected host XP \(amount)")
            capture("ProfileXP\(amount)")
            tap("Обучение")
        }
        profile(0)
        for replay in [false, true] {
            ready(first, "First theory").tap()
            lessonAction(replay ? "Повторить" : "Старт").tap()
            for page in 1...5 {
                text("Жест \(page) из 5")
                if page == 2 {
                    tap("maya.card")
                    text("Я")
                    let video = ready(app.buttons["Воспроизвести"].firstMatch, "Local card")
                    XCTAssertTrue(video.wait(for: \.isEnabled, toEqual: true, timeout: 8))
                    video.tap()
                    tap("practice.repeat")
                    text("Занятие завершено")
                    tap("progress.return")
                    text("Жест 2 из 5")
                }
                tap("Продолжить")
            }
            let finish = ready(app.buttons["Завершить урок"], "Finish first lesson")
            XCTAssertTrue(finish.wait(for: \.isEnabled, toEqual: true, timeout: 8))
            finish.tap()
            if app.buttons["Продолжить"].waitForExistence(timeout: 2) {
                let next = app.buttons["Продолжить"].firstMatch
                XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 8))
                next.tap()
            }
            XCTAssertTrue(ready(first, "Completed step").label.contains("Пройдено"))
            XCTAssertTrue(ready(second, "Next step").label.contains("Доступно"))
            profile(10)
        }
        ready(second, "Select next step").tap()
        tap("maya.menu")
        tap("maya.lesson")
        text("Ответы и помощь")
        capture("NextLesson")
        tap("practice.close")
    }
    #elseif MAYA_DELAYED_RECALL
    /// Requires the isolated SyntheticMayaRecall attachment from MayaAssistanceTests.
    func testMapProtectsPendingTargetsInBothLayouts() {
        launch()
        tap("maya.menu")
        tap("maya.map")
        ready(app.buttons["map.next"], "One global action")
        func checkBlind() {
            let action = ready(app.buttons["map.next"], "Pending check")
            XCTAssertEqual(action.label, "К проверке")
            for i in 0..<10 {
                let label = app.buttons["map.lesson.\(i)"].label
                XCTAssertFalse(label.contains("К повторению"), label)
                XCTAssertFalse(label.contains("Совет Майи"), label)
                XCTAssertFalse(label.contains("Купить"), label)
                XCTAssertFalse(label.contains("Цена"), label)
            }
            XCTAssertFalse(app.buttons["map.card.1"].exists)
        }
        checkBlind()
        capture("MapDue")
        app.segmentedControls["map.layout"].buttons["Список"].tap()
        checkBlind()
        tap("map.next")
        ready(app.buttons["map.check"], "Review without a disclosed target")
        XCTAssertFalse(app.staticTexts["Я"].exists)
        XCTAssertFalse(app.staticTexts["Купить"].exists)
        capture("MapDecision")
        tap("map.cancel")
        checkBlind()
        tap("map.lesson.9")
        tap("map.check")
        XCTAssertFalse(app.buttons["mistake.option.0"].exists)
        let first = ready(app.buttons["Воспроизвести"].firstMatch, "Blind prompt")
        XCTAssertTrue(first.wait(for: \.isEnabled, toEqual: true, timeout: 7))
        capture("MapBlind")
        first.tap()
        ready(app.buttons["mistake.option.0"], "The global oldest is in the first lesson")
        let labels = (0...3).map { app.buttons["mistake.option.\($0)"].label }
        XCTAssertTrue(labels.contains("Я") && labels.contains("Ты"), "\(labels)")
        tap("mistake.exit")
        tap("mistake.discard")
        checkBlind()
        tap("map.lesson.9")
        tap("map.study")
        ready(app.buttons["map.card.1"], "Assisted lesson")
        XCTAssertTrue(app.buttons["map.card.1"].label.contains("Купить"))
        capture("MapAssisted")
        tap("map.back")
        tap("map.back")
        tap("maya.menu")
        tap("maya.map")
        let next = ready(app.buttons["map.next"], "Normal recommendation")
        XCTAssertNotEqual(next.label, "К проверке")
        tap("map.lesson.9")
        ready(app.buttons["map.card.1"], "Still deferred after the second visit")
        app.terminate()
    }

    func testDelayedRecallExcludesTheVisibleLessonAndSurvivesRelaunch() throws {
        func question(capturePlan: Bool = false) throws -> Int {
            launch()
            ready(button(prefix: "Шаг 1, Теория, Знакомство,"), "Reveal the first lesson's names").tap()
            tap("maya.menu")
            tap("maya.mistakes")
            ready(app.buttons["mistake.check"], "Synthetic review due")
            if capturePlan { capture("LaterDue") }
            tap("mistake.check")
            text("Проверка по памяти")
            XCTAssertFalse(app.buttons["mistake.option.0"].exists)
            let player = ready(app.buttons["Воспроизвести"].firstMatch, "Local example")
            XCTAssertTrue(player.wait(for: \.isEnabled, toEqual: true, timeout: 7))
            player.tap()
            ready(app.buttons["mistake.option.0"], "Choices after playback")
            let options = (0...3).map { app.buttons["mistake.option.\($0)"] }
            let labels = options.map(\.label)
            XCTAssertEqual(Set(labels).count, 4)
            XCTAssertTrue(labels.contains("Цена"))
            XCTAssertTrue(Set(labels).isDisjoint(with: ["Я", "Ты"]))
            if !options[3].isHittable { app.swipeUp(velocity: .slow) }
            for option in options { XCTAssertTrue(option.isHittable) }
            return try XCTUnwrap(labels.firstIndex(of: "Купить"))
        }

        _ = try question(capturePlan: true)
        tap("mistake.exit")
        tap("mistake.discard")
        ready(app.buttons["mistake.group.errors"], "Discarding does not change history")
        XCTAssertFalse(app.buttons["mistake.check"].exists, "Do not immediately check an exposed option")
        app.terminate()
        let answer = try question()
        capture("LaterChoice")
        tap("mistake.option.\(answer)")
        ready(app.buttons["mistake.history"], "Delayed recognition accepted")
        capture("LaterResult")
        tap("mistake.return")
        ready(app.buttons["mistake.group.errors"], "There are still pending mistakes")
        XCTAssertFalse(app.buttons["mistake.check"].exists, "The other visible option is a hint")
        app.terminate()
        launch()
        tap("maya.menu")
        tap("maya.mistakes")
        let pending = ready(app.buttons["mistake.group.errors"], "Three pending errors")
        XCTAssertTrue(pending.label.contains("3 жеста"), pending.label)
        tap("mistake.group.later")
        ready(app.buttons["mistake.sign.9.1"], "Saved delayed recognition in history")
        capture("LaterHistory")
    }
    #elseif MAYA_RECALL_SAVE
    func testRecallRetainsLockedChoiceAfterSaveError() throws {
        launch()
        tap("maya.menu")
        tap("maya.map")
        tap("map.next")
        tap("map.check")
        let player = ready(app.buttons["Воспроизвести"].firstMatch, "Local recall clip")
        XCTAssertTrue(player.wait(for: \.isEnabled, toEqual: true, timeout: 7))
        player.tap()
        ready(app.buttons["mistake.option.0"], "Choices after the complete clip")
        let answer = try XCTUnwrap((0..<4).first { app.buttons["mistake.option.\($0)"].label == "Я" })
        tap("mistake.option.\(answer)")
        ready(app.buttons["mistake.retrySave"], "Locked answer available for retry")
        XCTAssertFalse(app.buttons["mistake.option.0"].exists)
        XCTAssertFalse(app.buttons["mistake.exit"].exists)
        tap("mistake.abandon")
        text("Выйти без сохранения?")
        ready(app.buttons["practice.confirmDiscard"], "Preserve the attempt until confirmed")
        tap("Остаться")
        capture("H09Write")
        tap("mistake.retrySave")
        ready(app.buttons["mistake.history"], "The original answer was recovered")
        capture("SavedRecall")
        tap("mistake.return")
        tap("map.settings")
        tap("memory.erase")
        tap("Очистить")
        tap("memory.back")
        ready(app.buttons["map.memory"], "Synthetic profile cleared")
        tap("map.back")
    }
    #elseif MAYA_SAVE_CONFLICT || MAYA_SAVE_DISCARD
    /// Run with a new synthetic profile and the conflict procedure in the integration notes.
    func testSaveConflictRequiresAnExplicitDecision() {
        launch()
        tap("maya.menu")
        tap("maya.today")
        ready(app.buttons["daily.enable"], "Fresh practice profile")
        tap("daily.settings")
        let control = ready(app.switches["memory.enabled"].firstMatch, "Enable practice memory")
        control.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        tap("memory.back")
        tap("maya.return")
        ready(button(prefix: "Шаг 1, Теория,"), "Open lesson").tap()
        let start = button(prefix: "Старт")
        lessonAction(start.waitForExistence(timeout: 2) ? "Старт" : "Повторить").tap()
        text("Жест 1 из 5")
        tap("maya.card")
        let player = ready(app.buttons["Воспроизвести"].firstMatch, "Local example")
        XCTAssertTrue(player.wait(for: \.isEnabled, toEqual: true, timeout: 7))
        player.tap()
        tap("practice.repeat")
        text("Не удалось сохранить занятие")
        XCTAssertFalse(app.buttons["practice.close"].exists)
        XCTAssertFalse(app.tabBars.buttons["Сегодня"].exists)
        XCTAssertFalse(app.buttons["maya.more"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["habit.receipt"].exists)
        let discard = ready(app.buttons["practice.abandon"], "Explicit discard")
        print("UI-CHECK discard", discard.frame)
        capture("SaveBeforeSwipe")
        for y in [CGFloat(0.5), 0.76] {
            let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: y))
            edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: y)))
            text("Не удалось сохранить занятие")
            XCTAssertFalse(app.buttons["practice.confirmDiscard"].exists)
        }
        discard.tap()
        text("Выйти без сохранения?")
        ready(app.buttons["practice.confirmDiscard"], "Unsaved data needs deliberate confirmation")
        capture("SaveConfirm")
        tap("Остаться")
        text("Не удалось сохранить занятие")
        capture("H09Write")
        #if MAYA_SAVE_DISCARD
        tap("practice.abandon")
        tap("practice.confirmDiscard")
        let expected = "0 из 50"
        #else
        tap("Повторить сохранение")
        text("Занятие завершено")
        capture("H09Recovered")
        tap("progress.return")
        let expected = "1 из 50"
        #endif
        text("Жест 1 из 5")
        tap("Закрыть")
        tap("Профиль")
        let entry = ready(app.buttons["maya.profile"], "Only an explicitly saved sign counts")
        XCTAssertTrue(entry.label.contains(expected), entry.label)
        capture("SaveProfile")
        tap("maya.profile")
        tap("progress.settings")
        tap("memory.erase")
        tap("Очистить")
        tap("memory.back")
        tap("progress.back")
    }
    #elseif MAYA_UNAVAILABLE_MEMORY
    func testUnavailableMemoryKeepsPracticeOpenWithoutSaving() {
        launch()
        tap("maya.menu")
        tap("maya.map")
        ready(app.buttons["map.memory"], "Unavailable profile only offers recovery")
        XCTAssertFalse(app.descendants(matching: .any)["map.coverage"].exists)
        XCTAssertFalse(app.buttons["map.next"].exists)
        capture("MapUnavailable")
        tap("map.memory")
        tap("memory.retry")
        ready(app.buttons["memory.retry"], "Still unreadable")
        tap("memory.back")
        tap("map.lesson.6")
        ready(app.buttons["map.card.1"], "Available without saving")
        tap("map.back")
        tap("map.back")
        tap("maya.menu")
        tap("maya.today")
        ready(app.buttons["daily.transient"], "Offline practice")
        XCTAssertFalse(app.buttons["daily.start"].exists)
        XCTAssertFalse(app.buttons["daily.enable"].exists)
        capture("LGUnavailable")
        tap("Ошибки")
        ready(app.buttons["mistake.samples"], "Examples without storage")
        XCTAssertFalse(app.buttons["mistake.check"].exists)
        XCTAssertFalse(app.buttons["mistake.enable"].exists)
        tap("Прогресс")
        text("Память недоступна")
        XCTAssertFalse(app.descendants(matching: .any)["progress.coverage"].exists)
        tap("Награды")
        text("Награды недоступны")
        XCTAssertFalse(app.buttons["habit.open"].exists)
        tap("rewards.memory")
        ready(app.buttons["memory.retry"], "Safe retry")
        XCTAssertFalse(app.switches["memory.enabled"].exists)
        tap("memory.erase")
        ready(app.alerts.firstMatch, "Erasing an unreadable file still requires confirmation")
        tap("Отмена")
        tap("memory.retry")
        ready(app.buttons["memory.retry"], "An unsupported snapshot remains unavailable")
        capture("LGMemoryRetry")
        tap("memory.back")
        text("Награды недоступны")
        tap("Сегодня")
        tap("daily.transient")
        text("Шаг 1 из 5")
        tap("practice.close")
        tap("Прервать раунд")
        ready(app.buttons["daily.transient"], "Unsaved practice remains available")
        tap("maya.return")
        ready(app.buttons["maya.menu"], "Return to the course")
    }
    #elseif MAYA_MISSING_MEDIA
    func testUnavailableMediaAndRetry() {
        launch()
        tap("maya.menu")
        tap("maya.map")
        text("Материалы недоступны")
        XCTAssertFalse(app.buttons["daily.start"].exists)
        capture("H08")
        tap("maya.retry")
        text("Материалы недоступны")
        tap("maya.return")
        ready(app.buttons["maya.menu"], "Safe return from unavailable materials")
        tap("Профиль")
        tap("maya.profile")
        text("Материалы недоступны")
        tap("maya.return")
        ready(app.buttons["maya.profile"], "Safe return to profile")
    }
    #else
    private var practiceBar: XCUIElement {
        app.tabBars.containing(.button, identifier: "Сегодня").firstMatch
    }

    private func assertHostBarCovered(file: StaticString = #filePath, line: UInt = #line) {
        // UIKit may retain the presenting tab bar in its accessibility tree.
        // None of its buttons may be reachable through the practice cover.
        for title in ["Обучение", "Профиль", "Настройки", "Словарь"] {
            let button = app.tabBars.buttons[title].firstMatch
            if button.exists { XCTAssertFalse(button.isHittable, title, file: file, line: line) }
        }
    }

    private func chooseTab(_ title: String) {
        let bar = ready(practiceBar, "Native practice tab bar")
        ready(bar.buttons[title], "Practice tab \(title)").tap()
    }

    private func assertFocusedPractice(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(practiceBar.waitForNonExistence(timeout: 3), "No tabs during practice",
                      file: file, line: line)
        XCTAssertFalse(app.buttons["maya.more"].exists, "No menu shortcut during practice", file: file, line: line)
    }

    private func showMap(large: Bool = false) {
        launch(large: large)
        openMenu("maya.map")
        ready(app.buttons["map.lesson.0"], "First topic")
        assertFocusedPractice()
        XCTAssertFalse(app.buttons["maya.picker"].exists)
        XCTAssertFalse(app.buttons["practice.open"].exists)
        XCTAssertFalse(app.staticTexts["Редакторский просмотр"].exists)
    }

    private func mapList() {
        ready(app.segmentedControls["map.layout"].buttons["Список"], "List control").tap()
        XCTAssertTrue(app.segmentedControls["map.layout"].buttons["Список"].isSelected)
    }

    private func mapLabels() -> [String] {
        (0..<10).map { index in
            let topic = ready(app.buttons["map.lesson.\(index)"], "Topic \(index)")
            XCTAssertTrue(topic.label.contains("Урок \(index + 1) из 10."), topic.label)
            XCTAssertGreaterThanOrEqual(topic.frame.height, 44)
            XCTAssertTrue(topic.isEnabled)
            return topic.label
        }
    }

    func testMapCardComparisonAndReturn() {
        showMap()
        ready(app.buttons["map.next"], "The first action does not require consent")
        checkLabel("map.next", contains: "без сохранения")
        XCTAssertFalse(app.descendants(matching: .any)["map.coverage"].exists)
        capture("MapOff")
        let expected = mapLabels()
        XCTAssertTrue(expected.allSatisfy { !$0.contains("В работе") })
        XCTAssertTrue(expected[2].contains("Семья и друзья"))
        mapList()
        XCTAssertEqual(mapLabels(), expected)
        capture("MapList")
        tap("map.lesson.2")
        ready(app.buttons["map.practice"], "All formats")
        capture("MapFamily")
        let labels = (0..<5).map { app.buttons["map.card.\($0)"].label }
        XCTAssertEqual(labels, ["Семья", "Мать", "Отец", "Ребёнок", "Друг"])
        tap("map.card.1")
        text("Мать")
        let player = ready(app.buttons["Воспроизвести"].firstMatch, "Local study card")
        XCTAssertTrue(player.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        let help = ready(app.buttons["practice.trouble"], "Visible before playback")
        XCTAssertTrue(help.isHittable)
        XCTAssertLessThan(help.frame.maxY, app.frame.maxY)
        XCTAssertFalse(app.buttons["practice.next"].exists)
        capture("MapCard")
        help.tap()
        text("Не удалось увидеть жест")
        XCTAssertFalse(app.buttons["practice.next"].exists)
        capture("MapRetry")
        tap("Повторить просмотр")
        text("Мать")
        XCTAssertFalse(app.buttons["practice.next"].exists)
        play()
        let forward = ready(app.buttons["practice.next"], "Full playback unlocks advancement")
        let again = ready(app.buttons["practice.repeat"], "Study choice")
        XCTAssertTrue(forward.isEnabled)
        XCTAssertTrue(forward.isHittable)
        XCTAssertTrue(again.isHittable)
        XCTAssertFalse(forward.frame.intersects(again.frame))
        XCTAssertLessThanOrEqual(max(forward.frame.maxY, again.frame.maxY), app.frame.maxY - 8)
        capture("MapStudyChoice")
        again.tap()
        text("Занятие завершено")
        XCTAssertFalse(app.descendants(matching: .any)["habit.receipt"].exists)
        tap("progress.return")
        XCTAssertTrue(ready(app.buttons["map.card.1"], "Card position").isHittable)
        tap("map.compare")
        ready(app.buttons["mistake.clip.1"], "Comparison examples")
        capture("MapCompare")
        play()
        tap("mistake.other")
        play()
        ready(app.buttons["mistake.try"], "Ready to rehearse the pair")
        tap("mistake.exit")
        XCTAssertTrue(ready(app.buttons["map.compare"], "Same topic and comparison").isHittable)
        tap("map.back")
        XCTAssertTrue(ready(app.buttons["map.lesson.2"], "Same place").isHittable)
        XCTAssertTrue(app.segmentedControls["map.layout"].buttons["Список"].isSelected)
        tap("map.back")
        ready(app.buttons["maya.menu"], "One return to the host")
    }

    func testMapLastLessonAndFormatRestore() {
        showMap()
        tap("map.lesson.9")
        checkLabel("map.card.4", contains: "Платить")
        capture("MapTenth")
        tap("map.practice")
        tap("format.recall")
        text("Слово по памяти")
        tap("practice.close")
        tap("Продолжить")
        text("Слово по памяти")
        tap("practice.close")
        tap("Прервать раунд")
        XCTAssertTrue(ready(app.buttons["format.recall"], "Keep the focused format").isHittable)
        capture("MapFormatReturn")
        tap("practice.close")
        checkLabel("map.card.4", contains: "Платить")
        tap("map.back")
        XCTAssertTrue(ready(app.buttons["map.lesson.9"], "Keep the last position").isHittable)
        capture("MapPathReturn")
        tap("map.back")
        ready(app.buttons["maya.menu"], "Course")
    }

    func testMapRestoresInvokingRowAndReadingPosition() {
        launch()
        openMenu("maya.today")
        tap("daily.map")
        let row = ready(app.buttons["map.lesson.5"], "Lesson six")
        for _ in 0..<5 where !row.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.isHittable)
        let y = row.frame.midY
        tap("map.lesson.5")
        checkLabel("map.card.2", contains: "Вода")
        tap("map.back")
        XCTAssertTrue(ready(row, "Continue reading at lesson six").isHittable)
        XCTAssertEqual(row.frame.midY, y, accuracy: 12)
        tap("map.back")
        XCTAssertTrue(ready(app.buttons["daily.map"], "Original entry remains visible").isHittable)
        tap("maya.return")
        ready(app.buttons["maya.menu"], "Back to the course")
    }

    func testMapFirstVisitAndMemoryPauseAreOptional() {
        showMap()
        checkLabel("map.next", contains: "без сохранения")
        tap("map.next")
        text("Шаг 1 из 5")
        tap("practice.close")
        tap("Прервать раунд")
        checkLabel("map.next", contains: "без сохранения")
        tap("map.memory")
        XCTAssertFalse(app.buttons["memory.erase"].exists)
        checkLabel("memory.scope", contains: "если вы ошиблись")
        checkLabel("memory.scope", contains: "истории разборов включается отдельно")
        capture("MapConsent")
        toggleMemory()
        tap("memory.back")
        checkLabel("map.coverage", contains: "0 из 50")
        capture("MapEmpty")
        tap("map.next")
        text("Шаг 1 из 5")
        tap("practice.close")
        tap("Прервать раунд")
        checkLabel("map.coverage", contains: "0 из 50")
        tap("map.settings")
        toggleMemory()
        tap("memory.back")
        checkLabel("map.memory", contains: "О паузе")
        XCTAssertFalse(app.buttons["map.next"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["map.coverage"].exists)
        XCTAssertTrue(mapLabels().allSatisfy { !$0.contains("В работе") })
        capture("MapPaused")
        tap("map.lesson.3")
        checkLabel("map.card.4", contains: "Почему")
        tap("map.back")
        tap("map.settings")
        tap("memory.erase")
        tap("Очистить")
        tap("memory.back")
        checkLabel("map.next", contains: "без сохранения")
        tap("map.back")
    }

    func testMapAccessibleTextAndPortraitLayout() {
        showMap(large: true)
        XCTAssertFalse(app.segmentedControls["map.layout"].exists)
        checkLabel("map.lesson.0", contains: "Знакомство")
        capture("MapLarge")
        tap("map.lesson.8")
        checkLabel("map.card.2", contains: "Завтра")
        capture("MapTopicLarge")
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        checkLabel("map.card.4", contains: "Вечер")
        XCTAssertLessThan(app.frame.width, app.frame.height, "Signa uses portrait on iPhone")
        tap("map.back")
        XCTAssertTrue(ready(app.buttons["map.lesson.8"], "Ninth lesson after rotation").isHittable)
        tap("map.back")
        ready(app.buttons["maya.menu"], "Back to the host")
    }

    func testPracticeTabsAndMenu() {
        launch()
        openMenu("maya.today")
        text("Практика на сегодня")
        assertHostBarCovered()
        let bar = ready(practiceBar, "One native tab bar")
        XCTAssertEqual(app.tabBars.containing(.button, identifier: "Сегодня").count, 1)
        for name in ["Сегодня", "Ошибки", "Прогресс", "Награды"] {
            XCTAssertTrue(bar.buttons[name].exists, name)
        }
        let newProfile = app.buttons["daily.enable"].exists
        let primary = app.buttons["daily.transient"].exists ? app.buttons["daily.transient"] : app.buttons["daily.start"]
        XCTAssertTrue(primary.isHittable)
        XCTAssertLessThan(primary.frame.maxY, 360, "First practice action above the fold")
        chooseTab("Ошибки")
        text("Работа над ошибками")
        chooseTab("Прогресс")
        text("Прогресс практики")
        chooseTab("Награды")
        ready(app.buttons["rewards.back"], "Reward root")
        capture("LGRewards")
        chooseTab("Сегодня")
        tap("maya.more")
        ready(app.buttons["maya.preferences"], "System menu")
        capture("LGMore")
        tap("maya.preferences")
        checkLabel("memory.back", contains: "К практике на сегодня")
        if newProfile {
            XCTAssertFalse(app.buttons["memory.erase"].exists, "No destructive action on an empty profile")
            XCTAssertTrue(app.switches["memory.enabled"].exists)
        }
        capture("LGMemory")
        assertFocusedPractice()
        tap("memory.back")
        tap("maya.more")
        tap("maya.map")
        text("Карта уроков")
        assertFocusedPractice()
        capture("LGLessons")
        tap("map.lesson.0")
        tap("map.practice")
        ready(app.buttons["practice.guided"], "All lesson formats")
        capture("MapFormats")
        tap("practice.guided")
        text("Шаг 1 из 10")
        assertFocusedPractice()
        assertHostBarCovered()
        capture("LGGuided")
        tap("practice.close")
        text("Прервать задание?")
        assertFocusedPractice()
        XCTAssertFalse(app.buttons["practice.close"].exists)
        tap("Прервать раунд")
        tap("practice.close")
        tap("map.back")
        tap("map.back")
        tap("maya.return")
        ready(app.buttons["maya.menu"], "Return to the same host route")
    }

    func testFiveUnsavedStepsKeepWordsHiddenAndEarnNothing() {
        launch()
        openMenu("maya.today")
        tap("daily.transient")
        for step in 1...5 {
            text("Шаг \(step) из 5")
            XCTAssertFalse(app.buttons["answer.0"].exists)
            XCTAssertFalse(app.buttons["Есть сомнения"].exists)
            if step == 1 {
                assertFocusedPractice()
                let playButton = ready(app.buttons["Воспроизвести"], "Ready to play")
                XCTAssertTrue(playButton.wait(for: \.isEnabled, toEqual: true, timeout: 7))
                for control in ["Показать сначала", "Воспроизвести", "Скорость"] {
                    let frame = ready(app.buttons[control], control).frame
                    XCTAssertGreaterThanOrEqual(frame.width, 44, control)
                    XCTAssertGreaterThanOrEqual(frame.height, 44, control)
                    XCTAssertEqual(frame.midY, playButton.frame.midY, accuracy: 4, control)
                }
                capture("LGDailyBlind")
                tap("Скорость")
                XCTAssertTrue((app.buttons["Скорость"].value as? String)?.contains("0,5") == true)
                tap("Скорость")
                XCTAssertTrue((app.buttons["Скорость"].value as? String)?.contains("обычная") == true)
            }
            play()
            ready(app.buttons["answer.0"], "Answers after viewing")
            if step == 1 { capture("LGDailyChoice") }
            tap(step == 2 ? "Есть сомнения" : "answer.0")
            ready(app.buttons["practice.next"], "One way to continue")
            if step == 2 { capture("LGDailyDoubt") }
            tap("practice.next")
        }
        text("Пять жестов пройдены")
        text("Занятие прошло без сохранения.")
        XCTAssertFalse(app.descendants(matching: .any)["habit.receipt"].exists)
        capture("LGDailyFinish")
        tap("daily.finish")
        ready(app.buttons["daily.transient"], "No consent as a side effect")
        chooseTab("Награды")
        ready(app.buttons["rewards.memory"], "No rewards without saving")
        XCTAssertFalse(app.buttons["habit.open"].exists)
        tap("rewards.back")
        ready(app.buttons["maya.menu"], "Return to course")
    }

    func testMenuOpensLessonsAndReturnsToProfileProgress() {
        launch()
        tap("Профиль")
        tap("maya.profile")
        text("Прогресс практики")
        tap("maya.more")
        tap("maya.map")
        checkLabel("map.back", contains: "К прогрессу")
        tap("map.back")
        text("Прогресс практики")
        checkLabel("progress.back", contains: "К профилю")
        tap("progress.today")
        checkLabel("maya.return", contains: "К прогрессу")
        tap("maya.return")
        checkLabel("progress.back", contains: "К профилю")
        tap("progress.back")
        ready(app.buttons["maya.profile"], "Same presenting profile")
    }

    func testAccessibleLessonAndChoices() {
        launch(large: true)
        selectFirst()
        openMenu("maya.lesson")
        ready(app.buttons["practice.guided"], "The guided lesson reflows")
        capture("LGLessonLarge")
        tap("format.meaning")
        text("Значение жеста")
        assertFocusedPractice()
        XCTAssertFalse(app.buttons["answer.0"].exists)
        capture("LGBlindLarge")
        play()
        let option = ready(app.buttons["answer.0"], "Unlocked large answer")
        XCTAssertGreaterThanOrEqual(option.frame.height, 44)
        if !option.isHittable { app.swipeUp() }
        capture("LGChoiceLarge")
        option.tap()
        ready(app.buttons["practice.next"], "Large-text advance must stay in the page")
        capture("LGFeedbackLarge")
        tap("practice.close")
        tap("Прервать раунд")
        tap("practice.close")
        ready(button(prefix: "Старт"), "Preserve selected lesson")
    }

    func testOnboard() {
        launch()
        ready(app.buttons["maya.menu"].firstMatch, "Maya menu")
        capture("H02")
        tap("maya.menu")
        ready(app.buttons["maya.today"].firstMatch, "Practice today")
        XCTAssertFalse(app.buttons["maya.lesson"].exists)
        capture("H02Menu")
        tap("maya.today")
        text("Практика на сегодня")
        capture("H06")
        tap("maya.return")
        ready(app.buttons["maya.menu"], "Return from daily")
    }

    private func selectFirst() {
        ready(button(prefix: "Шаг 1, Теория,"), "First theory marker").tap()
        lessonAction("Старт")
    }

    private func openMenu(_ id: String) {
        tap("maya.menu")
        tap(id)
    }

    func testLessonAndReturn() {
        launch()
        selectFirst()
        capture("H03")
        tap("maya.menu")
        ready(app.buttons["maya.lesson"], "Contextual lesson")
        capture("H03Menu")
        tap("maya.lesson")
        ready(app.buttons["practice.guided"], "Guided practice")
        text("Знакомство")
        for kind in ["study", "notice", "contrast", "order", "meaning", "reverse",
                     "pairs", "description", "album", "recall", "produce", "check"] {
            XCTAssertTrue(app.buttons["format." + kind].exists, kind)
        }
        capture("H07")
        tap("practice.guided")
        text("Шаг 1 из 10")
        tap("practice.close")
        text("Прервать задание?")
        assertFocusedPractice()
        capture("H09")
        tap("Продолжить")
        text("Шаг 1 из 10")
        tap("practice.close")
        tap("Прервать раунд")
        ready(app.buttons["practice.guided"], "Preserve the lesson menu")
        tap("practice.close")
        ready(button(prefix: "Старт"), "Preserve the selected node")
        capture("H03Return")
    }

    func testTheoryCard() {
        launch()
        selectFirst()
        button(prefix: "Старт").tap()
        text("Жест 1 из 5")
        text("Привет!")
        let timer = app.staticTexts["Время занятия"].firstMatch
        func elapsed() -> Int {
            guard let value = timer.value as? String else { return -1 }
            let numbers = value.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            guard let first = numbers.first else { return -1 }
            if numbers.count == 2 { return first * 60 + numbers[1] }
            return value.contains("мин") ? first * 60 : first
        }
        let before = elapsed()
        XCTAssertGreaterThanOrEqual(before, 0)
        capture("H04")
        tap("maya.card")
        text("Карточки")
        capture("H04Practice")
        tap("practice.close")
        tap("Прервать раунд")
        ready(timer, "Timer after leaving the exercise")
        let after = elapsed()
        XCTAssertGreaterThanOrEqual(after, before)
        XCTAssertLessThanOrEqual(after - before, 4, "Time spent practicing must not count toward theory")
        text("Жест 1 из 5")
        text("Привет!")
        ready(app.buttons["maya.card"], "Return to original theory page")
        capture("H04Return")
        tap("Закрыть")
        ready(app.buttons["maya.menu"], "Roadmap after leaving theory")
    }

    func testProfileAndMistakes() {
        launch()
        openMenu("maya.mistakes")
        text("Работа над ошибками")
        capture("H06Mistakes")
        tap("mistake.back")
        tap("Профиль")
        let profile = ready(app.buttons["maya.profile"], "Profile entry")
        XCTAssertTrue(profile.label.contains("Память практики выключена"), profile.label)
        capture("H10")
        tap("maya.profile")
        text("Прогресс практики")
        capture("H10Progress")
        tap("Память практики")
        ready(app.buttons["memory.back"], "Practice settings")
        tap("memory.back")
        text("Прогресс практики")
        tap("progress.back")
        ready(app.buttons["maya.profile"], "Return to profile")
    }

    func testDictionary() {
        launch()
        let dictionary = app.tabBars.buttons["Словарь"].firstMatch
        if dictionary.exists {
            dictionary.tap()
        } else {
            tap("Профиль")
            ready(app.buttons.matching(NSPredicate(format: "label CONTAINS '50 жестов с Майей'")).firstMatch,
                  "Dictionary link").tap()
        }
        ready(app.buttons["Привет!"].firstMatch, "Open first sign").tap()
        ready(app.navigationBars["Привет!"], "Dictionary detail")
        tap("maya.card")
        text("Карточки")
        play()
        text("Привет")
        capture("H04Watched")
        tap("practice.repeat")
        text("Занятие завершено")
        tap("progress.return")
        ready(app.navigationBars["Привет!"], "Same dictionary entry")
        capture("H04DictionaryReturn")
    }

    private func play() {
        let player: XCUIElement = ready(app.buttons["Воспроизвести"].firstMatch, "Play a local example")
        XCTAssertTrue(player.wait(for: \.isEnabled, toEqual: true, timeout: 7))
        player.tap()
    }

    func testPairWithoutStorage() {
        launch()
        openMenu("maya.mistakes")
        tap("mistake.samples")
        tap("mistake.pair.2.1.2")
        XCTAssertFalse(app.buttons["mistake.try"].exists)
        tap("mistake.trouble")
        tap("mistake.retryVideo")
        play()
        capture("LGWatched")
        tap("mistake.other")
        XCTAssertFalse(app.buttons["mistake.try"].exists)
        play()
        ready(app.buttons["mistake.try"], "Compare both examples")
        capture("Pair")
        tap("mistake.try")
        for i in 0..<2 {
            text("mistake.locked")
            assertFocusedPractice()
            XCTAssertFalse(app.buttons["mistake.option.0"].exists)
            if i == 0 {
                tap("mistake.exit")
                tap("mistake.resume")
            }
            play()
            ready(app.buttons["mistake.option.1"], "Two alternatives")
            XCTAssertEqual(Set([app.buttons["mistake.option.0"].label, app.buttons["mistake.option.1"].label]),
                           Set(["Мать", "Отец"]))
            if i == 0 { capture("Choice") }
            tap(i == 0 ? "mistake.option.0" : "mistake.doubt")
            ready(app.buttons["mistake.return"], "Pair explanation")
            if i == 0 { tap("mistake.next") }
        }
        tap("mistake.compare")
        tap("mistake.exit")
        tap("mistake.back")
        tap("mistake.back")
        ready(app.buttons["maya.menu"], "Return to roadmap from sample")
    }

    func testBackgroundResetsUnfinishedWork() {
        launch()
        selectFirst()
        openMenu("maya.lesson")
        tap("format.meaning")
        text("Значение жеста")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 6) || app.state == .runningBackgroundSuspended)
        app.activate()
        ready(button(prefix: "Старт"), "Selection after backgrounding")
        XCTAssertFalse(app.buttons["practice.close"].exists)
        openMenu("maya.today")
        ready(app.buttons["daily.enable"], "No accidental opt-in")
        tap("maya.return")
    }

    func testCompactTextAndCancellation() {
        launch(large: true)
        tap("maya.menu")
        ready(app.buttons["maya.mistakes"], "Menu with large text")
        capture("H02Large")
        tap("maya.mistakes")
        text("Работа над ошибками")
        capture("H06ErrorsLarge")
        tap("mistake.back")
        openMenu("maya.today")
        text("Практика на сегодня")
        capture("H06Large")
        tap("maya.return")
        tap("Профиль")
        tap("maya.profile")
        text("Прогресс практики")
        capture("H10ProgressLarge")
        tap("progress.back")
        ready(app.buttons["maya.profile"], "Profile with large text")
    }

    private func checkLabel(_ id: String, contains text: String) {
        let element = ready(app.descendants(matching: .any)[id].firstMatch, id)
        XCTAssertTrue(element.label.contains(text), element.label)
    }

    private func toggleMemory() {
        let control = ready(app.switches["memory.enabled"].firstMatch, "Memory opt-in")
        control.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
    }

    func testPersonalExplanationAndScopedErasure() throws {
        launch()
        openMenu("maya.mistakes")
        // Only a new QA installation qualifies. Never erase an existing profile.
        XCTAssertTrue(app.buttons["mistake.memory"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["mistake.enable"].exists)
        XCTAssertFalse(app.buttons["mistake.settings"].exists)
        XCTAssertFalse(app.staticTexts["Память на паузе"].exists)
        tap("mistake.memory")
        toggleMemory()
        tap("mistake.open")
        ready(app.buttons["mistake.enable"], "Second, independent opt-in")
        capture("Consent")
        tap("mistake.enable")
        ready(app.buttons["mistake.settings"], "Empty error list")
        XCTAssertFalse(app.buttons["mistake.group.pairs"].exists)
        tap("mistake.back")
        tap("Профиль")
        tap("maya.profile")
        tap("progress.lesson.2")
        tap("progress.practice")
        tap("format.album")
        let family = ["Семья", "Мать", "Отец", "Ребёнок", "Друг"]
        var pair = ""
        for target in [2, 4, 0] {
            play()
            ready(app.buttons["answer.0"], "Answer after the movie finishes")
            let options = (0...3).map { app.buttons["answer.\($0)"].label }
            let index = try XCTUnwrap(options.firstIndex { $0 != family[target] })
            if target == 2 {
                let other = try XCTUnwrap(family.firstIndex(of: options[index]))
                pair = "mistake.pair.2.\(min(2, other)).\(max(2, other))"
            }
            tap("answer.\(index)")
            tap("practice.next")
        }
        tap("mistake.open")
        checkLabel("mistake.group.errors", contains: "3 жеста")
        XCTAssertFalse(app.buttons["mistake.check"].exists)
        capture("Mistakes")
        tap("mistake.group.pairs")
        ready(app.buttons[pair], "Actual confused pair")
        capture("PersonalPairs")
        let top = ready(app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "mistake.pair.2.")
        ).firstMatch, "First saved pair for this lesson")
        let members = top.identifier.split(separator: ".").suffix(2).compactMap { Int($0) }
        XCTAssertEqual(members.count, 2)
        XCTAssertTrue(members.allSatisfy { family.indices.contains($0) })
        let names = members.map { family[$0] }.joined(separator: " и ")
        app.terminate()
        launch()
        openMenu("maya.map")
        tap("map.lesson.2")
        checkLabel("map.compare", contains: "Из ваших ошибок")
        checkLabel("map.compare", contains: names)
        capture("MapSavedPair")
        tap("map.compare")
        ready(app.buttons["mistake.clip.1"], "The saved pair is actionable")
        tap("mistake.exit")
        ready(app.buttons["map.compare"], "Return to the original pair")
        tap("map.back")
        tap("map.back")
        openMenu("maya.mistakes")
        tap("mistake.group.errors")
        tap("mistake.sign.2.2")
        play()
        ready(app.buttons["mistake.compare"], "Personal explanation")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'В альбоме'")).firstMatch.exists)
        capture("PersonalReason")
        tap("mistake.compare")
        ready(app.buttons["mistake.clip.1"], "Review a real confused pair")
        tap("mistake.exit")
        tap("mistake.back")
        tap("mistake.settings")
        tap("mistake.erase")
        tap("Отмена")
        tap("mistake.erase")
        tap("Удалить")
        ready(app.buttons["mistake.enable"], "Only the error history was deleted")
        tap("mistake.back")
        tap("Профиль")
        checkLabel("maya.profile", contains: "3 из 50")
        capture("H10Enabled")
        tap("maya.profile")
        checkLabel("progress.coverage", contains: "3 из 50")
        tap("progress.map")
        tap("map.lesson.2")
        checkLabel("map.compare", contains: "Примеры урока")
        checkLabel("map.compare", contains: "Мать и Отец")
        tap("map.back")
        tap("map.back")
        tap("progress.back")
        tap("Обучение")
        openMenu("maya.today")
        tap("daily.settings")
        toggleMemory()
        tap("memory.back")
        tap("maya.return")
        tap("Профиль")
        checkLabel("maya.profile", contains: "на паузе")
        capture("H10Paused")
        tap("maya.profile")
        tap("progress.settings")
        tap("memory.erase")
        tap("Очистить")
        tap("memory.back")
        text("Память выключена")
        tap("progress.back")
        checkLabel("maya.profile", contains: "выключена")
    }

    func testLockedLessonHasNoContextualAction() {
        launch()
        ready(button(prefix: "Шаг 2, Теория,"), "Locked second step").tap()
        XCTAssertFalse(button(prefix: "Старт").exists)
        tap("maya.menu")
        ready(app.buttons["maya.today"], "Independent practice remains available")
        XCTAssertFalse(app.buttons["maya.lesson"].exists)
        capture("H03LockedMenu")
        tap("maya.today")
        tap("maya.return")
        XCTAssertFalse(button(prefix: "Старт").exists)
        ready(button(prefix: "Шаг 2, Теория,"), "Keep the locked course step")
    }

    func testAllExerciseEntrances() {
        launch()
        selectFirst()
        openMenu("maya.lesson")
        let destinations = [
            ("study", "Карточки"), ("notice", "Заметьте деталь"),
            ("contrast", "Найдите отличие"), ("order", "В фокусе"),
            ("meaning", "Значение жеста"), ("reverse", "Найдите жест"),
            ("pairs", "Соберите пары"), ("description", "Выберите описание"),
            ("album", "Альбом Майи"), ("recall", "Слово по памяти"),
            ("produce", "Попробуйте сами"), ("check", "Проверка")
        ]
        for (kind, title) in destinations {
            tap("format." + kind)
            ready(app.navigationBars[title].firstMatch, "Expected \(kind) to open \(title)")
            ready(app.buttons["practice.close"].firstMatch, "Task close")
            XCTAssertFalse(app.buttons["practice.guided"].exists)
            assertFocusedPractice()
            if ["meaning", "check", "album", "notice", "pairs"].contains(kind) {
                XCTAssertFalse(app.buttons["answer.0"].exists, kind)
            } else if kind == "description" {
                XCTAssertTrue(app.buttons["answer.0"].exists, "A text-only question has no movie gate")
            }
            capture("Format-" + kind)
            tap("practice.close")
            tap("Прервать раунд")
            ready(app.buttons["practice.guided"], "Back to the same lesson from \(kind)")
        }
        tap("practice.today")
        tap("daily.map")
        text("Карта уроков")
        tap("map.back")
        tap("maya.return")
        ready(button(prefix: "Старт"), "Back to the same selected step")
    }

    func testThreeNeutralAnswersRevealTheReviewBeforeRewards() {
        launch()
        openMenu("maya.today")
        ready(app.buttons["daily.enable"], "Use a fresh practice profile")
        tap("daily.settings")
        toggleMemory()
        tap("memory.back")
        tap("daily.map")
        tap("map.lesson.0")
        tap("map.practice")
        tap("format.check")
        for i in 1...3 {
            text("Шаг \(i) из 3")
            XCTAssertFalse(app.buttons["answer.0"].exists)
            play()
            tap("Есть сомнения")
            text("Ответ принят")
            XCTAssertFalse(app.descendants(matching: .any)["practice.checkResult"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["habit.receipt"].exists)
            if i == 1 { capture("LGNeutral") }
            tap(i == 3 ? "Перейти к разбору" : "Следующий жест")
        }
        checkLabel("practice.checkResult", contains: "Были сомнения · 3")
        let result = app.descendants(matching: .any)["practice.checkResult"].firstMatch
        let receipt = ready(app.descendants(matching: .any)["habit.receipt"].firstMatch, "Saved practice receipt")
        XCTAssertLessThan(result.frame.maxY, receipt.frame.minY)
        capture("LGCheckResult")
        tap("practice.close")
        tap("practice.close")
        tap("map.back")
        tap("map.back")
        tap("daily.settings")
        tap("memory.erase")
        tap("Очистить")
        tap("memory.back")
        tap("maya.return")
    }

    func testDailyFeaturesAndNoAwardForDiscard() {
        launch()
        openMenu("maya.today")
        ready(app.buttons["daily.enable"], "Only a fresh test profile qualifies")
        tap("daily.settings")
        toggleMemory()
        tap("memory.back")
        chooseTab("Награды")
        ready(app.buttons["habit.open"], "The rewards tab uses active practice memory")
        capture("LGRewardsEnabled")
        for id in ["shop", "quests", "season", "league", "habit"] {
            tap(id + ".open")
            ready(app.buttons[id + ".back"], id)
            capture("Hub-" + id)
            if id == "habit" {
                tap("xp.open")
                ready(app.buttons["habit.back"], "Weekly XP")
                capture("Hub-xp")
                tap("habit.back")
                tap("habit.awards")
                capture("Hub-awards")
                tap("habit.back")
            }
            if id == "quests" {
                tap("quests.lessons")
                checkLabel("map.back", contains: "К наградам")
                tap("map.back")
                ready(app.buttons["rewards.back"], "Keep the reward tab")
            } else if id == "league" {
                tap("league.today")
                checkLabel("maya.return", contains: "К наградам")
                tap("maya.return")
                XCTAssertTrue(ready(app.buttons["rewards.back"], "One return from Today").isHittable)
                XCTAssertTrue(app.buttons["maya.more"].isHittable)
                capture("LGRewardReturn")
            } else {
                tap(id + ".back")
            }
        }
        chooseTab("Сегодня")
        tap("daily.start")
        assertFocusedPractice()
        tap("practice.close")
        tap("Прервать раунд")
        tap("daily.progress")
        checkLabel("progress.coverage", contains: "0 из 50")
        tap("progress.calendar")
        ready(app.buttons["progress.back"], "Calendar")
        assertFocusedPractice()
        capture("Hub-calendar")
        tap("progress.back")
        tap("progress.back")
        tap("daily.settings")
        tap("memory.erase")
        tap("Очистить")
        tap("memory.back")
        tap("maya.return")
    }

    func testMapClosesWithPracticeInBackground() {
        launch()
        openMenu("maya.today")
        ready(app.buttons["daily.settings"], "Practice settings")
        let needsConsent = app.buttons["daily.enable"].exists
        tap("daily.map")
        tap("map.lesson.2")
        ready(app.buttons["map.card.1"], "Lesson cards")
        capture("MapBackground")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 6) || app.state == .runningBackgroundSuspended)
        app.activate()
        ready(app.buttons["maya.menu"], "Return to the roadmap without the practice sheet")
        XCTAssertFalse(app.navigationBars["Карта уроков"].exists)
        XCTAssertFalse(app.buttons["map.card.1"].exists)
        openMenu("maya.today")
        ready(app.buttons["daily.settings"], "Return to practice after backgrounding")
        XCTAssertEqual(app.buttons["daily.enable"].exists, needsConsent)
        tap("maya.return")
    }

    func testCorrectAlbumCountsInProfileWithoutRecallEvents() throws {
        launch()
        openMenu("maya.today")
        ready(app.buttons["daily.enable"], "Only a fresh test profile qualifies")
        tap("daily.settings")
        toggleMemory()
        tap("memory.back")
        tap("daily.progress")
        tap("progress.lesson.2")
        tap("progress.practice")
        tap("format.album")
        assertFocusedPractice()
        for target in ["Отец", "Друг", "Семья"] {
            play()
            ready(app.buttons["answer.0"], "Wait for the end of the movie")
            let index = try XCTUnwrap((0...3).first { app.buttons["answer.\($0)"].label == target })
            tap("answer.\(index)")
            text("Совпало")
            if target == "Отец" { capture("LGFeedback") }
            tap("practice.next")
        }
        text("Занятие добавлено в календарь")
        assertFocusedPractice()
        capture("CoverageReceipt")
        let xp = ready(app.descendants(matching: .any)["habit.delta"].firstMatch, "Earned XP for one round")
        let initial = xp.label
        tap("habit.breakdown")
        assertFocusedPractice()
        capture("LGRewardDetails")
        tap("habit.breakdown")
        XCTAssertEqual(xp.label, initial)
        app.terminate()
        launch()
        tap("Профиль")
        checkLabel("maya.profile", contains: "3 из 50")
        capture("Coverage")
        tap("maya.profile")
        checkLabel("progress.coverage", contains: "3 из 50")
        capture("CoverageDetails")
        XCTAssertEqual(app.buttons.matching(identifier: "progress.settings").count, 1)
        tap("progress.settings")
        checkLabel("memory.back", contains: "К прогрессу")
        capture("MemoryFromProfile")
        toggleMemory()
        tap("memory.back")
        text("Прогресс скрыт")
        XCTAssertFalse(app.descendants(matching: .any)["progress.coverage"].firstMatch.exists)
        tap("progress.settings")
        toggleMemory()
        tap("memory.back")
        checkLabel("progress.coverage", contains: "3 из 50")
        tap("progress.settings")
        tap("memory.erase")
        tap("Очистить")
        tap("memory.back")
        text("Память выключена")
        tap("progress.back")
        checkLabel("maya.profile", contains: "выключена")
    }
    #endif
}
#endif
