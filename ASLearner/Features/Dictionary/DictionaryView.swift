import SwiftUI
import LearningDomain
import LearningProgress

struct DictionaryView: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @Environment(\.locale) private var locale
    @State private var searchText = ""

    var body: some View {
        let sections = GestureRepository.sections(matching: searchText, in: appViewModel.gestures, locale: locale)
        ZStack {
            LiquidGlassBackground()
            if appViewModel.gestures.isEmpty {
                ContentUnavailableView(Texts.DictionaryPage.emptyCatalogue, systemImage: "book.closed")
            } else if sections.isEmpty {
                ContentUnavailableView {
                    Label(Texts.DictionaryPage.emptySearch, systemImage: "magnifyingglass")
                } actions: {
                    Button(Texts.DictionaryPage.resetSearch) { searchText = "" }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(sections) { section in
                            Section {
                                ForEach(section.signs) { sign in
                                    NavigationLink {
                                        DictionaryDetailView(id: sign.type)
                                    } label: {
                                        dictionaryRow(sign)
                                    }
                                    .buttonStyle(.plain)
                                    .modifier(MayaDictionaryExposure(sign: sign))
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
                    Image(systemName: "book.closed").foregroundStyle(.secondary)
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
    @EnvironmentObject private var appViewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    let id: GestureType

    var body: some View {
        if let entry = appViewModel.offlineDictionary.entry(for: id) {
            let sign = entry.gesture
            ZStack {
                LiquidGlassBackground()
                ScrollView(showsIndicators: false) {
                    LiquidGlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            if entry.assessment == .study {
                                MayaStudyCard(sign: sign, assessmentLabel: entry.assessment.title)
                            } else {
                                Text("\(sign.category) · \(sign.difficulty.rawValue) уровень")
                                    .font(.subheadline.weight(.semibold))
                                Label(Texts.DictionaryPage.noMedia, systemImage: "photo")
                                    .foregroundStyle(.secondary)
                                Text(sign.executionDescription)
                                Text(entry.assessment.title).font(.callout.weight(.medium))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle(sign.russianName)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView {
                Label(Texts.DictionaryPage.unavailable, systemImage: "book.closed")
            } actions: {
                Button(Texts.DictionaryPage.returnToDictionary) { dismiss() }
            }
        }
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
