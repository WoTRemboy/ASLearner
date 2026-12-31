import Foundation

/// A delayed check uses a real four-choice position from the pinned lesson. It
/// includes the previous comparison partner without revealing which one it is.
nonisolated struct MemoryQuestion {
    let generation: UUID
    let key: CardKey
    let started: Date
    let prompt: String
    let options: [Int]

    init?(content: PracticeContent, generation: UUID, key: CardKey, partner: Int, at time: Date) {
        guard SignPair(key, partner).valid,
              let row = content.rows.filter({ row in
                  row.contains { $0.answer == key.sign && $0.order.contains(partner) }
              }).randomElement(), let i = row.firstIndex(where: { $0.answer == key.sign }) else { return nil }
        self.generation = generation
        self.key = key
        self.started = time
        prompt = content.prompt(lesson: key.lesson, position: i)
        options = row[i].order
    }

    func valid(for partner: Int) -> Bool {
        SignPair(key, partner).valid && options.count == 4 && Set(options).count == 4
            && options.allSatisfy { (0..<5).contains($0) } && options.contains(key.sign) && options.contains(partner)
    }
}

nonisolated struct MemoryAttempt {
    let question: MemoryQuestion
    let choice: Int?
    let ended: Date

    fileprivate init(_ question: MemoryQuestion, choice: Int?, at time: Date) {
        self.question = question
        self.choice = choice
        ended = time
    }
}

/// Only a blind question can emit a write. All other steps are assisted practice.
/// A new token revokes the previous tab, player, answer buttons and retry action.
nonisolated struct MistakeDrill {
    enum Mode { case study(CardKey), compare(SignPair), delayed(MemoryQuestion) }
    enum Phase { case examples, question, saving, feedback }
    enum Action {
        case select(Int), watched, failed, retry, start, answer(Int?), saved, next
        case close, resume
    }

    let mode: Mode
    let lesson: Int
    let examples: [Int]
    private(set) var phase: Phase
    private(set) var token = UUID()
    private(set) var tab = 0
    private(set) var watched = Set<Int>()
    private(set) var failed = false
    private(set) var confirming = false
    // A pending answer may only be retried or explicitly abandoned.
    var allowsBack: Bool { phase != .saving }
    private(set) var attempt: MemoryAttempt?
    private(set) var choice: Int?
    private(set) var position = 0
    private(set) var options = [Int]()
    private var questions: [Int]

    init(_ mode: Mode) {
        self.mode = mode
        switch mode {
        case .study(let key):
            lesson = key.lesson
            examples = [key.sign]
            questions = examples
            phase = .examples
        case .compare(let pair):
            lesson = pair.lesson
            examples = pair.members
            questions = examples.shuffled()
            phase = .examples
        case .delayed(let question):
            lesson = question.key.lesson
            examples = []
            questions = [question.key.sign]
            phase = .question
            options = question.options
        }
    }

    var delayed: Bool { if case .delayed = mode { true } else { false } }
    var isLast: Bool { position + 1 == questions.count }
    var canContinue: Bool {
        !failed && !confirming && (phase == .examples ? watched.count == examples.count :
                                   phase == .question && watched.contains(0))
    }
    var target: Int { questions[position] }
    var movie: Int { phase == .examples ? examples[tab] : target }
    var key: CardKey { CardKey(lesson: lesson, sign: target) }
    var pair: SignPair? { if case let .compare(pair) = mode { pair } else { nil } }

    private mutating func ask() {
        tab = 0
        watched.removeAll()
        choice = nil
        phase = .question
        if examples.count == 2 {
            options = examples.shuffled()
        } else {
            let others = (0..<5).filter { $0 != target }.shuffled().prefix(3)
            options = ([target] + others).shuffled()
        }
        token = UUID()
    }

    mutating func send(_ action: Action, from source: UUID, at time: Date = .now) {
        guard token == source else { return }
        if confirming {
            if case .resume = action { confirming = false; token = UUID() }
            return
        }
        if case .saved = action, phase == .saving {
            attempt = nil
            phase = .feedback
            token = UUID()
            return
        }
        if case .next = action, phase == .feedback, !isLast {
            position += 1
            ask()
            return
        }
        guard phase == .examples || phase == .question else { return }
        switch action {
        case .close:
            confirming = true
            token = UUID()
        case .retry where failed:
            failed = false
            token = UUID()
        case .failed where !failed:
            watched.remove(tab)
            failed = true
            token = UUID()
        case .watched where !failed:
            watched.insert(tab)
        case .select(let id) where !failed && phase == .examples && examples.indices.contains(id) && id != tab:
            tab = id
            token = UUID()
        case .start where phase == .examples && canContinue:
            ask()
        case .answer(let value) where phase == .question && canContinue:
            guard value.map(options.contains) ?? true else { return }
            choice = value
            if case let .delayed(question) = mode {
                attempt = MemoryAttempt(question, choice: value, at: time)
                phase = .saving
            } else {
                phase = .feedback
            }
            token = UUID()
        default: break
        }
    }
}
