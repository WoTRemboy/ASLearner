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
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Text(Texts.ProfilePage.levelTitle(appViewModel.progress.level))
                                .foregroundStyle(LiquidGlassTheme.foreground)
                            Text(Texts.ProfilePage.inlineXP(appViewModel.progress.xp))
                                .foregroundStyle(LiquidGlassTheme.mutedForeground)
                        }
                        .font(Font.title())
                    }
                    Spacer()
                    Text(Texts.ProfilePage.progressPercent(appViewModel.progress.levelProgress))
                        .font(Font.largeTitle3(.bold))
                        .foregroundStyle(LiquidGlassTheme.accent)
                }

                LiquidGlassProgressView(value: appViewModel.progress.levelProgress)

                Text(Texts.ProfilePage.nextLevelXP(appViewModel.progress.nextLevelXP))
                    .font(Font.caption())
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
                        .font(Font.largeTitle3(.semibold))
                        .foregroundStyle(LiquidGlassTheme.foreground)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(Font.largeTitle3(.bold))
                        .foregroundStyle(LiquidGlassTheme.mutedForeground)
                }

                if case .prototype = appViewModel.container.dictionarySource {
                    Label("\(appViewModel.gestures.count) жестов с Майей", systemImage: "book.closed.fill")
                        .foregroundStyle(LiquidGlassTheme.accent)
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
                            .font(Font.largeTitle3(.semibold))
                            .foregroundStyle(LiquidGlassTheme.foreground)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(Font.largeTitle3(.bold))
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
        .buttonStyle(.plain)
    }

    private var completedLearningStepCount: Int {
        appViewModel.completedLearningStepCount
    }

}

private struct ProfileStatTile: View {
    let title: String
    let value: String
    let systemImage: String
    var tint: Color = LiquidGlassTheme.accent

    var body: some View {
        LiquidGlassCard(cornerRadius: 22, padding: 14) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .center, spacing: 6) {
                    Image(systemName: systemImage)
                        .font(Font.largeTitle3(.semibold))
                        .foregroundStyle(tint)
                        .frame(width: 34, height: 34)
                        .background(tint.opacity(0.15), in: Circle())

                    Text(title)
                        .font(Font.caption())
                        .foregroundStyle(LiquidGlassTheme.mutedForeground)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(2)
                        .minimumScaleFactor(0.76)
                }
                Spacer(minLength: 6)

                Text(value)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(LiquidGlassTheme.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .center)
        }
    }
}
