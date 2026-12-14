/// Deliver one choice per presentation. Keep this instance alive across view updates.
@MainActor
public final class InformationScreenActions<ActionID> {
    private var didSend = false

    public init() {}

    public func send(_ action: ActionID, perform: (ActionID) -> Void) {
        guard !didSend else { return }
        didSend = true
        perform(action)
    }
}
