import SwiftUI

struct QuestCenter: View {
    let memory: PracticeMemory
    let practice: ((PracticeDestination) -> Void)?
    var resume: (() -> Void)?
    var monthFirst = false
    let leave: () -> Void
    @State private var alternate = false

    private struct Selection {
        let id = UUID()
        let tier: QuestChest
        let day: Int
        let generation: UUID
        let received: Bool
    }

    @State private var selected: Selection?
    @State private var problem = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize

    private func back() {
        if selected == nil {
            if alternate { alternate = false } else { leave() }
        } else {
            selected = nil
            problem = false
        }
    }

    private func inspect(_ tier: QuestChest, day: Int) {
        guard phase == .active, selected == nil else { return }
        problem = false
        selected = Selection(tier: tier, day: day, generation: memory.generation, received: false)
    }

    private func claim(_ source: Selection) {
        guard phase == .active, source.id == selected?.id, !source.received else { return }
        do {
            try memory.reward(.open(source.tier), displayedDay: source.day, generation: source.generation)
            problem = false
            selected = Selection(tier: source.tier, day: source.day, generation: memory.generation, received: true)
        } catch {
            problem = true
        }
    }

    private func activate(_ day: Int, generation: UUID, selection: UUID?) {
        guard phase == .active, selected?.id == selection else { return }
        do {
            try memory.reward(.activate, displayedDay: day, generation: generation)
            problem = false
            selected = nil
        } catch {
            problem = true
        }
    }

    var body: some View {
        if monthFirst != alternate {
            SeasonCenter(memory: memory, daily: { alternate.toggle() }, leave: back)
        } else {
            tasks
        }
    }

    private var taskTitle: String {
        (typeSize >= .accessibility3 ? selected?.tier.largeTextName : selected?.tier.name) ?? "Задания дня"
    }

    private var tasks: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                PracticeHeading(taskTitle)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let now = Date.now
                    if let board = memory.questBoard(at: now) {
                        if let selected {
                            detail(selected, board: board, now: now)
                        } else {
                            overview(board, now: now)
                        }
                    } else {
                        Label("Проверьте дату устройства и состояние памяти практики. Награды пока недоступны.",
                              systemImage: "clock").font(.headline)
                    }
                }
                Label("Черновик · Без оценки", systemImage: "info.circle")
                    .font(.footnote.bold()).foregroundStyle(Color.practiceHint)
            }
            .frame(maxWidth: 540, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .clipped().buttonStyle(PracticeButtonStyle()).id(selected?.id)
        .practiceBar(taskTitle, back: selected == nil ? (alternate ? "К испытанию" : practice == nil ? "К итогам" : "Назад") : "К заданиям",
            id: "quests.back", action: back)
        .accessibilityAction(.escape, back)
    }

    @ViewBuilder private func overview(_ board: QuestBoard, now: Date) -> some View {
        let day = board.progress
        Text(now.formatted(.dateTime.locale(Locale(identifier: "ru_RU")).day().month(.wide).weekday(.wide)))
            .font(.subheadline.bold()).foregroundStyle(Color.practiceHint)
        if board.until != nil { boost(board, now: now) }
        ChestTrack(day: day) { tier in inspect(tier, day: day.day) }
        QuestList(day: day)
        if board.until == nil { boost(board, now: now) }
        SeasonEntry(memory: memory) { alternate.toggle() }
        if let practice {
            if board.until == nil || board.remainingRounds == 0 {
                Button("К практике на сегодня") { practice(.today) }
                    .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("quests.today")
            }
            Button("Выбрать урок") { practice(.lessons) }.accessibilityIdentifier("quests.lessons")
        } else {
            Button("К итогам", action: leave).accessibilityIdentifier("quests.done")
        }
        Text("Засчитываются сохранённые раунды, даже после лимита XP. За один раунд можно выполнить несколько заданий. В полночь по местному времени появятся новые задания.")
            .font(.subheadline).foregroundStyle(Color(red: 0.18, green: 0.19, blue: 0.28))
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func detail(_ source: Selection, board: QuestBoard, now: Date) -> some View {
        let tier = source.tier
        let day = board.progress
        if day.day != source.day || source.generation != memory.generation {
            Text("Начался новый день или данные изменились. Вернитесь к заданиям.").font(.headline)
        } else {
            let opened = day.claimed(tier)
            QuestReveal(tier: tier, opened: opened)
            VStack(alignment: .leading, spacing: 8) {
                if opened {
                    Label(source.received ? "Награда получена!" : "Уже получено", systemImage: "checkmark.seal.fill")
                        .font(.headline).foregroundStyle(Color.practiceAccent)
                    Text(tier == .silver ? "Усилитель ×2" : tier.prize).font(.title.bold())
                    if tier == .silver {
                        Text("В запасе · \(board.reserve)")
                    } else if let wallet = memory.shop {
                        Text("Баланс · " + coins(wallet.balance))
                    }
                } else {
                    Text(tier == .silver ? "Усилитель ×2" : tier.prize).font(.title.bold())
                    if tier == .silver {
                        Text("Удвоит базовые XP за раунды на \(QuestState.minutes) минут. Останется в запасе, пока вы его не включите.")
                    } else {
                        Text("Монеты можно потратить в магазине на заморозку серии или оформление.")
                    }
                    if day.unlocked(tier) {
                        Text("Заберите награду до полуночи.").bold()
                    } else {
                        Label("Готово · \(day.finished) из \(tier.rawValue)", systemImage: "lock.fill").bold()
                    }
                }
            }
            .practiceCard().accessibilityElement(children: .combine)
            .accessibilityIdentifier(opened ? "quests.reward" : "quests.preview")
            if !opened && day.unlocked(tier) {
                if problem { retry }
                Button("Открыть сундук") { claim(source) }
                    .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("quests.claim")
            } else if opened && tier == .silver {
                boost(board, now: now)
            }
        }
        let later = source.tier == .silver && source.received && board.reserve > 0
        Button(later ? "Оставить на потом" : "К заданиям", action: back)
            .accessibilityIdentifier("quests.close")
    }

    private var retry: some View {
        Label("Не удалось сохранить. Награды не изменились. Повторите попытку.",
              systemImage: "exclamationmark.triangle").font(.headline)
    }

    private func reserve(_ board: QuestBoard) -> some View {
        HStack(spacing: 12) {
            XPBoostArt().frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text(board.until == nil ? "Усилитель ×2" : "Удвоение XP")
                    .font(.headline).foregroundStyle(Color.practiceAccent)
                    .fixedSize(horizontal: false, vertical: true)
                Text("В запасе · \(board.reserve)").font(.subheadline.bold())
                    .fixedSize(horizontal: false, vertical: true)
                if board.reserve == 0 && board.until == nil && !board.progress.claimed(.silver) {
                    Text(board.progress.unlocked(.silver) ?
                         "Усилитель в серебряном сундуке. Заберите до полуночи." :
                         "За два задания — ×2 на \(QuestState.minutes) минут.")
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine).accessibilityIdentifier("quests.reserve")
    }

    private func boost(_ board: QuestBoard, now: Date) -> some View {
        let generation = memory.generation
        let selection = selected?.id
        return VStack(alignment: .leading, spacing: 10) {
            if selected == nil { reserve(board) }
            if let end = board.until {
                let left = Int(ceil(end.timeIntervalSince(now)))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Осталось \(String(format: "%02d:%02d", left / 60, left % 60))")
                        .font(.title2.bold()).monospacedDigit().foregroundStyle(Color.practiceAccent)
                    Text("До " + questTime(end)).font(.subheadline.bold()).monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Удвоение действует до " + questTime(end))
                .accessibilityValue("Осталось минут \(left / 60), секунд \(left % 60)")
                .accessibilityIdentifier("quests.active")
            }
            if board.remainingRounds == 0 {
                Text("Базовые XP на сегодня получены. Снова удвоить опыт за раунды можно завтра.")
                    .bold().accessibilityIdentifier("quests.limit")
            } else if board.until != nil {
                VStack(alignment: .leading, spacing: 4) {
                    Text(board.remainingRounds == 1 ? "Остался 1 раунд с удвоением" :
                        "Осталось \(board.remainingRounds) раунда с удвоением").bold()
                    Text("Завершите раунд до конца отсчёта. Таймер идёт и вне приложения.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.callout).fontDesign(.default).lineSpacing(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                if selected == nil {
                    if let resume {
                        Button("К практике", action: resume)
                            .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("quests.resume")
                    } else if let practice {
                        Button("К практике на сегодня") { practice(.today) }
                            .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("quests.today")
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Осталось раундов с XP · \(board.remainingRounds) из 3").bold()
                        .fixedSize(horizontal: false, vertical: true)
                    if board.canStart {
                        Text("Первые три раунда дня дают по 20 XP вместо 10. Бонусы за цель и задания недели не удваиваются.")
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Таймер идёт \(QuestState.minutes) минут, даже вне приложения.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.callout).fontDesign(.default).lineSpacing(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("quests.rules")
            }
            if board.reserve == 0 && board.until == nil && board.progress.claimed(.silver) {
                Text("Усилитель использован. Следующий серебряный сундук появится завтра.")
                    .accessibilityIdentifier("quests.spent")
            }
            if problem { retry }
            if board.canStart {
                Button("Включить ×2 на \(QuestState.minutes) минут") {
                    activate(board.progress.day, generation: generation, selection: selection)
                }.buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("quests.activate")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.21))
        .background(Color(red: 0.93, green: 0.94, blue: 1), in: RoundedRectangle(cornerRadius: 20))
    }
}
