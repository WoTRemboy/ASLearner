import Foundation
import LearningDomain

/// The class identifies the sign. The suffix identifies this particular recording.
/// Changing the chosen performance does not change the identity of the sign.
nonisolated enum GestureRepository {
    struct Topic: Sendable {
        let lesson: LessonModel
        let signs: [GestureModel]

        init(_ id: String, _ title: String, _ icon: String, _ rows: [(GestureType, String, String, String)]) {
            signs = rows.map { type, take, name, cue in
                GestureModel(
                    id: type.id, type: type, englishName: name, russianName: name,
                    executionDescription: cue, difficulty: .beginner, category: title, symbolName: icon,
                    clip: String(type.id.dropFirst("slovo-".count)) + "-" + take
                )
            }
            lesson = LessonModel(
                id: "rsl-beginner-" + id, title: title, subtitle: signs.map(\.russianName).joined(separator: " · "),
                gestureTypes: signs.map(\.type), estimatedMinutes: 5, accentSymbolName: icon
            )
        }
    }

    static let topics: [Topic] = [
        Topic("introductions", "Знакомство", "hand.wave.fill", [
            (.rslHello, "a", "Привет!",
             "Открытая ладонь поднимается к лицу и слегка покачивается. Посмотрите, как меняется расстояние между пальцами."),
            (.rslI, "a", "Я",
             "Кисть поворачивается к себе, а указательный палец направлен к верхней части груди."),
            (.rslYou, "a", "Ты",
             "Указательный палец направляется к собеседнику. Проследите за разворотом кисти."),
            (.rslName, "b", "Имя",
             "Одна рука служит опорой. Вторая приподнимается и несколько раз возвращается к ней."),
            (.rslBye, "b", "Пока",
             "Пальцы несколько раз сгибаются к ладони и снова раскрываются. В конце большой палец тоже движется внутрь."),
        ]),
        Topic("responses", "Ответы и помощь", "bubble.left.and.bubble.right.fill", [
            (.rslYes, "b", "Да",
             "Два вытянутых пальца сгибаются, кисть чуть опускается. Обратите внимание на положение большого пальца."),
            (.rslGood, "a", "Хорошо",
             "Большой палец выпрямляется, пока кисть опускается и поворачивается."),
            (.rslBad, "a", "Плохо",
             "Большой палец и мизинец отведены в стороны. Кисть несколько раз движется вниз и возвращается."),
            (.rslUnderstand, "b", "Понять",
             "Указательный палец поднимается к виску. Затем пальцы раскрываются, и кисть проходит над второй ладонью."),
            (.rslHelp, "b", "Помочь",
             "Одна кисть находится над другой. Проследите, как пальцы нижней руки опускаются и поднимаются."),
        ]),
        Topic("family", "Семья и друзья", "person.2.fill", [
            (.rslFamily, "b", "Семья",
             "Кончики разведённых пальцев сближаются. Руки расходятся, поворачиваются вниз и снова сходятся."),
            (.rslMother, "a", "Мать",
             "Ладонь приближается к одной щеке, проходит перед нижней частью лица и останавливается у другой щеки."),
            (.rslFather, "b", "Отец",
             "Рука задерживается у лба и опускается вдоль лица. Посмотрите на положение кисти у подбородка."),
            (.rslChild, "b", "Ребёнок",
             "Указательный палец и мизинец выпрямлены. При поворотах кисти остальные пальцы остаются согнутыми."),
            (.rslFriend, "a", "Друг",
             "Кисть с полусогнутыми пальцами поворачивается и собирается в вертикально расположенный кулак."),
        ]),
        Topic("questions", "Вопросы", "questionmark.bubble.fill", [
            (.rslWho, "b", "Кто?",
             "Два пальца направлены по диагонали, большой палец отведён. Кончики пальцев несколько раз опускаются."),
            (.rslWhat, "b", "Что",
             "Один указательный палец движется из стороны в сторону. Проследите за сменой направления."),
            (.rslWhen, "b", "Когда",
             "Кисть остаётся рядом с подбородком. Указательный и средний пальцы вместе несколько раз приближаются к большому."),
            (.rslHowMany, "b", "Сколько",
             "Обе ладони поднимаются и разворачиваются вверх. Пальцы поочерёдно сгибаются и раскрываются."),
            (.rslWhy, "b", "Почему",
             "Указательный палец направлен вверх. Кисть поворачивается, остальные пальцы остаются согнутыми."),
        ]),
        Topic("home", "Дома", "house.fill", [
            (.rslHouse, "b", "Дом",
             "Кончики пальцев обеих рук сходятся под углом, задерживаются вместе и расходятся."),
            (.rslRoom, "b", "Комната",
             "Большой и указательный пальцы дважды опускаются к раскрытой ладони другой руки. Между движениями кисть поворачивается."),
            (.rslKey, "b", "Ключ",
             "Согнутый указательный палец остаётся рядом с большим. Кисть несколько раз поворачивается, словно с ключом."),
            (.rslOpen, "b", "Открыть",
             "Одна кисть сначала закрывает кончики пальцев другой, затем отходит в сторону и немного вперёд."),
            (.rslClose, "a", "Закрыть",
             "Обе ладони поднимаются, разворачиваются и сходятся перед собой. В конце пальцы остаются рядом."),
        ]),
        Topic("food", "За столом", "fork.knife", [
            (.rslFood, "a", "Еда",
             "Собранные вместе кончики пальцев тянутся к губам, немного отступают и приближаются снова."),
            (.rslBread, "a", "Хлеб",
             "Пальцы движутся над раскрытой ладонью. Затем кисть разворачивается и опускается на другую руку ребром со стороны мизинца."),
            (.rslWater, "b", "Вода",
             "Кисть у брови несколько раз наклоняется и возвращается. Обратите внимание на форму пальцев."),
            (.rslDrink, "a", "Пить",
             "Кисть образует полукруг у рта. Большой палец находится у нижней губы, затем кисть наклоняется и поднимается."),
            (.rslCup, "a", "Чашка",
             "Согнутый указательный и отведённый большой пальцы несколько раз приближаются к ладони другой руки."),
        ]),
        Topic("school", "В школе", "book.fill", [
            (.rslSchool, "b", "Школа",
             "Указательные пальцы сходятся над большими. Затем руки расходятся, а указательные пальцы остаются вытянутыми."),
            (.rslBook, "a", "Книга",
             "Сложенные вместе ладони раскрываются к себе, словно страницы книги. Движение повторяется."),
            (.rslRead, "a", "Читать",
             "Поднятые пальцы обращены к лицу и несколько раз проходят перед глазом."),
            (.rslPaper, "b", "Бумага",
             "Верхний кулак скользит по нижней кисти туда и обратно. Проследите за сменой направления."),
            (.rslWrite, "a", "Писать",
             "Указательный палец направлен вниз. Он описывает небольшую дугу, задерживается и сгибается при отведении руки."),
        ]),
        Topic("numbers", "Счёт до пяти", "number", [
            (.rslOne, "a", "Один",
             "Кисть повёрнута тыльной стороной к зрителю. Один указательный палец выпрямляется вверх."),
            (.rslTwo, "b", "Два",
             "Указательный и средний пальцы расходятся в форме буквы V. Остальные пальцы остаются согнутыми."),
            (.rslThree, "b", "Три",
             "К разведённым указательному и среднему пальцам добавляется отведённый в сторону большой палец."),
            (.rslFour, "b", "Четыре",
             "Четыре пальца раскрываются веером, большой палец остаётся за ладонью."),
            (.rslFive, "a", "Пять",
             "Кисть раскрывается, все пять пальцев расходятся в стороны. Перед опусканием рука немного поворачивается."),
        ]),
        Topic("time", "Дни и время суток", "clock.fill", [
            (.rslYesterday, "b", "Вчера",
             "Большой и указательный пальцы приближаются к щеке. Кисть поворачивается вверх, большой палец остаётся у щеки."),
            (.rslToday, "a", "Сегодня",
             "Обе кисти поднимаются и несколько раз опускаются. Четыре пальца собраны вместе, большие пальцы отведены."),
            (.rslTomorrow, "b", "Завтра",
             "Кулак поднимается к щеке. Большой палец дважды приближается к ней и отходит."),
            (.rslMorning, "a", "Утро",
             "Ладонь раскрывается у подбородка. Большой палец поднимается вдоль лица к виску, остальные пальцы собраны вместе."),
            (.rslEvening, "b", "Вечер",
             "Одна кисть образует дугу. Вторая дважды опускается поверх неё с небольшим перерывом."),
        ]),
        Topic("shopping", "В магазине", "cart.fill", [
            (.rslStore, "a", "Магазин",
             "Обе кисти с согнутыми пальцами направлены вперёд. Руки несколько раз сближаются и расходятся."),
            (.rslBuy, "b", "Купить",
             "Собранные пальцы опускаются к открытой ладони. Затем кисть поворачивается и движется вперёд."),
            (.rslPrice, "a", "Цена",
             "Соединённые указательный и средний пальцы поднимаются к лицу и опускаются к открытой ладони. Большой палец отведён."),
            (.rslMoney, "b", "Деньги",
             "Указательный и средний пальцы держатся вместе. При их сгибании большой палец отходит в сторону."),
            (.rslPay, "a", "Платить",
             "Указательный и средний пальцы сближаются с большим. Кисть движется наружу, а большой палец скользит вдоль них."),
        ]),
    ]

    static let gestures = topics.flatMap(\.signs)
    static let lessons = topics.map(\.lesson)
    static let review = SignReview(decisions: gestures.map { .pending($0.type) })

    static func gesture(for type: GestureType) -> GestureModel {
        gestures.first { $0.type == type } ?? unavailable(type)
    }

    static func unavailable(_ type: GestureType) -> GestureModel {
        // A saved legacy ID must never display the first unrelated Slovo animation.
        return GestureModel(
            id: type.id, type: type, englishName: "Архивный жест", russianName: "Архивный жест",
            executionDescription: "Этот пример больше не входит в курс.",
            difficulty: .beginner, category: "Архив", symbolName: "archivebox", clip: nil
        )
    }

    struct DictionarySection: Identifiable {
        let id: String
        let icon: String
        let signs: [GestureModel]
    }

    /// Derive both the order and the rows from the same injected catalogue.
    static func sections(
        matching query: String, in signs: [GestureModel], locale: Locale = .current
    ) -> [DictionarySection] {
        let results = search(query, in: signs, locale: locale)
        let groups = Dictionary(grouping: results, by: \.category)
        var seen: Set<String> = []
        return results.compactMap { sign in
            guard seen.insert(sign.category).inserted, let group = groups[sign.category] else { return nil }
            return DictionarySection(id: sign.category, icon: sign.symbolName, signs: group)
        }
    }

    static func search(_ query: String, in signs: [GestureModel], locale: Locale = .current) -> [GestureModel] {
        func normalized(_ text: String) -> String {
            text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                .folding(options: [.caseInsensitive, .widthInsensitive], locale: locale)
                .replacingOccurrences(of: "ё", with: "е")
        }
        let value = normalized(query)
        guard !value.isEmpty else { return signs }
        return signs.filter { sign in
            [sign.russianName, sign.category, sign.englishName].contains { normalized($0).contains(value) }
        }
    }
}
