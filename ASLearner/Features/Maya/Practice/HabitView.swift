import SwiftUI

private func dayCount(_ n: Int) -> String {
    let unit: String
    switch n % 100 {
    case 11...14: unit = "дней"
    default:
        switch n % 10 {
        case 1: unit = "день"
        case 2...4: unit = "дня"
        default: unit = "дней"
        }
    }
    return "\(n) \(unit)"
}

private func roundCount(_ n: Int) -> String { n == 1 ? "1 раунд" : "\(n) раунда" }

private struct GoalMeter: View {
    let themed: Bool
    let rounds: Int
    let goal: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(rounds >= goal ? "Цель выполнена" : "Цель на сегодня",
                  systemImage: rounds >= goal ? "checkmark.circle.fill" : "target")
                .font(.headline)
            HStack(spacing: 5) {
                ForEach(0..<goal, id: \.self) { i in
                    Capsule().fill(i < rounds
                        ? (themed ? LiquidGlassTheme.warning : Color.mayaTeal)
                        : (themed ? Color.white.opacity(0.26) : LiquidGlassTheme.accent.opacity(0.24)))
                }
            }.frame(height: 10)
            Text("Раунды · \(rounds) из \(goal)").font(.subheadline.bold()).monospacedDigit()
        }.accessibilityElement(children: .combine)
    }
}

struct HabitBanner: View {
    let state: HabitState
    let experience: ExperienceState
    let book: Daybook
    let today: Int
    let shop: ShopState?
    var compact = true
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let themed = (shop?.theme ?? .classic) != .classic
        let row = book.days.first { $0.id == today }
        let pending = shop?.pending(book: book, day: today) ?? []
        let streak = state.streak.current(book: book, today: today, pending: pending)
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                              : AnyLayout(HStackLayout(spacing: 18))
        VStack(alignment: .leading, spacing: 14) {
            if compact {
                HStack {
                    Text("Цели и достижения").font(.title3.bold())
                    Spacer()
                    Image(systemName: "chevron.right").font(.headline)
                }
            }
            if !book.canTrack(today) {
                Text("Проверьте дату устройства. Этот день вне календаря, сохранить занятие не получится.").bold()
            } else if let row, row.goal == nil {
                Text((book.days.last?.id ?? today) > today ?
                     "Цель вступит в силу в первый день без записей." : "Первая цель начнёт действовать завтра.").bold()
                Text(roundCount(state.target) + " в день").font(.subheadline.bold())
            } else {
                GoalMeter(themed: themed, rounds: row?.rounds ?? 0, goal: row?.goal ?? state.target)
            }
            if !pending.isEmpty {
                Label("Чтобы сохранить серию, завершите раунд сегодня. Заморозок потребуется · \(pending.count)",
                      systemImage: "snowflake").font(.subheadline.bold())
            }
            if compact {
                Label("Уровень \(experience.level) · \(experience.total) XP", systemImage: "star.fill")
                    .font(.headline).foregroundStyle(themed ? Color(red: 1, green: 0.88, blue: 0.52) : .practiceAccent)
                layout {
                    Label(dayCount(streak), systemImage: "flame.fill").accessibilityLabel("Серия · " + dayCount(streak))
                    Label("\(state.total) из \(Trophy.allCases.count)", systemImage: "trophy.fill")
                        .accessibilityLabel("Достижения · \(state.total) из \(Trophy.allCases.count)")
                }.font(.headline).symbolRenderingMode(.monochrome)
            }
        }
        .foregroundStyle(themed ? Color.white : LiquidGlassTheme.foreground)
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if themed {
                RewardBackdrop(theme: shop?.theme ?? .classic).clipShape(RoundedRectangle(cornerRadius: 26))
            } else {
                Color.clear.practiceSurface(radius: 26)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct HabitCenter: View {
    let memory: PracticeMemory
    let practice: (PracticeDestination) -> Void
    let leave: () -> Void
    private enum Page: Hashable { case overview, goal, awards, week }
    @State private var page = Page.overview
    @State private var league = false
    @State private var shop = false
    @State private var quests = false
    @State private var season = false
    @State private var proposed = 1
    @State private var generation: UUID?
    @State private var problem = false
    @Environment(\.scenePhase) private var phase

    private var title: String {
        switch page {
        case .overview: "Цели и достижения"
        case .goal: "Ежедневная цель"
        case .awards: "Достижения"
        case .week: "Опыт и задания"
        }
    }

    private func back() {
        if page == .overview { leave() } else { page = .overview }
    }

    var body: some View {
        if quests || season {
            QuestCenter(memory: memory, practice: practice, monthFirst: season) { quests = false; season = false }
        } else if shop {
            ShopCenter(memory: memory, practice: practice) { shop = false }
        } else if league {
            LeagueCenter(memory: memory, practice: practice) { league = false }
        } else {
            content
        }
    }

    private var content: some View {
        MayaPage(allowsSplit: page == .overview && memory.history != nil) {
            VStack(alignment: .leading, spacing: 15) {
                PracticeHeading(title)
                if let state = memory.habits, let history = memory.history, let experience = memory.experience {
                    TimelineView(.everyMinute) { time in
                        if let day = ReviewSchedule.day(time.date, zone: .current) {
                            let row = history.book.days.first { $0.id == day }
                            let earlier = (history.book.days.last?.id ?? day) > day
                            let week = earlier ? nil : experience.display(on: day)
                            switch page {
                            case .overview:
                                MayaColumns(spacing: 15) {
                                    HabitBanner(state: state, experience: experience, book: history.book, today: day,
                                                shop: memory.shop, compact: false)
                                    if let frozen = row?.goal, frozen != state.target {
                                        Text((earlier ? "Для новых дней · " : "С завтрашнего дня · ") + roundCount(state.target)).bold()
                                            .accessibilityIdentifier("habit.tomorrow")
                                    }
                                    Button("Изменить цель") {
                                        proposed = state.target
                                        generation = memory.generation
                                        problem = false
                                        page = .goal
                                    }.accessibilityIdentifier("habit.edit")
                                    if let wallet = memory.shop {
                                        ShopEntry(wallet: wallet) { shop = true }
                                    }
                                    QuestEntry(memory: memory) { quests = true }
                                    SeasonEntry(memory: memory) { season = true }
                                } second: {
                                    Button { page = .week } label: {
                                        LevelCard(total: experience.total, finished: week?.finished.count, compact: true)
                                    }.buttonStyle(.plain).accessibilityIdentifier("xp.open")
                                    LeagueEntry(board: memory.leagueBoard(day: day)) { league = true }
                                    StreakCard(book: history.book, streak: state.streak, today: day,
                                               pending: memory.shop?.pending(book: history.book, day: day) ?? [])
                                    Button { page = .awards } label: {
                                        Label("Достижения · \(state.total) из \(Trophy.allCases.count)", systemImage: "trophy.fill")
                                    }.buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("habit.awards")
                                    Text("Дней с выполненной целью · \(state.goalsReached)").font(.headline)
                                    Text("Считаем завершённые раунды с включённой памятью. Награды отмечают практику и не оценивают владение РЖЯ.")
                                        .font(.subheadline).foregroundStyle(Color.practiceHint)
                                }
                            case .goal:
                                editor(started: row != nil, laterDates: earlier && (row != nil || !history.book.canTrack(day)))
                            case .awards: TrophyGallery(items: state.gallery(history))
                            case .week:
                                WeeklyView(total: experience.total, day: day, week: week, practice: practice)
                            }
                        }
                    }
                } else {
                    Text("Для доступа к целям включите память и календарь.")
                }
                Label("Черновик · Без оценки", systemImage: "info.circle")
                    .foregroundStyle(Color.practiceHint).font(.footnote.bold())
            }
        }
        .clipped().buttonStyle(PracticeButtonStyle()).id(page)
        .practiceBar(title, back: page == .goal ? "Отмена" : "Назад",
            id: "habit.back", action: back)
        .accessibilityAction(.escape, back)
    }

    @ViewBuilder private func editor(started: Bool, laterDates: Bool) -> some View {
        Text("Сколько раундов в день вам удобно завершать?").font(.title3.bold())
        Text("Подборка из пяти жестов, задание из урока и дополнительное повторение дают по одному раунду.")
        ForEach(1...3, id: \.self) { n in
            Button {
                proposed = n
            } label: {
                HStack {
                    Text(roundCount(n))
                    Spacer()
                    Image(systemName: proposed == n ? "checkmark.circle.fill" : "circle")
                }.padding(.horizontal, 8)
            }.buttonStyle(PracticeButtonStyle(primary: proposed == n))
                .accessibilityIdentifier("habit.choice.\(n)")
                .accessibilityAddTraits(proposed == n ? .isSelected : [])
        }
        Label(laterDates ? "Новая цель действует для новых дней. Дни с записями не изменятся." :
              started ? "Сегодня уже был раунд. Новая цель начнёт действовать завтра." :
                  "Новая цель начнёт действовать сегодня.", systemImage: "calendar")
            .font(.subheadline).foregroundStyle(Color.practiceHint)
        if problem { Text("Не удалось сохранить цель. Попробуйте ещё раз.").bold() }
        Button("Сохранить цель") {
            guard phase == .active, let generation else { return }
            do {
                try memory.setGoal(proposed, generation: generation)
                page = .overview
            } catch { problem = true }
        }.buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("habit.save")
    }
}

private struct StreakCard: View {
    let book: Daybook
    let streak: PracticeStreak
    let today: Int
    let pending: [Int]

    private var dates: [Int] {
        guard let end = Daybook.date(today) else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return (-6...0).compactMap { calendar.date(byAdding: .day, value: $0, to: end).map(Daybook.id) }
    }

    var body: some View {
        let covered = streak.coveredDays(in: book)
        let current = streak.current(book: book, today: today, pending: pending)
        let active = Set(book.days.map(\.id))
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text(current == 0 ? "Начните серию" : current == 1 ? "Первый день серии" : "Серия · " + dayCount(current))
                    .font(.title2.bold()).accessibilityIdentifier("habit.streak")
            } icon: {
                Image(systemName: "flame.fill").font(.title).foregroundStyle(.orange.gradient)
            }
            Text("Рекорд · " + dayCount(streak.best)).font(.headline)
            HStack(spacing: 2) {
                ForEach(dates, id: \.self) { day in
                    if let date = Daybook.date(day) {
                        let done = active.contains(day)
                        let frozen = covered.contains(day)
                        let reserved = pending.contains(day)
                        let note = done ? ", занятие было" : frozen ? ", серия сохранена заморозкой" :
                                   reserved ? ", заморозка ожидает занятия" : ", нет записи"
                        let style = Date.FormatStyle(timeZone: .gmt).locale(Locale(identifier: "ru_RU"))
                        VStack(spacing: 5) {
                            Text(date.formatted(style.weekday(.abbreviated))).font(.caption.bold())
                            Image(systemName: done ? "checkmark.circle.fill" : frozen ? "snowflake" :
                                  reserved ? "clock" : "circle")
                                .font(.title3).foregroundStyle(done ? Color.practiceAccent :
                                    frozen || reserved ? Color.freezeInk : Color.practiceHint)
                            Text("\(day % 100)").font(.caption.bold())
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                        .background(day == today ? Color.practiceAccent.opacity(0.12) : .clear, in: Capsule())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel((day == today ? "Сегодня, " : "") +
                            date.formatted(style.day().month(.wide)) + note)
                    }
                }
            }.dynamicTypeSize(...DynamicTypeSize.xLarge)
            Text((book.days.last?.id ?? today) > today ? "В календаре уже есть более поздние занятия. Проверьте дату устройства." :
                 active.contains(today) ? "Сегодняшний день в серии. Продолжайте завтра!" :
                 current > 0 ? "Завершите раунд сегодня, чтобы продолжить серию." : "Завершите первый раунд сегодня.")
                .font(.subheadline.bold())
            if !pending.isEmpty {
                Label("Заморозки спишутся после раунда · \(pending.count)", systemImage: "clock")
                    .foregroundStyle(Color.freezeInk).font(.subheadline.bold())
            }
            Text("Для серии достаточно одного раунда в день. Заморозка сохраняет серию при пропуске. В длину серии входят только дни с занятиями.")
                .foregroundStyle(Color.practiceHint).font(.subheadline)
        }.practiceCard()
    }
}

struct HabitCelebration: View {
    let receipt: HabitReceipt
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    @ViewBuilder private var rewards: some View {
        if let xp = receipt.xp {
            Label("+\(xp.awarded) XP", systemImage: "star.fill")
                .font(.headline).foregroundStyle(Color.practiceAccent)
                .accessibilityIdentifier("habit.delta")
        }
        if let shop = receipt.shop, shop.earned > 0 {
            Label("+" + coins(shop.earned), systemImage: "circle.hexagongrid.fill")
                .font(.headline).foregroundStyle(Color.coinInk)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { rewards }.fixedSize()
                VStack(alignment: .leading, spacing: 8) { rewards }
            }
            if let target = receipt.target {
                Label(receipt.reached ? "Цель дня выполнена!" : receipt.rounds > target ? "Сверх цели" : "К цели дня",
                      systemImage: receipt.rounds >= target ? "checkmark.circle.fill" : "target")
                    .font(.title3.bold()).foregroundStyle(Color.practiceAccent)
                Text("Раунды · \(receipt.rounds) из \(target)").font(.headline)
            } else {
                Text("В этот день цель ещё не была задана.").font(.headline)
            }
            if receipt.firstToday {
                Label("Серия · " + dayCount(receipt.streak), systemImage: "flame.fill").font(.headline)
            }
            if receipt.shop != nil || receipt.xp != nil || receipt.league != nil {
                DisclosureGroup("Как начислены награды") {
                    VStack(alignment: .leading, spacing: 12) {
                        if let xp = receipt.xp { XPRecap(reward: xp) }
                        if let shop = receipt.shop { ShopRecap(receipt: shop) }
                        if let league = receipt.league { LeagueRecap(receipt: league) }
                    }
                    .padding(.top, 8)
                }
                .tint(Color.practiceAccent)
                .accessibilityIdentifier("habit.breakdown")
            }
            ForEach(receipt.newAwards, id: \.self) { trophy in
                HStack(spacing: 12) {
                    TrophySeal(trophy: trophy, earned: true).frame(width: 46, height: 46)
                        .scaleEffect(reduceMotion || revealed ? 1 : 0.8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Новое достижение").font(.caption.bold()).foregroundStyle(Color.practiceHint)
                        Text(trophy.title).font(.headline)
                    }
                }.accessibilityElement(children: .combine)
            }
        }
        .practiceCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("habit.receipt")
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.38)) { revealed = true }
        }
    }
}
