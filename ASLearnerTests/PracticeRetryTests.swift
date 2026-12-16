import Foundation
import LearningProgress
import LearningDomain
import LearningFeature
import PracticeFeature
import SwiftUI
import Testing
import XCTest
@testable import ASLearner

/// These attempts use the retired 25 XP fixture. No camera or RSL recognizer runs.
@MainActor
struct PracticeRetryTests {
    @Test("P1, P2, P4 · Only the first decision for a capture survives relaunch", arguments: [true, false])
    func decisionOrder(skipFirst: Bool) async throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        app.applyLearningNodeAward(app.learningFlow.nodes[0])
        let node = app.learningFlow.nodes[1]
        let before = app.progress
        let recognition = app.container.makeRecognition(.yes, origin: .course(StepID(rawValue: node.id)))
        let capture = recognition.practice.begin()
        recognition.practice.cameraReady(for: capture)
        let accepted = try fixture.accepted(node, id: capture.id)
        var confirmation = PracticeSkipConfirmation()

        if !skipFirst {
            let reward = try #require(app.finishPractice(node, outcome: accepted))
            #expect(reward.gainedXP == 25)
            #expect(app.progress.unlockedAchievementIDs.contains("first-recognition"))
        }
        confirmation.open(recognition, fallbackID: UUID())
        let pending = confirmation.confirm()
        let skip = try #require(pending)
        #expect(skip.id == capture.id)
        #expect(skip.skipped)
        let duplicate = confirmation.confirm()
        #expect(duplicate == nil)
        app.finishPractice(node, outcome: skip)
        let saved = app.snapshot
        await withCheckedContinuation { stopped in
            recognition.stopBeforeTransition { stopped.resume() }
        }
        #expect(recognition.practice.activeAttempt == nil)
        let late = CameraObservation(attemptID: capture.id, evidence: .detected(.yes, method: .pose, confidence: 1))
        recognition.practice.receive(late) { _ in Issue.record("Late frame after stop") }
        #expect(app.finishPractice(node, outcome: accepted) == nil)
        #expect(app.snapshot == saved)
        let restored = fixture.launch()
        #expect(restored.snapshot == saved)
        #expect(restored.snapshot.attempts[capture.id] == (skipFirst ? .skipped : .accepted))
        #expect(restored.learningFlow.nodes[1].status == (skipFirst ? .skipped : .completed))
        #expect(restored.learningFlow.currentAvailableNodeID == restored.learningFlow.nodes[2].id)
        #expect(restored.completedLearningStepCount == (skipFirst ? 1 : 2))
        if skipFirst {
            #expect(restored.progress == before)
        } else {
            #expect(restored.progress.xp == before.xp + 25)
            #expect(restored.progress.recognizedGestures == [.yes])
        }
    }

    @Test("P3, P5 · A retry pays 0, 25, 0 across launches and a later skip preserves success")
    func retryReplayAndLaterSkip() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        app.applyLearningNodeAward(app.learningFlow.nodes[0])
        let start = app.progress.xp
        let node = app.learningFlow.nodes[1]
        var confirmation = PracticeSkipConfirmation()
        let id = UUID()
        let idle = app.container.makeRecognition(.yes, origin: .course(StepID(rawValue: node.id)))
        confirmation.open(idle, fallbackID: id)
        let pending = confirmation.confirm()
        let skip = try #require(pending)
        #expect(skip.id == id)
        app.finishPractice(node, outcome: skip)

        let retry = fixture.launch()
        #expect(retry.snapshot.pendingSkips.contains(node.id))
        #expect(retry.learningFlow.startNode(id: node.id))
        let success = try fixture.accepted(node, id: UUID())
        let reward = try #require(retry.finishPractice(node, outcome: success))
        #expect(reward.gainedXP == 25)
        #expect(retry.finishPractice(node, outcome: success) == nil)
        let replay = fixture.launch()
        #expect(replay.snapshot.pendingSkips.isEmpty)
        #expect(replay.learningFlow.nodes[1].status == .completed)
        let repeatSuccess = try fixture.accepted(node, id: UUID())
        let noReward = try #require(replay.finishPractice(node, outcome: repeatSuccess))
        #expect(noReward.gainedXP == 0)
        let deltas = [app.progress.xp - start, retry.progress.xp - app.progress.xp, replay.progress.xp - retry.progress.xp]
        #expect(deltas == [0, 25, 0])

        let earned = replay.progress
        let laterID = UUID()
        replay.finishPractice(node, outcome: .skipped(laterID))
        let final = fixture.launch()
        #expect(final.snapshot.attempts[laterID] == .skipped)
        #expect(final.snapshot.pendingSkips.isEmpty)
        #expect(final.progress == earned)
        #expect(final.progress.recognizedGestures == [.yes])
        #expect(final.learningFlow.nodes[1].status == .completed)
    }

    @Test("P6 · Cancelling resumes the very same capture with unchanged progress")
    func cancelConfirmation() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        app.applyLearningNodeAward(app.learningFlow.nodes[0])
        let node = app.learningFlow.nodes[1]
        let before = app.snapshot
        let recognition = app.container.makeRecognition(.yes, origin: .course(StepID(rawValue: node.id)))
        let capture = recognition.practice.begin()
        recognition.practice.cameraReady(for: capture)
        defer { recognition.stop() }
        var confirmation = PracticeSkipConfirmation()
        confirmation.open(recognition, fallbackID: UUID())
        #expect(confirmation.isPresented)
        #expect(recognition.isRecognitionPaused)
        confirmation.cancel(recognition)
        #expect(!confirmation.isPresented)
        #expect(!recognition.isRecognitionPaused)
        #expect(recognition.practice.phase == .scanning(capture))
        let stale = confirmation.confirm()
        #expect(stale == nil)
        let restored = fixture.launch()
        #expect(restored.snapshot == before)
        #expect(restored.learningFlow.currentAvailableNodeID == node.id)
        let frame = CameraObservation(attemptID: capture.id, evidence: .detected(.yes, method: .pose, confidence: 1))
        recognition.practice.receive(frame) { result in
            app.finishPractice(node, outcome: .accepted(result))
        }
        #expect(app.progress.xp == before.progress.xp + 25)
        confirmation.open(recognition, fallbackID: UUID())
        #expect(!confirmation.isPresented)
    }

    @Test("D6 · A quiz camera skip keeps the real score once and pays zero")
    func quizCaptureAndSubmissionAreDistinct() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        app.applyLearningNodeAward(app.learningFlow.nodes[0])
        app.finishPractice(app.learningFlow.nodes[1], outcome: .skipped(UUID()))
        let quiz = app.learningFlow.nodes[2]
        let before = app.progress
        let submission = UUID()
        let origin = QuizSubmissionID(step: StepID(rawValue: quiz.id), id: submission)
        let recognition = app.container.makeRecognition(quiz.gestureId ?? .hello, origin: .quiz(origin))
        let capture = recognition.practice.begin()
        defer { recognition.stop() }
        var confirmation = PracticeSkipConfirmation()
        confirmation.open(recognition, fallbackID: submission)
        let pending = confirmation.confirm()
        let skip = try #require(pending)
        #expect(skip.id == capture.id)
        let questions = (1...3).map { index in
            QuizQuestion(type: .chooseGesture, prompt: "Q\(index)", gesture: .yes, answers: [
                QuizAnswer(title: "Yes", isCorrect: true), QuizAnswer(title: "No", isCorrect: false)
            ], hint: "Fixture")
        }
        let selections = Dictionary(uniqueKeysWithValues: questions.enumerated().map { index, question in
            (question.id, question.answers[index == 2 ? 1 : 0])
        })
        app.finishQuiz(quiz, submissionID: submission, questions: questions, selectedAnswers: selections, outcome: skip)
        let late = try fixture.accepted(quiz, id: UUID(), submission: submission)
        app.finishQuiz(quiz, submissionID: submission, questions: questions, selectedAnswers: selections, outcome: late)
        let restored = fixture.launch()
        #expect(restored.progress.quizScores.map(\.id) == [submission])
        #expect(restored.progress.quizScores.first?.correctAnswers == 2)
        #expect(restored.progress.quizScores.first?.totalQuestions == 3)
        #expect(restored.progress.xp == before.xp)
        #expect(restored.snapshot.pendingSkips.contains(quiz.id))
        #expect(restored.snapshot.attempts[capture.id] == .skipped)
    }
}

final class PracticeRetryScreenTests: XCTestCase {
    @MainActor
    func testSkippedStateAtPhoneWidth() throws {
        for size in [DynamicTypeSize.large, .accessibility5] {
            let renderer = ImageRenderer(content: SkippedPracticeResult(saved: true)
                .environment(\.dynamicTypeSize, size)
                .padding(20).frame(width: 375).background(.white).preferredColorScheme(.light))
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertEqual(image.size.width, 375)
            let attachment = XCTAttachment(image: image)
            attachment.name = size.isAccessibilitySize ? "09.02-Skipped-Large" : "09.02-Skipped"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
