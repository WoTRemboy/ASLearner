import SwiftUI

extension PracticeKind {
    func title(_ lesson: PracticeContent.Lesson) -> String {
        switch self {
        case .study: "Карточки"
        case .notice: "Заметьте деталь"
        case .contrast: "Найдите отличие"
        case .order: lesson.practice.observation ? "В фокусе" : "По шагам"
        case .meaning: "Значение жеста"
        case .reverse: "Найдите жест"
        case .pairs: "Соберите пары"
        case .description: "Выберите описание"
        case .album: "Альбом Майи"
        case .recall: "Слово по памяти"
        case .produce: "Попробуйте сами"
        case .check: "Три жеста"
        }
    }

    var icon: String {
        switch self {
        case .study: "rectangle.stack"
        case .notice: "eye"
        case .contrast: "rectangle.split.2x1"
        case .order: "list.number"
        case .meaning: "character.bubble"
        case .reverse: "play.rectangle.on.rectangle"
        case .pairs: "link"
        case .description: "text.alignleft"
        case .album: "book"
        case .recall: "lightbulb"
        case .produce: "hand.raised"
        case .check: "square.stack.3d.up"
        }
    }

    func hint(_ lesson: PracticeContent.Lesson) -> String {
        switch self {
        case .study: "Пять жестов с подсказками"
        case .notice: "Ответьте на вопрос о движении"
        case .contrast: "Сравните два примера"
        case .order: lesson.practice.observation ? "Проследите за тремя деталями" : "Восстановите порядок движений"
        case .meaning: "Выберите слово по ролику"
        case .reverse: "Выберите ролик по слову"
        case .pairs: "Соедините три ролика со словами"
        case .description: "Узнайте движение по тексту"
        case .album: "Подпишите три страницы"
        case .recall: "Вспомните слово без вариантов"
        case .produce: "Повторите жест без камеры"
        case .check: "Разбор после трёх ответов"
        }
    }
}

struct PracticeRoom: View {
    @State private var session: MayaPracticeSession
    @Environment(PracticeMemory.self) private var memory
    @Environment(\.scenePhase) private var phase
    @State private var selectedClipToken: UUID?
    @State private var pending: RecallBatch?
    @State private var receipt: HabitReceipt?
    private enum Panel: Int, Identifiable {
        case quests, month
        var id: Int { rawValue }
    }
    @State private var panel: Panel?
    @State private var reviewing = false
    private var fromProgress = false
    private var directCard = false
    private var returnTitle: String
    @State private var lastActivity: PracticeKind?
    @AccessibilityFocusState private var menuFocus: PracticeKind?
    private var openToday: (() -> Void)?
    let leave: () -> Void
    private enum Focus { case heading, resume }
    @AccessibilityFocusState private var focus: Focus?
    private var lesson: PracticeContent.Lesson { session.lesson }
    private var queue: PracticeQueue { session.queue }

    init(content: PracticeContent, lesson: Int, card: Int?, memory: PracticeMemory, returnTitle: String,
         openToday: (() -> Void)? = nil, leave: @escaping () -> Void) {
        self.leave = leave
        self.returnTitle = returnTitle
        self.openToday = openToday
        self.directCard = card != nil
        var start = MayaPracticeSession(plan: PracticePlan(content: content, lesson: lesson))
        if let card {
            start.send(.start(.card(card)), from: start.token, generation: memory.enabled ? memory.generation : nil)
        }
        _session = State(initialValue: start)
    }

    init(daily: MayaPracticeSession, fromProgress: Bool = false, returnTitle: String? = nil,
         leave: @escaping () -> Void) {
        self.returnTitle = returnTitle ?? (fromProgress ? "К прогрессу" : "К практике на сегодня")
        self.fromProgress = fromProgress
        self.leave = leave
        _session = State(initialValue: daily)
    }

    private func save(_ batch: RecallBatch) {
        guard phase == .active else { return }
        do {
            receipt = try memory.commit(batch)
            memory.markAssisted(Array(session.revealed))
            pending = nil
        } catch { pending = batch }
    }

    private var title: String {
        if pending != nil { return "Не удалось сохранить занятие" }
        if session.daily && session.route == .summary {
            return session.extra ? "Повторение завершено" : "Пять жестов пройдены"
        }
        if session.confirming { return "Прервать задание?" }
        if session.failed { return "Не удалось увидеть жест" }
        switch session.route {
        case .menu: return lesson.title
        case .summary: return session.round == .activity(.check) ? "Разбор трёх жестов" : "Занятие завершено"
        case .inspect(let target): return lesson.signs[target].label
        case .receipt: return "Ответ принят"
        case .feedback: return session.outcome.map { $0 ? "Совпало" : "Разберём вместе" } ?? "Сверьтесь с Майей"
        case .task:
            // The format name itself contains a proposed number in lesson 08.
            return session.step?.kind == .check ? "Проверка" : session.step?.kind.title(lesson) ?? ""
        }
    }

    typealias Send = (MayaPracticeSession.Action) -> Void

    var body: some View {
        let source = session.token
        let send: Send = { action in
            guard session.token == source, pending == nil else { return }
            // Verification can fail before the first scene activation.
            if case .failed = action {
                session.send(.failed, from: source)
                return
            }
            guard phase == .active else { return }
            if case .discard = action, session.confirming {
                memory.markAssisted(Array(session.revealed))
            }
            if case .start(let round) = action {
                if case .activity(let kind) = round { lastActivity = kind }
                else if round == .guided { lastActivity = nil }
            }
            let review: MissedSign?
            if case .start(.activity(.check)) = action {
                review = memory.reviewCandidate(in: session.plan.lesson)
            } else { review = nil }
            session.send(action, from: source, generation: memory.enabled ? memory.generation : nil, review: review)
            // Changing clips rebuilds the player. Keep focus on the new selection.
            if case .tab = action, source != session.token { selectedClipToken = session.token }
            if session.route != .summary { receipt = nil }
            if let batch = session.takeSubmission() {
                save(batch)
            } else if session.route == .summary, !memory.enabled {
                memory.markAssisted(Array(session.revealed))
            }
            if session.route == .menu {
                if session.daily { leave() }
                if directCard, case .discard = action { leave() }
            }
        }
        let close = {
            guard session.token == source, pending == nil else { return }
            if session.route == .menu || ((session.daily || fromProgress || directCard) && session.route == .summary) {
                leave()
            } else {
                send(.close)
            }
        }
        // On a single-column review the replay controls and the next action
        // must scroll together, including when VoiceOver scrolls to a control.
        PracticeScroll(allowPin: !hasInlineChoices,
                       pinOnlyWhenSplit: session.route == .feedback && session.movie != nil,
                       allowsSplit: allowsSplit,
                       scrollTo: session.route == .menu ? lastActivity : nil) {
            heading
            content(send, close: close)
        } advance: {
            advance(send)
        }
        .id(source)
        .practiceBar(barTitle, back: exitLabel, id: "practice.close",
                     close: session.route != .menu || directCard,
                     canLeave: !session.confirming && pending == nil, action: close)
        .accessibilityAction(.escape, close)
        .task(id: source) {
            await Task.yield()
            guard !Task.isCancelled else { return }
            if session.confirming { focus = .resume }
            else if session.route == .menu, let lastActivity { menuFocus = lastActivity }
            else if selectedClipToken != source && (session.route != .task || session.failed) { focus = .heading }
        }
    }

    private var exitLabel: String {
        if fromProgress && [.menu, .summary].contains(session.route) { return "К прогрессу" }
        if session.daily && session.route == .summary { return returnTitle }
        if session.route == .menu || (directCard && session.route == .summary) { return returnTitle }
        if case .inspect = session.route { return "К разбору" }
        return "Выйти из задания"
    }

    private var hasInlineChoices: Bool {
        guard session.route == .task, let step = session.step else { return false }
        return step.kind == .pairs || (step.kind == .order && !lesson.practice.observation)
    }

    private var allowsSplit: Bool {
        guard pending == nil, !session.confirming, !session.failed else { return false }
        return switch session.route {
        case .menu: true
        case .task, .feedback, .inspect: session.movie != nil
        case .summary: session.daily || !session.responses.isEmpty
        case .receipt: false
        }
    }

    private var barTitle: String {
        guard pending == nil, !session.confirming, !session.failed else { return "Практика с Майей" }
        switch session.route {
        case .menu: return "Задания урока"
        case .summary: return "Итоги"
        case .receipt: return "Проверка"
        case .feedback, .inspect: return "Разбор"
        case .task: return title
        }
    }

    @ViewBuilder private var heading: some View {
        if pending != nil || session.confirming || session.failed {
            PracticeIcon(symbol: pending != nil ? "exclamationmark.triangle.fill" :
                            session.failed ? "film.stack" : "pause.fill", color: .mayaAmber, size: 60)
                .padding(.top, 14)
            Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focus, equals: .heading)
        } else {
            switch session.route {
            case .menu:
                PracticeNotice()
                Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focus, equals: .heading)
            case .summary:
                Label(title, systemImage: "checkmark.seal.fill")
                    .font(.title2.bold()).foregroundStyle(Color.mayaTeal)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focus, equals: .heading)
            case .task, .feedback, .receipt:
                PracticeStepHeader(number: session.position + 1, total: session.steps.count)
                if session.route == .task {
                    // The prompt owns initial focus, including when the heading moves into the scroll view.
                    PracticeHeading(title, focusOnAppear: false)
                } else {
                    Label(title, systemImage: session.route == .receipt ? "checkmark.circle" :
                            session.outcome == true ? "checkmark.circle.fill" : "lightbulb.fill")
                        .font(.title2.bold())
                        .foregroundStyle(session.outcome == true ? Color.mayaTeal : .practiceAccent)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("practice.outcome")
                        .accessibilityValue(session.route == .feedback && session.outcome == false ? "Ответ не совпал" : "")
                        .accessibilityFocused($focus, equals: .heading)
                }
            case .inspect:
                Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focus, equals: .heading)
            }
        }
    }

    @ViewBuilder private func advance(_ send: @escaping Send) -> some View {
        if pending == nil && !session.confirming && !session.failed {
            switch session.route {
            case .task, .feedback:
                if let step = session.step {
                    PracticeExercise(session: session, step: step, send: send).advance
                }
            case .receipt:
                Button(session.position == 2 ? "Перейти к разбору" : "Следующий жест") { send(.next) }
                    .buttonStyle(PracticeButtonStyle(primary: true))
            case .summary:
                if session.daily {
                    Button(returnTitle, action: leave)
                        .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("daily.finish")
                } else if fromProgress || directCard {
                    Button(returnTitle, action: leave).buttonStyle(PracticeButtonStyle(primary: true))
                        .accessibilityIdentifier("progress.return")
                } else {
                    Button("К выбору заданий") { send(.menu) }
                        .buttonStyle(PracticeButtonStyle(primary: true))
                }
            default:
                EmptyView()
            }
        }
    }

    @ViewBuilder private func content(_ send: @escaping Send, close: @escaping () -> Void) -> some View {
        if let pending {
            if let day = ReviewSchedule.day(pending.ended, zone: pending.zone),
               memory.history?.book.canTrack(day) == false {
                Text("Дата занятия раньше первой даты в заполненном календаре. Проверьте дату устройства. Раунд не засчитан, прежняя история сохранена.")
            } else {
                Text("Память не обновлена. При выходе или сворачивании эти результаты будут потеряны.")
                Button("Повторить сохранение") { if self.pending != nil { save(pending) } }
                    .buttonStyle(PracticeButtonStyle(primary: true))
            }
            PracticeDiscardButton {
                guard self.pending != nil else { return }
                memory.markAssisted(Array(session.revealed))
                leave()
            }
        } else if session.confirming {
            Text("Ответы этого раунда будут удалены. Предыдущие занятия не изменятся.")
            Button("Продолжить") { send(.resume) }.buttonStyle(PracticeButtonStyle(primary: true))
                .accessibilityFocused($focus, equals: .resume)
                .accessibilityHint("Задание продолжится с того же шага. При прерывании ответы этого раунда будут удалены.")
            Button("Прервать раунд") { send(.discard) }
        } else if session.failed {
            Text("Попробуйте открыть ролик заново. Ошибка видео не повлияет на повторение.")
            Button("Повторить просмотр") { send(.retry) }.buttonStyle(PracticeButtonStyle(primary: true))
            Button("Назад") { send(.close) }
        } else {
            switch session.route {
            case .menu:
                menu(send)
            case .summary:
                MayaColumns(spacing: 14) {
                    summaryHeader
                } second: {
                    if !session.responses.isEmpty { checkResult(send) }
                    summaryLinks(close: close)
                    if session.daily { dailySummary } else { summary(send) }
                }
            case .inspect(let id):
                MayaColumns(spacing: 14) {
                    PracticePlayer(session: session, send: send)
                } second: {
                    Text(lesson.signs[id].cue)
                    Button("К разбору") { send(.back) }
                }
            case .receipt:
                Text("Разбор откроется в конце серии.").foregroundStyle(Color.practiceHint)
            case .task, .feedback:
                if let step = session.step {
                    PracticeExercise(session: session, step: step, send: send, focusClip: selectedClipToken == session.token)
                }
            }
        }
    }

    @ViewBuilder private func checkResult(_ send: @escaping Send) -> some View {
        let matches = session.responses.filter { $0.choice == $0.target }.count
        let doubts = session.responses.filter { $0.choice == nil }.count
        let misses = session.responses.count - matches - doubts
        VStack(alignment: .leading, spacing: 8) {
            Label("Совпало · \(matches)", systemImage: "checkmark.circle").foregroundStyle(Color.mayaTeal)
            Label("Разошлись с примером · \(misses)", systemImage: "arrow.triangle.2.circlepath")
            Label("Были сомнения · \(doubts)", systemImage: "questionmark.bubble")
        }
        .font(.headline).practiceCard().accessibilityElement(children: .combine)
        .accessibilityIdentifier("practice.checkResult")
        ForEach(session.responses.indices, id: \.self) { i in
            let response = session.responses[i]
            let sign = lesson.signs[response.target]
            VStack(alignment: .leading, spacing: 9) {
                Text("Жест \(i + 1)").font(.headline).foregroundStyle(Color.practiceAccent)
                Text("Ваш выбор · " + (response.choice.map { lesson.signs[$0].label } ?? "Есть сомнения"))
                Text("В этом примере — «\(sign.label)»").font(.headline)
                Text(sign.cue)
                Button("Посмотреть жест \(i + 1)") { send(.inspect(response.target)) }
            }.practiceCard()
        }
    }

    @ViewBuilder private var summaryHeader: some View {
        if session.daily {
            let tricky = session.events.filter {
                [.miss, .doubt, .difficulty].contains($0.signal)
            }.count
            Text("Сомнения и несовпадения · \(tricky) из \(session.events.count)")
                .font(.headline).accessibilityIdentifier("daily.result")
            if session.extra {
                Text("Расписание обновлено. Отметка за день не изменилась.")
            } else {
                Text(memory.enabled ? "Расписание обновлено. Даты повторения указаны под жестами." :
                     "Занятие прошло без сохранения.")
            }
        } else {
            Text(lesson.title).font(.headline)
            Text("Пройдено шагов · \(session.steps.count)").font(.subheadline).foregroundStyle(Color.practiceHint)
            if !memory.enabled {
                Text("Занятие прошло без сохранения.").foregroundStyle(Color.practiceHint)
            } else if !session.events.isEmpty {
                Label("Расписание обновлено", systemImage: "calendar.badge.checkmark")
                    .font(.subheadline.bold()).foregroundStyle(Color.practiceAccent)
            } else if memory.history != nil {
                Label("Занятие добавлено в календарь", systemImage: "calendar.badge.checkmark")
                    .font(.subheadline.bold()).foregroundStyle(Color.practiceAccent)
            } else {
                Text("Только расписание. Даты повторения не изменились.").foregroundStyle(Color.practiceHint)
            }
        }
    }

    @ViewBuilder private func summaryLinks(close: @escaping () -> Void) -> some View {
        if let receipt {
            HabitCelebration(receipt: receipt)
        }
        // Returning from an inspected clip keeps the review available even after
        // the one-time award receipt has been cleared.
        if memory.mistakes != nil || reviewing {
            MistakeEntry(memory: memory) { reviewing = true }
                .sheet(isPresented: $reviewing) {
                    practiceSheet {
                        MistakeCenter(content: session.plan.content, memory: memory,
                                      settings: { reviewing = false }) { reviewing = false }
                    }
                    .interactiveDismissDisabled()
                }
        }
        if let reward = receipt?.quests {
            QuestEntry(memory: memory, receipt: reward) { panel = .quests }
                .sheet(item: $panel) { source in
                    practiceSheet {
                        QuestCenter(memory: memory, practice: nil, resume: {
                            guard panel == source, phase == .active else { return }
                            panel = nil
                            close()
                        }, monthFirst: source == .month) { panel = nil }
                    }
                }
            if let earned = receipt?.season {
                SeasonEntry(memory: memory, receipt: earned) { panel = .month }
            }
        }
    }

    private func practiceSheet<Content: View>(@ViewBuilder body: () -> Content) -> some View {
        NavigationStack { body() }
            .opacity(phase == .active ? 1 : 0)
            .accessibilityHidden(phase != .active)
            .fontDesign(.rounded)
            .preferredColorScheme(.light)
            .environment(\.locale, Locale(identifier: "ru_RU"))
    }

    private func menu(_ send: @escaping Send) -> some View {
        MayaColumns(spacing: 14) {
            guidedSession(send)
        } second: {
            group("Движение", [.study, .notice, .contrast, .order], .mayaTeal, send)
            group("Узнавание", [.meaning, .reverse, .pairs, .description], .practiceAccent, send)
            group("Память и контекст", [.album, .recall, .produce, .check], .mayaAmber, send)
            Text("Учебные примеры ждут проверки специалистом РЖЯ. Прогресс курса не изменится.")
                .font(.footnote).foregroundStyle(Color.practiceHint)
        }
    }

    @ViewBuilder private func guidedSession(_ send: @escaping Send) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PracticeIcon(symbol: "play.fill", color: .mayaTeal)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Занятие с Майей").font(.headline)
                    Text("5 жестов · 10 шагов").font(.subheadline).foregroundStyle(Color.practiceHint)
                }
            }
            Button("Начать занятие") { send(.start(.guided)) }
                .buttonStyle(PracticeButtonStyle(primary: true))
                .accessibilityHint("10 шагов")
                .accessibilityIdentifier("practice.guided")
            if !queue.targets.isEmpty { repeatButton(send) }
            Text(memory.enabled
                 ? memory.history == nil ? "Сохраняется только расписание повторов." :
                    "Завершённый раунд попадёт в календарь практики. Очередь урока исчезнет при выходе."
                 : "Без сохранения. Повторы доступны до выхода или сворачивания.")
                .font(.subheadline).foregroundStyle(Color.practiceHint)
        }.practiceCard()
        if let openToday {
            Button(action: openToday) {
                Label("Практика на сегодня", systemImage: "sun.max")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(Color.practiceAccent)
                    .font(.headline)
            }
            .buttonStyle(.plain).accessibilityIdentifier("practice.today")
        }
    }

    private func group(_ title: String, _ kinds: [PracticeKind], _ color: Color,
                       _ send: @escaping Send) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(kinds, id: \.self) { kind in
                    if kind != kinds.first { Divider().padding(.leading, 68) }
                    Button { send(.start(.activity(kind))) } label: {
                        HStack(spacing: 12) {
                            PracticeIcon(symbol: kind.icon, color: color, size: 42)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(kind.title(lesson)).font(.headline)
                                Text(kind.hint(lesson)).font(.subheadline).foregroundStyle(Color.practiceHint)
                                    .padding(.vertical, 1)
                            }
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").foregroundStyle(Color.practiceHint)
                                .font(.footnote.bold()).accessibilityHidden(true)
                        }
                        .padding(13).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("format." + kind.rawValue)
                    .accessibilityFocused($menuFocus, equals: kind)
                    .id(kind)
                }
            }.practiceSurface()
        }
    }

    private func repeatButton(_ send: @escaping Send) -> some View {
        Button("Повторить сложные · \(queue.targets.count)") { send(.start(.review)) }
            .accessibilityIdentifier("practice.repeat")
    }

    private func reasons(_ id: Int) -> String {
        let flags = queue.reasons(id)
        var lines = [String]()
        if flags.contains(.mismatch) { lines.append("Ответ отличался") }
        if flags.contains(.doubt) { lines.append("Были сомнения") }
        if flags.contains(.requested) { lines.append("Вы выбрали повтор") }
        return lines.joined(separator: " · ")
    }

    @ViewBuilder private var dailySummary: some View {
        ForEach(session.events, id: \.key) { event in
            ReviewDetail(content: session.plan.content, key: event.key, entry: memory.schedule.records[event.key],
                         result: event.signal)
        }
    }

    @ViewBuilder private func summary(_ send: @escaping Send) -> some View {
        if session.round == .activity(.album) {
            ForEach(lesson.practice.album.indices, id: \.self) { i in
                let id = lesson.practice.album[i].target
                Button("Страница \(i + 1) · \(lesson.signs[id].label)") { send(.inspect(id)) }
            }
        }
        if !queue.targets.isEmpty {
            Text("На повторение").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Text("Сначала вернутся жесты, которые чаще вызывали затруднения.")
                .font(.subheadline).foregroundStyle(Color.practiceHint)
            ForEach(queue.targets, id: \.self) { id in
                VStack(alignment: .leading, spacing: 4) {
                    Text(lesson.signs[id].label).font(.headline)
                    Text(reasons(id)).font(.subheadline).foregroundStyle(Color.practiceHint)
                }.practiceCard()
            }
            repeatButton(send)
        } else {
            Label("В очереди урока пока нет жестов.", systemImage: "checkmark.circle")
                .foregroundStyle(Color.practiceHint)
        }
        if session.round != .review {
            Button("Пройти ещё раз") { send(.start(session.round)) }
        }
        if fromProgress || directCard { Button("К выбору заданий") { send(.menu) } }
    }
}
