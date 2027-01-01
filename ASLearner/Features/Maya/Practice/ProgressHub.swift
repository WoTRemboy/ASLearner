import SwiftUI

struct ProgressHub: View {
    enum Page: Hashable { case overview, calendar, lesson(Int) }
    let content: PracticeContent
    let memory: PracticeMemory
    let backTitle: String
    let practice: (PracticeDestination) -> Void
    let settings: () -> Void
    let leave: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var page = Page.overview
    @State private var playing: MayaPracticeSession?
    @State private var habits = false
    @State private var reviewing = false
    @State private var upgradeFailed = false
    @AccessibilityFocusState private var signsFocused: Bool
    @Environment(\.dynamicTypeSize) private var size
    private let teal = Color.mayaTeal

    private var title: String {
        switch page {
        case .overview: "Прогресс практики"
        case .calendar: "Календарь занятий"
        case .lesson(let i): content.lessons[i].title
        }
    }

    private func back() {
        if page == .overview { leave() } else { page = .overview }
    }

    var body: some View {
        if let playing {
            PracticeRoom(daily: playing, fromProgress: true) { self.playing = nil }
                .environment(memory)
        } else if reviewing {
            MistakeCenter(content: content, memory: memory, settings: settings) { reviewing = false }
        } else if habits {
            HabitCenter(memory: memory, practice: { destination in
                habits = false
                practice(destination)
            }) { habits = false }
        } else {
            MayaPage(allowsSplit: memory.enabled) {
                VStack(alignment: .leading, spacing: 15) {
                    PracticeHeading(title)
                    if memory.enabled {
                        TimelineView(.everyMinute) { time in
                            let model = ProgressModel(schedule: memory.schedule, history: memory.history, now: time.date)
                            switch page {
                            case .overview: overview(model)
                            case .calendar:
                                if let history = model.history,
                                   let day = ReviewSchedule.day(time.date, zone: .current) {
                                    ActivityCalendar(book: history.book, today: day,
                                        protected: memory.habits?.streak.coveredDays(in: history.book) ?? [],
                                        pending: memory.shop?.pending(book: history.book, day: day) ?? [])
                                    Text("В календаре до 366 последних дней с занятиями. Более ранние записи могут отсутствовать.")
                                        .font(.footnote).foregroundStyle(Color.practiceHint)
                                } else { upgrade }
                            case .lesson(let i): lesson(i, model)
                            }
                        }
                    } else {
                        unavailable
                        mapLink
                    }
                    Label("Черновик · Без оценки", systemImage: "info.circle")
                        .foregroundStyle(Color.practiceHint).font(.footnote.bold())
                }
            }
            .clipped().buttonStyle(PracticeButtonStyle()).id(page)
            .practiceBar(title, back: page == .overview ? backTitle : "К прогрессу",
                id: "progress.back", root: page == .overview, action: back)
            .accessibilityAction(.escape, back)
        }
    }

    private var mapLink: some View {
        PracticeLink(icon: "map.fill", title: "Карта уроков", detail: "Все темы и задания", color: .mayaTeal) {
            practice(.lessons)
        }.accessibilityIdentifier("progress.map")
        .modifier(PracticeMapTrigger(target: .row))
    }

    private var unavailable: some View {
        VStack(alignment: .leading, spacing: 12) {
            PracticeIcon(symbol: "chart.bar.fill", size: 54)
            Text(memory.broken ? "Память недоступна" :
                 memory.paused ? "Прогресс скрыт" : "Память выключена").font(.title2.bold())
            if !memory.persistent {
                Text("История недоступна в режиме предпросмотра.")
            } else {
                Text(memory.broken ? "Проверьте файл памяти. Записи остались без изменений." :
                     memory.paused ? "Включите память, чтобы вернуться к своим занятиям." :
                     "Включите память для прогресса по урокам, календаря, целей, опыта и рекомендаций на этом устройстве.")
                Button(memory.broken ? "Проверить память" : "Память практики", action: settings)
                    .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("progress.settings")
                Button("К практике на сегодня") { practice(.today) }
                    .accessibilityHint("Можно заниматься без сохранения").accessibilityIdentifier("progress.today")
            }
        }.practiceCard()
    }

    private var upgrade: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Добавить календарь?").font(.title3.bold())
            Text("Расписание останется. Начнём считать раунды по жестам и отмечать до 366 дней с занятиями. Появятся цели, награды, XP, задания дня и недели, испытания месяца, значки, рамки, сундуки, усилители, лиги с виртуальными соперниками, монеты и магазин. Из старой версии можно перенести только дату последней подборки.")
            Text("Для доступа к новым записям потребуется эта версия практики или более новая.")
                .font(.footnote).foregroundStyle(Color.practiceHint)
            if upgradeFailed { Text("Запись не удалась. Расписание не изменилось.").bold() }
            Button("Включить календарь и счётчики") {
                guard phase == .active, memory.enabled, memory.history == nil else { return }
                do { try memory.enableHistory() } catch { upgradeFailed = true }
            }.buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("progress.upgrade")
        }.practiceCard()
    }

    private func overview(_ model: ProgressModel) -> some View {
        MayaColumns(spacing: 15) {
            progressActions(model)
        } second: {
            if model.total == 0 {
                Text("Завершите первое занятие, чтобы увидеть прогресс.").foregroundStyle(Color.practiceHint)
            }
            suggestion(model.recommendation(content))
            if model.history != nil { MistakeEntry(memory: memory) { reviewing = true } }
            progressRows(model)
        }
    }

    @ViewBuilder private func progressActions(_ model: ProgressModel) -> some View {
        let count = model.total
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                              : AnyLayout(HStackLayout(spacing: 18))
        layout {
            ZStack {
                Circle().stroke(LiquidGlassTheme.accent.opacity(0.25), lineWidth: 8)
                Circle().trim(from: 0, to: CGFloat(count) / 50)
                    .stroke(Color.mayaTeal,
                            style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("\(count)").font(.largeTitle.bold())
                    Text("из 50").font(.footnote.bold())
                }.dynamicTypeSize(...DynamicTypeSize.xLarge)
            }.frame(width: 94, height: 94)
            VStack(alignment: .leading, spacing: 6) {
                Text("Жесты в работе").font(.title3.bold())
                Text("В расписании · \(model.schedule.records.count)")
                Text("Особое внимание · \(model.needsAttention)")
            }.font(.subheadline)
        }
        .practiceCard(padding: 20, radius: 26)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("В работе \(count) из 50 жестов. В расписании \(model.schedule.records.count). Требуют внимания \(model.needsAttention).")
        .accessibilityIdentifier("progress.coverage")
        mapLink
        PracticeLink(icon: "clock.arrow.circlepath", title: "Память практики",
                     detail: "Повторы и хранение данных", open: settings)
            .accessibilityIdentifier("progress.settings")
        if model.history == nil {
            upgrade
        } else {
            PracticeLink(icon: "calendar", title: "Календарь занятий",
                         detail: "Занятия и серии по дням", color: .mayaTeal) { page = .calendar }
                .accessibilityIdentifier("progress.calendar")
            PracticeLink(icon: "trophy.fill", title: "Цели и достижения",
                         detail: "Серия, опыт и награды", color: .mayaAmber) { habits = true }
                .accessibilityIdentifier("progress.habits")
        }
    }

    @ViewBuilder private func progressRows(_ model: ProgressModel) -> some View {
        Text("По урокам").font(.title2.bold()).accessibilityAddTraits(.isHeader)
        Text("Считаем каждый жест из завершённых раундов и расписания один раз.")
            .foregroundStyle(Color.practiceHint).font(.subheadline)
        ForEach(content.lessons.indices, id: \.self) { i in
            let n = model.coverage(i)
            Button {
                page = .lesson(i)
            } label: {
                let row = size.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 14))
                row {
                    Text(String(format: "%02d", i + 1)).font(.headline.monospacedDigit())
                        .foregroundStyle(Color.practiceAccent)
                    VStack(alignment: .leading, spacing: 9) {
                        Text(content.lessons[i].title).font(.headline).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 5) {
                            ForEach(0..<5, id: \.self) { position in
                                Capsule().fill(position < n ? teal : Color.practiceAccent.opacity(0.13))
                                    .frame(height: 7)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(n)/5").monospacedDigit().font(.headline)
                    if !size.isAccessibilitySize {
                        Image(systemName: "chevron.right").foregroundStyle(Color.practiceHint)
                    }
                }.practiceCard().contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Урок \(i + 1). \(content.lessons[i].title). В работе \(n) из 5.")
            .accessibilityIdentifier("progress.lesson.\(i)")
        }
    }

    private func suggestion(_ tip: ProgressModel.Suggestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Что дальше", systemImage: "sparkles")
                .font(.headline).foregroundStyle(teal).accessibilityAddTraits(.isHeader)
            Text(tip.reason)
            Button(tip.title) { launch(tip.action) }
                .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("progress.suggest")
                .modifier(PracticeNameExposure(memory: memory, keys: {
                    if case let .card(key) = tip.action { return [key] }
                    return []
                }()))
        }.practiceCard()
    }

    private func lesson(_ i: Int, _ model: ProgressModel) -> some View {
        MayaColumns(spacing: 15) {
            Text("В работе · \(model.coverage(i)) из 5").font(.headline).foregroundStyle(teal)
            Button("Задания урока") { launch(.lesson(i)) }
                .accessibilityIdentifier("progress.practice")
        } second: {
            lessonReview(i, model)
        }
    }

    @ViewBuilder private func lessonReview(_ i: Int, _ model: ProgressModel) -> some View {
        if memory.reviewCandidate(in: i) != nil {
            // A named recommendation would reveal a due answer before the user
            // could choose the ordinary practice route or an independent review.
            VStack(alignment: .leading, spacing: 12) {
                Text("Сначала без подсказок?").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text("Если открыть список, проверку этих жестов по памяти отложим до следующего входа.")
                Button("Работа над ошибками") {
                    guard phase == .active else { return }
                    reviewing = true
                }
                .buttonStyle(PracticeButtonStyle(primary: true))
                .accessibilityHint("Открыть общую очередь проверок по всем урокам")
                .accessibilityIdentifier("progress.review")
                Button("Показать жесты урока") {
                    guard phase == .active, page == .lesson(i) else { return }
                    memory.markAssisted(content.lessons[i].signs.indices.map { CardKey(lesson: i, sign: $0) })
                    Task { @MainActor in
                        await Task.yield()
                        if page == .lesson(i), playing == nil, !reviewing { signsFocused = true }
                    }
                }.accessibilityIdentifier("progress.reveal")
            }.fixedSize(horizontal: false, vertical: true).practiceCard()
        } else {
            signs(i, model)
        }
    }

    @ViewBuilder private func signs(_ i: Int, _ model: ProgressModel) -> some View {
        let lesson = content.lessons[i]
        let tip = model.recommendation(for: i, content: content)
        if case .card = tip.action { suggestion(tip) }
        Text("Жесты").font(.title2.bold()).accessibilityAddTraits(.isHeader).accessibilityFocused($signsFocused)
        Text(model.history == nil ? "Нажмите на жест, чтобы открыть карточку." :
             "Нажмите на жест, чтобы открыть карточку. Учитываются раунды после включения календаря.")
            .font(.subheadline).foregroundStyle(Color.practiceHint)
        ForEach(lesson.signs.indices, id: \.self) { sign in
            let key = CardKey(lesson: i, sign: sign)
            let entry = model.schedule.records[key]
            Button {
                launch(.card(key))
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(lesson.signs[sign].label).font(.title3.bold())
                        if let entry {
                            Label(entry.caption, systemImage: entry.prioritySince == nil ? "clock" : "arrow.clockwise")
                                .foregroundStyle(entry.prioritySince == nil ? teal : Color.practiceAccent)
                            Text(entry.when(at: model.now))
                            if entry.days > 0 { Text("Интервал в сутках · \(entry.days)") }
                        } else { Text("Пока нет в расписании") }
                        if let history = model.history {
                            Text("Раунды · \(history.rounds(key))").font(.footnote.bold())
                        }
                    }.font(.subheadline).multilineTextAlignment(.leading)
                    Spacer(minLength: 2)
                    Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Color.practiceAccent)
                        .accessibilityHidden(true)
                }.practiceCard().contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint("Открыть карточку жеста")
            .accessibilityIdentifier("progress.sign.\(sign)")
            .modifier(PracticeNameExposure(memory: memory, keys: [key]))
        }
    }

    private func launch(_ action: ProgressModel.Action) {
        guard phase == .active, memory.enabled, playing == nil else { return }
        let now = Date.now
        switch action {
        case .daily:
            guard !memory.schedule.done(on: now) else { return }
            playing = MayaPracticeSession(content: content, schedule: memory.schedule,
                                      generation: memory.generation, now: now)
        case .extra:
            playing = MayaPracticeSession.extraReview(content: content, schedule: memory.schedule,
                                                   generation: memory.generation, now: now)
        case .lesson(let lesson):
            playing = MayaPracticeSession(plan: PracticePlan(content: content, lesson: lesson))
        case .card(let key):
            memory.markAssisted([key])
            var session = MayaPracticeSession(plan: PracticePlan(content: content, lesson: key.lesson))
            session.send(.start(.card(key.sign)), from: session.token, generation: memory.generation)
            playing = session
        }
    }
}
