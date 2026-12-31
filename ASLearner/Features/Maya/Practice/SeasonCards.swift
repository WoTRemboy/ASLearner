import SwiftUI

enum SeasonCopy {
    private static let months = ["Январь", "Февраль", "Март", "Апрель", "Май", "Июнь",
                                 "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"]
    private static let names = ["Кристалл", "Варежка", "Росток", "Капля", "Цвет яблони", "Солнце",
                                "Клубника", "Парус", "Кленовый лист", "Жёлудь", "Фонарик", "Ёлочка"]

    static func month(_ n: Int) -> String { months[n - 1] }
    static func name(_ n: Int) -> String { names[n - 1] }
    static func title(_ index: Int) -> String { ["Зима", "Весна", "Лето", "Осень"][index] }
    static func frame(_ index: Int) -> String { ["Иней", "Цветение", "Полдень", "Листопад"][index] }
    static func span(_ index: Int) -> String {
        ["Декабрь — февраль", "Март — май", "Июнь — август", "Сентябрь — ноябрь"][index]
    }
    static func label(_ key: Int) -> String { month(key % 100) + " " + String(key / 100) }

    static func date(_ day: Int, year: Bool = true) -> String {
        guard let date = Daybook.date(day) else { return "" }
        var format = Date.FormatStyle.dateTime.locale(Locale(identifier: "ru_RU")).day().month(.wide)
        format.timeZone = .gmt
        return date.formatted(year ? format.year() : format)
    }

    static func progress(_ value: Int, _ goal: Int) -> String { "\(min(value, goal)) из \(goal)" }

    static func tip(_ month: Int) -> String {
        let tips = [
            "Начните с подборки дня. Следом повторите один знакомый жест без подсказки.",
            "Сравните два похожих жеста. Сначала обратите внимание на положение ладони.",
            "Попробуйте жест из нового урока, а затем вернитесь к знакомому.",
            "Посмотрите движение ещё раз. Попробуйте заметить, где оно начинается и заканчивается.",
            "Откройте два разных урока. Вспомните по одному жесту из каждого.",
            "Выберите жест, который было трудно вспомнить. Вернитесь к нему в следующем раунде.",
            "Сначала посмотрите пример без подписи. Затем проверьте себя по карточке.",
            "Потренируйтесь с подборкой дня, а на следующий день проверьте, что запомнили.",
            "Найдите знакомый жест в новом задании. Вспомните его значение до выбора ответа.",
            "Поработайте с парой примеров. Отметьте, что помогает различить их движения.",
            "При повторе обратите внимание на выражение лица и положение рук.",
            "Выберите из пройденных уроков жест, который хочется вспомнить, и повторите его."
        ]
        return tips[month - 1]
    }
}

struct FramedAvatar: View {
    let style: RewardAvatarStyle
    let index: Int?
    let side: CGFloat

    var body: some View {
        let inner = index == nil ? side : side * 0.70
        ZStack {
            RewardAvatar(style: style).frame(width: inner, height: inner)
            if let index { SeasonRim(index: index).frame(width: side, height: side) }
        }
        .frame(width: side, height: side).accessibilityHidden(true)
    }
}

struct SeasonEntry: View {
    let memory: PracticeMemory
    var receipt: SeasonReceipt?
    let show: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let board = memory.seasonBoard(at: .now)
            if memory.history != nil, let entry = SeasonEntryState(board: board, receipt: receipt) {
                let month = receipt == nil ? SeasonCopy.month(entry.month) : SeasonCopy.label(entry.key)
                let value = SeasonCopy.progress(entry.credits, entry.goal)
                let title = entry.badge ? "Значок «\(SeasonCopy.name(entry.month))» получен!" :
                    entry.unlocked ? "Испытание пройдено" : "Испытание месяца"
                let count = entry.gained > 0 ? "\(month) · +\(entry.gained) · \(value)" : "\(month) · \(value)"
                Button(action: show) {
                    HStack(spacing: 12) {
                        if !size.isAccessibilitySize {
                            MonthMedal(month: entry.month).frame(width: 52, height: 52)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text(title).font(.headline).foregroundStyle(Color.practiceAccent)
                            Text(count).font(.subheadline.bold())
                            if let index = entry.frame {
                                Text("Новая рамка «\(SeasonCopy.frame(index))»").font(.subheadline.bold())
                            }
                            if let board, entry.key != board.day / 100 {
                                Text("К испытанию · " + SeasonCopy.label(board.day / 100)).font(.footnote.bold())
                            }
                            ProgressView(value: Double(entry.credits), total: Double(entry.goal))
                                .tint(entry.unlocked ? Color(red: 0, green: 0.4, blue: 0.32) : Color.practiceAccent)
                                .accessibilityHidden(true)
                        }.fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "chevron.right").font(.headline).foregroundStyle(Color.practiceAccent)
                            .accessibilityHidden(true)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18))
                    .overlay { RoundedRectangle(cornerRadius: 18).stroke(Color.practiceAccent.opacity(0.18)) }
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(receipt == nil ? "season.open" : "season.receipt")
                .accessibilityHint("Открыть текущее испытание, значки и рамки")
            } else if memory.history != nil {
                Label("Испытание месяца недоступно. Проверьте дату и время.", systemImage: "clock")
                    .font(.callout).practiceCard().accessibilityIdentifier("season.clock")
            }
        }
    }
}

struct MonthChallenge: View {
    let board: SeasonBoard
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    var body: some View {
        let layout = size >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) :
                                       AnyLayout(HStackLayout(spacing: 6))
        VStack(alignment: .leading, spacing: 14) {
            layout {
                VStack(alignment: .leading, spacing: 6) {
                    Text(SeasonCopy.label(board.day / 100)).font(.headline)
                    Text(SeasonCopy.name(board.month)).font(.title.bold())
                    if board.unlocked {
                        Label("Значок получен", systemImage: "checkmark.seal.fill")
                            .font(.headline).foregroundStyle(Color.mayaTeal)
                    } else {
                        Text("До " + SeasonCopy.date(board.end, year: false) + " включительно")
                            .font(.subheadline.bold())
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                MonthMedal(month: board.month)
                    .frame(width: 112, height: 112)
                    .scaleEffect(reduceMotion || !board.unlocked || arrived ? 1 : 0.8)
            }
            Text("Задания дня · " + SeasonCopy.progress(board.credits, board.goal)).font(.headline)
            GeometryReader { box in
                let rate = CGFloat(min(board.goal, board.credits)) / CGFloat(board.goal)
                ZStack(alignment: .leading) {
                    Capsule().fill(LiquidGlassTheme.accent.opacity(0.25))
                    Capsule().fill(Color.mayaTeal)
                        .frame(width: box.size.width * rate)
                }
            }.frame(height: 9).accessibilityHidden(true)
            if board.unlocked {
                Text("Значок уже в коллекции. Он останется у вас после смены месяца.")
            } else if !board.possible {
                Text("До конца месяца заданий уже не хватит. Новое испытание начнётся первого числа.")
            } else {
                Text("Одно задание дня даёт один шаг. Сундуки можно не открывать.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            if board.joined == nil && board.finishedToday > 0 {
                Text("Уже выполненные сегодня задания учтём после следующего сохранённого раунда.").bold()
            }
            if board.joined == nil {
                Text("Цель зависит от даты первого сохранённого раунда.")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
            } else if board.goal < SeasonCalendar.target {
                Text("В первый месяц цель сокращена. Дальше — \(SeasonCalendar.target) задания в месяц.")
                    .font(.callout)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .practiceCard(padding: 18, radius: 26)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("season.progress")
        .onAppear {
            if board.unlocked && !reduceMotion { withAnimation(.spring(duration: 0.45, bounce: 0.38)) { arrived = true } }
        }
    }
}
