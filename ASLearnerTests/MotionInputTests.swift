import Foundation
import LearningDomain
import Testing
import Vision
@testable import ASLearner

struct MotionInputTests {
    @Test func sourceIdentityAndTakeAreBoundIndependentlyOfOrder() throws {
        let catalogue = GestureRepository.gestures
        #expect(catalogue.count == 50)
        let reversed = Array(catalogue.reversed())
        for sign in catalogue {
            #expect(MotionCatalogue.supports(sign, in: reversed))
            let raw = String(sign.id.dropFirst("slovo-".count))
            #expect(MotionCatalogue.evidence(for: raw) == .uncertain(candidate: sign.type))
        }
        let target = try #require(catalogue.first)
        let stale = GestureModel(id: target.id, type: target.type, englishName: target.englishName,
                                 russianName: target.russianName, executionDescription: target.executionDescription,
                                 difficulty: target.difficulty, category: target.category, symbolName: target.symbolName,
                                 clip: "476-obsolete")
        #expect(!MotionCatalogue.supports(stale, in: catalogue))
        var edited = catalogue
        edited[0] = stale
        #expect(!MotionCatalogue.supports(stale, in: edited))
        #expect(!MotionCatalogue.supports(catalogue[1], in: edited))
        #expect(!MotionCatalogue.supports(target, in: Array(catalogue.dropLast())))
        #expect(!MotionCatalogue.supports(GestureRepository.gesture(for: .yes), in: catalogue))
    }

    @Test func abstentionDoesNotSubstituteThePrompt() {
        #expect(MotionCatalogue.evidence(for: nil) == .uncertain(candidate: nil))
        for label in ["", "476-a", "slovo-476", "000", "yes", "unrecognized", "no_event", "476 "] {
            #expect(MotionCatalogue.evidence(for: label) == .unavailable)
        }
    }

    @Test func anatomicalOrderAndMissingLandmarksSurviveProjection() throws {
        let left = MotionPoint(x: 0, y: 0)
        let right = MotionPoint(x: 0.8, y: 0.4)
        let a = [MotionPoint?](repeating: left, count: 21)
        let b = [MotionPoint?](repeating: right, count: 21)
        let signals = MotionSignals(hands: [(.right, b), (.left, a)], body: [], face: [])
        #expect(signals.points.count == 59)
        #expect(Array(signals.points[0..<21]) == a)
        #expect(Array(signals.points[21..<42]) == b)
        #expect(signals.points[42...].allSatisfy { $0 == nil })
        let ambiguous = MotionSignals(hands: [(.left, a), (.left, a), (.unknown, b)], body: [], face: [])
        #expect(ambiguous.points.allSatisfy { $0 == nil })
        #expect(MotionPoint(CGPoint(x: 0, y: 1), confidence: 0.2) == left)
        #expect(MotionPoint(CGPoint(x: 0, y: 1), confidence: 0.19) == nil)
        #expect(MotionPoint(CGPoint(x: CGFloat.infinity, y: 0)) == nil)
        #expect(MotionVision.orientation(mirrored: true) == .upMirrored)
        #expect(MotionVision.orientation(mirrored: false) == .up)
    }

    @Test @MainActor func normalInstallationDoesNotRequirePrivateResources() {
        #expect(!ProcessInfo.processInfo.arguments.contains("-KAN104MotionStudy"))
        #expect(LocalMotionProcessor.researchFactory == nil)
        #expect(Bundle.main.url(forResource: "Scores", withExtension: "mlmodelc") == nil)
        #expect(Bundle.main.url(forResource: "Ending", withExtension: "mlmodelc") == nil)
    }
}
