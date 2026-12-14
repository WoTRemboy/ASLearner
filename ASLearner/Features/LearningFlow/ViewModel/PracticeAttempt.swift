import Combine
import Foundation

@MainActor
final class PracticeAttempt: ObservableObject {
    private struct Help {
        let id = UUID()
        var isPresented = true
    }

    let id = UUID()
    let recognition: LiveGestureRecognitionViewModel
    @Published private var help: Help?

    init(recognition: LiveGestureRecognitionViewModel) {
        self.recognition = recognition
    }

    var helpID: UUID? { help?.id }
    var isPresentingHelp: Bool { help?.isPresented == true }

    @discardableResult
    func openHelp() -> UUID? {
        guard help == nil, !recognition.isPreparing else { return nil }
        recognition.setRecognitionPaused(true)
        help = Help()
        return helpID
    }

    @discardableResult
    func requestHelpDismissal(id: UUID) -> Bool {
        guard helpID == id, isPresentingHelp else { return false }
        help?.isPresented = false
        return true
    }

    // Only the sheet's onDismiss commits a return. Keep the presentation ID
    // until then so a stale callback cannot resume a later presentation.
    @discardableResult
    func completeHelpDismissal(id: UUID) -> Bool {
        guard helpID == id, !isPresentingHelp else { return false }
        help = nil
        recognition.setRecognitionPaused(false)
        return true
    }
}
