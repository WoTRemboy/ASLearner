import SwiftUI
import Testing
@testable import ASLearner

@MainActor
struct MayaHubPathTests {
    @Test func directEntriesCloseToTheirPresenters() {
        for tab in [MayaHubPath.Section.today, .mistakes, .progress, .rewards] {
            var stack = MayaHubPath(tab)
            #expect(stack.origin == nil)
            let handled = stack.back()
            #expect(!handled)
            #expect(stack.section == tab)
        }
    }

    @Test func openingMemoryFromErrorsAndReturningDoesNotCreateACycle() {
        var stack = MayaHubPath(.mistakes)
        stack.details.append(.memory)
        stack.select(.mistakes, shortcut: true)
        #expect(stack == MayaHubPath(.mistakes))
        let handled = stack.back()
        #expect(!handled)
    }

    @Test func openingSettingsFromAShortcutPreservesBothReturns() {
        var stack = MayaHubPath(.today)
        stack.select(.progress, shortcut: true)
        stack.details.append(.memory)
        let poppedMemory = stack.back()
        #expect(poppedMemory)
        #expect(stack.section == .progress)
        #expect(stack.origin == .today)
        let poppedProgress = stack.back()
        #expect(poppedProgress)
        #expect(stack == MayaHubPath(.today))
        let atRoot = stack.back()
        #expect(!atRoot)
    }

    @Test func manualTabChangesDropShortcutsAndRewardDestinations() {
        var stack = MayaHubPath(.today)
        stack.select(.mistakes, shortcut: true)
        stack.select(.rewards)
        #expect(stack.origin == nil)
        stack.details.append(.shop)
        stack.select(.today)
        #expect(stack == MayaHubPath(.today))
        let handled = stack.back()
        #expect(!handled)
    }

    @Test func selectingTheOriginUnwindsTheShortcut() {
        var stack = MayaHubPath(.progress)
        stack.details.append(.memory)
        stack.select(.mistakes, shortcut: true)
        #expect(stack.details.isEmpty)
        #expect(stack.origin == .progress)
        stack.select(.progress, shortcut: true)
        #expect(stack == MayaHubPath(.progress))
    }

    @Test func mapPreservesTheCallingControlAndClearsItOnTabChange() {
        for trigger in [MayaHubPath.MapTrigger.more, .row, .extra] {
            var hub = MayaHubPath(.today)
            hub.select(.progress, shortcut: true)
            hub.details.append(.memory)
            var restored = hub.returningFromMap(to: trigger)
            #expect(restored.details.isEmpty)
            #expect(restored.mapReturn == trigger)
            #expect(restored.section == .progress)
            #expect(restored.origin == .today)
            restored.select(.rewards)
            #expect(restored.mapReturn == nil)
            #expect(restored.origin == nil)
        }
    }

    @Test func longAndAccessibilityHeadingsMoveIntoThePage() {
        #expect(PracticeHeading.inContent("Проверка по памяти", .accessibility1))
        #expect(PracticeHeading.inContent("Не удалось сохранить занятие", .large))
        #expect(!PracticeHeading.inContent("Практика на сегодня", .large))
    }
}
