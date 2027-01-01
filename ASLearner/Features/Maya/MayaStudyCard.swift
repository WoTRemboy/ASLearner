import SwiftUI
import QuickLook

/// One example, shared between a lesson page and the offline dictionary.
struct MayaStudyCard: View {
    let sign: GestureModel
    var position: Int?
    var total: Int?
    var assessmentLabel: String?
    var layout: StudyLayout?
    @EnvironmentObject private var app: AppViewModel
    @State private var comparison: MayaComparisonSession?
    @State private var rehearsal = false
    @State private var credits = false

    @Environment(\.mayaPracticeHost) private var host
    @Environment(\.mayaPracticeVisibility) private var practiceVisibility
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type
    @AccessibilityFocusState(for: .voiceOver) private var compareFocused: Bool
    @State private var restoreComparisonFocus = false
    @AccessibilityFocusState private var practiceFocused: Bool
    @Environment(MayaTabPresenter.self) private var presenter: MayaTabPresenter?
    @State private var practicing = false

    private func markVisibleSign() {
        guard phase == .active, !practicing, let host,
              let key = host.index.key(for: sign) else { return }
        host.memory.markAssisted([key])
    }

    private var suspended: Bool {
        if practicing || comparison != nil { return true }
        return rehearsal || credits
    }

    private func present(_ tool: MayaComparison) {
        guard phase == .active, !suspended else { return }
        practiceVisibility?.wrappedValue = true
        if case .choose = tool { restoreComparisonFocus = true }
        comparison = MayaComparisonSession(tool)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if let position, let total {
                    let layout = type >= .xxLarge
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                        : AnyLayout(HStackLayout(spacing: 8))
                    layout {
                        Text(sign.russianName)
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Жест \(position) из \(total)")
                            .font(.subheadline.weight(.semibold))
                    }
                } else {
                    Text("\(sign.category) · \(sign.difficulty.rawValue) уровень")
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                }
                Button {
                    credits = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Источник Slovo и лицензия")
            }
            .fixedSize(horizontal: false, vertical: true)
            Text("Учебный пример · Ожидает проверки специалистом РЖЯ")
                .font(.caption)
                .foregroundStyle(.primary.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)

            // Both variants keep a single player and the same action owners.
            // Swapping two complete cards would discard playback on every resize.
            let beside = layout?.sideBySideExample == true
            let panes = beside
                ? AnyLayout(HStackLayout(alignment: .top, spacing: 28))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            panes {
                MayaPlayer(sign: sign, suspended: suspended,
                           pin: host?.index.key(for: sign) == nil ? nil : { present(.freeze($0)) })
                    .id(sign.id)
                    .frame(maxWidth: beside ? layout?.exampleWidth : (position == nil ? 320 : 260))
                    .frame(maxWidth: beside ? nil : .infinity)
                instructions
            }
            .padding(.top, beside && layout?.shortExample == false ? 12 : 0)
        }
        .accessibilityHidden(suspended)
        .onAppear { markVisibleSign() }
        .onChange(of: phase) { markVisibleSign() }
        .fullScreenCover(item: $comparison, onDismiss: {
            practiceVisibility?.wrappedValue = false
            if restoreComparisonFocus {
                restoreComparisonFocus = false
                compareFocused = true
            }
            markVisibleSign()
        }) { tool in
            MayaComparisonView(sign: sign, session: tool)
        }
        .fullScreenCover(isPresented: $rehearsal) {
            MayaRehearsal(sign: sign)
        }
        .sheet(isPresented: $credits) { MayaCredits() }
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(sign.executionDescription)
                .font(.body)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            if let assessmentLabel {
                Label(assessmentLabel, systemImage: "person.crop.square")
                    .font(.callout.weight(.medium))
            }

            if let host, let presenter, let key = host.index.key(for: sign) {
                Button {
                    guard phase == .active, !suspended, presenter.visit == nil else { return }
                    host.memory.markAssisted([key])
                    practiceVisibility?.wrappedValue = true
                    practicing = true
                    let item = MayaHostVisit(destination: .card(key), source: position == nil ? .dictionary : .theory)
                    presenter.show(item) {
                        practicing = false
                        practiceVisibility?.wrappedValue = false
                        markVisibleSign()
                        practiceFocused = true
                    }
                } label: {
                    VStack(spacing: 4) {
                        Label("Потренироваться с Майей", systemImage: "play.circle.fill").font(.headline)
                        Text("Без камеры · Отдельная практика").font(.subheadline)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.glass)
                .foregroundStyle(colorScheme == .dark ? Color.white : Color.practiceAccent)
                .accessibilityIdentifier("maya.card")
                .accessibilityFocused($practiceFocused)
            }

            LiquidGlassButton(title: "Повторить с камерой", systemImage: "camera.viewfinder",
                              tint: Color.SupportColors.blue) {
                rehearsal = true
            }

            if position == nil, let host, let key = host.index.key(for: sign) {
                let others = app.gestures.filter {
                    $0.id != sign.id && host.index.key(for: $0)?.lesson == key.lesson
                }
                if !others.isEmpty {
                    Button {
                        present(.choose(others))
                    } label: {
                        Label("Сравнить с другим жестом", systemImage: "rectangle.split.2x1")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("study.compare")
                    .accessibilityFocused($compareFocused)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MayaCredits: View {
    @Environment(\.dismiss) private var dismiss
    @State private var document: URL?

    var body: some View {
        NavigationStack {
            List {
                Section("Жесты и записи") {
                    Text("Slovo, Russian Sign Language Dataset · ICVS 2023")
                    Text("Alexander Kapitanov, Karina Kvanchiani, Alexander Nagaev, Elizaveta Petrova")
                    Link("Проект Slovo", destination: URL(string: "https://github.com/hukenovs/slovo")!)
                }
                Section("Майя · Версия 6") {
                    Text("Движения рук и мимика Майи адаптированы по видеопримерам Slovo. При перекрытии пальцев их положение восстановлено приблизительно.")
                    Text("Условия указания авторства и распространения на тех же условиях приведены в лицензии Slovo.")
                    if let url = Bundle.main.url(forResource: "Slovo-license-ru", withExtension: "pdf") {
                        Button("Лицензия Slovo") { document = url }
                    }
                    if let url = Bundle.main.url(forResource: "MayaCredits", withExtension: "txt") {
                        Button("Авторы и список записей") { document = url }
                    }
                }
            }
            .navigationTitle("Источники")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
            .quickLookPreview($document)
        }
    }
}
