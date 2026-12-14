import LearningDomain
import SwiftUI

/// The host resolves strings, colors and artwork. The preview can be a live
/// surface or a placeholder and never exposes capture buffers to this target.
public struct PracticeView<Preview: View, Illustration: View>: View {
    @ObservedObject private var session: PracticeSession
    private let title: String
    private let instructions: String
    private let previewTitle: String
    private let statusTitle: String
    private let feedback: String
    private let acceptedTitle: String
    private let actionTitle: String
    private let isScanning: Bool
    private let isPreparing: Bool
    private let accent: Color
    private let secondaryAccent: Color
    private let warning: Color
    private let success: Color
    private let foreground: Color
    private let mutedForeground: Color
    private let toggleScanning: () -> Void
    private let preview: Preview
    private let illustration: Illustration

    public init(
        session: PracticeSession,
        title: String,
        instructions: String,
        previewTitle: String,
        statusTitle: String,
        feedback: String,
        acceptedTitle: String,
        actionTitle: String,
        isScanning: Bool,
        isPreparing: Bool,
        accent: Color,
        secondaryAccent: Color,
        warning: Color,
        success: Color,
        foreground: Color,
        mutedForeground: Color,
        toggleScanning: @escaping () -> Void,
        @ViewBuilder preview: () -> Preview,
        @ViewBuilder illustration: () -> Illustration
    ) {
        self.session = session
        self.title = title
        self.instructions = instructions
        self.previewTitle = previewTitle
        self.statusTitle = statusTitle
        self.feedback = feedback
        self.acceptedTitle = acceptedTitle
        self.actionTitle = actionTitle
        self.isScanning = isScanning
        self.isPreparing = isPreparing
        self.accent = accent
        self.secondaryAccent = secondaryAccent
        self.warning = warning
        self.success = success
        self.foreground = foreground
        self.mutedForeground = mutedForeground
        self.toggleScanning = toggleScanning
        self.preview = preview()
        self.illustration = illustration()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            panel

            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(foreground)

                illustration

                Text(instructions)
                    .font(.title3)
                    .fontWeight(.medium)
                    .lineSpacing(4)
                    .foregroundStyle(mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var panel: some View {
        VStack(spacing: 14) {
            cameraPreview

            if session.accepted != nil {
                acceptedGestureMessage
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            Button {
                toggleScanning()
            } label: {
                Label {
                    Text(actionTitle)
                        .contentTransition(.numericText())
                } icon: {
                    Image(systemName: isScanning ? "stop.circle.fill" : "viewfinder")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(.white)
            }
            .buttonStyle(.glassProminent)
            .tint(isScanning ? warning : accent)
            .disabled(isPreparing)
            .opacity(isPreparing ? 0.72 : 1)
            .animation(.spring(response: 0.34, dampingFraction: 0.82), value: actionTitle)
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: session.accepted != nil)
    }

    private var cameraPreview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.black.opacity(0.24))
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.white.opacity(0.22), lineWidth: 1)
                }

            preview
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .opacity(session.failure == nil ? 1 : 0.16)

            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 2, dash: [10, 8]))
                .padding(38)
                .allowsHitTesting(false)

            VStack {
                HStack {
                    Label(previewTitle, systemImage: "camera.metering.center.weighted")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.28), in: Capsule())
                    Spacer()
                }

                Spacer()

                VStack(spacing: 8) {
                    Label(statusTitle, systemImage: statusSymbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(statusColor)

                    Text(feedback)
                        .font(.caption.weight(.medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(14)
        }
    }

    private var acceptedGestureMessage: some View {
        Label(acceptedTitle, systemImage: "checkmark.seal.fill")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(success)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .glassEffect(.regular.tint(success.opacity(0.16)), in: .rect(cornerRadius: 18))
    }

    private var statusSymbol: String {
        switch session.observation?.evidence {
        case .detected:
            return "checkmark.seal.fill"
        case .uncertain, .unknownClass:
            return "exclamationmark.triangle.fill"
        case .noDetection:
            return "hand.raised.slash.fill"
        case .unavailable, nil:
            return "waveform"
        }
    }

    private var statusColor: Color {
        switch session.observation?.evidence {
        case .detected:
            return success
        case .uncertain, .unknownClass:
            return warning
        case .noDetection:
            return secondaryAccent
        case .unavailable, nil:
            return .white
        }
    }
}
