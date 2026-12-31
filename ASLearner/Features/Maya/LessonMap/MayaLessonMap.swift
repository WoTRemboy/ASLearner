import SwiftUI

/// Owns only the current visit. Only one page is mounted, including during a blind check.
/// Keeping the layout and return targets here avoids preloading named cards below the video.
struct MayaLessonMap: View {
    let content: PracticeContent
    let memory: PracticeMemory
    let backTitle: String
    let atEntry: Bool
    let leave: () -> Void

    private enum Page {
        case overview, detail(Int), decision(Int?), settings, mistakes(history: Bool)
        case tasks(Int, card: Int?), set(MayaPracticeSession), drill(MistakeDrill, from: Int?)
    }

    @Environment(\.scenePhase) private var phase
    @State private var page = Page.overview
    @State private var layout = MapLayout.path
    @State private var mapFocus: MapFocus?
    @State private var savedViewport: MapViewport?
    @State private var lessonFocus: MapFocus?
    @State private var deferred = Set<Int>()
    @State private var revision = UUID()
    @AccessibilityFocusState private var settingsFocused: Bool

    var body: some View {
        NavigationStack {
            pageContent
                .id(revision)
        }
        .onChange(of: memory.generation) {
            if memory.mistakes == nil { deferred.removeAll() }
        }
    }

    @ViewBuilder private var pageContent: some View {
        switch page {
        case .overview: overview
        case .decision(let requested):
            MapCheckDecision(check: check, study: { assist(requested) }, back: back)
                .practiceBar("Проверка по памяти", back: "К карте уроков", id: "map.back", action: back)
                .accessibilityAction(.escape, back)
        case .detail(let index):
            LessonMapDetail(content: content, memory: memory, index: index, deferred: deferred.contains(index),
                            returning: lessonFocus) {
                lessonFocus = .practice
                go(.tasks(index, card: nil))
            } card: { key in
                lessonFocus = .card(key.sign)
                go(.tasks(index, card: key.sign))
            } compare: { pair in
                lessonFocus = .pair
                compare(pair, from: index)
            }
            .practiceBar(content.lessons[index].title, back: "К карте уроков", id: "map.back", action: back)
            .accessibilityAction(.escape, back)
        case .tasks(let index, let card):
            PracticeRoom(content: content, lesson: index, card: card, memory: memory,
                         returnTitle: "К уроку") { show(index) }
        case .set(let session):
            PracticeRoom(daily: session, returnTitle: "К карте уроков", leave: back)
        case .drill(let drill, let origin):
            MistakePractice(content: content, memory: memory, initial: drill, explanation: nil,
                            returnTitle: origin == nil ? "К карте уроков" : "К уроку") { destination in
                switch destination {
                case .center, .back:
                    if let origin { show(origin) } else { back() }
                case .history: go(.mistakes(history: true))
                case .compare(let pair): compare(pair, from: origin)
                }
            }
        case .settings:
            PracticeMemoryPage(content: content, memory: memory, backTitle: "К карте уроков",
                               mistakes: { go(.mistakes(history: false)) }, back: back)
        case .mistakes(let history):
            MistakeCenter(content: content, memory: memory, backTitle: "К карте уроков",
                          showHistory: history, settings: settings, leave: back)
        }
    }

    private var overview: some View {
        TimelineView(.everyMinute) { _ in
            LessonMapOverview(model: LessonMapModel(content: content, memory: memory, at: .now),
                              layout: $layout, savedViewport: $savedViewport,
                              returning: mapFocus, next: next, settings: settings) { index in
                select(index, from: .lesson(index))
            }
        }
        .practiceBar("Карта уроков", back: backTitle, id: "map.back", close: atEntry, action: leave)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: settings) {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel("Память практики")
                .accessibilityIdentifier("map.settings")
                .accessibilityFocused($settingsFocused)
                .task {
                    if mapFocus == .settings && memory.enabled { settingsFocused = true }
                }
            }
        }
        .accessibilityAction(.escape, leave)
    }

    private func go(_ destination: Page) {
        guard phase == .active else { return }
        page = destination
        revision = UUID()
    }

    private func settings() {
        mapFocus = .settings
        go(.settings)
    }

    private func back() { go(.overview) }

    private func select(_ index: Int, from focus: MapFocus) {
        guard phase == .active, case .overview = page, content.lessons.indices.contains(index) else { return }
        mapFocus = focus
        lessonFocus = nil
        if memory.mapLessonNeedsDecision(index) { go(.decision(index)) }
        else { show(index) }
    }

    private func show(_ index: Int) {
        guard phase == .active else { return }
        memory.revealMapLesson(index)
        go(.detail(index))
    }

    private func next(_ requested: LessonMapModel.Next) {
        guard phase == .active, case .overview = page else { return }
        let now = Date.now
        let current = LessonMapModel(content: content, memory: memory, at: now)
        guard requested == current.next else {
            // A change of day or a just-due question can supersede a visible action.
            back()
            return
        }
        mapFocus = .next
        switch requested {
        case .check: go(.decision(nil))
        case .lesson(let index): select(index, from: .next)
        case .daily:
            let session = MayaPracticeSession(content: content, schedule: memory.schedule,
                                              generation: memory.enabled ? memory.generation : nil, now: now)
            go(.set(session))
        case .extra:
            if let session = MayaPracticeSession.extraReview(content: content, schedule: memory.schedule,
                                                             generation: memory.generation, now: now) {
                go(.set(session))
            } else { back() }
        }
    }

    private func check() {
        guard phase == .active, case .decision = page else { return }
        guard let question = memory.memoryQuestion(content: content) else { back(); return }
        go(.drill(MistakeDrill(.delayed(question)), from: nil))
    }

    private func assist(_ requested: Int?) {
        guard phase == .active, case .decision = page else { return }
        let now = Date.now
        let due = memory.mistakes?.due(at: now, excluding: memory.assisted(at: now))
        guard let index = requested ?? due?.first?.lesson else { back(); return }
        if memory.mapLessonNeedsDecision(index, at: now) { deferred.insert(index) }
        lessonFocus = nil
        show(index)
    }

    private func compare(_ pair: SignPair, from origin: Int?) {
        guard phase == .active, pair.valid else { return }
        memory.markAssisted(pair.keys)
        go(.drill(MistakeDrill(.compare(pair)), from: origin))
    }
}
