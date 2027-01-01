import SwiftUI

/// Each presenter owns its own sheet. A visit on a lesson page therefore covers the lesson,
/// without dismissing its course destination or replacing the dictionary's navigation stack.
struct MayaPracticeCover: View {
    let visit: MayaHostVisit
    @Environment(\.mayaPracticeHost) private var host
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    // Keep the loaded visit intact during the tab bar/sidebar handoff, when
    // the presenting view's optional environment can be temporarily absent.
    private struct VisitContent {
        let memory: PracticeMemory
        let course: PracticeContent
    }

    @State private var loaded: VisitContent?
    @State private var failure = false
    @State private var retry = UUID()
    private enum Focus { case checking, retry }
    @AccessibilityFocusState private var focus: Focus?

    var body: some View {
        ZStack {
            LiquidGlassBackground()
            Group {
                if let loaded {
                    MayaPracticeNavigation(content: loaded.course, memory: loaded.memory, visit: visit) {
                        dismiss()
                    }
                    .environment(loaded.memory)
                    .id(visit.id)
                } else {
                    NavigationStack { checking }
                }
            }
            .opacity(phase == .active ? 1 : 0)
            .accessibilityHidden(phase != .active)
        }
        .preferredColorScheme(.light)
        .environment(\.locale, Locale(identifier: "ru_RU"))
        .tint(.practiceAccent)
        .foregroundStyle(LiquidGlassTheme.foreground)
        .fontDesign(.rounded)
        .task(id: retry) {
            guard loaded == nil else { return }
            do {
                guard let host else { throw PracticeContent.Invalid.content }
                let draft = try await host.load()
                guard !Task.isCancelled, phase != .background else { return }
                loaded = VisitContent(memory: host.memory, course: draft)
            } catch {
                if !Task.isCancelled { failure = true }
            }
        }
        .onChange(of: phase) {
            if phase == .background { dismiss() }
        }
        .interactiveDismissDisabled()
    }

    private var checking: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if failure {
                    Image(systemName: "film.stack").font(.largeTitle).accessibilityHidden(true)
                    Text("Материалы недоступны").font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text("Не удалось проверить материалы Майи. Прогресс курса сохранён.")
                    Button("Повторить") {
                        failure = false
                        retry = UUID()
                    }
                    .buttonStyle(PracticeButtonStyle(primary: true))
                    .accessibilityFocused($focus, equals: .retry)
                    .accessibilityIdentifier("maya.retry")
                    .task { focus = .retry }
                } else {
                    ProgressView("Проверяем материалы…")
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Проверяем материалы…")
                        .accessibilityIdentifier("maya.checking")
                        .accessibilityFocused($focus, equals: .checking)
                        .task { focus = .checking }
                }
            }
            .padding(20).frame(maxWidth: 540).frame(maxWidth: .infinity)
        }
        .practiceBar("Практика с Майей", back: visit.source.rawValue, id: "maya.return", close: true) { dismiss() }
        .accessibilityAction(.escape) { dismiss() }
    }
}

private struct MayaPracticeNavigation: View {
    let content: PracticeContent
    let memory: PracticeMemory
    let visit: MayaHostVisit
    let leave: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var route: Route

    private enum Route {
        case home(MayaHubPath), map(MayaHubPath?), lesson(Int), card(CardKey)
    }

    init(content: PracticeContent, memory: PracticeMemory, visit: MayaHostVisit, leave: @escaping () -> Void) {
        self.content = content
        self.memory = memory
        self.visit = visit
        self.leave = leave
        let start: Route = switch visit.destination {
        case .map: .map(nil)
        case .today: .home(MayaHubPath(.today))
        case .progress: .home(MayaHubPath(.progress))
        case .mistakes: .home(MayaHubPath(.mistakes))
        case .lesson(let index): .lesson(index)
        case .card(let key): .card(key)
        }
        _route = State(initialValue: start)
    }

    var body: some View {
        let back = visit.source.rawValue
        switch route {
        case .home(let path):
            DailyHome(content: content, memory: memory, path: path, backTitle: back, leave: leave) { origin in
                guard phase == .active else { return }
                route = .map(origin)
            }
        case .map(let origin):
            MayaLessonMap(content: content, memory: memory, backTitle: origin?.section.backTitle ?? back,
                          atEntry: origin == nil) {
                if let origin { route = .home(origin) } else { leave() }
            }
        case .card(let key):
            NavigationStack {
                PracticeRoom(content: content, lesson: key.lesson, card: key.sign, memory: memory,
                             returnTitle: back, openToday: today, leave: leave)
            }
        case .lesson(let index):
            NavigationStack {
                PracticeRoom(content: content, lesson: index, card: nil, memory: memory,
                             returnTitle: back, openToday: today, leave: leave)
            }
        }
    }

    private func today() {
        guard phase == .active else { return }
        route = .home(MayaHubPath(.today))
    }
}
