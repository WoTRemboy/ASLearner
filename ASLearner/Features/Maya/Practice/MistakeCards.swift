import SwiftUI

private let reviewTeal = Color(red: 0.00, green: 0.36, blue: 0.30)
private let reviewAmber = Color(red: 0.53, green: 0.22, blue: 0.02)

struct MistakeEntry: View {
    let memory: PracticeMemory
    let open: () -> Void

    var body: some View {
        if memory.persistent && !memory.broken {
            TimelineView(.everyMinute) { _ in
                PracticeLink(icon: "rectangle.on.rectangle", title: "Работа над ошибками",
                            detail: detail(at: .now), open: open)
                    .accessibilityIdentifier("mistake.open")
            }
        }
    }

    private func detail(at now: Date) -> String {
        guard let book = memory.mistakes else {
            return memory.paused ? "Разбор на паузе · Примеры без записи" : "Подсказки Майи и тренировка пар"
        }
        let due = book.due(at: now, excluding: memory.assisted(at: now)).count
        if due > 0 { return "Пора проверить · " + MistakeGuide.number(due) }
        if !book.pending.isEmpty { return "Для разбора · " + MistakeGuide.number(book.pending.count) }
        return "Открыть повторы и сравнения"
    }
}

struct ReviewOverview: View {
    let guide: MistakeGuide
    let now: Date
    let assisted: Set<CardKey>
    let check: () -> Void
    let show: (MistakeGroup) -> Void

    var body: some View {
        let open = guide.book.pending
        let due = guide.book.due(at: now, excluding: assisted)
        if !due.isEmpty {
            VStack(alignment: .leading, spacing: 11) {
                Label("Пора проверить", systemImage: "clock").font(.headline)
                Text(MistakeGuide.number(due.count)).font(.title.bold())
                Text("Попробуйте узнать значение по ролику. По одному жесту за раз.")
                Button("Проверить по памяти", action: check)
                    .buttonStyle(PracticeButtonStyle(primary: true))
                    .accessibilityIdentifier("mistake.check")
            }
            .fixedSize(horizontal: false, vertical: true)
            .practiceCard(padding: 18, radius: 26)
        } else if let first = open.first, let item = guide.book[first] {
            VStack(alignment: .leading, spacing: 8) {
                Label("Проверим позже", systemImage: "clock").font(.title3.bold()).foregroundStyle(Color.practiceAccent)
                if item.due <= now {
                    Text("Вы уже видели названия или подсказки. Вернитесь к проверке по памяти позже.")
                } else {
                    Text("Ближайшая проверка · " + item.due.reviewText).bold()
                    Text("Дадим памяти сутки. А пока можно сравнить жесты и разобрать движение.")
                }
            }.fixedSize(horizontal: false, vertical: true).practiceCard().accessibilityIdentifier("mistake.waiting")
        } else if guide.empty {
            VStack(alignment: .leading, spacing: 10) {
                Label("Пока нечего разбирать", systemImage: "checkmark.circle").font(.title3.bold())
                    .foregroundStyle(reviewTeal)
                Text("После занятия здесь появятся жесты, которые вы захотите повторить или выберете неверно.")
            }.fixedSize(horizontal: false, vertical: true).practiceCard().accessibilityIdentifier("mistake.empty")
        } else if !guide.book.recovered.isEmpty {
            Label("Все отложенные проверки пройдены", systemImage: "checkmark.circle.fill")
                .font(.headline).foregroundStyle(reviewTeal).practiceCard()
        }
        ForEach(MistakeGroup.allCases, id: \.self) { group in
            let count = group == .pairs ? guide.book.pairs.count : guide.items(group).count
            if count > 0 {
                PracticeLink(icon: group.symbol, title: group.title,
                            detail: MistakeGuide.number(count, pair: group == .pairs), color: group.tint) {
                    show(group)
                }.accessibilityIdentifier("mistake.group." + group.rawValue)
            }
        }
    }
}

extension MistakeGroup {
    var tint: Color {
        switch self {
        case .errors: reviewAmber
        case .later: reviewTeal
        default: .practiceAccent
        }
    }

    var symbol: String {
        switch self {
        case .errors: "list.bullet"
        case .pairs: "arrow.left.arrow.right"
        case .requests: "arrow.triangle.2.circlepath"
        case .doubts: "questionmark.bubble"
        case .attention: "calendar"
        case .later: "checkmark.circle"
        }
    }
}

/// A named note only appears during deliberate study or after the first answer.
struct MayaNote<Content: View>: View {
    @ViewBuilder let note: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("Подсказка Майи", systemImage: "sparkles")
                .font(.headline).foregroundStyle(Color.practiceAccent).accessibilityAddTraits(.isHeader)
            note()
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(LiquidGlassTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .contain).accessibilityIdentifier("mistake.note")
    }
}

struct PairExplanation: View {
    let pair: SignPair
    let content: PracticeContent

    var body: some View {
        let signs = content.lessons[pair.lesson].signs
        MayaNote {
            if let explanation = pair.comparison(in: content) {
                Text("1 · " + signs[pair.first].label + "   /   2 · " + signs[pair.second].label).bold()
                Text(explanation).accessibilityIdentifier("mistake.contrast")
            } else {
                Text("1 · " + signs[pair.first].label).bold()
                Text(signs[pair.first].cue).accessibilityIdentifier("mistake.cue.first")
                Divider()
                Text("2 · " + signs[pair.second].label).bold()
                Text(signs[pair.second].cue).accessibilityIdentifier("mistake.cue.second")
            }
        }
    }
}
