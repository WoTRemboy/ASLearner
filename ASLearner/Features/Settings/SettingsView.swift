import SwiftUI

struct SettingsView: View {
    @AppStorage(CameraLandmarks.preference) private var showLandmarks = false

    var body: some View {
        ZStack {
            LiquidGlassBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    settingsSection(
                        title: Texts.SettingsPage.learning,
                        rows: [
                            .init(title: Texts.SettingsPage.dailyGoal, value: Texts.SettingsPage.dailyGoalValue, systemImage: "target"),
                            .init(title: Texts.SettingsPage.reminders, value: Texts.SettingsPage.remindersValue, systemImage: "bell.badge.fill")
                        ]
                    )

                    settingsSection(
                        title: Texts.SettingsPage.recognition,
                        rows: [
                            .init(title: Texts.SettingsPage.cameraMode, value: Texts.SettingsPage.cameraModeValue, systemImage: "camera.viewfinder")
                        ],
                        showsLandmarkToggle: true
                    )

                    settingsSection(
                        title: Texts.SettingsPage.about,
                        rows: [
                            .init(title: Texts.SettingsPage.appVersion, value: Texts.SettingsPage.appVersionValue, systemImage: "info.circle.fill")
                        ]
                    )
                }
                .frame(maxWidth: StudyLayout.readingWidth)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle(Texts.SettingsPage.title)
        .navigationBarTitleDisplayMode(.large)
    }

    private func settingsSection(title: String, rows: [SettingsRow.Model], showsLandmarkToggle: Bool = false) -> some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(LiquidGlassTheme.foreground)

                ForEach(rows) { row in
                    SettingsRow(model: row)
                        .accessibilityElement(children: .combine)

                    if row.id != rows.last?.id || showsLandmarkToggle {
                        Divider()
                            .overlay(Color.white.opacity(0.14))
                    }
                }

                if showsLandmarkToggle {
                    Toggle(isOn: $showLandmarks) {
                        SettingsRow(model: .init(title: Texts.SettingsPage.landmarkTitle,
                                                 value: Texts.SettingsPage.landmarkHint,
                                                 systemImage: "hand.raised.fingers.spread"))
                    }
                    .tint(LiquidGlassTheme.controlInk)
                    .accessibilityLabel(Texts.SettingsPage.landmarkTitle)
                    .accessibilityHint(Texts.SettingsPage.landmarkHint)
                }
            }
        }
    }
}

private struct SettingsRow: View {
    struct Model: Identifiable {
        let id = UUID()
        let title: String
        let value: String
        let systemImage: String
    }

    @Environment(\.dynamicTypeSize) private var type
    let model: Model

    var body: some View {
        HStack(spacing: 12) {
            if !type.isAccessibilitySize {
                Image(systemName: model.systemImage)
                    .accessibilityHidden(true)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(LiquidGlassTheme.controlInk)
                    .frame(minWidth: 38, minHeight: 38)
                    .background(LiquidGlassTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(model.title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(LiquidGlassTheme.foreground)
                Text(model.value)
                    .fixedSize(horizontal: false, vertical: true)
                    .font(.subheadline)
                    .foregroundStyle(LiquidGlassTheme.mutedForeground)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
