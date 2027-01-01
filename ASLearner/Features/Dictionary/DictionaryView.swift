import SwiftUI
import LearningDomain
import LearningProgress

/// The tab and the profile keep separate searches. The split view owns the
/// transition between list and detail, including a live resize of the window.
struct DictionaryView: View {
    enum Presentation { case pushed, browser, fromProfile }
    var presentation: Presentation = .pushed
    @EnvironmentObject private var appViewModel: AppViewModel
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var selection: GestureType?
    @State private var showingMaya = false

    var body: some View {
        let sections = GestureRepository.sections(matching: searchText, in: appViewModel.gestures, locale: locale)
        if presentation == .pushed {
            catalogue(sections)
                .searchable(text: $searchText, placement: .toolbarPrincipal, prompt: "Жест или тема")
        } else {
            NavigationSplitView {
                catalogue(sections)
                    .navigationSplitViewColumnWidth(min: 288, ideal: 340, max: 440)
                    .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always),
                                prompt: "Жест или тема")
                    .toolbar {
                        if presentation == .fromProfile {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("К профилю", systemImage: "xmark") { dismiss() }
                            }
                        }
                    }
            } detail: {
                if let selection {
                    DictionaryDetailView(id: selection)
                        .environment(\.mayaPracticeVisibility, $showingMaya)
                        .id(selection)
                } else {
                    ZStack {
                        LiquidGlassBackground()
                        if appViewModel.gestures.isEmpty {
                            ContentUnavailableView(Texts.DictionaryPage.emptyCatalogue, systemImage: "book.closed")
                        } else if sections.isEmpty {
                            ContentUnavailableView("Измените запрос", systemImage: "magnifyingglass",
                                                   description: Text("Попробуйте другое слово или тему."))
                        } else {
                            ContentUnavailableView("Выберите жест", systemImage: "book.pages",
                                                   description: Text("Откройте жест в списке, чтобы посмотреть пример."))
                        }
                    }
                }
            }
            .navigationSplitViewStyle(.balanced)
            .onChange(of: sections.flatMap { $0.signs.map(\.type) }) { _, matches in
                if let selection, !matches.contains(selection) { self.selection = nil }
            }
        }
    }

    private func catalogue(_ sections: [GestureRepository.DictionarySection]) -> some View {
        ZStack {
            LiquidGlassBackground()
            if appViewModel.gestures.isEmpty {
                ContentUnavailableView(Texts.DictionaryPage.emptyCatalogue, systemImage: "book.closed")
            } else if sections.isEmpty {
                ContentUnavailableView {
                    Label(Texts.DictionaryPage.emptySearch, systemImage: "magnifyingglass")
                } actions: {
                    Button(Texts.DictionaryPage.resetSearch) { searchText = "" }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.SupportColors.blue)
                        .controlSize(.large)
                }
            } else if presentation == .pushed {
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
                                    .foregroundStyle(LiquidGlassTheme.markerInk)
                                    .padding(.top, 10)
                                    .accessibilityAddTraits(.isHeader)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 28)
                }
            } else {
                List(selection: $selection) {
                    ForEach(sections) { section in
                        Section {
                            ForEach(section.signs) { sign in
                                NavigationLink(value: sign.type) {
                                    HStack(spacing: 12) {
                                        MayaThumbnail(clip: sign.clip)
                                        Text(sign.russianName)
                                            .font(.headline)
                                            .lineLimit(nil)
                                            .fixedSize(horizontal: false, vertical: true)
                                        if sign.type == selection {
                                            Spacer(minLength: 0)
                                            Image(systemName: "checkmark")
                                                .accessibilityHidden(true)
                                        }
                                    }
                                    .padding(.vertical, 3)
                                }
                                .accessibilityAddTraits(sign.type == selection ? .isSelected : [])
                                .accessibilityRemoveTraits(sign.type == selection ? [] : .isSelected)
                                .modifier(MayaDictionaryExposure(sign: sign))
                            }
                        } header: {
                            Text(section.id)
                                .foregroundStyle(LiquidGlassTheme.markerInk)
                                .accessibilityAddTraits(.isHeader)
                        }
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
            }
        }
        .accessibilityHidden(showingMaya)
        .navigationTitle(Texts.DictionaryPage.title)
        .navigationBarTitleDisplayMode(.large)
    }

    private func dictionaryRow(_ sign: GestureModel) -> some View {
        LiquidGlassCard(cornerRadius: 22, padding: 14) {
            HStack(spacing: 14) {
                MayaThumbnail(clip: sign.clip)
                Text(sign.russianName)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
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

struct MayaThumbnail: View {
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
    @Environment(\.dynamicTypeSize) private var type
    @EnvironmentObject private var appViewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    let id: GestureType

    var body: some View {
        if let entry = appViewModel.offlineDictionary.entry(for: id) {
            let sign = entry.gesture
            ZStack {
                LiquidGlassBackground()
                GeometryReader { bounds in
                    let layout = StudyLayout(size: bounds.size, type: type)
                    ScrollView(showsIndicators: false) {
                        LiquidGlassCard {
                            VStack(alignment: .leading, spacing: 12) {
                                if entry.assessment == .study {
                                    MayaStudyCard(sign: sign, assessmentLabel: entry.assessment.title, layout: layout)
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
                        .frame(maxWidth: layout.sideBySideExample ? StudyLayout.contentWidth : 620)
                        .padding(.horizontal, 20)
                        .padding(.top, layout.sideBySideExample ? 16 : 0)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 28)
                    }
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
