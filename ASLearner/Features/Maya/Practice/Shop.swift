import Foundation

nonisolated enum RewardTheme: String, CaseIterable, Codable { case classic, aurora, sunset, night }
nonisolated enum RewardAvatarStyle: String, CaseIterable, Codable { case standard, whale, owlSky }

/// Prices are part of the v6 file format. A price change requires a migration.
nonisolated enum ShopItem: String, CaseIterable, Codable, Identifiable {
    case freeze, classic, aurora, sunset, night, standard, whale, owlSky
    var id: String { rawValue }

    var price: Int {
        switch self {
        case .classic, .standard: 0
        case .freeze, .aurora, .whale: 10
        case .sunset, .owlSky: 20
        case .night: 30
        }
    }

    var theme: RewardTheme? { RewardTheme(rawValue: rawValue) }
    var avatar: RewardAvatarStyle? { RewardAvatarStyle(rawValue: rawValue) }
}

nonisolated enum ShopAction: Equatable {
    case buy(ShopItem)
    case apply(ShopItem)
}

nonisolated struct ShopReceipt {
    let first: Bool
    let goal: Bool
    let balance: Int
    let protected: [Int]
    let stock: Int
    var earned: Int { (first ? ShopState.bonus : 0) + (goal ? ShopState.bonus : 0) }
}

nonisolated struct ShopState: Codable, Equatable {
    static let bonus = 5
    static let capacity = 2

    private var firsts = 0
    private var goals = 0
    private var chestCredits: Int?
    private var purchases = 0
    private var acquired: [Int] = []
    private var owned: [ShopItem] = []
    private var lastAction: Int?
    private(set) var armed = true
    private(set) var theme = RewardTheme.classic
    private(set) var avatar = RewardAvatarStyle.standard
    init() {}

    var stock: Int { acquired.count }
    var chestBonus: Int { chestCredits ?? 0 }
    var earned: Int { (firsts + goals) * Self.bonus + chestBonus }
    var spent: Int { purchases * ShopItem.freeze.price + owned.reduce(0) { $0 + $1.price } }
    var balance: Int { earned - spent }

    func owns(_ item: ShopItem) -> Bool { item.price == 0 || owned.contains(item) }
    func selected(_ item: ShopItem) -> Bool { item.theme == theme || item.avatar == avatar }

    func valid(book: Daybook, habits: HabitState, xp: ExperienceState) -> Bool {
        let bound = book.isFull ? 3_652_059 : book.days.count
        guard (0...bound).contains(firsts), (0...min(bound, habits.goalsReached)).contains(goals),
              (0...(bound * 5)).contains(chestBonus), (0...(bound + bound / 2)).contains(purchases),
              stock <= Self.capacity, stock <= purchases,
              acquired == acquired.sorted(), acquired.allSatisfy({ Daybook.date($0) != nil }),
              owned.count <= ShopItem.allCases.count, Set(owned).count == owned.count,
              owned.allSatisfy({ $0 != .freeze && $0.price > 0 }),
              theme == .classic || owned.contains(where: { $0.theme == theme }),
              avatar == .standard || owned.contains(where: { $0.avatar == avatar }),
              firsts * XPRules.round + goals * XPRules.goal <= xp.total, balance >= 0,
              habits.streak.coveredDays(in: book).count <= purchases - stock else { return false }
        // Late practice may replace a snowflake, but never the two real endpoints.
        // Before eviction, every used unit has to fit between those endpoints.
        let used = purchases - stock
        if used > 0 && !book.isFull {
            guard let first = book.days.first.flatMap({ Daybook.date($0.id) }),
                  let last = book.days.last.flatMap({ Daybook.date($0.id) }),
                  last.timeIntervalSince(first) >= Double(used + 1) * 86_400 else { return false }
        }
        if let lastAction {
            guard spent > 0, Daybook.date(lastAction) != nil, let first = book.days.first?.id,
                  book.isFull || (lastAction >= first && acquired.allSatisfy({ $0 >= first })),
                  acquired.allSatisfy({ $0 <= lastAction }) else { return false }
        } else if spent != 0 { return false }
        return true
    }

    func canAct(on day: Int, book: Daybook) -> Bool {
        Daybook.date(day) != nil && day >= (book.days.last?.id ?? day) && day >= (lastAction ?? day)
    }

    mutating func perform(_ action: ShopAction, day: Int, book: Daybook) throws {
        let bad = PracticeContent.Invalid.content
        guard canAct(on: day, book: book) else { throw bad }
        let item: ShopItem
        switch action {
        case .buy(let choice):
            guard !owns(choice), balance >= choice.price else { throw bad }
            item = choice
            if choice == .freeze {
                guard stock < Self.capacity else { throw bad }
                acquired.append(day)
                purchases += 1
            } else {
                owned.append(choice)
            }
        case .apply(let choice):
            guard owns(choice), !selected(choice) else { throw bad }
            item = choice
        }
        if let style = item.theme { theme = style }
        if let style = item.avatar { avatar = style }
        lastAction = day
    }

    // No calendar row or stock mutation until a real return is saved. Consume oldest
    // first, only when the entire gap is covered and each unit existed on its day.
    func pending(book: Daybook, day: Int) -> [Int] {
        guard armed, stock > 0, canAct(on: day, book: book), let last = book.days.last?.id,
              let gap = PracticeStreak.gap(last, day), !gap.isEmpty, gap.count <= stock,
              zip(acquired, gap).allSatisfy({ $0 <= $1 }) else { return [] }
        return gap
    }

    mutating func collect(_ chest: QuestChest) {
        if chest.coins > 0 { chestCredits = chestBonus + chest.coins }
    }

    mutating func pause() { armed = false }

    mutating func record(_ receipt: HabitReceipt, covered: [Int]) throws -> ShopReceipt {
        guard covered.count <= stock, covered.isEmpty || receipt.firstToday else { throw PracticeContent.Invalid.content }
        if receipt.firstToday { firsts += 1 }
        if receipt.reached { goals += 1 }
        acquired.removeFirst(covered.count)
        armed = true
        return ShopReceipt(first: receipt.firstToday, goal: receipt.reached, balance: balance,
                           protected: covered, stock: stock)
    }
}
