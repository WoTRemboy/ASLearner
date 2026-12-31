import SwiftUI

struct LessonMapDetail: View {
    let content: PracticeContent
    let memory: PracticeMemory
    let index: Int
    let deferred: Bool
    let returning: MapFocus?
    let start: () -> Void
    let card: (CardKey) -> Void
    let compare: (SignPair) -> Void
    @Environment(\.dynamicTypeSize) private var size
    @AccessibilityFocusState private var focus: MapFocus?

    private var lesson: PracticeContent.Lesson { content.lessons[index] }
    private var progress: ProgressModel? {
        memory.enabled ? ProgressModel(schedule: memory.schedule, history: memory.history, now: .now) : nil
    }

    private var prioritizeComparison: Bool {
        if deferred { return true }
        guard let progress else { return false }
        return memory.mistakes?.pending.contains { $0.lesson == index } == true ||
            progress.schedule.records.contains { key, entry in key.lesson == index && entry.prioritySince != nil }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PracticeHeading(lesson.title)
                    HStack(spacing: 15) {
                        if !size.isAccessibilitySize {
                            MapTopicArtwork(index: index, diameter: 70, numbered: false)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Урок \(index + 1) из 10").font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.practiceAccent)
                            if let progress {
                                Text("В работе · \(progress.coverage(index)) из 5")
                                    .font(.title3.bold()).foregroundStyle(Color.mayaTeal)
                            } else {
                                Text("5 жестов").font(.title3.bold())
                                Text("Без сохранения").font(.subheadline).foregroundStyle(Color.practiceHint)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }.accessibilityElement(children: .combine)
                    if deferred {
                        PracticeNotice(text: "Вы открыли подсказки. Проверка этих жестов отложена.")
                            .accessibilityIdentifier("map.assisted")
                    }
                    Button("К заданиям урока", action: start)
                        .buttonStyle(PracticeButtonStyle(primary: true))
                        .accessibilityHint("Занятие из 10 шагов и 12 видов заданий")
                        .accessibilityIdentifier("map.practice")
                        .accessibilityFocused($focus, equals: .practice)
                        .id(MapFocus.practice)
                    if prioritizeComparison { comparison }
                    VStack(alignment: .leading, spacing: 9) {
                        Text("Карточки жестов").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                        signs
                    }
                    if !prioritizeComparison { comparison }
                    PracticeNotice(text: "Учебные примеры ждут проверки специалистом РЖЯ. Занятие не меняет прогресс курса.")
                }
                .frame(maxWidth: 540, alignment: .leading)
                .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
            .task {
                guard let returning else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                if returning != .practice { proxy.scrollTo(returning) }
                focus = returning
            }
        }
    }

    private var signs: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lesson.signs.indices, id: \.self) { sign in
                let key = CardKey(lesson: index, sign: sign)
                let name = lesson.signs[sign].label
                let status = progress.map { $0.included(key) ? "В работе" : "Без записи" }
                if sign > 0 { Divider().padding(.leading, size.isAccessibilitySize ? 12 : 57) }
                Button { card(key) } label: {
                    HStack(spacing: 12) {
                        if !size.isAccessibilitySize {
                            PracticeIcon(symbol: "play.fill", size: 33)
                        }
                        let arrangement = size >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                                           : AnyLayout(HStackLayout())
                        arrangement {
                            Text(name).font(.headline)
                            if size < .xxLarge { Spacer(minLength: 2) }
                            if let status {
                                Text(status).font(.footnote.weight(.semibold))
                                    .foregroundStyle(progress?.included(key) == true ? Color.mayaTeal : .practiceHint)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.forward")
                            .font(.footnote.bold()).foregroundStyle(Color.practiceAccent)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .padding(.vertical, 12).padding(.horizontal, 14).frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name + (status.map { ". " + $0 } ?? ""))
                .accessibilityHint("Открыть карточку")
                .accessibilityIdentifier("map.card.\(sign)")
                .accessibilityFocused($focus, equals: .card(sign))
                .id(MapFocus.card(sign))
            }
        }.practiceSurface()
    }

    private var comparison: some View {
        // Every lesson supplies the authored pair [1, 2]. Personalised pairs require separate consent.
        let saved = memory.mistakes?.pairs.first { $0.lesson == index }
        let pair = saved ?? SignPair(CardKey(lesson: index, sign: 1), 2)
        let names = pair.members.map { lesson.signs[$0].label }.joined(separator: " и ")
        return PracticeLink(icon: "rectangle.split.2x1", title: "Сравнить жесты",
                            detail: (saved == nil ? "Примеры урока" : "Из ваших ошибок") + " · " + names,
                            color: .mayaTeal) { compare(pair) }
            .accessibilityIdentifier("map.compare")
            .accessibilityFocused($focus, equals: .pair)
            .id(MapFocus.pair)
    }
}

struct MapCheckDecision: View {
    let check: () -> Void
    let study: () -> Void
    let back: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                PracticeHeading("Проверка по памяти")
                PracticeIcon(symbol: "clock.arrow.circlepath", color: .mayaTeal, size: 58)
                Text("Сначала без подсказки?").font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text("Посмотрите одно движение и выберите его значение. Майя покажет жест, который дольше всего ждёт повтора. Он может быть из другого урока.")
                Text("Если открыть карточки сейчас, проверка этих жестов отложится. Ваши очки и серия не изменятся.")
                    .font(.subheadline).foregroundStyle(Color.practiceHint)
                Button("К проверке", action: check)
                    .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("map.check")
                Button("Отложить и открыть урок", action: study)
                    .buttonStyle(PracticeButtonStyle()).accessibilityIdentifier("map.study")
                Button(action: back) {
                    Text("Вернуться к карте").foregroundStyle(Color.practiceAccent)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("map.cancel")
                PracticeNotice()
            }
            .frame(maxWidth: 540, alignment: .leading)
            .padding(18).frame(maxWidth: .infinity)
        }
    }
}
