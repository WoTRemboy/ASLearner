import Foundation

/// All recommendations refer to the same eligibility rules as the practice room.
struct ProgressModel {
    enum Action: Equatable { case daily, extra, lesson(Int), card(CardKey) }
    struct Suggestion {
        let title: String
        let reason: String
        let action: Action
    }

    let schedule: ReviewSchedule
    let history: PracticeHistory?
    let now: Date
    var zone: TimeZone = .current

    func included(_ key: CardKey) -> Bool {
        schedule.records[key] != nil || (history?.rounds(key) ?? 0) > 0
    }

    func coverage(_ lesson: Int) -> Int {
        (0..<5).filter { included(CardKey(lesson: lesson, sign: $0)) }.count
    }

    var total: Int { (0..<10).reduce(0) { $0 + coverage($1) } }

    var needsAttention: Int { schedule.records.values.filter { $0.prioritySince != nil }.count }

    func recommendation(_ content: PracticeContent) -> Suggestion {
        if !schedule.done(on: now, zone: zone) {
            let set = schedule.plan(at: now)
            let priority = set.filter { schedule.records[$0]?.prioritySince != nil }.count
            let due = set.filter { (schedule.records[$0]?.due ?? .distantFuture) <= now }.count
            let fresh = set.filter { schedule.records[$0] == nil }.count
            let reason: String
            if priority > 0 {
                reason = "Начните с подборки дня. В неё вошли жесты, которые вы отметили или которые вызвали затруднение — \(priority) из 5."
            } else if due > 0 {
                reason = "Вспомните знакомые движения. Пора повторить \(due) из 5 жестов."
            } else if fresh == 5 {
                reason = total == 0 ? "Начните с пяти жестов. Замечайте детали движения, затем сверьтесь с Майей."
                                     : "Продолжайте знакомство. В расписание добавятся пять жестов."
            } else {
                reason = "Можно потренироваться до срока. Верный ответ не увеличит текущий интервал."
            }
            return Suggestion(title: "Начать подборку дня", reason: reason, action: .daily)
        }
        let due = schedule.outstanding(at: now, zone: zone).count
        if due > 0 {
            return Suggestion(title: "Повторить по сроку · \(min(5, due))",
                              reason: "В очереди ещё \(due). Начните с тех, что ждут дольше всего.", action: .extra)
        }
        let counts = (0..<10).map(coverage)
        if let least = counts.min(), least < 5, let lesson = counts.firstIndex(of: least) {
            return Suggestion(title: "Открыть урок «\(content.lessons[lesson].title)»",
                              reason: "Здесь в работе \(least) из 5 жестов. Попробуйте формат «Карточки».",
                              action: .lesson(lesson))
        }
        let byVolume = (0..<10).map { lesson in
            (0..<5).reduce(0) { $0 + (history?.rounds(CardKey(lesson: lesson, sign: $1)) ?? 0) }
        }
        let minimum = byVolume.min() ?? 0
        let lesson = byVolume.firstIndex(of: minimum) ?? 0
        let explanation = byVolume.contains { $0 > minimum }
            ? "У жестов этого урока наименьшая сумма счётчиков. Попробуйте «Слово по памяти»."
            : "Все 50 жестов в работе. Попробуйте «Слово по памяти»."
        return Suggestion(title: "Открыть урок «\(content.lessons[lesson].title)»",
                          reason: explanation, action: .lesson(lesson))
    }

    func recommendation(for lesson: Int, content: PracticeContent) -> Suggestion {
        let keys = (0..<5).map { CardKey(lesson: lesson, sign: $0) }
        let priority = keys.compactMap { key -> (CardKey, Date)? in
            guard let time = schedule.records[key]?.prioritySince else { return nil }
            return (key, time)
        }.min { $0.1 < $1.1 }
        if let key = priority?.0, let entry = schedule.records[key] {
            let name = content.lessons[lesson].signs[key.sign].label
            return Suggestion(title: "Посмотреть «\(name)»", reason: entry.caption +
                              ". Сверьте движение с Майей. Карточка не сдвинет срок повтора.",
                              action: .card(key))
        }
        if let first = keys.first(where: { !included($0) }) {
            let name = content.lessons[lesson].signs[first.sign].label
            return Suggestion(title: "Посмотреть «\(name)»", reason: "По этому жесту пока нет записей.",
                              action: .card(first))
        }
        return Suggestion(title: "Открыть задания урока",
                          reason: "Все пять жестов в работе. Попробуйте выбрать значение по ролику без подсказки.",
                          action: .lesson(lesson))
    }
}
