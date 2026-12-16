import Foundation
import LearningDomain
import SwiftUI

/// A detail route and the search results must use the same set of permitted IDs.
struct OfflineDictionary {
    enum Source {
        case prototype
        case published(SignReview, diagrams: [SignReview.Reference] = [])
    }

    enum Assessment {
        case experimental
        case rehearsal
        case available

        var title: String {
            switch self {
            case .experimental: Texts.DictionaryPage.experimental
            case .rehearsal: Texts.DictionaryPage.rehearsal
            case .available: Texts.DictionaryPage.available
            }
        }
    }

    struct Entry: Identifiable {
        let gesture: GestureModel
        let assessment: Assessment
        let includesDiagram: Bool
        var id: GestureType { gesture.type }

        var hasDiagram: Bool {
            guard includesDiagram, let name = Image.GestureScheme.assetName(for: id) else { return false }
            return UIImage(named: name, in: .main, compatibleWith: nil) != nil
        }
    }

    let entries: [Entry]

    init(
        gestures: [GestureModel], source: Source,
        assessor: (GestureType) -> SignReview.Assessor? = { _ in nil }
    ) {
        entries = gestures.compactMap { gesture in
            switch source {
            case .prototype:
                return Entry(gesture: gesture, assessment: .experimental, includesDiagram: true)
            case let .published(review, diagrams):
                let sign = gesture.type
                guard let lesson = review.lessons(for: [sign], using: assessor(sign)).first else { return nil }
                let reference: SignReview.Reference
                switch lesson {
                case .rehearsal(let reviewed): reference = reviewed
                case .assessable(let validation): reference = validation.reference
                }
                // A revised reference replaces both provisional labels and the instructions.
                let approved = GestureModel(
                    id: gesture.id, type: sign,
                    englishName: reference.meaning, russianName: reference.meaning,
                    executionDescription: reference.movement, difficulty: gesture.difficulty,
                    category: gesture.category, symbolName: gesture.symbolName,
                    mediaPlaceholderName: gesture.mediaPlaceholderName
                )
                return Entry(
                    gesture: approved, assessment: lesson.assessment == nil ? .rehearsal : .available,
                    includesDiagram: diagrams.contains(reference)
                )
            }
        }
    }

    func entry(for id: GestureType) -> Entry? {
        entries.first { $0.id == id }
    }

    func results(for query: String, locale: Locale) -> [Entry] {
        func normalized(_ text: String) -> String {
            text.split(whereSeparator: \.isWhitespace)
                .joined(separator: " ")
                .folding(options: [.caseInsensitive, .widthInsensitive], locale: locale)
        }
        let term = normalized(query)
        guard !term.isEmpty else { return entries }
        return entries.filter { entry in
            let gesture = entry.gesture
            return [gesture.englishName, gesture.russianName, gesture.category].contains {
                normalized($0).contains(term)
            }
        }
    }
}

extension Texts.DictionaryPage {
    static let emptyCatalogue = "Словарь пока пуст"
    static let resetSearch = "Сбросить поиск"
    static let unavailable = "Жест недоступен"
    static let returnToDictionary = "Вернуться в словарь"
    static let meaning = "Значение"
    static let noDiagram = "Схемы пока нет"
    static let assessment = "Автоматическая проверка"
    static let experimental = "Экспериментальный режим. Камера не подтверждает правильность жеста."
    static let rehearsal = "Недоступна. Можно тренироваться без оценки."
    static let available = "Доступна"
}
