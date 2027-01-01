import SwiftUI
import LearningProgress

struct ProfileView: View {
    @EnvironmentObject private var appViewModel: AppViewModel

    @State private var showsDictionary = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ZStack {
            LiquidGlassBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    profileHeader
                        .padding(.horizontal, 20)

                    overviewGrid
                        .padding(.horizontal, 20)

                    if let host = appViewModel.mayaHost {
                        MayaProfileEntry(host: host)
                            .padding(.horizontal, 20)
                    }

                    dictionaryLink
                        .padding(.horizontal, 20)

                    achievementGallery
                        .padding(.horizontal, 20)
                }
                .frame(maxWidth: StudyLayout.readingWidth)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 28)
            }
        }
        .accessibilityHidden(showsDictionary)
        .navigationTitle(Texts.ProfilePage.title)
        .navigationBarTitleDisplayMode(.large)
        .fullScreenCover(isPresented: $showsDictionary) {
            DictionaryView(presentation: .fromProfile)
                .modifier(MayaVisitHost())
                .tint(Color.SupportColors.blue)
        }
    }

    private var profileHeader: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 16) {
                let level = Texts.ProfilePage.levelTitle(appViewModel.progress.level)
                let percent = Texts.ProfilePage.progressPercent(appViewModel.progress.levelProgress)
                let layout = type >= .xxLarge
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    Text(level).font(.title2.bold())
                    Text("\(appViewModel.progress.xp) XP")
                        .font(.headline)
                        .foregroundStyle(LiquidGlassTheme.mutedForeground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(percent)
                        .font(.title2.bold())
                        .foregroundStyle(Color.SupportColors.blue)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(level + Texts.ProfilePage.inlineXP(appViewModel.progress.xp))
                .accessibilityValue("Прогресс уровня \(percent)")

                LiquidGlassProgressView(value: appViewModel.progress.levelProgress)
                    .accessibilityHidden(true)

                Text(Texts.ProfilePage.nextLevelXP(appViewModel.progress.nextLevelXP))
                    .font(.subheadline)
                    .foregroundStyle(LiquidGlassTheme.mutedForeground)
            }
        }
    }

    private var overviewGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: type.isAccessibilitySize ? 1 : 2)
        return LazyVGrid(columns: columns, spacing: 14) {
            ProfileStatTile(title: Texts.Stats.streak, value: "\(appViewModel.progress.streak)", systemImage: "flame.fill", tint: LiquidGlassTheme.secondaryAccent)
            ProfileStatTile(title: Texts.Stats.lessons, value: "\(completedLearningStepCount)", systemImage: "play.fill")
        }
    }

    @ViewBuilder private var dictionaryLink: some View {
        if StudyLayout.splitDictionary {
            Button { showsDictionary = true } label: { dictionaryCard }
                .buttonStyle(.plain)
        } else {
            NavigationLink { DictionaryView() } label: { dictionaryCard }
                .buttonStyle(.plain)
        }
    }

    private var dictionaryCard: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(Texts.DictionaryPage.title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(LiquidGlassTheme.foreground)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.headline).accessibilityHidden(true)
                        .foregroundStyle(LiquidGlassTheme.mutedForeground)
                }

                if case .prototype = appViewModel.container.dictionarySource {
                    Label("\(appViewModel.gestures.count) жестов с Майей", systemImage: "book.closed.fill")
                        .foregroundStyle(Color.SupportColors.blue)
                    Text("Повторяйте жесты из любого урока в удобном темпе.")
                        .foregroundStyle(LiquidGlassTheme.mutedForeground)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Label("Доступно жестов: \(appViewModel.gestures.count)", systemImage: "book.closed.fill")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var achievementGallery: some View {
        NavigationLink {
            AchievementsView()
        } label: {
            LiquidGlassCard {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(Texts.ProfilePage.latestAchievements)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(LiquidGlassTheme.foreground)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.headline).accessibilityHidden(true)
                            .foregroundStyle(LiquidGlassTheme.mutedForeground)
                    }

                    HStack(spacing: 10) {
                        ForEach(Array(appViewModel.achievements.prefix(4).enumerated()), id: \.element.id) { index, achievement in
                            AchievementGalleryIcon(
                                achievement: achievement,
                                tint: LiquidGlassGalleryPalette.tint(for: index),
                                showsNewBadge: true,
                                showsLockOverlay: true
                            )
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .accessibilityLabel(Texts.ProfilePage.viewAchievements)
        .buttonStyle(.plain)
    }

    private var completedLearningStepCount: Int {
        appViewModel.completedLearningStepCount
    }

}

private struct ProfileStatTile: View {
    @Environment(\.dynamicTypeSize) private var type
    let title: String
    let value: String
    let systemImage: String
    var tint: Color = LiquidGlassTheme.accent

    var body: some View {
        LiquidGlassCard(cornerRadius: 22, padding: 14) {
            let layout = type >= .xxLarge
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 10))
            layout {
                VStack(alignment: .center, spacing: 6) {
                    Image(systemName: systemImage)
                        .font(Font.largeTitle3(.semibold))
                        .foregroundStyle(tint)
                        .frame(width: 34, height: 34)
                        .background(tint.opacity(0.15), in: Circle())

                    Text(title)
                        .font(.caption)
                        .foregroundStyle(LiquidGlassTheme.mutedForeground)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if type < .xxLarge { Spacer(minLength: 4) }

                Text(value)
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(LiquidGlassTheme.foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .center)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}
