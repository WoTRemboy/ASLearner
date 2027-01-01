import SwiftUI

struct MistakeCenter: View {
    let content: PracticeContent
    let memory: PracticeMemory
    var backTitle = "Назад"
    var hubRoot = false
    let settings: () -> Void
    let leave: () -> Void

    private enum Page: Hashable {
        case home, group(MistakeGroup), samples, preferences
        var title: String {
            switch self {
            case .home: "Работа над ошибками"
            case .group(let g): g.title
            case .samples: "Пары для тренировки"
            case .preferences: "Настройки разбора"
            }
        }
    }

    @Environment(\.scenePhase) private var phase
    @State private var page = Page.home
    @State private var activity: MistakeDrill?
    @State private var problem: String?
    @State private var confirming = false
    @State private var explanation: String?

    init(content: PracticeContent, memory: PracticeMemory, backTitle: String = "Назад",
         hubRoot: Bool = false, showHistory: Bool = false, settings: @escaping () -> Void,
         leave: @escaping () -> Void) {
        self.content = content
        self.memory = memory
        self.backTitle = backTitle
        self.hubRoot = hubRoot
        self.settings = settings
        self.leave = leave
        _page = State(initialValue: showHistory ? .group(.later) : .home)
    }

    private var guide: MistakeGuide? {
        memory.mistakes.map { MistakeGuide(book: $0, schedule: memory.schedule) }
    }

    private func move(_ to: Page) {
        guard phase == .active else { return }
        page = to
        problem = nil
    }

    private func back() {
        if page == .home { leave() } else { move(.home) }
    }

    private func setReview(_ enabled: Bool, generation: UUID) {
        guard phase == .active else { return }
        do {
            try memory.setMistakes(enabled, generation: generation)
            move(.home)
        } catch { problem = "Не удалось изменить настройки. Повторите попытку или вернитесь назад." }
    }

    private func start(_ mode: MistakeDrill.Mode, reason: String? = nil) {
        guard phase == .active, activity == nil else { return }
        problem = nil
        explanation = reason
        switch mode {
        case .compare(let pair): memory.markAssisted(pair.keys)
        case .study(let key): memory.markAssisted([key])
        case .delayed: break
        }
        activity = MistakeDrill(mode)
    }

    private func check() {
        if let q = memory.memoryQuestion(content: content) { start(.delayed(q)) }
        else { problem = "Срок изменился. Откройте разбор заново." }
    }

    var body: some View {
        if let activity {
            MistakePractice(content: content, memory: memory, initial: activity, explanation: explanation) { destination in
                self.activity = nil
                switch destination {
                case .back: break
                case .center: move(.home)
                case .history: move(.group(.later))
                case .compare(let pair): start(.compare(pair))
                }
            }.id(activity.token)
        } else {
            desk
        }
    }

    private var desk: some View {
        let generation = memory.generation
        return MayaPage(allowsSplit: page == .home && guide != nil) {
            VStack(alignment: .leading, spacing: 15) {
                PracticeHeading(page.title)
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle").font(.headline)
                        .accessibilityIdentifier("mistake.warning")
                }
                if page == .samples {
                    samples
                } else if let guide {
                    switch page {
                    case .home:
                        MayaColumns(spacing: 15) {
                            TimelineView(.everyMinute) { _ in
                                let now = Date.now
                                ReviewOverview(guide: guide, now: now, assisted: memory.assisted(at: now),
                                               check: check) { move(.group($0)) }
                            }
                        } second: {
                            if guide.empty {
                                Button("Вернуться к занятиям", action: leave)
                                    .buttonStyle(PracticeButtonStyle(primary: true))
                            }
                            sampleButton
                            Button("Настройки разбора") { move(.preferences) }
                                .accessibilityIdentifier("mistake.settings")
                            Text("Проверить себя можно через сутки. Разборы здесь не меняют XP, серию и расписание.")
                                .font(.footnote).foregroundStyle(Color.practiceHint)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    case .group(let group): list(group, guide)
                    case .preferences:
                        privacy
                        Button("Отключить и удалить разборы…") { confirming = true }
                            .accessibilityIdentifier("mistake.erase")
                    case .samples: EmptyView()
                    }
                } else {
                    consent(generation: generation)
                }
                Label("Черновик · Без оценки", systemImage: "info.circle")
                    .font(.footnote.bold()).foregroundStyle(Color.practiceHint)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .clipped().buttonStyle(PracticeButtonStyle()).id(page)
        .practiceBar(page.title, back: page == .home ? backTitle : "К разбору",
            id: "mistake.back", root: hubRoot && page == .home, action: back)
        .accessibilityAction(.escape, back)
        .alert("Удалить разборы?", isPresented: $confirming) {
            Button("Отмена", role: .cancel) {}
            Button("Удалить", role: .destructive) { setReview(false, generation: generation) }
                .accessibilityIdentifier("mistake.confirm")
        } message: {
            Text("Исчезнут записи об ошибках, парах и отложенных проверках. Расписание с причинами повторов, календарь и награды сохранятся.")
        }
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Разбор с Майей", systemImage: "rectangle.on.rectangle")
                .font(.title3.bold()).foregroundStyle(Color.practiceAccent)
            Text("Сравнивайте перепутанные жесты, а спустя сутки проверяйте себя по памяти.")
            Divider()
            Text("На этом устройстве останутся номера жестов и пар, вид задания, счётчики и даты ошибок и повторов. Их можно удалить отдельно.")
            Text("Разборы хранятся до удаления. На паузе они скрыты. Прошлые пары не добавятся. Причины повторов остаются в расписании.")
            Text("Для новых записей потребуется практика Майи версии 1.11 или новее.")
                .font(.subheadline).foregroundStyle(Color.practiceHint)
        }.fixedSize(horizontal: false, vertical: true).practiceCard()
    }

    @ViewBuilder private func consent(generation: UUID) -> some View {
        if memory.history != nil {
            privacy
            Button("Включить разбор") { setReview(true, generation: generation) }
                .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("mistake.enable")
            Button("Продолжить без сохранения пар", action: leave)
                .accessibilityIdentifier("mistake.decline")
            Text("Обычная память практики продолжит работать.").font(.footnote)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(memory.paused ? "Память на паузе" : "Разбор с Майей").font(.title2.bold())
                Text(memory.scheduleOnly && memory.enabled
                     ? "Сначала добавьте календарь в разделе «Мой прогресс». После этого можно включить разбор."
                     : memory.broken ? "Проверьте память практики. Пока доступны пары без сохранения." :
                     "Сравнивать жесты можно без сохранения. Для личного разбора включите память и отдельно разрешите сохранять пары.")
                if memory.persistent && (!memory.scheduleOnly || !memory.enabled) {
                    Button(memory.broken ? "Проверить память" : "Память практики", action: settings)
                        .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("mistake.memory")
                }
            }.practiceCard()
        }
        sampleButton
    }

    private var sampleButton: some View {
        PracticeLink(icon: "play.rectangle.on.rectangle", title: "Пары для тренировки",
                    detail: "27 сравнений из уроков · Без записи") { move(.samples) }
            .accessibilityIdentifier("mistake.samples")
    }

    private var samples: some View {
        Group {
            Text("Выберите два примера из урока. Эти тренировки не попадают в историю ошибок.")
                .foregroundStyle(Color.practiceHint)
            ForEach(content.lessons.indices, id: \.self) { index in
                let lesson = content.lessons[index]
                Text(lesson.title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                ForEach(lesson.practice.contrasts.indices, id: \.self) { j in
                    let members = lesson.practice.contrasts[j].members
                    let pair = SignPair(CardKey(lesson: index, sign: members[0]), members[1])
                    pairLink(pair, count: 0)
                }
            }
        }
    }

    private func pairLink(_ pair: SignPair, count: Int) -> some View {
        MistakePairLink(content: content, memory: memory, pair: pair, count: count) { reason in
            start(.compare(pair), reason: reason)
        }
    }

    @ViewBuilder private func list(_ group: MistakeGroup, _ guide: MistakeGuide) -> some View {
        Text(group.introduction).foregroundStyle(Color.practiceHint)
            .fixedSize(horizontal: false, vertical: true)
        if group == .pairs {
            ForEach(guide.book.pairs, id: \.self) { pair in
                pairLink(pair, count: guide.book.count(pair))
            }
        } else {
            ForEach(guide.items(group), id: \.self) { key in
                let lesson = content.lessons[key.lesson]
                PracticeLink(icon: group.symbol, title: lesson.signs[key.sign].label,
                            detail: caption(key, group, guide.book), color: group.tint) {
                    if group == .errors, let row = guide.book[key] {
                        // The reason names the chosen partner, even if its own row is off screen.
                        memory.markAssisted(SignPair(key, row.other).keys)
                    }
                    start(.study(key), reason: guide.reason(for: key, group: group, in: content))
                }.accessibilityIdentifier("mistake.sign.\(key.lesson).\(key.sign)")
                    .modifier(PracticeNameExposure(memory: memory, keys: [key]))
            }
        }
    }

    private func caption(_ key: CardKey, _ group: MistakeGroup, _ book: MistakeBook) -> String {
        let title = content.lessons[key.lesson].title
        guard let row = book[key] else { return title }
        if group == .later, let date = row.recovered {
            return title + " · " + date.reviewText + "\nВспомнили позже · " + MistakeGuide.frequency(row.recoveries)
        }
        if group == .errors {
            return title + (row.recoveries > 0 ? " · Снова на повторении" : "") +
                "\nРасхождений · " + String(row.count) + " · " + row.lastMiss.reviewText
        }
        return title
    }
}
struct MistakePairLink: View {
    let content: PracticeContent
    let memory: PracticeMemory
    let pair: SignPair
    let count: Int
    let open: (String?) -> Void

    var body: some View {
        let lesson = content.lessons[pair.lesson]
        let names = pair.members.map { lesson.signs[$0].label }.joined(separator: " и ")
        let label = count > 0 ? lesson.title + " · " + MistakeGuide.frequency(count) : "Сравнить два примера"
        PracticeLink(icon: "arrow.left.arrow.right", title: names, detail: label) {
            open(count > 0 ? "В этой паре ответы расходились " + MistakeGuide.frequency(count) + "." : nil)
        }.accessibilityIdentifier("mistake.pair.\(pair.lesson).\(pair.first).\(pair.second)")
            .modifier(PracticeNameExposure(memory: memory, keys: pair.keys))
    }
}
