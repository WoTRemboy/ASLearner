import InformationScreens
import SwiftUI

@MainActor
public final class LearningReferenceActions {
    public init() {}

    public enum Action {
        case close
        case forward
    }

    private let actions = InformationScreenActions<Action>()

    public func send(_ action: Action, canMoveForward: Bool, close: () -> Void, moveForward: () -> Void) {
        guard action != .forward || canMoveForward else { return }
        actions.send(action) { choice in
            switch choice {
            case .close: close()
            case .forward: moveForward()
            }
        }
    }
}

public struct LessonReference<Illustration: View>: View {
    private let screen: InformationScreen<Illustration>

    public init(
        title: String, text: String, notes: [String], foreground: Color,
        mutedForeground: Color, noteTint: Color, @ViewBuilder illustration: () -> Illustration
    ) {
        screen = InformationScreen(
            title: title, text: text, notes: notes, foreground: foreground,
            mutedForeground: mutedForeground, noteTint: noteTint, illustration: illustration
        )
    }

    public var body: some View { screen }
}
