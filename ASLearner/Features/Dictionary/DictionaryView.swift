import SwiftUI
import LearningDomain
import LearningProgress

struct DictionaryView: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @State private var searchText = ""

    var body: some View {
        let sections = GestureRepository.sections(matching: searchText, in: appViewModel.gestures)
        ZStack {
            LiquidGlassBackground()
            if sections.isEmpty {
                ContentUnavailableView.search(text: searchText)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(sections) { section in
                            Section {
                                ForEach(section.signs) { sign in
                                    NavigationLink {
                                        DictionaryDetailView(gesture: sign)
                                    } label: {
                                        dictionaryRow(sign)
                                    }
                                    .buttonStyle(.plain)
                                }
                            } header: {
                                Label(section.id, systemImage: section.icon)
                                    .font(.title3.bold())
                                    .padding(.top, 10)
                                    .accessibilityAddTraits(.isHeader)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 28)
                }
            }
        }
        .navigationTitle(Texts.DictionaryPage.title)
        .navigationBarTitleDisplayMode(.large)
        .toolbarRole(.navigationStack)
        .searchable(text: $searchText, placement: .toolbarPrincipal, prompt: "Жест или тема")
    }

    private func dictionaryRow(_ sign: GestureModel) -> some View {
        LiquidGlassCard(cornerRadius: 22, padding: 14) {
            HStack(spacing: 14) {
                MayaThumbnail(clip: sign.clip)
                Text(sign.russianName)
                    .font(.headline)
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
    }
}

private struct MayaThumbnail: View {
    let clip: String?
    @State private var poster: CGImage?

    var body: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(Color(red: 1, green: 0.976, blue: 0.941))
            .frame(width: 56, height: 56)
            .overlay {
                if let poster {
                    Image(decorative: poster, scale: 3)
                        .resizable()
                        .scaledToFill()
                        .offset(y: 2.4)
                        .scaleEffect(1.25)
                } else {
                    Image(systemName: "play.fill").foregroundStyle(.secondary)
                }
            }
            .clipShape(.rect(cornerRadius: 14))
            .accessibilityHidden(true)
            .task(id: clip) {
                poster = nil
                guard let clip, let url = Bundle.main.url(forResource: clip, withExtension: "gif") else { return }
                let image = await MayaAnimation.thumbnail(url: url)
                if !Task.isCancelled { poster = image }
            }
    }
}

struct DictionaryDetailView: View {
    let gesture: GestureModel

    var body: some View {
        ZStack {
            LiquidGlassBackground()
            ScrollView(showsIndicators: false) {
                LiquidGlassCard {
                    MayaStudyCard(sign: gesture)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle(gesture.russianName)
        .navigationBarTitleDisplayMode(.inline)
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
