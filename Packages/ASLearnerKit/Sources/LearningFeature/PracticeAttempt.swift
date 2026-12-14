import Combine
import Foundation
import LearningDomain
import PracticeFeature

@MainActor
public protocol LessonRecognition: AnyObject {
    var practice: PracticeSession { get }
    var isPreparing: Bool { get }
    func setRecognitionPaused(_ paused: Bool)
}

@MainActor
public final class PracticeAttempt<Recognition: LessonRecognition>: ObservableObject {
    private struct Help {
        let id = UUID()
        var isPresented = true
    }

    public let id = UUID()
    public let recognition: Recognition
    @Published private var help: Help?

    public init(recognition: Recognition) {
        self.recognition = recognition
    }

    public var helpID: UUID? { help?.id }
    public var isPresentingHelp: Bool { help?.isPresented == true }

    public func accepts(_ result: PracticeResult, for step: StepID) -> Bool {
        help == nil && result.attempt.origin == .course(step) && recognition.practice.accepted == result
    }

    @discardableResult
    public func openHelp() -> UUID? {
        guard help == nil, !recognition.isPreparing else { return nil }
        recognition.setRecognitionPaused(true)
        help = Help()
        return helpID
    }

    @discardableResult
    public func requestHelpDismissal(id: UUID) -> Bool {
        guard helpID == id, isPresentingHelp else { return false }
        help?.isPresented = false
        return true
    }

    // Only the sheet's onDismiss commits a return. Keep the presentation ID
    // until then so a stale callback cannot resume a later presentation.
    @discardableResult
    public func completeHelpDismissal(id: UUID) -> Bool {
        guard helpID == id, !isPresentingHelp else { return false }
        help = nil
        recognition.setRecognitionPaused(false)
        return true
    }
}
