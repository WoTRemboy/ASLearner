import LearningDomain

/// Search and direct navigation use the same catalogue, including a genuinely empty one.
struct OfflineDictionary {
    enum Source {
        case prototype
        case published(SignReview)
    }

    enum Assessment {
        case study
        case rehearsal
        case available

        var title: String {
            switch self {
            case .study: "Самопроверка без оценки"
            case .rehearsal: "Автоматическая проверка недоступна. Можно тренироваться без оценки."
            case .available: "Автоматическая проверка доступна"
            }
        }
    }

    struct Entry: Identifiable {
        let gesture: GestureModel
        let assessment: Assessment
        var id: GestureType { gesture.type }
    }

    let entries: [Entry]

    init(
        gestures: [GestureModel], source: Source,
        assessor: (GestureType) -> SignReview.Assessor? = { _ in nil }
    ) {
        entries = gestures.compactMap { gesture in
            switch source {
            case .prototype:
                return Entry(gesture: gesture, assessment: .study)
            case .published(let review):
                let sign = gesture.type
                guard let lesson = review.lessons(for: [sign], using: assessor(sign)).first else { return nil }
                let reference: SignReview.Reference
                switch lesson {
                case .rehearsal(let reviewed): reference = reviewed
                case .assessable(let validation): reference = validation.reference
                }
                // The bundled Maya clips are drafts, even if the text has been reviewed.
                let approved = GestureModel(
                    id: gesture.id, type: sign,
                    englishName: reference.meaning, russianName: reference.meaning,
                    executionDescription: reference.movement, difficulty: gesture.difficulty,
                    category: gesture.category, symbolName: gesture.symbolName, clip: nil
                )
                return Entry(gesture: approved, assessment: lesson.assessment == nil ? .rehearsal : .available)
            }
        }
    }

    func entry(for id: GestureType) -> Entry? {
        entries.first { $0.id == id }
    }
}

extension Texts.DictionaryPage {
    static let emptyCatalogue = "Словарь пока пуст"
    static let resetSearch = "Сбросить поиск"
    static let unavailable = "Жест недоступен"
    static let returnToDictionary = "Вернуться в словарь"
    static let noMedia = "Демонстрация пока недоступна"
}
