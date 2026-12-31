import SwiftUI

struct OnboardingActionButtonsView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject var viewModel: OnboardingViewModel
    let namespace: Namespace.ID
    let action: () -> Void

    private var stacked: Bool { dynamicTypeSize >= .xxLarge }

    var body: some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        GlassEffectContainer {
            layout {
                if viewModel.showSkipButton {
                    skipPermissionButton
                }

                actionButton
            }
            .disabled(viewModel.isRequesting)
            .padding(.horizontal)
            .padding(.vertical, stacked ? 8 : 18)
        }
    }

    private var actionButton: some View {
        Button {
            viewModel.handleActionButtonTap(externalAction: action)
        } label: {
            Text(viewModel.buttonType.title)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 32)
        }
        .contentTransition(.numericText())
        .buttonStyle(.glassProminent)
        .glassEffectID(Texts.GlassEffectId.Onboarding.permission, in: namespace)
        .foregroundStyle(Color.LabelColors.white)
        .tint(Color.SupportColors.blue)
        .frame(maxWidth: .infinity)
        .animation(.easeInOut, value: viewModel.cameraAuthorizationStatus)
    }

    private var skipPermissionButton: some View {
        Button {
            viewModel.handleSkipButtonTap(externalAction: action)
        } label: {
            Text(Texts.OnboardingPage.skipPermission)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: stacked ? .infinity : 100, minHeight: 32)
        }
        .buttonStyle(.glass)
        .tint(Color.SupportColors.blue)
        .accessibilityLabel(Texts.OnboardingPage.continueWithoutCamera)
        .glassEffectID(Texts.GlassEffectId.Onboarding.skipPermission, in: namespace)
        .foregroundStyle(Color.LabelColors.white)
        .tint(Color.SupportColors.blue)
    }
}
