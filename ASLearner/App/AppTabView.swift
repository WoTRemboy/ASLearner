import SwiftUI

struct AppTabView: View {
    @EnvironmentObject private var appViewModel: AppViewModel

    @Environment(\.scenePhase) private var phase

    // The container is stable for the life of the scene. NavigationSplitView
    // collapses itself in narrow iPad windows without replacing the search.
    private let usesSplitBrowser = UIDevice.current.userInterfaceIdiom == .pad

    var body: some View {
        TabView {
            Tab(Texts.Tabbar.path, systemImage: "house.fill") {
                NavigationStack {
                    LearningFlowView(viewModel: appViewModel.learningFlow)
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
        .environment(\.mayaPracticeHost, appViewModel.mayaHost)
        .onChange(of: phase) {
            if phase == .background { appViewModel.mayaHost?.enteredBackground() }
        }
    }
}
