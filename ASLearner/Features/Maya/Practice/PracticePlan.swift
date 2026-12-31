nonisolated enum PracticeKind: String, CaseIterable {
    case study, notice, contrast, order, meaning, reverse, pairs, description, album, recall, produce, check

    fileprivate var returnKind: Self {
        switch self {
        case .notice, .order, .reverse, .produce: self
        default: .recall
        }
    }
}

nonisolated struct PracticeStep {
    let kind: PracticeKind
    let target: Int
    let clips: [Int]
    let options: [Int]
    let prompt: String
    let contrast: Int?
}

/// One in-memory entry per sign, with reasons and comparisons scoped to each return activity.
nonisolated struct PracticeQueue {
    enum Reason: Hashable { case mismatch, doubt, requested }

    private struct Activity {
        let kind: PracticeKind
        var count = 0
        var reasons: Set<Reason> = []
        var others: Set<Int> = []
    }

    private struct Entry {
        let target: Int
        var activities: [Activity] = []
        var frequency: Int { activities.reduce(0) { $0 + $1.count } }

        mutating func add(_ kind: PracticeKind, reason: Reason, other: Int?) {
            let index = activities.firstIndex { $0.kind == kind } ?? activities.endIndex
            if index == activities.endIndex { activities.append(Activity(kind: kind)) }
            activities[index].count += 1
            activities[index].reasons.insert(reason)
            if let other, other != target { activities[index].others.insert(other) }
        }
    }

    private var entries: [Entry] = []

    var targets: [Int] {
        // Stable sort preserves the first request order on ties.
        entries.sorted { $0.frequency > $1.frequency }.map(\.target)
    }

    private func activities(_ target: Int) -> [Activity] {
        entries.first { $0.target == target }?.activities ?? []
    }

    func reasons(_ target: Int) -> Set<Reason> {
        Set(activities(target).flatMap(\.reasons))
    }

    fileprivate func kinds(_ target: Int) -> [PracticeKind] {
        activities(target).map(\.kind)
    }

    fileprivate func compares(_ target: Int, with other: Int) -> Bool {
        activities(target).contains { $0.others.contains(other) }
    }

    mutating func request(_ target: Int, kind: PracticeKind, reason: Reason, other: Int? = nil) {
        guard (0..<5).contains(target), kind != .order || target == 0 else { return }
        let index = entries.firstIndex { $0.target == target } ?? entries.endIndex
        if index == entries.endIndex { entries.append(Entry(target: target)) }
        entries[index].add(kind.returnKind, reason: reason, other: other)
    }

    mutating func resolve(_ target: Int, kind: PracticeKind) {
        guard let index = entries.firstIndex(where: { $0.target == target }) else { return }
        entries[index].activities.removeAll { $0.kind == kind.returnKind }
        if entries[index].activities.isEmpty { entries.remove(at: index) }
    }
}

nonisolated struct PracticePlan {
    let content: PracticeContent
    let lesson: Int

    private var practice: PracticeContent.Practice { content.lessons[lesson].practice }
    private var signs: Range<Int> { content.lessons[lesson].signs.indices }

    func steps(_ kind: PracticeKind, review: MissedSign? = nil) -> [PracticeStep] {
        guard content.lessons.indices.contains(lesson) else { return [] }
        switch kind {
        case .study:
            return signs.map { step(kind, $0) }
        case .contrast:
            return practice.contrasts.indices.map(comparison)
        case .order:
            return [step(kind, 0)]
        case .album:
            return practice.album.map { step(kind, $0.target, prompt: $0.line) }
        case .check:
            // A validated joint row fixes all three targets, positions and option orders.
            let selected: [[PracticeContent.Slot]]
            if let review, review.key.lesson == lesson, review.pair.valid {
                selected = content.rows.filter { row in
                    row.contains { $0.answer == review.key.sign && $0.order.contains(review.other) }
                        && !row.contains { $0.answer == review.other }
                }
            } else {
                selected = content.rows
            }
            guard let row = selected.randomElement() ?? content.rows.randomElement() else { return [] }
            return row.enumerated().map { position, slot in
                PracticeStep(kind: kind, target: slot.answer, clips: [slot.answer], options: slot.order,
                             prompt: content.prompt(lesson: lesson, position: position), contrast: nil)
            }
        case .pairs:
            guard let target = signs.randomElement() else { return [] }
            return [step(kind, target)]
        default:
            return signs.shuffled().prefix(3).enumerated().map { position, target in
                step(kind, target, position: position)
            }
        }
    }

    func dailyStep(target: Int, isNew: Bool, position: Int) -> PracticeStep {
        step(isNew ? .notice : .meaning, target, position: position % 3)
    }

    func guided() -> [PracticeStep] {
        guard content.lessons.indices.contains(lesson),
              let bc = practice.contrasts.firstIndex(where: { $0.members == [1, 2] }) else { return [] }
        return [
            step(.study, 1), step(.notice, 2), comparison(bc),
            step(.study, 4), step(.meaning, 1), step(.order, 0),
            step(.study, 3), step(.reverse, 4), step(.pairs, 3, group: [0, 3, 4]),
            step(.produce, 2)
        ]
    }

    func repeatSteps(_ queue: PracticeQueue) -> [PracticeStep] {
        let targets = queue.targets
        guard !targets.isEmpty, content.lessons.indices.contains(lesson) else { return [] }
        var result = targets.map { step(.study, $0) }
        var used = Set<Int>()
        var rounds: [[PracticeStep]] = []
        for target in targets {
            for (index, pair) in practice.contrasts.enumerated() where pair.members.contains(target) {
                if let other = pair.members.first(where: { $0 != target }),
                   queue.compares(target, with: other), used.insert(index).inserted {
                    result.append(comparison(index))
                }
            }
            for (round, kind) in queue.kinds(target).enumerated() {
                if round == rounds.count { rounds.append([]) }
                rounds[round].append(step(kind, target))
            }
        }
        if used.isEmpty, let other = signs.filter({ !targets.contains($0) }).randomElement() {
            result.append(step(.notice, other))
        }
        return result + rounds.flatMap { $0 }
    }

    private func comparison(_ index: Int) -> PracticeStep {
        let clips = practice.contrasts[index].members
        return PracticeStep(kind: .contrast, target: clips[0], clips: clips,
                            options: [], prompt: "", contrast: index)
    }

    private func step(_ kind: PracticeKind, _ target: Int, position: Int = 0,
                      prompt: String = "", group: [Int]? = nil) -> PracticeStep {
        func draw(_ count: Int) -> [Int] {
            let others = signs.filter { $0 != target }.shuffled().prefix(count - 1)
            return ([target] + others).shuffled()
        }
        var clips = [target]
        var options: [Int] = []
        switch kind {
        case .notice:
            options = [1, 2, 3].shuffled()
        case .order:
            options = [0, 1, 2].shuffled()
            if options == [0, 1, 2] { options.reverse() }
        case .meaning, .album:
            options = draw(4)
        case .reverse:
            clips = draw(4)
        case .pairs:
            clips = group?.shuffled() ?? draw(3)
            options = clips.shuffled()
        case .description:
            options = draw(3)
        case .study, .recall, .produce:
            break
        case .contrast, .check:
            preconditionFailure("These steps require an authored pair or joint row")
        }
        let line = kind == .meaning ? content.prompt(lesson: lesson, position: position) : prompt
        return PracticeStep(kind: kind, target: target, clips: clips,
                            options: options, prompt: line, contrast: nil)
    }
}
