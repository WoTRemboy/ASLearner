import Foundation

/// The guide combines saved reasons with the exact text for a pinned sign.
nonisolated enum MistakeGroup: String, CaseIterable {
    case errors, pairs, doubts, requests, attention, later

    var title: String {
        switch self {
        case .errors: "Ошибки"
        case .pairs: "Сравнить жесты"
        case .doubts: "Есть сомнения"
        case .requests: "Хочу повторить"
        case .attention: "Из расписания"
        case .later: "Вспомнили позже"
        }
    }

    var introduction: String {
        switch self {
        case .errors: "Выберите жест, чтобы разобрать последний ответ и потренироваться с Майей."
        case .pairs: "Сначала пары, в которых ответы расходились чаще. Перестановка двух слов в одном задании считается один раз."
        case .doubts: "Здесь жесты, в которых вы сомневались. За сомнение ошибка не добавляется."
        case .requests: "Вы просили вернуться к этим жестам. Посмотрите их в удобном темпе."
        case .attention: "В расписании есть повод повторить эти жесты. Конкретная пара для этого повтора не записана."
        case .later: "Здесь жесты, значение которых вы узнали по ролику спустя сутки или позже. Если ответ снова разойдётся с примером, жест вернётся в «Ошибки»."
        }
    }
}

nonisolated struct MistakeGuide {
    let book: MistakeBook
    let schedule: ReviewSchedule

    func items(_ group: MistakeGroup) -> [CardKey] {
        switch group {
        case .errors: return book.pending
        case .later: return book.recovered
        case .pairs: return []
        case .requests, .doubts, .attention:
            return schedule.records.compactMap { key, entry -> CardKey? in
                switch (group, entry.reason) {
                case (.requests, .request), (.doubts, .doubt): key
                case (.attention, .miss), (.attention, .difficulty):
                    // A newer difficulty may coexist with an earlier, even recovered, pair.
                    (entry.prioritySince ?? .distantPast) > (book[key]?.lastMiss ?? .distantPast) ? key : nil
                default: nil
                }
            }.sorted { ($0.lesson, $0.sign) < ($1.lesson, $1.sign) }
        }
    }

    var empty: Bool {
        book.tracked.isEmpty && items(.doubts).isEmpty && items(.requests).isEmpty && items(.attention).isEmpty
    }

    func reason(for key: CardKey, group: MistakeGroup, in content: PracticeContent) -> String {
        let lesson = content.lessons[key.lesson]
        switch group {
        case .requests: return "Вы просили повторить этот жест. Попробуйте вспомнить движение до просмотра."
        case .doubts: return "Вы отметили, что сомневаетесь. Рассмотрите движение на замедленной скорости."
        case .attention:
            return schedule.records[key]?.reason == .miss
                ? "Раньше значение не совпало с примером. Давайте посмотрим его ещё раз."
                : "Это задание вызвало затруднение. Посмотрите, как начинается и заканчивается движение."
        case .later: return "Вы вспомнили значение при повторной проверке. Сравните движение со своим воспоминанием."
        case .errors, .pairs:
            guard let item = book[key] else { return "Посмотрите движение ещё раз." }
            let other = "«" + lesson.signs[item.other].label + "»"
            switch item.source {
            case .meaning: return "К этому ролику вы выбирали слово \(other)."
            case .guided: return "В занятии с подсказками вы выбрали \(other). Сравните оба движения."
            case .reverse: return "Подбирая ролик к слову, вы выбрали пример \(other)."
            case .matching: return "При сопоставлении вы соединили этот ролик со словом \(other)."
            case .description: return "Вы выбрали описание другого жеста — \(other). Сравните движения."
            case .story: return "В альбоме вы выбрали подпись \(other). Посмотрите сам жест ещё раз."
            }
        }
    }

    static func number(_ n: Int, pair: Bool = false) -> String {
        let form = (11...14).contains(n % 100) ? 2 : n % 10 == 1 ? 0 : (2...4).contains(n % 10) ? 1 : 2
        let noun = pair ? ["пара", "пары", "пар"] : ["жест", "жеста", "жестов"]
        return String(n) + (n == MistakeBook.cap ? "+ " : " ") + noun[form]
    }

    static func frequency(_ n: Int) -> String {
        let few = (2...4).contains(n % 10) && !(12...14).contains(n % 100)
        return String(n) + (n == MistakeBook.cap ? "+ раз" : few ? " раза" : " раз")
    }
}
