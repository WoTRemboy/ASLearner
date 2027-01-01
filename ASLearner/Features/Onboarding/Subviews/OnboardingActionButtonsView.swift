import SwiftUI

struct OnboardingActionButtonsView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject var viewModel: OnboardingViewModel
    let action: () -> Void

    private var stacked: Bool { dynamicTypeSize >= .xxLarge }

    var body: some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        // A morphing glass group can leave the primary action covering the new deferral button.
        Group {
            layout {
                if viewModel.showSkipButton {
                    skipPermissionButton
                }

                actionButton
            }
            .transaction { $0.animation = nil }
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
        .id(viewModel.isLastPage)
        .buttonStyle(.glassProminent)
        .foregroundStyle(Color.LabelColors.white)
        .tint(Color.SupportColors.blue)
        .frame(maxWidth: .infinity)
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
        .accessibilityLabel(Texts.OnboardingPage.continueWithoutCamera)
        .accessibilityInputLabels([Texts.OnboardingPage.skipPermission, Texts.OnboardingPage.continueWithoutCamera])
        .foregroundStyle(Color.LabelColors.primary)
    }
}
