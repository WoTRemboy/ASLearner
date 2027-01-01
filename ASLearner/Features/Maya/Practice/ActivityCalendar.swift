import SwiftUI

/// The day identifiers already represent civil dates at completion. Keep them
/// in GMT throughout display and navigation, even after the device changes zone.
struct ActivityCalendar: View {
    let book: Daybook
    let today: Int
    let protected: Set<Int>
    let pending: [Int]
    @State private var selection: Int?
    @Environment(\.dynamicTypeSize) private var textSize
    private let teal = Color(red: 0, green: 0.40, blue: 0.37)

    private static let gregorian: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday = 2
        return calendar
    }()

    private var latest: Int { max(today, book.days.last?.id ?? today) / 100 }
    private var month: Int { min(selection ?? today / 100, latest) }
    private var start: Date? { Daybook.date(month * 100 + 1) }
    private var entries: [Daybook.Day] { book.days.filter { $0.id / 100 == month } }

    private func label(_ id: Int, monthOnly: Bool = false) -> String {
        guard let date = Daybook.date(id) else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.calendar = Self.gregorian
        formatter.timeZone = .gmt
        formatter.dateFormat = monthOnly ? "LLLL yyyy" : "d MMMM yyyy"
        let value = formatter.string(from: date)
        return value.prefix(1).uppercased() + value.dropFirst()
    }

    var body: some View {
        MayaColumns(spacing: 15) {
            calendar
        } second: {
            activities
        }
    }

    private var calendar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                arrow(-1)
                Menu {
                    Button("Текущий месяц") { selection = nil }
                    let months = Set(book.days.map { $0.id / 100 } + pending.map { $0 / 100 }).sorted(by: >)
                    ForEach(months, id: \.self) { item in
                        Button(label(item * 100 + 1, monthOnly: true)) { selection = item }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(label(month * 100 + 1, monthOnly: true))
                            .font(.headline).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "chevron.down").font(.caption.bold())
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(Color.practiceAccent)
                }
                .accessibilityHint("Выбрать месяц с записями")
                .accessibilityIdentifier("calendar.month")
                arrow(1)
            }
            .buttonStyle(.plain)
            if !textSize.isAccessibilitySize, let start {
                grid(start)
                VStack(alignment: .leading, spacing: 5) {
                    Label("Подборка дня", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(teal)
                    Label("Практика по уроку или повтор", systemImage: "circle.fill")
                        .foregroundStyle(Color.practiceAccent)
                }.font(.footnote.weight(.medium))
            }
            let frozen = protected.filter { $0 / 100 == month }.sorted()
            if !frozen.isEmpty {
                Label("Серия сохранена без занятия", systemImage: "snowflake").font(.subheadline.bold())
                    .foregroundStyle(Color.freezeInk)
                Text(frozen.map { label($0) }.joined(separator: ", ")).font(.subheadline)
                    .accessibilityIdentifier("calendar.protected")
            }
            let waiting = pending.filter { $0 / 100 == month }
            if !waiting.isEmpty {
                Label("Заморозка ждёт занятия", systemImage: "clock").font(.subheadline.bold())
                    .foregroundStyle(Color.freezeInk)
                Text("Завершите раунд сегодня, чтобы защитить " + frozenDates(waiting) + ".")
                    .font(.subheadline).accessibilityIdentifier("calendar.pending")
            }
            if month != today / 100 {
                Button("Текущий месяц") { selection = nil }.accessibilityIdentifier("calendar.today")
            } else {
                Text("Сегодня · " + label(today)).font(.subheadline).foregroundStyle(Color.practiceHint)
            }
        }.practiceCard()
    }

    @ViewBuilder private var activities: some View {
        if entries.isEmpty {
            Text(book.days.isEmpty ? "Пока нет сохранённых занятий." :
                 pending.contains(where: { $0 / 100 == month }) ? "В этом месяце ещё не было занятий." : "За этот месяц нет записей.")
                .foregroundStyle(Color.practiceHint)
        } else {
            Text("Дней с занятиями · \(entries.count)")
                .font(.title3.bold()).accessibilityAddTraits(.isHeader)
            ForEach(entries.reversed(), id: \.id) { day in
                activity(day)
            }
        }
    }

    private func arrow(_ amount: Int) -> some View {
        let previous = amount < 0
        let disabled = previous ? month <= 101 : month >= latest
        return Button {
            guard let start, let target = Self.gregorian.date(byAdding: .month, value: amount, to: start) else { return }
            selection = Daybook.id(target) / 100
        } label: {
            Image(systemName: previous ? "chevron.left" : "chevron.right")
                .font(.headline).frame(width: 44, height: 44)
                .background(Color.practiceAccent.opacity(0.08), in: Circle())
                .foregroundStyle(Color.practiceAccent)
        }
        .disabled(disabled).opacity(disabled ? 0.32 : 1)
        .accessibilityLabel(previous ? "Предыдущий месяц" : "Следующий месяц")
        .accessibilityIdentifier(previous ? "calendar.prev" : "calendar.next")
    }

    private func grid(_ start: Date) -> some View {
        let first = (Self.gregorian.component(.weekday, from: start) + 5) % 7
        let count = Self.gregorian.range(of: .day, in: .month, for: start)?.count ?? 0
        let days = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 3), count: 7),
                         spacing: 5) {
            ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"], id: \.self) { name in
                Text(name).font(.caption.bold()).foregroundStyle(Color.practiceHint)
            }
            ForEach(0..<(first + count), id: \.self) { slot in
                if slot < first {
                    Color.clear.frame(height: 1)
                } else {
                    let number = slot - first + 1
                    let id = month * 100 + number
                    cell(number, entry: days[id], current: id == today)
                }
            }
        }
        // VoiceOver gets the complete, dated rows below rather than a second
        // reading of the same activity and three dozen non-interactive labels.
        .accessibilityHidden(true)
    }

    private func cell(_ number: Int, entry: Daybook.Day?, current: Bool) -> some View {
        let frozen = entry == nil && protected.contains(month * 100 + number)
        let waiting = entry == nil && pending.contains(month * 100 + number)
        let color = frozen || waiting ? Color.freezeInk : entry?.daily == true ? teal : Color.practiceAccent
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return VStack(spacing: 2) {
            Text(String(number)).font(.subheadline.weight(entry == nil ? .regular : .bold))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
            HStack(spacing: 3) {
                if frozen || waiting {
                    Image(systemName: frozen ? "snowflake" : "clock").font(.system(size: 11, weight: .bold))
                }
                if entry?.daily == true {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11))
                }
                if let entry, entry.lessons + entry.extras > 0 {
                    Circle().fill(Color.practiceAccent).frame(width: 5, height: 5)
                }
            }.frame(height: 11)
        }
        .foregroundStyle(entry == nil && !frozen && !waiting ? Color.practiceHint : color)
        .frame(maxWidth: .infinity, minHeight: 43)
        .background(color.opacity(entry == nil && !frozen ? 0 : 0.10), in: shape)
        .overlay { if current { shape.stroke(Color.practiceAccent, lineWidth: 2) } }
    }

    private func activity(_ day: Daybook.Day) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label(day.id)).font(.headline)
            if day.daily {
                Label("Подборка дня пройдена", systemImage: "checkmark.circle.fill").foregroundStyle(teal)
            }
            if day.lessons > 0 { Text("Раунды по урокам · \(day.lessons)") }
            if day.extras > 0 { Text("Дополнительные повторы · \(day.extras)") }
            if let goal = day.goal {
                Label(day.reached ? "Цель выполнена · \(day.rounds) из \(goal)" : "Цель дня · \(day.rounds) из \(goal)",
                      systemImage: day.reached ? "checkmark.circle.fill" : "target")
                    .foregroundStyle(Color.practiceAccent).font(.subheadline.bold())
            }
            if day.partial {
                Text("За эту дату сохранилась только часть истории.")
                    .font(.footnote).foregroundStyle(Color.practiceHint)
            }
        }
        .font(.subheadline)
        .practiceCard()
        .accessibilityElement(children: .combine)
    }
}
