import SwiftUI

/// The map and the hub share the same opt-ins, data retention text and recovery actions.
struct PracticeMemoryPage: View {
    let content: PracticeContent
    let memory: PracticeMemory
    let backTitle: String
    let mistakes: () -> Void
    let back: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var problem: String?
    @State private var confirming = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PracticeHeading("Память практики")
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle").font(.headline)
                }
                preferences
            }
            .frame(maxWidth: 540, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PracticeButtonStyle())
        .practiceBar("Память практики", back: backTitle, id: "memory.back", action: back)
        .accessibilityAction(.escape, back)
        .alert("Очистить память практики?", isPresented: $confirming) {
            Button("Отмена", role: .cancel) {}
            Button("Очистить", role: .destructive) {
                update("Не удалось очистить память.") { try memory.erase() }
            }
        } message: {
            Text("Расписание, разборы ошибок и пары, календарь, счётчики жестов, цели, серии, награды, опыт, задания дня и недели, испытания месяца, значки, рамки, усилители, лига, дуэль, монеты, покупки и заморозки этой практики на устройстве будут удалены. Память отключится. Прогресс курса сохранится.")
        }
    }

    private func update(_ message: String, action: () throws -> Void) {
        guard phase == .active else { return }
        do {
            try action()
            problem = nil
        } catch { problem = message }
    }

    @ViewBuilder private var preferences: some View {
        if !memory.persistent {
            Text("В режиме предпросмотра память отключена.")
        } else if memory.broken {
            MemoryRecovery(memory: memory)
        } else {
            Toggle("Запоминать занятия", isOn: Binding(get: { memory.enabled }, set: { value in
                update("Не удалось изменить настройку.") { try memory.setEnabled(value) }
            }))
            .font(.headline).tint(Color.practiceAccent).accessibilityIdentifier("memory.enabled")
            .practiceCard()
            if memory.enabled || memory.paused {
                Text(memory.paused ? "Память на паузе" : "Если выключить память").font(.headline)
                Text("Записи и покупки сохраняются, прогресс и магазин скрыты. Занятия на паузе не учитываются. Таймер усилителя продолжает отсчёт. Защита серии возобновится после следующего сохранённого раунда.")
                    .font(.subheadline).foregroundStyle(Color.practiceHint).fixedSize(horizontal: false, vertical: true)
            } else {
                MemoryIntro()
                PracticeNotice(text: "Память практики не меняет прогресс курса")
            }
        }
        if memory.persistent {
            if memory.scheduleOnly {
                Text("В этом профиле есть только расписание. Когда память включена, в разделе «Мой прогресс» можно добавить календарь, счётчики, цели, опыт, задания, испытания месяца, коллекцию значков, лиги и магазин.")
                    .font(.subheadline).foregroundStyle(Color.practiceHint)
            } else {
                MemoryRetention()
                if memory.history != nil {
                    MistakeEntry(memory: memory) { mistakes() }
                }
            }
            if memory.enabled || memory.paused || memory.broken {
                Button("Очистить память…", role: .destructive) { confirming = true }
                    .buttonStyle(.bordered).tint(.red).controlSize(.large).buttonSizing(.flexible)
                    .accessibilityIdentifier("memory.erase")
            }
        }
        if memory.enabled {
            Text("Интервалы повторения").font(.title3.bold())
            Text("После знакомства и первого узнавания повтор назначается через сутки. Если в срок вспомнить значение без подсказки, следующий интервал составит 3, затем 7 суток. Досрочный повтор не увеличивает интервал.")
            Text("Сначала выбираем сложные жесты. После основной пятёрки можно повторить остальные жесты, для которых подошёл срок, по пять за раз.")
            Text("В расписании · \(memory.schedule.records.count) из 50").font(.headline)
            ForEach(memory.schedule.records.keys.sorted {
                ($0.lesson, $0.sign) < ($1.lesson, $1.sign)
            }, id: \.self) { key in
                ReviewDetail(content: content, key: key, entry: memory.schedule.records[key])
                    .modifier(PracticeNameExposure(memory: memory, keys: [key]))
            }
        }
    }
}

struct MemoryIntro: View {
    var body: some View {
        Text("На устройстве останутся расписание, календарь и награды. Майя запомнит, почему нужно повторить жест, в том числе если вы ошиблись. Сохранение перепутанных пар и истории разборов включается отдельно.")
            .accessibilityIdentifier("memory.scope")
            .font(.subheadline).foregroundStyle(Color.practiceHint)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct MemoryRetention: View {
    var body: some View {
        DisclosureGroup("Что сохраняется") {
            VStack(alignment: .leading, spacing: 12) {
                Label("Только на этом устройстве", systemImage: "lock.shield").font(.headline)
                Text("Видео и журнал ответов не сохраняются. Календарь охватывает 366 последних дней с занятиями.")
                Text("До очистки остаются расписание, причины повторения, счётчики жестов, цели, серии, награды, опыт, монеты, покупки, значки и рамки.")
                Text("Для заданий остаются прогресс и набор жестов за последний день и неделю занятий, время активации усилителя и последнего изменения заданий.")
                Text("Для испытаний сохраняются дата начала, число заданий за каждый день последнего месяца занятий и даты наград. В лигах остаются выбранный виртуальный соперник и итог последней завершённой недели с участием.")
                Text("Пары жестов, виды заданий, счётчики и даты разборов добавятся только с отдельного согласия. Их можно удалить отдельно.")
            }
            .font(.subheadline).foregroundStyle(Color.practiceHint)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
        }.font(.headline).tint(Color.practiceAccent).practiceCard()
    }
}

struct MemoryRecovery: View {
    let memory: PracticeMemory
    var body: some View {
        Label("Не удалось открыть память", systemImage: "exclamationmark.triangle")
            .font(.headline)
        Text("Проверьте версию сборки и материалов. Файл сохранён без изменений. Прогресс курса в безопасности.")
        Button("Повторить") { memory.reload() }
            .accessibilityIdentifier("memory.retry")
    }
}
