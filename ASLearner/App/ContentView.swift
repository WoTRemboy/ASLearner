//
//  ContentView.swift
//  ASLearner
//
//  Created by Roman Tverdokhleb on 16/12/2025.
//

import LearningFeature
import SwiftUI

struct ContentView: View {
    @StateObject private var appViewModel = AppViewModel()

    var body: some View {
        Group {
            if appViewModel.needsRecovery {
                ContentUnavailableView {
                    Label("Не удалось открыть прогресс", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Сохранённые данные не изменены. Попробуйте открыть их ещё раз.")
                } actions: {
                    Button("Повторить", action: appViewModel.retryLoadingProgress)
                }
            } else if appViewModel.hasCompletedOnboarding {
                AppTabView()
                    .modifier(ProgressSaveAlert())
            } else {
                OnboardingView()
                    .modifier(ProgressSaveAlert(retry: appViewModel.completeOnboarding))
            }
        }
        .environmentObject(appViewModel)
    }
}

/// Present on the active sheet so a sheet never obscures the failure.
struct ProgressSaveAlert: ViewModifier {
    @EnvironmentObject private var app: AppViewModel
    @Environment(\.dismiss) private var dismiss
    var retry: (() -> Void)? = nil
    var allowsExit = false

    func body(content: Content) -> some View {
        let visible = Binding(
            get: { app.storageFailure != nil && !app.needsRecovery &&
                (allowsExit || app.learningFlow.activeNode == nil) },
            set: { if !$0 { app.clearSaveError() } }
        )
        content.alert("Не удалось сохранить прогресс", isPresented: visible) {
            if let retry {
                Button("Повторить") {
                    Task { @MainActor in retry() }
                }
            }
            if allowsExit {
                Button("Выйти без сохранения", role: .destructive) { dismiss() }
            }
            Button("Остаться", role: .cancel) {}
        } message: {
            Text("Предыдущие результаты сохранены. Проверьте свободное место на устройстве и повторите попытку.")
        }
    }
}

#Preview {
    ContentView()
}
