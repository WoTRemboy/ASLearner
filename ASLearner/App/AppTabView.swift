import SwiftUI

/// Present above the adaptive tab container so a sidebar transition never
/// replaces the active practice navigation, map page or exercise session.
@MainActor @Observable
final class MayaTabPresenter {
    var visit: MayaHostVisit?
    private var restore: (() -> Void)?

    func show(_ item: MayaHostVisit, onReturn: @escaping () -> Void) {
        guard visit == nil, restore == nil else { return }
        restore = onReturn
        visit = item
    }

    func didDismiss() {
        let action = restore
        restore = nil
        action?()
    }
}

/// Each existing modal route needs its own presenter. Attach this to the
/// stable parent of a tab or split view, never to a collapsible detail.
struct MayaVisitHost: ViewModifier {
    @State private var presenter = MayaTabPresenter()

    func body(content: Content) -> some View {
        ZStack { content.environment(presenter) }
            .accessibilityHidden(presenter.visit != nil)
            .fullScreenCover(item: $presenter.visit, onDismiss: presenter.didDismiss) { item in
                MayaPracticeCover(visit: item)
            }
    }
}

struct AppTabView: View {
    @Namespace private var courseNamespace
    @EnvironmentObject private var appViewModel: AppViewModel

    @Environment(\.scenePhase) private var phase

    // The container is stable for the life of the scene. NavigationSplitView
    // collapses itself in narrow iPad windows without replacing the search.
    private let usesSplitBrowser = StudyLayout.splitDictionary

    var body: some View {
        tabs
            .modifier(MayaVisitHost())
            .modifier(LearningCoursePresentations(viewModel: appViewModel.learningFlow, namespace: courseNamespace))
            .environment(\.mayaPracticeHost, appViewModel.mayaHost)
            .onChange(of: phase) {
                if phase == .background { appViewModel.mayaHost?.enteredBackground() }
            }
    }

    private var tabs: some View {
        TabView {
            Tab(Texts.Tabbar.path, systemImage: "house.fill") {
                NavigationStack {
                    LearningFlowView(viewModel: appViewModel.learningFlow, courseNamespace: courseNamespace)
                }
            }

            Tab(Texts.Tabbar.profile, systemImage: "person.crop.circle.fill") {
                NavigationStack {
                    ProfileView()
                }
            }

            Tab(Texts.Tabbar.settings, systemImage: "gearshape.fill") {
                NavigationStack {
                    SettingsView()
                }
            }

            Tab(Texts.Tabbar.dictionary, systemImage: "book.closed.fill", role: usesSplitBrowser ? nil : .search) {
                if usesSplitBrowser {
                    DictionaryView(presentation: .browser)
                } else {
                    NavigationStack { DictionaryView() }
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tint(Color.SupportColors.blue)
    }
}
