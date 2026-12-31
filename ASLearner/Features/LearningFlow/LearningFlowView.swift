import LearningDomain
import LearningFeature
import SwiftUI

struct LearningFlowView: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var viewModel: LearningFlowViewModel
    @Namespace private var namespace
    @State private var shouldShowCurrentLessonButton = false

    @State private var mayaVisit: MayaHostVisit?
    @State private var returningFromMaya = false
    @AccessibilityFocusState private var mayaFocused: Bool
    @Environment(\.scenePhase) private var phase

    private let sectionsTransitionID = "learning-sections"

    var body: some View {
        ScrollViewReader { proxy in
            ZStack {
                LiquidGlassBackground()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                            viewModel.dismissSelectedNode()
                        }
                    }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        LearningRoadmap(model: viewModel) {
                            LearningPathLine()
                        } marker: { node, current, selected, select in
                            LearningNodeCircle(
                                node: node, isCurrent: current, isSelected: selected,
                                namespace: namespace, action: select
                            )
                        }
                        .id(viewModel.module?.id)
                        .padding(.horizontal, 10)
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                    .background {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                                    viewModel.dismissSelectedNode()
                                }
                            }
                    }
                }
                .coordinateSpace(name: RoadmapPosition.coordinateSpace)
                .scrollBounceBehavior(.basedOnSize, axes: [.vertical])
                .onPreferenceChange(RoadmapPosition.self) { minY in
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                        shouldShowCurrentLessonButton = (minY ?? 120) < -80
                    }
                }
            }
            .navigationTitle(Texts.LearningFlowPage.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let host = appViewModel.mayaHost, viewModel === appViewModel.learningFlow,
                   viewModel.module?.id == IntroductoryCourse.module.id {
                    ToolbarItem(placement: .topBarTrailing) {
                        MayaRoadmapMenu(host: host, flow: viewModel) { target in
                            guard phase == .active, mayaVisit == nil,
                                  let item = appViewModel.roadmapVisit(target) else { return }
                            returningFromMaya = true
                            mayaVisit = item
                        }
                        .accessibilityFocused($mayaFocused)
                    }
                }
            }
            .fullScreenCover(item: $mayaVisit, onDismiss: {
                mayaFocused = true
                returningFromMaya = false
            }) { item in
                MayaPracticeCover(visit: item)
            }
            .safeAreaInset(edge: .top) {
                if let module = viewModel.module {
                    Group {
                        if appViewModel.learningSections.count > 1 {
                            ModuleHeaderCard(module: module, transitionID: sectionsTransitionID, namespace: namespace) {
                                viewModel.showSections()
                            }
                        } else {
                            ModuleHeaderCard(module: module)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if let detail = viewModel.detailNode {
                        LearningNodeDetailCard(node: detail) {
                            viewModel.startSelectedNodeAfterDetailDismissal()
                        }
                        .background(.clear)
                        .onAppear { markVisibleDetail() }
                        .onChange(of: detail.id) { markVisibleDetail() }
                        .onChange(of: phase) { markVisibleDetail() }
                    }

                    if shouldShowCurrentLessonButton {
                        CurrentLessonButton {
                            scrollToCurrentNode(using: proxy)
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    if viewModel.module != nil {
                        ModuleProgressDock(progress: viewModel.moduleProgress, skippedCount: viewModel.skippedCount)
                    }
                }
                .padding(.bottom, 8)
            }
            .onAppear {
                guard !returningFromMaya else { return }
                scrollToCurrentNode(using: proxy, animated: false, delay: 180_000_000)
            }
            .onChange(of: viewModel.module?.id) {
                shouldShowCurrentLessonButton = false
                scrollToCurrentNode(using: proxy, animated: false, delay: 180_000_000)
            }
            .onChange(of: viewModel.currentAvailableNodeID) {
                scrollToCurrentNode(using: proxy, delay: 260_000_000)
            }
            .fullScreenCover(item: Binding(
                get: { viewModel.activeNode },
                set: { if $0 == nil { viewModel.dismissActiveNode() } }
            ), onDismiss: {
                if let id = viewModel.module?.id { viewModel.selectModule(id) }
                scrollToCurrentNode(using: proxy, delay: 220_000_000)
            }) { node in
                LearningNodeFullScreenView(node: node, namespace: namespace) {
                    appViewModel.applyLearningNodeAward(node)
                }
            }
            .fullScreenCover(isPresented: $viewModel.isShowingSections) {
                LearningSectionsView(
                    sections: appViewModel.learningSections,
                    onSelect: { appViewModel.selectModule($0) },
                    transitionID: sectionsTransitionID,
                    namespace: namespace
                )
                .interactiveDismissDisabled(true)
            }
        }
    }

    private func markVisibleDetail() {
        guard phase == .active, mayaVisit == nil,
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
                .font(Font.caption(.bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .foregroundStyle(.white)
                .background(LiquidGlassTheme.accent, in: Capsule())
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

private struct LearningNodeFullScreenView: View {
    @Environment(\.dismiss) private var dismiss

    let node: LearningNode
    let namespace: Namespace.ID
    let onComplete: () -> GamificationUpdate?

    var body: some View {
        NavigationStack {
            LearningNodeDestinationView(node: node, onComplete: onComplete)
        }
        .interactiveDismissDisabled(true)
        .navigationTransition(
            .zoom(sourceID: node.id, in: namespace)
        )
    }
}
