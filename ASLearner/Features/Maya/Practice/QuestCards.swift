import SwiftUI

extension DailyQuest {
    var title: String {
        switch self {
        case .first: "Завершите один раунд"
        case .twoRounds: "Завершите два раунда"
        case .threeRounds: "Завершите три раунда"
        case .twoSigns: "Потренируйте два разных жеста"
        case .threeSigns: "Потренируйте три разных жеста"
        case .lesson: "Пройдите задание из урока"
        case .twoLessons: "Потренируйте жесты из двух разных уроков"
        case .revisit: "Вернитесь к тому же жесту в другом раунде"
        case .setOrLessons: "Пройдите подборку дня или два задания из уроков"
        }
    }

    var symbol: String {
        switch self {
        case .first: "flag.fill"
        case .twoRounds, .threeRounds: "circle.grid.2x2.fill"
        case .twoSigns, .threeSigns: "hand.raised.fill"
        case .lesson, .twoLessons: "books.vertical.fill"
        case .revisit: "arrow.triangle.2.circlepath"
        case .setOrLessons: "sun.max.fill"
        }
    }
}

extension QuestChest {
    var name: String {
        switch self {
        case .bronze: "Бронзовый сундук"
        case .silver: "Серебряный сундук"
        case .gold: "Золотой сундук"
        }
    }
    var largeTextName: String {
        switch self {
        case .bronze: "Сундук из бронзы"
        case .silver: "Сундук из серебра"
        case .gold: "Сундук из золота"
        }
    }
    var prize: String {
        self == .silver ? "×2 XP" : "+" + coinReward
    }
    var coinReward: String { "\(coins) монеты" }
    var reward: String { self == .silver ? "×2 за раунды на \(QuestState.minutes) минут" : coinReward }
}

private let questTeal = Color(red: 0.0, green: 0.39, blue: 0.32)

func questTime(_ end: Date) -> String {
    end.formatted(.dateTime.locale(Locale(identifier: "ru_RU")).hour().minute().second())
}

/// Reuse the same status in Rewards, Goals and the summary of a saved round.
struct QuestEntry: View {
    let memory: PracticeMemory
    var receipt: QuestReceipt?
    let show: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let board = memory.questBoard(at: .now)
            let progress = board?.progress
            let open = progress?.available.first
            let count = progress?.finished ?? 0
            let headline = open == nil ? "Задания дня" : "Открыть сундук"
            Button(action: show) {
                HStack(spacing: 9) {
                    if !size.isAccessibilitySize {
                        QuestChestArt(tier: open?.rawValue ?? min(3, count + 1), opened: count == 3 && open == nil)
                            .frame(width: 46, height: 46)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(headline).font(.headline).foregroundStyle(Color.practiceAccent)
                        if let board {
                            if let receipt, receipt.day == board.progress.day, open != nil {
                                Text("Доступно сундуков · \(board.progress.available.count)").font(.subheadline.bold())
                            }
                            Text("Выполнено · \(count) из 3").font(.subheadline).foregroundStyle(Color.practiceHint)
                            if let end = board.until {
                                let caption = board.remainingRounds > 0 ? "×2 за раунды до " : "Лимит XP за раунды · таймер до "
                                Label(caption + questTime(end), systemImage: "bolt.fill")
                                    .font(.subheadline.bold()).foregroundStyle(Color.practiceAccent)
                            } else if board.reserve > 0 {
                                Text("Усилители ×2 · \(board.reserve)").font(.subheadline.bold())
                                    .foregroundStyle(Color.practiceAccent)
                            }
                        } else {
                            Text("Проверьте дату и время").font(.subheadline).foregroundStyle(Color.practiceHint)
                        }
                    }.fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.headline).foregroundStyle(Color.practiceAccent)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(.white, in: RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).stroke(Color.practiceAccent.opacity(0.18)) }
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain).accessibilityIdentifier(receipt == nil ? "quests.open" : "quests.receipt")
        }
    }
}

struct ChestTrack: View {
    let day: QuestDay
    let show: (QuestChest) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let layout = size >= .xxLarge ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 7))
        VStack(alignment: .leading, spacing: 12) {
            Text(day.finished == 3 ? "Все задания выполнены!" : "Выполнено · \(day.finished) из 3")
                .font(.title3.bold()).accessibilityIdentifier("quests.progress")
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(i < day.finished ? Color.mayaTeal : LiquidGlassTheme.accent.opacity(0.22))
                }
            }.frame(height: 8).accessibilityHidden(true)
            layout {
                ForEach(QuestChest.allCases) { tier in
                    chest(tier)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                if day.finished == 3 && day.available.isEmpty {
                    Text("Все награды получены.")
                    Text("В полночь появятся новые задания.")
                } else {
                    Text("За каждое задание даём сундук.").fixedSize(horizontal: false, vertical: true)
                    Text("Заберите награды до полуночи.").fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.callout).foregroundStyle(Color.practiceHint).lineSpacing(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("quests.instructions")
        }
        .practiceCard(padding: 15, radius: 26)
    }

    private func chest(_ tier: QuestChest) -> some View {
        let opened = day.claimed(tier)
        let ready = day.unlocked(tier) && !opened
        let status = opened ? "Получено" : ready ? "Забрать" : "Закрыто"
        let symbol = opened ? "checkmark.circle.fill" : ready ? "sparkles" : "lock.fill"
        let layout = size >= .xxLarge ? AnyLayout(HStackLayout(spacing: 9)) : AnyLayout(VStackLayout(spacing: 4))
        return Button { show(tier) } label: {
            layout {
                QuestChestArt(tier: tier.rawValue, opened: opened)
                    .aspectRatio(1, contentMode: .fit).frame(maxWidth: 82, maxHeight: 82)
                VStack(spacing: 4) {
                    Text(tier.prize).font(.footnote.bold()).monospacedDigit()
                    HStack(spacing: 3) {
                        if size <= .large { Image(systemName: symbol) }
                        Text(status)
                    }.font(.caption.bold())
                }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(ready ? Color(red: 0.26, green: 0.13, blue: 0.02) : .practiceHint)
            .frame(maxWidth: .infinity, minHeight: 54).padding(.horizontal, 3).padding(.vertical, 9)
            .background(ready ? Color(red: 1, green: 0.88, blue: 0.57) : LiquidGlassTheme.accent.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tier.name). \(tier.reward). \(status)")
        .accessibilityIdentifier("quests.chest.\(tier.rawValue)")
    }
}

struct QuestList: View {
    let day: QuestDay
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(day.tasks, id: \.self) { task in
                if task != .first { Divider() }
                let count = day.count(task)
                let done = count == task.target
                let tint = done ? questTeal : Color.practiceAccent
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 9)) :
                                                        AnyLayout(HStackLayout(spacing: 12))
                layout {
                    Image(systemName: done ? "checkmark.circle.fill" : task.symbol)
                        .font(.title3.bold()).foregroundStyle(tint)
                        .frame(width: 40, height: 40).background(tint.opacity(0.09), in: Circle())
                    VStack(alignment: .leading, spacing: 7) {
                        Text(task.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            ProgressView(value: Double(count), total: Double(task.target)).tint(tint)
                            Text(done ? "Готово" : "\(count) из \(task.target)")
                                .font(.caption.bold()).monospacedDigit().foregroundStyle(tint)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(task.title + (done ? ". Выполнено." : ". \(count) из \(task.target)."))
                .accessibilityIdentifier("quests.task." + task.rawValue)
            }
        }.practiceCard()
    }
}

struct QuestReveal: View {
    let tier: QuestChest
    let opened: Bool
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        QuestChestArt(tier: tier.rawValue, opened: opened)
            .frame(width: 152, height: 152).frame(maxWidth: .infinity)
            .scaleEffect(!opened || reduce || appeared ? 1 : 0.76)
            .onAppear {
                if opened && !reduce { withAnimation(.spring(duration: 0.45, bounce: 0.4)) { appeared = true } }
            }
    }
}
