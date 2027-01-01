import SwiftUI

struct MistakePractice: View {
    enum Destination { case back, center, history, compare(SignPair) }
    let content: PracticeContent
    let memory: PracticeMemory
    let explanation: String?
    private let returnTitle: String
    private let onExit: (Destination) -> Void
    @State private var visibleWords = Set<CardKey>()
    @State private var drill: MistakeDrill
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size
    private enum Focus { case heading, resume }
    @AccessibilityFocusState private var focus: Focus?
    @AccessibilityFocusState private var ready: Bool
    @AccessibilityFocusState private var answerFocus: Int?

    init(content: PracticeContent, memory: PracticeMemory, initial: MistakeDrill, explanation: String?,
         returnTitle: String = "К разбору", leave: @escaping (Destination) -> Void) {
        self.content = content
        self.memory = memory
        self.explanation = explanation
        self.returnTitle = returnTitle
        onExit = leave
        _drill = State(initialValue: initial)
    }

    private var lesson: PracticeContent.Lesson { content.lessons[drill.lesson] }
    private func name(_ sign: Int) -> String { lesson.signs[sign].label }

    private var title: String {
        if drill.confirming { return "Прервать тренировку?" }
        if drill.failed { return "Не удалось увидеть жест" }
        switch drill.phase {
        case .examples: return drill.pair == nil ? name(drill.movie) : "Сравнить жесты"
        case .question:
            if drill.delayed { return "Проверка по памяти" }
            return drill.pair == nil ? "Вспомните значение" : "Тренировка пары"
        case .saving: return "Не удалось сохранить ответ"
        case .feedback:
            if drill.choice == nil { return "Посмотрим ещё раз" }
            if drill.choice == drill.target { return drill.delayed ? "Вспомнили позже" : "Совпало" }
            return drill.delayed ? "Вернёмся к жесту" : "Разберём вместе"
        }
    }

    private func leave(_ destination: Destination) {
        memory.markAssisted(Array(visibleWords))
        onExit(destination)
    }

    private func save(_ attempt: MemoryAttempt, token: UUID) {
        guard drill.token == token, phase == .active, drill.phase == .saving else { return }
        do {
            // Keep a locked answer eligible during retries. Options shown in this
            // question may help the next one, never this question itself.
            try memory.review(attempt)
            memory.markAssisted(Array(visibleWords))
            // Wrong-answer feedback below shows the other sign's cue as well.
            if let other = attempt.choice, other != drill.target {
                memory.markAssisted([CardKey(lesson: drill.lesson, sign: other)])
            }
            drill.send(.saved, from: token)
        } catch {
            // Keep the original locked answer and time. The learner can retry or leave.
        }
    }

    private typealias Send = (MistakeDrill.Action) -> Void

    var body: some View {
        let source = drill.token
        let send: Send = { action in
            guard source == drill.token else { return }
            if case .failed = action {
                drill.send(action, from: source)
                return
            }
            guard phase == .active else { return }
            drill.send(action, from: source)
            if case .answer(let choice) = action, !drill.delayed, drill.phase == .feedback,
               let choice, choice != drill.target {
                memory.markAssisted([CardKey(lesson: drill.lesson, sign: choice)])
            }
            if let attempt = drill.attempt { save(attempt, token: drill.token) }
        }
        let back: () -> Void = {
            guard phase == .active, drill.token == source, drill.allowsBack else { return }
            if drill.confirming { send(.resume) }
            else if drill.phase == .question && !drill.failed { send(.close) }
            else { leave(.back) }
        }
        let hasClip = !drill.confirming && !drill.failed && (drill.phase == .examples || drill.phase == .question)
        // The comparison grows after playback. Keep its action below the last explanation.
        PracticeScroll(allowPin: drill.phase != .examples, allowsSplit: hasClip) {
            if drill.confirming || drill.failed || drill.phase == .saving || drill.phase == .feedback {
                PracticeIcon(symbol: drill.confirming ? "pause.fill" :
                                drill.phase == .feedback && !drill.failed ? "lightbulb.fill" : "exclamationmark.triangle",
                             color: drill.phase == .feedback ? .mayaTeal : .mayaAmber)
                Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true).accessibilityFocused($focus, equals: .heading)
            } else {
                PracticeHeading(title)
                if drill.phase == .question {
                    PracticeStepHeader(number: drill.position + 1, total: drill.pair == nil ? 1 : 2)
                } else {
                    PracticeNotice()
                }
            }
            if drill.confirming {
                Text("Тренировка прервётся. Предыдущие записи не изменятся.")
                Button("Продолжить") { send(.resume) }.buttonStyle(PracticeButtonStyle(primary: true))
                    .accessibilityFocused($focus, equals: .resume)
                    .accessibilityHint("Тренировка продолжится с того же шага.")
                    .accessibilityIdentifier("mistake.resume")
                Button("Прервать тренировку") { leave(.back) }.accessibilityIdentifier("mistake.discard")
            } else if drill.failed {
                Text("Можно посмотреть ролик ещё раз или выйти. За пропуск ошибка не появится.")
                Button("Повторить загрузку") { send(.retry) }.buttonStyle(PracticeButtonStyle(primary: true))
                    .accessibilityIdentifier("mistake.retryVideo")
                Button(returnTitle) { leave(.center) }.accessibilityIdentifier("mistake.return")
            } else {
                switch drill.phase {
                case .examples: examples(send)
                case .question: question(send)
                case .feedback: feedback
                case .saving:
                    if let attempt = drill.attempt {
                        Text("Повторно выбирать ответ не нужно. Если выйти или свернуть приложение сейчас, ответ не сохранится.")
                        Button("Повторить сохранение") { save(attempt, token: source) }
                            .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("mistake.retrySave")
                        PracticeDiscardButton(identifier: "mistake.abandon") {
                            guard drill.token == source, drill.phase == .saving else { return }
                            leave(.center)
                        }
                    }
                }
            }
        } advance: {
            if !drill.confirming && !drill.failed {
                if drill.phase == .examples && drill.canContinue {
                    Button("Попробовать без подсказки") { send(.start) }
                        .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("mistake.try")
                } else if drill.phase == .feedback {
                    if drill.isLast {
                        Button(returnTitle) { leave(.center) }
                            .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("mistake.return")
                    } else {
                        Button("Следующий жест") { send(.next) }
                            .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("mistake.next")
                    }
                }
            }
        }
        .id(source)
        .practiceBar(drill.confirming || drill.failed || drill.phase == .saving || drill.phase == .feedback
                        ? "Разбор с Майей" : title,
                     back: drill.phase == .question ? "Выйти" : "Назад", id: "mistake.exit",
                     close: drill.phase == .question, canLeave: drill.allowsBack && !drill.confirming, action: back)
        .accessibilityAction(.escape, back)
        .task(id: source) {
            await Task.yield()
            if !Task.isCancelled { focus = drill.confirming ? .resume : .heading }
        }
        .onChange(of: drill.canContinue) {
            guard drill.canContinue else { return }
            if drill.phase == .question { answerFocus = 0 } else { ready = true }
        }
    }

    private func player(_ send: @escaping Send) -> some View {
        PracticeMovie(content: content, lesson: drill.lesson, sign: drill.movie,
                    videoWidth: size.isAccessibilitySize ? 308 : 244) { event in
            switch event {
            case .watched: send(.watched)
            case .failed: send(.failed)
            }
        }
        .id(drill.token)
        .frame(maxWidth: .infinity)
    }

    private func trouble(_ send: @escaping Send) -> some View {
        Button {
            send(.failed)
        } label: {
            Text("Не получается посмотреть")
                .font(.subheadline.bold()).foregroundStyle(Color.practiceAccent)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("mistake.trouble")
    }

    private func examples(_ send: @escaping Send) -> some View {
        MayaExercisePanels {
            Text(lesson.title).font(.headline).foregroundStyle(Color.practiceAccent)
                .accessibilityFocused($focus, equals: .heading)
            if let explanation { Text(explanation).fixedSize(horizontal: false, vertical: true) }
        } media: {
            examplesPicker(send)
            player(send)
        } response: {
            exampleActions(send)
        }
    }

    @ViewBuilder private func examplesPicker(_ send: @escaping Send) -> some View {
        if drill.pair != nil {
            let layout = size >= .xxLarge ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                ForEach(drill.examples.indices, id: \.self) { i in
                    let watched = drill.watched.contains(i)
                    let label = "\(i + 1) · " + name(drill.examples[i])
                    Button { send(.select(i)) } label: {
                        HStack(spacing: 5) {
                            if watched { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                            Text(label)
                        }
                    }
                    .buttonStyle(PracticeButtonStyle(primary: drill.tab == i))
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(drill.tab == i ? .isSelected : [])
                    .accessibilityRemoveTraits(drill.tab == i ? [] : .isSelected)
                    .accessibilityValue(watched ? "Просмотрен" : "Не просмотрен")
                    .accessibilityIdentifier("mistake.clip.\(i)")
                }
            }
        }
    }

    @ViewBuilder private func exampleActions(_ send: @escaping Send) -> some View {
        if drill.canContinue {
            Label(drill.pair == nil ? "Пример просмотрен" : "Оба примера просмотрены", systemImage: "checkmark.circle")
                .font(.headline).foregroundStyle(Color.practiceAccent)
                .accessibilityFocused($ready).accessibilityIdentifier("mistake.seen")
            if let pair = drill.pair {
                PairExplanation(pair: pair, content: content)
            } else {
                MayaNote { Text(lesson.signs[drill.movie].cue) }
                if let row = memory.mistakes?[drill.key] {
                    Button("Сравнить жесты") { leave(.compare(SignPair(drill.key, row.other))) }
                        .accessibilityIdentifier("mistake.compare")
                }
            }
            Text("Это тренировка. Проверку по памяти пройдём отдельно.").font(.subheadline)
                .foregroundStyle(Color.practiceHint)
        } else if drill.watched.contains(drill.tab) {
            Button("Посмотреть другой жест") { send(.select(1 - drill.tab)) }
                .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("mistake.other")
        } else {
            Text("Посмотрите ролик до конца.").font(.subheadline).foregroundStyle(Color.practiceHint)
        }
        trouble(send)
    }

    private func question(_ send: @escaping Send) -> some View {
        MayaExercisePanels {
            if case let .delayed(q) = drill.mode {
                Text(q.prompt).font(.headline).accessibilityFocused($focus, equals: .heading)
            } else {
                Text("Выберите значение жеста.").font(.headline).accessibilityFocused($focus, equals: .heading)
            }
        } media: {
            player(send)
        } response: {
            choices(send)
        }
    }

    @ViewBuilder private func choices(_ send: @escaping Send) -> some View {
        let source = drill.token
        let unlocked = drill.canContinue
        if unlocked {
            Text("Выберите ответ").font(.headline)
        } else {
            Text("Варианты появятся после просмотра.").foregroundStyle(Color.practiceHint)
                .accessibilityIdentifier("mistake.locked")
        }
        PracticeAnswers(count: drill.options.count, lesson: lesson, words: true, unlocked: unlocked) { index in
            let option = drill.options[index]
            Button(name(option)) { send(.answer(option)) }
                .accessibilityIdentifier("mistake.option.\(index)")
                .accessibilityFocused($answerFocus, equals: index)
                .onScrollVisibilityChange(threshold: 0.1) { visible in
                    guard visible, phase == .active, source == drill.token, drill.canContinue else { return }
                    visibleWords.insert(CardKey(lesson: drill.lesson, sign: option))
                }
        }
        if unlocked {
            Button("Есть сомнения") { send(.answer(nil)) }.accessibilityIdentifier("mistake.doubt")
        }
        trouble(send)
    }

    @ViewBuilder private var feedback: some View {
        let match = drill.choice == drill.target
        let wrong = !match && drill.choice != nil
        VStack(alignment: .leading, spacing: 7) {
            Label(match ? "Ответ совпал с примером" : "В примере — «" + name(drill.target) + "»",
                  systemImage: match ? "checkmark.circle.fill" : "play.rectangle")
                .font(.headline).foregroundStyle(Color.practiceAccent)
            if let choice = drill.choice {
                Text("Ваш выбор · " + name(choice))
            } else {
                Text("Вы отметили сомнение. Новая ошибка не добавлена.")
            }
        }.practiceCard().accessibilityIdentifier("mistake.feedback")
        MayaNote {
            Text(name(drill.target)).bold()
            Text(lesson.signs[drill.target].cue)
            if let choice = drill.choice, wrong {
                Divider()
                Text(name(choice)).bold()
                Text(lesson.signs[choice].cue)
            }
        }
        if drill.delayed {
            if match {
                Text("Вы узнали значение без подсказки. Жест теперь в разделе «Вспомнили позже».")
                Button("История повторений") { leave(.history) }.accessibilityIdentifier("mistake.history")
            } else if let entry = memory.mistakes?[drill.key] {
                Text("Следующая проверка · " + entry.due.reviewText).bold()
                Button("Сравнить жесты") { leave(.compare(SignPair(drill.key, entry.other))) }
                    .accessibilityIdentifier("mistake.compare")
            }
        } else {
            Text("Тренировка не меняет историю ошибок.").font(.subheadline).foregroundStyle(Color.practiceHint)
            if !match, let pair = drill.pair ?? drill.choice.map({ SignPair(drill.key, $0) }) {
                Button("Сравнить ещё раз") { leave(.compare(pair)) }
                    .accessibilityIdentifier("mistake.compare")
            }
        }
        if !drill.isLast {
            Button(returnTitle) { leave(.center) }.accessibilityIdentifier("mistake.return")
        }
    }
}
