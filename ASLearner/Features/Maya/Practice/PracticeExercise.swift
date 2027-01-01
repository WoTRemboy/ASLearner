import SwiftUI

struct PracticePlayer: View {
    let session: MayaPracticeSession
    let send: PracticeRoom.Send

    var body: some View {
        if let sign = session.movie {
            PracticeMovie(content: session.plan.content, lesson: session.plan.lesson, sign: sign) { event in
                switch event {
                case .watched: send(.watched)
                case .failed: send(.failed)
                }
            }
            .id(session.token)
            .frame(maxWidth: .infinity)
        }
    }
}

struct PracticeExercise: View {
    let session: MayaPracticeSession
    let step: PracticeStep
    let send: PracticeRoom.Send
    var focusClip = false
    @AccessibilityFocusState private var clipFocus: Int?
    @AccessibilityFocusState private var ready: Bool
    @AccessibilityFocusState private var promptFocus: Bool
    @Environment(\.dynamicTypeSize) private var type
    @AccessibilityFocusState private var answerFocus: Int?
    private var sign: PracticeContent.Lesson.Sign { session.lesson.signs[step.target] }
    private var info: PracticeContent.Practice { session.lesson.practice }
    private var watched: Bool { session.seen.contains(session.tab) }
    private var feedback: Bool { session.route == .feedback }
    private var answersVisible: Bool {
        step.kind == .description || (step.kind == .pairs ? watched : session.complete)
    }
    private var selfCheck: Bool { [.produce, .recall].contains(step.kind) }
    private var last: Bool { session.position == session.steps.count - 1 }
    private func label(_ id: Int) -> String { session.lesson.signs[id].label }

    var body: some View {
        MayaExercisePanels(spacing: step.kind == .study ? 8 : 10) {
            // Do not include the lesson title. It may name the answer.
            if feedback {
                explanation
            } else {
                question
            }
        } media: {
            if step.clips.count > 1 && (!feedback || step.kind != .reverse) { tabs }
            PracticePlayer(session: session, send: send)
        } response: {
            if feedback {
                if selfCheck {
                    if session.complete {
                        Button("Хочу повторить") { send(.request) }
                            .accessibilityFocused($ready)
                    } else {
                        gate
                    }
                }
            } else if step.kind == .study {
                // Keep help in the same place while the movie plays. The two outcomes
                // replace the instruction in the scroll view once viewing is complete.
                trouble
                if session.complete { studyActions } else { gate }
            } else {
                if session.movie != nil { gate }
                answers
                if session.movie != nil { trouble }
            }
        }
        .task {
            if focusClip { clipFocus = session.tab }
        }
        .onChange(of: watched) {
            if watched {
                if answersVisible && !feedback && !step.options.isEmpty {
                    answerFocus = 0
                } else {
                    ready = true
                }
            }
        }
    }

    private var trouble: some View {
        Button { send(.failed) } label: {
            Text("Не могу рассмотреть жест")
                .font(.subheadline.bold()).foregroundStyle(Color.practiceAccent)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("practice.trouble")
    }

    private var studyActions: some View {
        let layout = type >= .xLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            if session.round != .review {
                Button("Хочу повторить") { send(.request) }
                    .accessibilityIdentifier("practice.repeat")
            }
            next
                .accessibilityHint("Ролик просмотрен до конца")
                .accessibilityFocused($ready)
        }
    }

    private var next: some View {
        Button(last ? "К итогу" : "Дальше") { send(.next) }
            .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("practice.next")
    }

    private var gate: some View {
        let message: String = {
            if !watched { return step.options.isEmpty ? "Посмотрите ролик до конца." : "Ответы появятся после просмотра." }
            if session.complete { return step.kind == .study ? "Можно перейти дальше." : "Просмотр завершён." }
            return "Просмотрено \(session.seen.count) из \(step.clips.count). Выберите другой ролик."
        }()
        return Label(message, systemImage: watched ? "checkmark.circle.fill" : "play.circle")
            .font(.subheadline).foregroundStyle(watched ? Color.mayaTeal : .practiceHint)
            .accessibilityFocused($ready)
    }

    private func prompt(_ text: String, font: Font = .headline) -> some View {
        Text(text).font(font)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("practice.prompt")
            .accessibilityFocused($promptFocus)
            .task {
                await Task.yield()
                if !Task.isCancelled && !focusClip { promptFocus = true }
            }
    }

    @ViewBuilder private var question: some View {
        switch step.kind {
        case .study:
            prompt(sign.label, font: .title2.bold())
            Text(sign.cue).foregroundStyle(Color.practiceHint)
        case .notice:
            prompt(info.notices[step.target][0])
            if !session.daily {
                Text("Посмотрите жест «\(sign.label)».").foregroundStyle(Color.practiceHint)
            }
        case .contrast:
            prompt("Посмотрите оба жеста и сравните движения.")
        case .order:
            if info.observation {
                prompt(sign.label, font: .title3.bold())
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(info.sequence, id: \.self) { Text("•  " + $0) }
                }.practiceCard()
            } else {
                prompt("Посмотрите жест «\(sign.label)». Выберите части движения по порядку.")
            }
        case .meaning, .check:
            prompt(step.prompt, font: .title3.bold())
            if step.kind == .check {
                Text("Разбор в конце серии.").font(.subheadline).foregroundStyle(Color.practiceHint)
            }
        case .reverse:
            prompt("Где показан жест «\(sign.label)»?", font: .title3.bold())
            Text("Посмотрите все ролики, затем вернитесь к нужному.").font(.subheadline)
        case .pairs:
            prompt("Подберите слово к каждому ролику. Повторное нажатие снимает выбор.")
        case .description:
            prompt("Как выглядит жест «\(sign.label)»?", font: .title3.bold())
        case .album:
            album
            prompt(step.prompt)
        case .recall:
            prompt("Вспомните значение жеста без подсказок.")
        case .produce:
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "hand.raised.fill").font(.system(size: 44)).foregroundStyle(Color.practiceAccent)
                prompt("Покажите жест «\(sign.label)»", font: .title.bold())
                Text("Сначала попробуйте по памяти. Затем сравните своё движение с примером Майи.")
                Label("Камера выключена. Вы проверяете себя сами.", systemImage: "video.slash")
                    .font(.subheadline).foregroundStyle(Color.practiceHint)
            }.practiceCard()
        }
    }

    private var album: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(info.album.indices, id: \.self) { i in
                let visible = i < session.position || (feedback && i == session.position)
                let status = visible ? label(info.album[i].target) : (i == session.position ? "Сейчас" : "Дальше")
                let layout = type >= .xxLarge
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    Label("Страница \(i + 1)", systemImage: visible ? "book.fill" : "book")
                    if type < .xxLarge { Spacer(minLength: 0) }
                    Text(status).bold()
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .foregroundStyle(i == session.position ? Color.practiceAccent : .practiceHint)
                .contentShape(.accessibility, Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel("Страница \(i + 1)")
                .accessibilityValue(Text(status))
                .accessibilityIdentifier("album.page.\(i)")
            }
        }.font(.subheadline).practiceCard()
    }

    private var tabs: some View {
        let named = step.kind == .contrast
        let vertical = type.isAccessibilitySize || (named && type >= .xxLarge)
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ForEach(step.clips.indices, id: \.self) { i in
                let checked = session.seen.contains(i)
                Button {
                    send(.tab(i))
                } label: {
                    HStack(spacing: 4) {
                        if checked { Image(systemName: "checkmark").font(.caption.bold()).accessibilityHidden(true) }
                        Text(named ? label(step.clips[i]) : String(i + 1))
                    }
                }
                .modifier(ClipChoiceStyle(numberedGrid: step.kind == .reverse, selected: session.tab == i))
                .accessibilityLabel(named ? label(step.clips[i]) : "Ролик \(i + 1)")
                .accessibilityValue(checked ? "Просмотрен" : "Не просмотрен")
                .accessibilityAddTraits(session.tab == i ? .isSelected : [])
                .accessibilityRemoveTraits(session.tab == i ? [] : .isSelected)
                .accessibilityIdentifier("clip.\(i)")
                .accessibilityFocused($clipFocus, equals: i)
            }
        }
    }

    private func option(_ id: Int) -> String {
        switch step.kind {
        case .notice: return info.notices[step.target][id]
        case .description: return info.descriptions[id]
        case .order:
            let number = session.sequence.firstIndex(of: id).map { "\($0 + 1). " } ?? ""
            return number + info.sequence[id]
        case .pairs:
            let i = step.clips.firstIndex { session.matches[$0] == id }
            return label(id) + (i.map { " · Ролик \($0 + 1)" } ?? "")
        default: return label(id)
        }
    }

    @ViewBuilder private var options: some View {
        let words = [.meaning, .pairs, .album, .check].contains(step.kind)
        PracticeAnswers(count: step.options.count, lesson: session.lesson, words: words, unlocked: answersVisible) { i in
            let id = step.options[i]
            let assigned = step.kind == .pairs && session.matches[step.clips[session.tab]] == id
            let ordered = step.kind == .order && session.sequence.contains(id)
            Button(option(id)) { send(.pick(id)) }
                .buttonStyle(PracticeButtonStyle(primary: assigned))
                .disabled(ordered)
                .accessibilityAddTraits(assigned || ordered ? .isSelected : [])
                .accessibilityIdentifier("answer.\(i)")
                .accessibilityFocused($answerFocus, equals: i)
                .onScrollVisibilityChange(threshold: 0.1) { visible in
                    if words && visible { send(.visibleWord(id)) }
                }
        }
    }

    @ViewBuilder private var answers: some View {
        switch step.kind {
        case .order where !info.observation:
            options
            if session.complete {
                Button("Отменить шаг") { send(.undo) }.disabled(session.sequence.isEmpty)
            }
        case .pairs:
            options
        case .notice, .meaning, .check, .description, .album:
            options
            if (step.kind == .check || session.daily) && session.complete {
                Button("Есть сомнения") { send(.doubt) }
            }
        default:
            EmptyView()
        }
    }

    /// This is built with the same source token as the question, even when it is pinned.
    @ViewBuilder var advance: some View {
        if feedback {
            if selfCheck {
                if session.complete {
                    Button("Вспомнилось") { send(.remembered) }
                        .buttonStyle(PracticeButtonStyle(primary: true))
                }
            } else {
                next
            }
        } else {
            switch step.kind {
            case .order where info.observation:
                if session.complete { next }
            case .order:
                Button("Проверить порядок") { send(.verify) }
                    .buttonStyle(PracticeButtonStyle(primary: true))
                    .disabled(!session.complete || session.sequence.count != 3)
            case .contrast, .recall, .produce:
                let enabled = session.complete || step.kind == .produce
                let title = step.kind == .contrast ? "Показать отличие" :
                    (step.kind == .produce ? "Свериться с Майей" : "Показать значение")
                if enabled {
                    Button(title) { send(.reveal) }
                        .buttonStyle(PracticeButtonStyle(primary: true))
                        .accessibilityIdentifier("practice.reveal")
                }
            case .reverse:
                if session.complete {
                    Button("Выбрать ролик \(session.tab + 1)") { send(.verify) }
                        .buttonStyle(PracticeButtonStyle(primary: true))
                        .accessibilityIdentifier("practice.chooseClip")
                }
            case .pairs:
                Button("Сверить пары") { send(.verify) }
                    .buttonStyle(PracticeButtonStyle(primary: true))
                    .disabled(!session.complete || session.matches.count != 3)
            default:
                EmptyView()
            }
        }
    }

    @ViewBuilder private var explanation: some View {
        if step.kind == .album { album }
        VStack(alignment: .leading, spacing: 9) {
            if let i = step.contrast {
                Text(info.contrasts[i].cue)
            } else if step.kind == .pairs {
                ForEach(step.clips.indices, id: \.self) { i in
                    Text("Ролик \(i + 1) · " + label(step.clips[i])).bold()
                }
            } else {
                Text("В этом примере — «\(sign.label)»").font(.title3.bold())
                if step.kind == .notice {
                    Text(info.notices[step.target][1]).font(.headline)
                } else if step.kind == .order {
                    ForEach(info.sequence.indices, id: \.self) { i in
                        Text("\(i + 1). " + info.sequence[i])
                    }
                } else if step.kind == .reverse {
                    Text("Ролик \((step.clips.firstIndex(of: step.target) ?? 0) + 1)").bold()
                }
                Text(sign.cue)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 2)
            }
        }.practiceCard()
    }
}

/// Keep the four anonymous choices in a stable row. The checkmark and number
/// share one touch surface, even when the selected clip becomes watched.
private struct ClipChoiceStyle: ViewModifier {
    let numberedGrid: Bool
    let selected: Bool

    func body(content: Content) -> some View {
        if numberedGrid {
            content
                .buttonStyle(NumberedClipStyle(selected: selected))
                .contentShape(.accessibility, Rectangle())
                .accessibilityActivationPoint(.center)
        } else {
            content.buttonStyle(PracticeButtonStyle(primary: selected))
        }
    }

    private struct NumberedClipStyle: ButtonStyle {
        let selected: Bool

        func makeBody(configuration: Configuration) -> some View {
            let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
            configuration.label
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(selected ? Color.white : .practiceAccent)
                .background(selected ? Color.practiceAccent : .white, in: shape)
                .overlay { shape.strokeBorder(Color.practiceAccent, lineWidth: selected ? 3 : 1) }
                .contentShape(Rectangle())
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}
