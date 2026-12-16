import SwiftUI
import LearningDomain
import LearningProgress

struct DictionaryView: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @Environment(\.locale) private var locale
    @State private var searchText = ""

    var body: some View {
        let dictionary = appViewModel.offlineDictionary
        let results = dictionary.results(for: searchText, locale: locale)
        ZStack {
            LiquidGlassBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    if results.isEmpty {
                        emptyState(hasEntries: !dictionary.entries.isEmpty)
                            .padding(.top, 60)
                            .transition(.blurReplace.combined(with: .opacity))
                    } else {
                        ForEach(results) { entry in
                            NavigationLink {
                                DictionaryDetailView(id: entry.id)
                            } label: {
                                dictionaryRow(entry.gesture)
                                    .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 20)
                            .transition(
                                .asymmetric(
                                    insertion: .move(edge: .bottom).combined(with: .opacity),
                                    removal: .scale(scale: 0.96).combined(with: .opacity)
                                )
                            )
                        }
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 28)
                .animation(.spring(response: 0.36, dampingFraction: 0.86), value: results.map(\.id))
            }
        }
        .navigationTitle(Texts.DictionaryPage.title)
        .navigationBarTitleDisplayMode(.large)
        .toolbarRole(.navigationStack)
        .searchable(
            text: $searchText,
            placement: .toolbarPrincipal,
            prompt: Texts.DictionaryPage.search
        )
    }

    private func emptyState(hasEntries: Bool) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48, weight: .semibold))
                .foregroundStyle(LiquidGlassTheme.mutedForeground)

            Text(hasEntries ? Texts.DictionaryPage.emptySearch : Texts.DictionaryPage.emptyCatalogue)
                .font(Font.largeTitle3(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(LiquidGlassTheme.foreground)
            if hasEntries {
                Button(Texts.DictionaryPage.resetSearch) { searchText = "" }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
    }

    private func dictionaryRow(_ gesture: GestureModel) -> some View {
        LiquidGlassCard(cornerRadius: 22, padding: 14) {
            HStack(spacing: 14) {
                GestureGalleryIcon(
                    gesture: gesture,
                    isUnlocked: isGestureRecognized(gesture),
                    tint: gestureTint(for: gesture),
                    size: 52
                )
                .frame(width: 52)

                VStack(alignment: .leading, spacing: 4) {
                    Text(gesture.englishName)
                        .font(.headline)
                        .foregroundStyle(LiquidGlassTheme.foreground)
                    Text(gesture.englishName == gesture.russianName ? gesture.category :
                        Texts.DictionaryPage.rowSubtitle(name: gesture.russianName, category: gesture.category))
                        .font(.caption)
                        .foregroundStyle(LiquidGlassTheme.mutedForeground)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .foregroundStyle(LiquidGlassTheme.mutedForeground)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func isGestureRecognized(_ gesture: GestureModel) -> Bool {
        appViewModel.progress.recognizedGestures.contains(gesture.type)
    }

    private func gestureTint(for gesture: GestureModel) -> Color {
        let index = appViewModel.gestures.firstIndex { $0.id == gesture.id } ?? 0
        return LiquidGlassGalleryPalette.tint(for: index)
    }
}

struct DictionaryDetailView: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isShowingPractice = false
    let id: GestureType

    var body: some View {
        if let entry = appViewModel.offlineDictionary.entry(for: id) {
            detail(entry)
        } else {
            ContentUnavailableView {
                Label(Texts.DictionaryPage.unavailable, systemImage: "book.closed")
            } actions: {
                Button(Texts.DictionaryPage.returnToDictionary) { dismiss() }
            }
        }
    }

    private func detail(_ entry: OfflineDictionary.Entry) -> some View {
        let gesture = entry.gesture
        return ZStack {
            LiquidGlassBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    LiquidGlassCard {
                        VStack(alignment: .leading, spacing: 18) {
                            if entry.hasDiagram {
                                GestureSchemeImageView(gesture: gesture.type, widthRatio: 0.46, maxSide: 190)
                                    .padding(.vertical, 8)
                            } else {
                                Label(Texts.DictionaryPage.noDiagram, systemImage: "photo")
                                    .foregroundStyle(LiquidGlassTheme.mutedForeground)
                            }

                            detailRow(title: Texts.DictionaryPage.meaning, value: gesture.russianName)

                            detailRow(title: Texts.DictionaryPage.category, value: gesture.category)
                            detailRow(title: Texts.DictionaryPage.difficulty, value: gesture.difficulty.rawValue)
                            detailRow(title: Texts.DictionaryPage.howToPerform, value: gesture.executionDescription)
                            detailRow(title: Texts.DictionaryPage.assessment, value: entry.assessment.title)
                        }
                    }
                    .padding(.horizontal, 20)

                    if entry.assessment != .rehearsal {
                        LiquidGlassButton(
                            title: Texts.DictionaryPage.practiceGesture,
                            systemImage: "camera.viewfinder",
                            tint: Color.SupportColors.blue
                        ) {
                            isShowingPractice = true
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .padding(.bottom, 28)
            }
        }
        .navigationTitle(gesture.englishName)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $isShowingPractice) {
            if entry.assessment != .rehearsal {
                DictionaryGesturePracticeSheet(gesture: gesture)
            }
        }
    }

    private func detailRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption.bold())
                .foregroundStyle(Color.LabelColors.blue)
            Text(value)
                .font(.body)
                .foregroundStyle(LiquidGlassTheme.foreground)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct DictionaryGesturePracticeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appViewModel: AppViewModel

    let gesture: GestureModel

    @State private var credit = DictionaryPracticeCredit()
    @State private var cameraStopRequest = 0
    @State private var isWaitingForCameraStop = false

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassBackground()

                ScrollView(showsIndicators: false) {
                    LiveGestureCameraPanel(
                        gesture: gesture,
                        title: Texts.DictionaryPage.practiceTitle(gesture.englishName),
                        recognition: appViewModel.container.makeRecognition(gesture.type, origin: .dictionary),
                        stopRequest: cameraStopRequest
                    ) { outcome in
                        handleRecognitionAccepted(outcome)
                    } onStopCompleted: {
                        isWaitingForCameraStop = false
                        dismiss()
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
                .scrollBounceBehavior(.basedOnSize, axes: [.vertical])
            }
            .navigationTitle(gesture.englishName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        closeAfterCameraStops()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .disabled(isWaitingForCameraStop)
                    .accessibilityLabel(Texts.LearningFlowPage.close)
                }
            }
            .interactiveDismissDisabled(true)
        }
    }

    private func handleRecognitionAccepted(_ result: PracticeResult) {
        guard !isWaitingForCameraStop else { return }
        credit.apply(result, for: gesture.type, to: appViewModel)
    }

    private func closeAfterCameraStops() {
        guard !isWaitingForCameraStop else { return }
        isWaitingForCameraStop = true
        cameraStopRequest += 1
    }
}

/// One sheet can earn standalone credit once and cannot advance a course step.
@MainActor
struct DictionaryPracticeCredit {
    private var didAward = false

    mutating func apply(_ result: PracticeResult, for target: GestureType, to model: AppViewModel) {
        guard !didAward, result.attempt.origin == .dictionary, result.attempt.target == target,
              case .assessed(.accepted, _) = result.outcome else { return }
        didAward = model.applyGestureAward(for: target, lessonID: nil, attemptID: result.attempt.id) != nil
    }
}
