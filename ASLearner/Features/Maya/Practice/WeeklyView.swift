import SwiftUI

extension WeeklyTask {
    var title: String {
        switch self {
        case .days: "В ритме недели"
        case .rounds: "Пять раундов"
        case .goals: "Две цели"
        case .daily: "Встречи с Майей"
        case .themes: "Новые горизонты"
        case .signs: "Дюжина жестов"
        }
    }

    var instruction: String {
        switch self {
        case .days: "Занимайтесь в 3 разных дня."
        case .rounds: "Завершите 5 раундов. В день учитываются первые 3."
        case .goals: "Выполните дневную цель в 2 разных дня."
        case .daily: "Пройдите 2 подборки дня."
        case .themes: "Потренируйте жесты из 6 разных уроков."
        case .signs: "Потренируйте 12 разных жестов."
        }
    }

    var icon: String {
        switch self {
        case .days: "calendar"
        case .rounds: "flag.checkered"
        case .goals: "target"
        case .daily: "sun.max.fill"
        case .themes: "books.vertical.fill"
        case .signs: "hands.sparkles.fill"
        }
    }

    var tint: Color {
        switch self {
        case .days: Color(red: 0.75, green: 0.29, blue: 0.04)
        case .rounds, .goals, .daily: .practiceAccent
        case .themes, .signs: Color(red: 0, green: 0.40, blue: 0.36)
        }
    }
}

private struct TaskRow: View {
    let task: WeeklyTask
    let progress: Int
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let earned = progress >= task.threshold
        let count = min(progress, task.threshold)
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                              : AnyLayout(HStackLayout(spacing: 12))
        let reward = earned ? "Получено · \(XPRules.task) XP" : "+\(XPRules.task) XP"
        VStack(alignment: .leading, spacing: 11) {
            layout {
                Image(systemName: earned ? "checkmark.seal.fill" : task.icon)
                    .font(.title2.bold()).foregroundStyle(task.tint)
                    .frame(width: 42, height: 42).background(task.tint.opacity(0.11), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title).font(.headline)
                    Text(task.instruction).font(.subheadline).foregroundStyle(Color.practiceHint)
                }.fixedSize(horizontal: false, vertical: true)
            }
            ProgressView(value: Double(count), total: Double(task.threshold)).tint(task.tint)
            layout {
                Text("\(count) из \(task.threshold)").monospacedDigit()
                if !size.isAccessibilitySize { Spacer(minLength: 0) }
                Label(reward, systemImage: earned ? "checkmark.circle.fill" : "star.fill")
                    .foregroundStyle(task.tint)
            }.font(.subheadline.bold())
        }
        .practiceCard()
        .overlay { RoundedRectangle(cornerRadius: 18).stroke(task.tint.opacity(earned ? 0.36 : 0.11)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(task.title). \(task.instruction) \(count) из \(task.threshold). \(reward)")
        .accessibilityIdentifier("xp.task." + task.rawValue)
    }
}

struct WeeklyView: View {
    let total: Int
    let day: Int
    let week: PracticeWeek?
    let practice: (PracticeDestination) -> Void

    static func range(_ monday: Int) -> String {
        guard let start = Daybook.date(monday) else { return "" }
        // Render the same civil labels across time zones, including year boundaries.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let end = calendar.date(byAdding: .day, value: 6, to: start) else { return "" }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.timeZone = .gmt
        formatter.dateFormat = calendar.isDate(start, equalTo: end, toGranularity: .year) ? "d MMMM" : "d MMMM yyyy"
        let left = formatter.string(from: start)
        formatter.dateFormat = "d MMMM yyyy"
        return left + " – " + formatter.string(from: end)
    }

    var body: some View {
        LevelCard(total: total, finished: week?.finished.count, compact: false)
            .accessibilityIdentifier("xp.level")
        if let week {
            Text("Задания недели").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(Self.range(week.monday)).font(.subheadline.bold()).foregroundStyle(Color.practiceHint)
                .accessibilityIdentifier("xp.range")
            ForEach(week.tasks, id: \.self) { task in
                TaskRow(task: task, progress: week.count(task))
            }
            if week.finished.count == 3 {
                Label("Все три задания выполнены!", systemImage: "checkmark.seal.fill")
                    .font(.headline).foregroundStyle(Color.practiceAccent)
            }
            Text("Новые задания появятся в понедельник. Бонусы начисляются автоматически, накопленный опыт остаётся.")
                .font(.subheadline).foregroundStyle(Color.practiceHint)
            Button("К практике на сегодня") { practice(.today) }
                .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("xp.today")
            Button("Выбрать урок") { practice(.lessons) }.accessibilityIdentifier("xp.lessons")
            VStack(alignment: .leading, spacing: 10) {
                Text("Как заработать опыт").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text("Базовые XP сегодня · \(week.rounds(on: day) * XPRules.round) из \(XPRules.dailyLimit * XPRules.round) XP")
                    .font(.headline).foregroundStyle(Color.practiceAccent)
                Text("+\(XPRules.round) XP за каждый из первых трёх завершённых раундов дня.")
                Text("+\(XPRules.goal) XP за выполнение дневной цели.")
                Text("+\(XPRules.task) XP за каждое задание недели.")
                Text("Усилитель из серебряного сундука удваивает только базовые XP за раунды. Бонус за удвоение за неделю · \(week.boostedRounds * XPRules.round) XP.")
                Text("Каждые \(XPRules.levelStep) XP открывают новый уровень. Ошибки не уменьшают опыт.")
                Text("Опыт учитывает занятия с момента обновления практики. Уровень показывает объём практики и не оценивает владение РЖЯ.")
                    .font(.subheadline).foregroundStyle(Color.practiceHint)
            }.practiceCard()
        } else {
            Label("В памяти есть занятия с более поздней датой. Проверьте дату устройства. Начисление XP и недельные задания приостановлены.",
                  systemImage: "calendar.badge.exclamationmark").practiceCard()
        }
    }
}

enum PracticeDestination { case today, lessons }

struct XPRecap: View {
    let reward: XPReceipt
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if reward.clockBehind {
                Text("Дата раньше последнего занятия. XP и задания недели не изменились.")
            } else {
                if reward.awarded > 0 {
                    HStack(spacing: 12) {
                        LevelStar().frame(width: 50, height: 50)
                            .scaleEffect(reduceMotion || revealed ? 1 : 0.75)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("+\(reward.awarded) XP").font(.title2.bold()).foregroundStyle(Color.practiceAccent)
                                .accessibilityIdentifier("xp.awarded")
                            Text(reward.advanced ? "Новый уровень · \(reward.level)" :
                                 "Уровень \(reward.level) · всего \(reward.total) XP").font(.headline)
                        }
                    }
                    if reward.round > 0 { Text("Раунд · +\(reward.round) XP") }
                    if reward.boost > 0 {
                        HStack(spacing: 5) {
                            Image(systemName: "bolt.fill").accessibilityHidden(true)
                            Text("Удвоение · +\(reward.boost) XP").accessibilityIdentifier("quests.boostXP")
                        }.font(.subheadline.bold()).foregroundStyle(Color.practiceAccent)
                    }
                    if reward.goal > 0 || !reward.completed.isEmpty {
                        if reward.goal > 0 { Text("Цель дня · +\(reward.goal) XP") }
                        ForEach(reward.completed, id: \.self) { task in
                            Label("\(task.title) · +\(XPRules.task) XP", systemImage: "checkmark.seal.fill")
                                .font(.subheadline.bold()).foregroundStyle(task.tint)
                        }
                    }
                }
                if reward.round == 0 {
                    Text("Все \(XPRules.dailyLimit * XPRules.round) базовых XP за день занятия уже получены. Занятие сохранено.")
                        .accessibilityIdentifier("xp.limit")
                }
            }
        }
        .font(.subheadline)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.35)) { revealed = true }
        }
        Divider()
    }
}
