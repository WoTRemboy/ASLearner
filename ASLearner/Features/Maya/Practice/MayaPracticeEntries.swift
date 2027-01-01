import LearningDomain
import LearningFeature
import SwiftUI

extension EnvironmentValues {
    @Entry var mayaPracticeHost: MayaPracticeHost? = nil
    @Entry var mayaPracticeVisibility: Binding<Bool>? = nil
}

struct MayaRoadmapMenu: View {
    let host: MayaPracticeHost
    @ObservedObject var flow: LearningFlowViewModel
    // A toolbar can supply a smaller effective size than the course itself.
    let type: DynamicTypeSize
    let open: (MayaHostVisit.Destination) -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var ink: Color { colorScheme == .dark ? .white : .practiceAccent }

    var body: some View {
        Menu {
            Button { open(.map) } label: {
                Label("Карта уроков", systemImage: "map")
            }.accessibilityIdentifier("maya.map")
            Button { open(.today) } label: {
                Label("Практика на сегодня", systemImage: "calendar")
            }.accessibilityIdentifier("maya.today")
            Button { open(.mistakes) } label: {
                Label("Работа над ошибками", systemImage: "arrow.triangle.2.circlepath")
            }.accessibilityIdentifier("maya.mistakes")
            if let node = flow.detailNode, let lesson = host.index.lesson(for: node) {
                Button { open(.lesson(lesson)) } label: {
                    Label("Задания · \(node.title)", systemImage: "rectangle.stack")
                }.accessibilityIdentifier("maya.lesson")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "map.fill").imageScale(.small)
                if !type.isAccessibilitySize || flow.detailNode != nil { Text("Майя") }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(ink)
            .fixedSize()
            .frame(minWidth: 44, minHeight: 44)
        }
        .tint(ink)
        .disabled(flow.activeNode != nil || flow.isShowingSections)
        .accessibilityLabel("Практика с Майей")
        .accessibilityIdentifier("maya.menu")
    }
}

struct MayaProfileEntry: View {
    let host: MayaPracticeHost
    @Environment(\.scenePhase) private var phase
    @Environment(MayaTabPresenter.self) private var presenter: MayaTabPresenter?
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        Button {
            guard phase == .active, let presenter else { return }
            presenter.show(MayaHostVisit(destination: .progress, source: .profile)) { focused = true }
        } label: {
            LiquidGlassCard {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Label("Практика с Майей", systemImage: "hand.wave.fill")
                            .font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").accessibilityHidden(true)
                    }
                    Text(host.summary).font(.body.weight(.medium))
                    Text("Отдельный прогресс. Награды курса не меняются.")
                        .font(.subheadline).foregroundStyle(LiquidGlassTheme.mutedForeground)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Открыть прогресс практики")
        .accessibilityIdentifier("maya.profile")
        .accessibilityFocused($focused)
        .opacity(phase == .active ? 1 : 0)
        .accessibilityHidden(phase != .active)
    }
}

/// A page can remain mounted beneath a pushed screen. Only names visible on the
/// active page can change eligibility for a later blind question.
struct PracticeNameExposure: ViewModifier {
    let memory: PracticeMemory
    let keys: [CardKey]
    @Environment(\.scenePhase) private var phase
    @Environment(\.mayaHubCovered) private var covered
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: 0.1) { visible = $0 }
            .onChange(of: visible && phase == .active && !covered) {
                if visible && phase == .active && !covered { memory.markAssisted(keys) }
            }
            .onChange(of: keys) {
                if visible && phase == .active && !covered { memory.markAssisted(keys) }
            }
    }
}

/// Off-screen rows in a lazy stack may be created in advance. Only visible names count as help.
struct MayaDictionaryExposure: ViewModifier {
    let sign: GestureModel
    @Environment(\.mayaPracticeHost) private var host
    @Environment(\.scenePhase) private var phase
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: 0.01) { shown in
                visible = shown
                if shown { expose() }
            }
            .onChange(of: phase) { if visible { expose() } }
    }

    private func expose() {
        guard phase == .active, let host, let key = host.index.key(for: sign) else { return }
        host.memory.markAssisted([key])
    }
}
