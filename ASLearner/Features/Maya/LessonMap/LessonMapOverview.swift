import SwiftUI

enum MapFocus: Hashable {
    case next, lesson(Int), settings, practice, card(Int), pair
}

struct MapViewport {
    let offset: CGFloat
    let type: DynamicTypeSize
    let layout: MapLayout
}

struct LessonMapOverview: View {
    let model: LessonMapModel
    @Binding var layout: MapLayout
    @Binding var savedViewport: MapViewport?
    let returning: MapFocus?
    let next: (LessonMapModel.Next) -> Void
    let settings: () -> Void
    let open: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focus: MapFocus?
    @State private var position = ScrollPosition(edge: .top)
    @State private var offset: CGFloat = 0

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    VStack(alignment: .leading, spacing: 8) {
                        PracticeHeading("Карта уроков")
                        coverage
                        PracticeNotice(text: "Учебные примеры · Без оценки")
                    }.id("map.top")
                    suggestion
                    if size.isAccessibilitySize {
                        Text("При крупном шрифте уроки показаны списком.")
                            .font(.subheadline).foregroundStyle(Color.practiceHint)
                    } else {
                        Picker("Вид уроков", selection: $layout) {
                            Text("Карта").tag(MapLayout.path)
                            Text("Список").tag(MapLayout.list)
                        }.pickerStyle(.segmented).frame(minHeight: 44)
                            .accessibilityIdentifier("map.layout")
                    }
                    LessonMapTopics(topics: model.topics, layout: layout.effective(for: size),
                                    focus: $focus, open: open)
                    if model.total != nil {
                        Text("В работе — разные жесты из сохранённых занятий и расписания. Каждый жест учитывается один раз.")
                            .font(.subheadline).foregroundStyle(Color.practiceHint)
                    }
                    PracticeNotice(text: "Учебные примеры ждут проверки специалистом РЖЯ. Практика не меняет опыт курса.")
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy) {
                            proxy.scrollTo("map.top", anchor: .top)
                        }
                        focus = model.next == nil ? .settings : .next
                    } label: {
                        Label("К началу", systemImage: "arrow.up")
                            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(Color.practiceAccent)
                        .accessibilityIdentifier("map.top")
                }
                .frame(maxWidth: 540, alignment: .leading)
                .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 18)
                .frame(maxWidth: .infinity)
            }
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                max(0, geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, current in offset = current }
            .onDisappear {
                savedViewport = MapViewport(offset: offset, type: size, layout: layout)
            }
            .task {
                guard let returning else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                if let savedViewport, savedViewport.type == size, savedViewport.layout == layout {
                    position.scrollTo(y: savedViewport.offset)
                } else if case .lesson = returning {
                    proxy.scrollTo(returning)
                }
                focus = returning
            }
        }
    }

    @ViewBuilder private var coverage: some View {
        if let total = model.total {
            let arrangement = size >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                                               : AnyLayout(HStackLayout())
            VStack(spacing: 9) {
                arrangement {
                    Text("10 уроков").foregroundStyle(Color.practiceHint)
                    if size < .xxLarge { Spacer() }
                    Text("В работе · \(total) из 50").foregroundStyle(Color.mayaTeal)
                }
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) {
                    ForEach(model.topics) { topic in
                        GeometryReader { bounds in
                            Capsule().fill(Color.practiceAccent.opacity(0.15))
                            Capsule().fill(Color.mayaTeal)
                                .frame(width: bounds.size.width * CGFloat(topic.count ?? 0) / 5)
                        }
                    }
                }.frame(height: 6)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("10 уроков. В работе \(total) из 50 жестов")
            .accessibilityIdentifier("map.coverage")
        } else {
            Text("10 уроков · 50 жестов").font(.subheadline.bold())
                .foregroundStyle(Color.practiceHint)
                .accessibilityIdentifier("map.catalogue")
        }
    }

    private var suggestion: some View {
        let message = MapSuggestion(model)
        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(message.kicker, systemImage: message.symbol)
                        .font(.footnote.bold()).foregroundStyle(Color.practiceAccent)
                    Text(message.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("map.suggestion")
                    Text(message.detail).font(.subheadline).foregroundStyle(Color.practiceHint)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if size < .xxLarge {
                    Image(message.artwork)
                        .resizable().scaledToFit().frame(width: 76, height: 76)
                        .rotationEffect(.degrees(6))
                        .accessibilityHidden(true)
                }
            }
            if let action = model.next {
                Button(message.button) { next(action) }
                    .buttonStyle(PracticeButtonStyle(primary: true))
                    .accessibilityIdentifier("map.next")
                    .accessibilityFocused($focus, equals: .next)
                if model.access == .off {
                    Button(action: settings) {
                        Text("О памяти").font(.headline).foregroundStyle(Color.practiceAccent)
                            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityFocused($focus, equals: .settings)
                    .accessibilityIdentifier("map.memory")
                }
            } else {
                Button(message.button, action: settings)
                    .buttonStyle(PracticeButtonStyle(primary: true))
                    .accessibilityIdentifier("map.memory")
                    .accessibilityFocused($focus, equals: .settings)
            }
        }.practiceCard(padding: 17, radius: 26)
    }
}

private struct MapSuggestion {
    var kicker = "Майя предлагает"
    var symbol = "sparkles"
    var artwork = "MayaLessonMap"
    let title: String
    let detail: String
    let button: String

    init(_ model: LessonMapModel) {
        switch model.next {
        case .check:
            kicker = "Пора повторить"
            symbol = "clock"
            title = "Проверка по памяти"
            detail = "Один жест без подсказки. Можно отложить."
            button = "К проверке"
        case .daily where model.access == .off:
            kicker = "Память выключена"
            symbol = "clock.arrow.circlepath"
            title = "5 жестов с Майей"
            detail = "Попробуйте подборку дня или выберите любой урок."
            button = "Начать без сохранения"
        case .daily:
            title = model.total == 0 ? "Пять первых жестов" : "Подборка дня"
            detail = model.total == 0 ? "Начните с подборки дня или выберите любой урок."
                                      : "Пять жестов с учётом ваших ответов."
            button = "К подборке дня"
        case .extra(let count):
            title = "Пора повторить"
            detail = "Подборка дня пройдена. Остались жесты, которые пора вспомнить."
            button = count == 1 ? "Повторить 1 жест" : count == 5 ? "Повторить 5 жестов" : "Повторить \(count) жеста"
        case .lesson(let index):
            let topic = model.topics[index]
            title = topic.title
            artwork = "MayaTopic\(index + 1)"
            detail = model.total == 50 ? "Все жесты в работе. Попробуйте «Слово по памяти»."
                : topic.review ? "Сравните два примера из этого урока."
                : "Здесь ещё есть новые жесты. Начните с карточек."
            button = "Продолжить"
        case nil where model.access == .paused:
            kicker = "Память на паузе"
            symbol = "pause.circle"
            title = "Выберите любой урок"
            detail = "Занимайтесь без сохранения. Прежние записи скрыты."
            button = "О паузе"
        case nil:
            kicker = "Память недоступна"
            symbol = "exclamationmark.triangle"
            title = "Записи не открылись"
            detail = "Занимайтесь без сохранения. Прежние данные останутся на месте."
            button = "Как восстановить доступ"
        }
    }
}
