import SwiftUI

/// Only deliberate links preserve a return destination. A tab tap starts at its root.
struct MayaHubPath: Equatable {
    enum Section: Hashable {
        case today, mistakes, progress, rewards
        var backTitle: String {
            switch self {
            case .today: "К практике на сегодня"
            case .mistakes: "К разбору"
            case .progress: "К прогрессу"
            case .rewards: "К наградам"
            }
        }
    }

    enum Detail: Hashable { case memory, habits, league, shop, quests, season }

    enum MapTrigger: Hashable { case row, extra, more }
    private(set) var mapReturn: MapTrigger?
    private(set) var section: Section
    private(set) var origin: Section?
    var details: [Detail] = []

    init(_ section: Section) { self.section = section }

    mutating func select(_ target: Section, shortcut: Bool = false) {
        details.removeAll()
        mapReturn = nil
        if shortcut && target == section { return }
        origin = shortcut && target != origin ? section : nil
        section = target
    }

    func returningFromMap(to trigger: MapTrigger?) -> Self {
        var root = self
        root.mapReturn = trigger
        root.details.removeAll()
        return root
    }

    mutating func back() -> Bool {
        if !details.isEmpty {
            details.removeLast()
        } else if let origin {
            select(origin)
        } else {
            return false
        }
        return true
    }
}

struct DailyHome: View {
    typealias Landing = MayaHubPath.Section
    let content: PracticeContent
    let memory: PracticeMemory
    let backTitle: String
    let leave: () -> Void
    let chooseLesson: (MayaHubPath) -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type
    @State private var active: MayaPracticeSession?
    @State private var path: MayaHubPath
    @State private var problem: String?

    init(content: PracticeContent, memory: PracticeMemory, path: MayaHubPath, backTitle: String,
         leave: @escaping () -> Void, chooseLesson: @escaping (MayaHubPath) -> Void) {
        self.content = content
        self.memory = memory
        self.backTitle = backTitle
        self.leave = leave
        self.chooseLesson = chooseLesson
        _path = State(initialValue: path)
    }

    private func openMap(_ trigger: MayaHubPath.MapTrigger) {
        guard phase == .active, active == nil, path.details.isEmpty else { return }
        chooseLesson(path.returningFromMap(to: trigger))
    }

    private var returnTitle: String { path.origin?.backTitle ?? backTitle }

    var body: some View {
        if let active {
            NavigationStack {
                PracticeRoom(daily: active) { self.active = nil }
            }
            .environment(memory)
        } else {
            TabView(selection: Binding(get: { path.section }, set: { select($0) })) {
                Tab("Сегодня", systemImage: "sun.max", value: Landing.today) { section(.today) }
                Tab("Ошибки", systemImage: "arrow.triangle.2.circlepath", value: Landing.mistakes) { section(.mistakes) }
                Tab("Прогресс", systemImage: "chart.bar", value: Landing.progress) { section(.progress) }
                Tab("Награды", systemImage: "trophy", value: Landing.rewards) { section(.rewards) }
            }
            .tabBarMinimizeBehavior(.never)
            .environment(\.mayaHubActions, MayaHubActions(atEntry: path.origin == nil,
                                                          mapReturn: path.mapReturn,
                                                          settings: { open(.memory) }, lessons: { openMap(.more) }))
        }
    }

    /// Do not mount learner content on preloaded tabs. Even an offscreen named example
    /// can otherwise count as assistance before a blind question.
    @ViewBuilder private func section(_ tab: Landing) -> some View {
        // A retained, empty stack can lose its navigation bar when a shortcut
        // changes tabs while popping a detail. Keep the whole stack with its root.
        if tab == path.section {
            NavigationStack(path: Binding(
                get: { path.section == tab ? path.details : [] },
                set: { if path.section == tab { path.details = $0 } }
            )) {
                ScrollViewReader { proxy in
                    root(tab)
                        .environment(\.mayaHubCovered, !path.details.isEmpty)
                        .task {
                            guard let target = path.mapReturn, target != .more, path.details.isEmpty else { return }
                            await Task.yield()
                            if !Task.isCancelled { proxy.scrollTo(target, anchor: .center) }
                        }
                }
                .navigationDestination(for: MayaHubPath.Detail.self) { page in
                    detail(page)
                        .environment(\.mayaHubCovered, false)
                        .navigationBarBackButtonHidden()
                }
            }
        }
    }

    @ViewBuilder private func root(_ tab: Landing) -> some View {
        switch tab {
        case .today: today
        case .mistakes:
            MistakeCenter(content: content, memory: memory, backTitle: returnTitle, hubRoot: true,
                          settings: { open(.memory) }, leave: back)
        case .progress:
            ProgressHub(content: content, memory: memory, backTitle: returnTitle,
                        practice: practice, settings: { open(.memory) }, leave: back)
        case .rewards: rewards
        }
    }

    @ViewBuilder private func detail(_ page: MayaHubPath.Detail) -> some View {
        switch page {
        case .memory:
            PracticeMemoryPage(content: content, memory: memory, backTitle: path.section.backTitle,
                               mistakes: { select(.mistakes, shortcut: true) }, back: back)
        case .quests, .season:
            QuestCenter(memory: memory, practice: practice, monthFirst: page == .season, leave: back)
        case .shop:
            ShopCenter(memory: memory, practice: practice, leave: back)
        case .league:
            LeagueCenter(memory: memory, practice: practice, leave: back)
        case .habits:
            HabitCenter(memory: memory, practice: practice, leave: back)
        }
    }

    private var today: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PracticeHeading("Практика на сегодня")
                if let problem, path.details.isEmpty {
                    Label(problem, systemImage: "exclamationmark.triangle").font(.headline)
                }
                TimelineView(.everyMinute) { context in
                    plan(at: context.date)
                }
                Text("Ещё потренироваться").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                PracticeLink(icon: "map.fill", title: "Карта уроков",
                            detail: "10 уроков · 12 видов заданий", color: .mayaTeal) { openMap(.row) }
                    .accessibilityIdentifier("daily.map")
                    .modifier(PracticeMapTrigger(target: .row))
                MistakeEntry(memory: memory) { select(.mistakes, shortcut: true) }
                if memory.enabled {
                    PracticeLink(icon: "chart.bar.fill", title: "Мой прогресс",
                                detail: "Календарь, уроки и рекомендации") { select(.progress, shortcut: true) }
                        .accessibilityIdentifier("daily.progress")
                }
                memoryEntry
                Text("Практика с Майей · 1.12").font(.footnote).foregroundStyle(Color.practiceHint)
            }
            .frame(maxWidth: 540, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PracticeButtonStyle())
        .practiceBar("Практика на сегодня", back: returnTitle, id: "maya.return", root: true, action: back)
        .accessibilityAction(.escape, back)
    }

    private var rewards: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PracticeHeading("Награды")
                if let state = memory.habits, let history = memory.history, let experience = memory.experience {
                    TimelineView(.everyMinute) { context in
                        if let day = ReviewSchedule.day(context.date, zone: .current) {
                            Button { open(.habits) } label: {
                                HabitBanner(state: state, experience: experience, book: history.book, today: day, shop: memory.shop)
                            }.buttonStyle(.plain).accessibilityIdentifier("habit.open")
                            if let wallet = memory.shop { ShopEntry(wallet: wallet) { open(.shop) } }
                            Text("Задания и испытания").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            QuestEntry(memory: memory) { open(.quests) }
                            SeasonEntry(memory: memory) { open(.season) }
                            LeagueEntry(board: memory.leagueBoard(day: day)) { open(.league) }
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        PracticeIcon(symbol: "trophy.fill", color: .mayaAmber, size: 54)
                        Text(memory.broken ? "Награды недоступны" :
                             memory.paused ? "Награды на паузе" : "Награды за практику").font(.title2.bold())
                        if memory.broken {
                            Text("Не удалось открыть память практики. Сохранённые записи остались без изменений.")
                            Button("Проверить память") { open(.memory) }
                                .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("rewards.memory")
                        } else if memory.scheduleOnly && memory.enabled {
                            Text("Добавьте календарь в разделе «Прогресс», чтобы получать награды за занятия.")
                            Button("К прогрессу") { select(.progress, shortcut: true) }
                                .buttonStyle(PracticeButtonStyle(primary: true))
                        } else {
                            Text(memory.paused ? "Включите память, чтобы вернуться к своим наградам." :
                                 "Сохраняйте занятия, чтобы выполнять задания, получать опыт и собирать значки.")
                            Button("Память практики") { open(.memory) }
                                .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("rewards.memory")
                        }
                    }.practiceCard()
                }
                PracticeNotice(text: "Награды практики не меняют прогресс курса")
            }
            .frame(maxWidth: 540, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PracticeButtonStyle())
        .practiceBar("Награды", back: returnTitle, id: "rewards.back", root: true, action: back)
        .accessibilityAction(.escape, back)
    }

    @ViewBuilder private var memoryEntry: some View {
        if memory.broken {
            MemoryRecovery(memory: memory)
        } else if !memory.persistent {
            Text("В режиме предпросмотра память отключена.")
        } else {
            PracticeLink(icon: "clock.arrow.circlepath", title: "Память практики",
                        detail: memory.enabled ? "Включена · Расписание повторений" :
                            memory.paused ? "На паузе · Управление данными" : "Выключена · Настроить повторения") {
                open(.memory)
            }.accessibilityIdentifier("daily.settings")
            if !memory.enabled && !memory.paused {
                MemoryIntro()
                MemoryRetention()
                Button("Включить память и начать") { start(save: true) }
                    .accessibilityIdentifier("daily.enable")
            }
        }
    }

    private func open(_ page: MayaHubPath.Detail) {
        guard phase == .active, active == nil, path.details.isEmpty else { return }
        problem = nil
        path.details.append(page)
    }

    private func select(_ tab: Landing, shortcut: Bool = false) {
        guard phase == .active, active == nil else { return }
        problem = nil
        path.select(tab, shortcut: shortcut)
    }

    private func back() {
        problem = nil
        if !path.back() { leave() }
    }

    private func practice(_ destination: PracticeDestination) {
        guard phase == .active, active == nil else { return }
        switch destination {
        case .today: select(.today, shortcut: true)
        case .lessons:
            chooseLesson(path.returningFromMap(to: path.section == .progress && path.details.isEmpty ? .row : nil))
        }
    }

    private func update(_ message: String, action: () throws -> Void) {
        guard phase == .active else { return }
        do {
            try action()
            problem = nil
        } catch { problem = message }
    }

    private func start(save: Bool) {
        guard phase == .active, active == nil, path.details.isEmpty else { return }
        update("Не удалось включить память. Попробуйте ещё раз или занимайтесь без сохранения.") {
            if save && !memory.enabled { try memory.setEnabled(true) }
            let now = Date.now
            guard !memory.schedule.done(on: now) else { return }
            active = MayaPracticeSession(content: content, schedule: memory.schedule,
                                     generation: save ? memory.generation : nil, now: now)
        }
    }

    @ViewBuilder private func plan(at now: Date) -> some View {
        let schedule = memory.schedule
        let done = schedule.done(on: now)
        let cards = schedule.plan(at: now)
        let fresh = cards.filter { schedule.records[$0] == nil }.count
        let count = schedule.records.count
        let remaining = schedule.outstanding(at: now).count
        let next = schedule.records.values.map(\.due).filter { !done || $0 > now }.min()
        let date = now.formatted(.dateTime.locale(Locale(identifier: "ru_RU")).weekday(.wide).day().month(.wide))
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(date.prefix(1).uppercased() + date.dropFirst())
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.practiceAccent)
                    Text(done ? "Подборка пройдена" : "5 жестов с Майей")
                        .font(.title.bold()).accessibilityAddTraits(.isHeader)
                        .lineLimit(type <= .large && !done ? 1 : nil)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if type < .xxLarge {
                    Image(systemName: done ? "checkmark.seal.fill" : "sun.max.fill")
                        .font(.system(size: 36, weight: .medium))
                        .foregroundStyle(done ? Color.mayaTeal : LiquidGlassTheme.secondaryAccent)
                        .frame(width: 54, height: 54)
                        .background((done ? Color.mayaTeal : LiquidGlassTheme.warning).opacity(0.13), in: Circle())
                        .accessibilityHidden(true)
                }
            }
            if done {
                if let date = schedule.nextDay() {
                    Text("Следующая подборка · " + date.formatted(.dateTime.locale(Locale(identifier: "ru_RU")).day().month(.wide)))
                        .font(.subheadline).foregroundStyle(Color.practiceHint)
                }
                if remaining > 0 {
                    let count = min(remaining, 5)
                    let unit = count == 1 ? "жест" : count == 5 ? "жестов" : "жеста"
                    Button("Повторить \(count) \(unit)") {
                        guard phase == .active, active == nil, path.details.isEmpty, memory.enabled else { return }
                        active = MayaPracticeSession.extraReview(content: content, schedule: memory.schedule,
                                                               generation: memory.generation, now: .now)
                    }.buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("daily.review")
                    Text("Дополнительный раунд не изменит отметку за день.").font(.subheadline)
                } else {
                    Button("Дополнительная практика") { openMap(.extra) }
                        .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("daily.extra")
                        .modifier(PracticeMapTrigger(target: .extra))
                }
            } else {
                let labels = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                                       : AnyLayout(HStackLayout(spacing: 18))
                labels {
                    if fresh == 5 {
                        Label("Знакомимся с новыми жестами", systemImage: "sparkles").foregroundStyle(Color.mayaTeal)
                    } else if fresh == 0 {
                        Label("Повторяем знакомые жесты", systemImage: "arrow.clockwise").foregroundStyle(Color.practiceAccent)
                    } else {
                        Label("Новые · \(fresh)", systemImage: "sparkles").foregroundStyle(Color.mayaTeal)
                        Label("Повторение · \(5 - fresh)", systemImage: "arrow.clockwise").foregroundStyle(Color.practiceAccent)
                    }
                }
                .font(.subheadline.bold()).monospacedDigit()
                if memory.enabled {
                    Button("Начать занятие") { start(save: true) }
                        .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("daily.start")
                } else {
                    Button("Заниматься без сохранения") { start(save: false) }
                        .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("daily.transient")
                }
            }
            if memory.enabled {
                Text("В расписании · \(count) из 50").font(.subheadline.weight(.semibold))
                ProgressView(value: Double(count), total: 50).accessibilityHidden(true)
                if remaining > 0 {
                    Text("Пора повторить · \(remaining)").font(.subheadline.bold())
                } else if let next {
                    Text(next <= now ? "Есть жесты для повторения" : "Ближайший повтор · " + next.reviewText)
                        .font(.subheadline).foregroundStyle(Color.practiceHint)
                } else if !done {
                    Text("Расписание обновится в конце занятия.").font(.subheadline).foregroundStyle(Color.practiceHint)
                }
            } else if memory.broken {
                Text("Память недоступна. Занятие не изменит прежние записи.")
                    .font(.subheadline).foregroundStyle(Color.practiceHint)
            } else if memory.paused {
                Text("Память на паузе. Чтобы вернуться к расписанию, включите её.")
                    .font(.subheadline).foregroundStyle(Color.practiceHint)
                Button("Возобновить подбор повторов") {
                    update("Не удалось включить память.") { try memory.setEnabled(true) }
                }
            } else {
                Text("Смотрите на движение рук. После ответа Майя покажет значение жеста.")
                    .font(.subheadline).foregroundStyle(Color.practiceHint)
            }
            PracticeNotice(text: "Черновик · Примеры ждут проверки специалистом РЖЯ")
        }.practiceCard(padding: 18, radius: 26)
    }


}

extension Date {
    var reviewText: String {
        formatted(.dateTime.locale(Locale(identifier: "ru_RU")).day().month(.abbreviated).hour().minute())
    }
}

extension ReviewSchedule.Entry {
    var caption: String {
        switch reason {
        case .request: "Вы выбрали повтор"
        case .doubt: "Были сомнения"
        case .difficulty: "Сложное задание"
        case .miss: "Значение не совпало"
        case .study: "Знакомство с жестом"
        case .match: "Значение совпало"
        }
    }

    func when(at now: Date) -> String {
        due > now ? due.reviewText :
            availableForExtra(at: now) ? "Пора повторить" : "Вернёмся в другой день"
    }
}

struct ReviewDetail: View {
    let content: PracticeContent
    let key: CardKey
    let entry: ReviewSchedule.Entry?

    var result: ReviewSignal?

    @ViewBuilder private func feedback(_ signal: ReviewSignal) -> some View {
        switch signal {
        case .match: Label("Совпало", systemImage: "checkmark.circle.fill").foregroundStyle(Color.mayaTeal)
        case .miss: Label("Разошлись с примером", systemImage: "arrow.triangle.2.circlepath")
        case .doubt: Label("Есть сомнения", systemImage: "questionmark.bubble")
        case .difficulty, .request: Label("Стоит повторить", systemImage: "arrow.clockwise")
        case .study: Label("Посмотрели пример", systemImage: "play.circle")
        }
    }

    var body: some View {
        let lesson = content.lessons[key.lesson]
        VStack(alignment: .leading, spacing: 5) {
            Text(lesson.title).font(.subheadline.bold()).foregroundStyle(Color.practiceAccent)
            Text(lesson.signs[key.sign].label).font(.headline)
            if let result {
                feedback(result).font(.subheadline.bold()).foregroundStyle(Color.mayaAmber)
            }
            if let entry {
                Text(entry.caption + " · " + entry.when(at: .now)).font(.subheadline).foregroundStyle(Color.practiceHint)
            }
        }.practiceCard().accessibilityElement(children: .combine)
    }
}
