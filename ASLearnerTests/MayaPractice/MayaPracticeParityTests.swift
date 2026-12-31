import Testing
import CryptoKit
import Foundation
@testable import ASLearner

@MainActor
struct MayaPracticeParityTests {
    @Test func mediaAndPracticePermutations() async throws {
        let content = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        for (lesson, topic) in content.lessons.enumerated() {
            for sign in topic.signs.indices {
                _ = try await content.movie(lesson: lesson, sign: sign)
            }
        }
        let rows = content.rows.map { row in row.flatMap { [$0.answer] + $0.order } }
        #expect(rows.count == 1_920)
        let bytes = rows.sorted { $0.lexicographicallyPrecedes($1) }.flatMap { $0.map(UInt8.init) }
        let digest = SHA256.hash(data: Data(bytes)).map { String(format: "%02x", $0) }.joined()
        #expect(digest == "1446b244686ac90a967e13a3a0d730d5213980b26e8b7b86ddc89c666f0255d4")
    }

    @Test func practice() async throws {
        let draft = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        try PracticeCheck.run(draft)
    }

    @Test func mistake() async throws {
        let draft = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        try MistakeCheck.run(draft)
    }

    @Test func daily() async throws {
        let draft = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        try DailyCheck.run(draft)
    }

    @Test func progress() async throws {
        let draft = try await PracticeContent.load(pin: PracticeContentPin.catalogue)
        try ProgressCheck.run(draft)
    }

    @Test func calendar() throws { try CalendarCheck.run() }
    @Test func store() throws { try StoreCheck.run() }
    @Test func daybook() throws { try DaybookCheck.run() }
    @Test func streak() throws { try StreakCheck.run() }
    @Test func freeze() throws { try FreezeCheck.run() }
    @Test func shop() throws { try ShopCheck.run() }
    @Test func boostScore() throws { try BoostScoreCheck.run() }
    @Test func quest() throws { try QuestCheck.run() }
    @Test func season() throws { try SeasonCheck.run() }
    @Test func habit() throws { try HabitCheck.run() }
    @Test func week() throws { try WeekCheck.run() }
    @Test func experience() throws { try ExperienceCheck.run() }
    @Test func leagueTable() throws { try LeagueTableCheck.run() }
    @Test func league() throws { try LeagueCheck.run() }
}
