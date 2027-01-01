import LearningDomain
import LearningFeature
import SwiftUI

struct LearningFlowView: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var viewModel: LearningFlowViewModel
    var courseNamespace: Namespace.ID?
    @Namespace private var previewNamespace
    private var namespace: Namespace.ID { courseNamespace ?? previewNamespace }
    @State private var shouldShowCurrentLessonButton = false

    @Environment(MayaTabPresenter.self) private var presenter: MayaTabPresenter?
    @State private var returningFromMaya = false
    @AccessibilityFocusState private var mayaFocused: Bool
    @AccessibilityFocusState private var courseFocus: CourseFocus?
    @Environment(\.scenePhase) private var phase

    fileprivate static let sectionsTransitionID = "learning-sections"

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ScrollViewReader { proxy in
            ZStack {
                LiquidGlassBackground()
                GeometryReader { bounds in
                    let layout = StudyLayout(size: bounds.size, type: type)
                    HStack(alignment: .top, spacing: 0) {
                        path(layout.roadmap, proxy: proxy)
                            .frame(maxWidth: 620)
                        if layout.roadmap == .columns {
                            companion(proxy: proxy)
                                .frame(width: layout.companionWidth)
                        }
                    }
                    .frame(maxWidth: StudyLayout.contentWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            // On iPad the presenting stack can remain in the accessibility
            // hierarchy underneath the practice sheet, including lesson names.
            .accessibilityHidden(presenter?.visit != nil || viewModel.activeNode != nil || viewModel.isShowingSections)
            .navigationTitle(Texts.LearningFlowPage.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if supportsPractice && !inlinePractice {
                    ToolbarItem(placement: .topBarTrailing) { practiceMenu }
                }
            }
            .onAppear {
                guard !returningFromMaya, viewModel.detailNode == nil else { return }
                scrollToCurrentNode(using: proxy, animated: false, delay: 180_000_000)
            }
            .onChange(of: viewModel.module?.id) {
                shouldShowCurrentLessonButton = false
                scrollToCurrentNode(using: proxy, animated: false, delay: 180_000_000)
            }
            .onChange(of: viewModel.currentAvailableNodeID) {
                scrollToCurrentNode(using: proxy, delay: 260_000_000)
            }
            .onChange(of: viewModel.activeNode?.id) {
                if viewModel.activeNode == nil {
                    scrollToCurrentNode(using: proxy, delay: 220_000_000)
                }
            }
        }
    }

    private var supportsPractice: Bool {
        appViewModel.mayaHost != nil && viewModel === appViewModel.learningFlow &&
        viewModel.module?.id == IntroductoryCourse.module.id
    }

    // Large text can scroll the navigation bar off the folded display.
    private var inlinePractice: Bool { type.isAccessibilitySize && viewModel.detailNode != nil }

    @ViewBuilder private var practiceMenu: some View {
        if let host = appViewModel.mayaHost {
            MayaRoadmapMenu(host: host, flow: viewModel, type: type) { target in
                guard phase == .active, let presenter, presenter.visit == nil,
                      let item = appViewModel.roadmapVisit(target) else { return }
                returningFromMaya = true
                presenter.show(item) {
                    mayaFocused = true
                    returningFromMaya = false
                }
            }
            .accessibilityFocused($mayaFocused)
        }
    }

    /// The path keeps the same scroll view, transition sources and selection
    /// when the companion column folds into the top and bottom edges.
    private func path(_ mode: StudyLayout.Roadmap, proxy: ScrollViewProxy) -> some View {
        VStack(spacing: 0) {
            if mode == .stacked { moduleHeader.padding(.bottom, 8) }
            markers(mode, proxy: proxy)
            if mode == .stacked {
                VStack(spacing: 8) {
                    detail()
                    jumpButton(proxy: proxy)
                    progress
                }
                .padding(.vertical, 8)
            }
        }
    }

    private func markers(_ mode: StudyLayout.Roadmap, proxy: ScrollViewProxy) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                if mode == .inline {
                    moduleHeader
                    progress
                    if let selected = viewModel.detailNode {
                        VStack(spacing: 12) {
                            if supportsPractice && inlinePractice {
                                practiceMenu.buttonStyle(.glass)
                            }
                            detail()
                        }
                        .id("course.selection")
                        Button {
                            proxy.scrollTo(selected.id, anchor: .center)
                            courseFocus = .marker(selected.id)
                        } label: {
                            Label("К выбранному шагу", systemImage: "arrow.down.circle")
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("course.backToStep")
                        .padding(.horizontal, 20)
                    }
                }
                LearningRoadmap(model: viewModel) {
                    LearningPathLine()
                } marker: { node, current, selected, select in
                    LearningNodeCircle(node: node, isCurrent: current, isSelected: selected, namespace: namespace) {
                        select()
                        Task { @MainActor in
                            await Task.yield()
                            guard viewModel.detailNode?.id == node.id else { return }
                            if mode == .inline {
                                revealSelection(using: proxy)
                            } else if mode == .stacked {
                                proxy.scrollTo(node.id, anchor: .center)
                            }
                            courseFocus = .detail(node.id)
                        }
                    }
                    .accessibilityFocused($courseFocus, equals: .marker(node.id))
                }
                .id(viewModel.module?.id)
                .padding(.horizontal, 10)
            }
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .coordinateSpace(name: RoadmapPosition.coordinateSpace)
        .scrollBounceBehavior(.basedOnSize, axes: [.vertical])
        .onPreferenceChange(RoadmapPosition.self) { minY in
            let show = (minY ?? 120) < -80
            guard show != shouldShowCurrentLessonButton else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                shouldShowCurrentLessonButton = show
            }
        }
        .safeAreaInset(edge: .bottom) {
            if mode == .inline && !type.isAccessibilitySize {
                jumpButton(proxy: proxy)
            }
        }
        .onChange(of: mode) { _, newMode in
            guard let selected = viewModel.detailNode else { return }
            if newMode == .inline {
                revealSelection(using: proxy)
            } else {
                proxy.scrollTo(selected.id, anchor: .center)
            }
        }
    }

    private func revealSelection(using proxy: ScrollViewProxy) {
        Task { @MainActor in
            await Task.yield()
            guard viewModel.detailNode != nil else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                proxy.scrollTo("course.selection", anchor: .top)
            }
        }
    }

    private func companion(proxy: ScrollViewProxy) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                moduleHeader
                progress
                if viewModel.detailNode != nil {
                    detail(showsBadge: true)
                } else {
                    VStack(spacing: 14) {
                        Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                            .font(.system(size: 34, weight: .medium))
                            .foregroundStyle(Color.SupportColors.blue)
                            .accessibilityHidden(true)
                        Text("Выберите шаг на карте")
                            .font(.title3.bold())
                            .multilineTextAlignment(.center)
                        if let id = viewModel.currentAvailableNodeID,
                           let next = viewModel.eligibleNode(id: id) {
                            Button {
                                viewModel.select(next)
                                scrollToCurrentNode(using: proxy)
                            } label: {
                                Label("Показать следующий шаг", systemImage: "location.fill")
                                    .font(.headline)
                                    .frame(minHeight: 40)
                            }
                            .buttonStyle(.glass)
                            .accessibilityIdentifier("course.current")
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 28)
                }
                if viewModel.detailNode != nil { jumpButton(proxy: proxy) }
            }
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder private var moduleHeader: some View {
        if let module = viewModel.module {
            Group {
                if appViewModel.learningSections.count > 1 {
                    ModuleHeaderCard(module: module, transitionID: Self.sectionsTransitionID, namespace: namespace) {
                        viewModel.showSections()
                    }
                } else {
                    ModuleHeaderCard(module: module)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder private var progress: some View {
        if viewModel.module != nil {
            ModuleProgressDock(progress: viewModel.moduleProgress, skippedCount: viewModel.skippedCount)
        }
    }

    @ViewBuilder private func detail(showsBadge: Bool = false) -> some View {
        if let detail = viewModel.detailNode {
            LearningNodeDetailCard(node: detail, showsBadge: showsBadge, focus: $courseFocus) {
                viewModel.startSelectedNodeAfterDetailDismissal()
            }
            .onAppear { markVisibleDetail() }
            .onChange(of: detail.id) { markVisibleDetail() }
            .onChange(of: phase) { markVisibleDetail() }
        }
    }

    @ViewBuilder private func jumpButton(proxy: ScrollViewProxy) -> some View {
        if shouldShowCurrentLessonButton {
            CurrentLessonButton { scrollToCurrentNode(using: proxy) }
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func markVisibleDetail() {
        guard phase == .active, presenter?.visit == nil,
              viewModel.module?.id == IntroductoryCourse.module.id,
              let host = appViewModel.mayaHost else { return }
        host.memory.markAssisted(host.index.labels(for: viewModel.detailNode))
    }

    private func scrollToCurrentNode(
        using proxy: ScrollViewProxy,
        animated: Bool = true,
        delay: UInt64 = 0
    ) {
        guard let currentNodeID = viewModel.currentAvailableNodeID else { return }

        Task { @MainActor in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }

            guard currentNodeID == viewModel.currentAvailableNodeID else { return }
            if animated && !reduceMotion {
                withAnimation(.spring(response: 0.52, dampingFraction: 0.86)) {
                    proxy.scrollTo(currentNodeID, anchor: .center)
                }
            } else {
                proxy.scrollTo(currentNodeID, anchor: .center)
            }
        }
    }
}

private struct CurrentLessonButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(Texts.LearningFlowPage.currentLesson, systemImage: "arrow.up.circle.fill")
                .font(.caption.bold())
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .foregroundStyle(.white)
                .background(LiquidGlassTheme.controlInk, in: Capsule())
                .overlay {
                    Capsule()
                        .stroke(Color.white.opacity(0.42), lineWidth: 1)
                }
                .shadow(color: LiquidGlassTheme.accent.opacity(0.28), radius: 16, x: 0, y: 8)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// Place modal course destinations above the tab container. SwiftUI can rebuild
/// a tab's presentation host while moving between the two displays.
struct LearningCoursePresentations: ViewModifier {
    @ObservedObject var viewModel: LearningFlowViewModel
    @EnvironmentObject private var appViewModel: AppViewModel
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(viewModel.activeNode != nil || viewModel.isShowingSections)
            .fullScreenCover(item: Binding(
                get: { viewModel.activeNode },
                set: { if $0 == nil { viewModel.dismissActiveNode() } }
            ), onDismiss: {
                if let id = viewModel.module?.id { viewModel.selectModule(id) }
            }) { node in
                LearningNodeFullScreenView(node: node, namespace: namespace) {
                    appViewModel.applyLearningNodeAward(node)
                }
            }
            .fullScreenCover(isPresented: $viewModel.isShowingSections) {
                LearningSectionsView(
                    sections: appViewModel.learningSections,
                    onSelect: { appViewModel.selectModule($0) },
                    transitionID: LearningFlowView.sectionsTransitionID,
                    namespace: namespace
                )
                .interactiveDismissDisabled(true)
            }
    }
}

private struct LearningNodeFullScreenView: View {
    @Environment(\.dismiss) private var dismiss

    let node: LearningNode
    let namespace: Namespace.ID
    let onComplete: () -> GamificationUpdate?

    var body: some View {
        NavigationStack {
            LearningNodeDestinationView(node: node, onComplete: onComplete)
        }
        .modifier(MayaVisitHost())
        .interactiveDismissDisabled(true)
        .navigationTransition(
            .zoom(sourceID: node.id, in: namespace)
        )
    }
}
