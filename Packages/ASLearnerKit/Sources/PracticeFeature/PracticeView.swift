import LearningDomain
import SwiftUI

/// Geometry changes move the two existing children. They never replace the
/// lesson reference, playback state or preview with a second copy.
struct PracticePanels: Layout {
    let accessible: Bool
    let referenceFirstWhenStacked: Bool

    static let gap: CGFloat = 24
    static let maxPanelWidth: CGFloat = 460

    func isWide(_ width: CGFloat) -> Bool {
        !accessible && width >= 720
    }

    func panelWidth(for width: CGFloat) -> CGFloat {
        isWide(width) ? min(Self.maxPanelWidth, (width - Self.gap) / 2) : min(560, width)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? max(0, $0) : nil } ?? Self.maxPanelWidth
        let item = ProposedViewSize(width: panelWidth(for: width), height: nil)
        let camera = subviews[0].sizeThatFits(item)
        let reference = subviews[1].sizeThatFits(item)
        let height = isWide(width) ? max(camera.height, reference.height) : camera.height + 16 + reference.height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = panelWidth(for: bounds.width)
        let item = ProposedViewSize(width: width, height: nil)
        if isWide(bounds.width) {
            subviews[0].place(at: CGPoint(x: bounds.midX - Self.gap / 2, y: bounds.minY),
                              anchor: .topTrailing, proposal: item)
            subviews[1].place(at: CGPoint(x: bounds.midX + Self.gap / 2, y: bounds.minY),
                              anchor: .topLeading, proposal: item)
        } else {
            let first = referenceFirstWhenStacked ? 1 : 0
            let nextY = bounds.minY + subviews[first].sizeThatFits(item).height + 16
            subviews[first].place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: item)
            subviews[1 - first].place(at: CGPoint(x: bounds.midX, y: nextY), anchor: .top, proposal: item)
        }
    }
}

private extension EnvironmentValues {
    @Entry var practiceCameraHeight: CGFloat = .infinity
}

/// Keeps the complete 4:3 preview inside the area left by the live Stop
/// control. Text may scroll independently of the preview's aspect ratio.
public struct PracticePreview<Content: View>: View {
    @Environment(\.practiceCameraHeight) private var height
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        Color.black
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay { content }
            .clipShape(.rect(cornerRadius: 22))
            .frame(maxWidth: min(PracticePanels.maxPanelWidth, height * 4 / 3))
            .frame(maxWidth: .infinity)
    }
}

/// An adaptive self-comparison or graded practice screen. The caller owns its
/// session and actions. Only the two content panes scroll, never the Stop action.
public struct PracticeWorkspace<Camera: View, Reference: View, Controls: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    private let active: Bool
    private let referenceFirstWhenStacked: Bool
    private let camera: (Bool) -> Camera
    private let reference: (Bool) -> Reference
    private let controls: Controls
    private enum Anchor { case camera }

    public init(
        active: Bool,
        referenceFirstWhenStacked: Bool,
        @ViewBuilder camera: @escaping (_ sideBySide: Bool) -> Camera,
        @ViewBuilder reference: @escaping (_ sideBySide: Bool) -> Reference,
        @ViewBuilder controls: () -> Controls
    ) {
        self.active = active
        self.referenceFirstWhenStacked = referenceFirstWhenStacked
        self.camera = camera
        self.reference = reference
        self.controls = controls()
    }

    public var body: some View {
        let panels = PracticePanels(accessible: typeSize.isAccessibilitySize,
                                    referenceFirstWhenStacked: referenceFirstWhenStacked && !active)
        VStack(spacing: 0) {
            GeometryReader { viewport in
                let sideBySide = panels.isWide(viewport.size.width - 40)
                ScrollViewReader { reader in
                    ScrollView {
                        panels {
                            VStack { camera(sideBySide) }
                                .environment(\.practiceCameraHeight, active ? max(0, viewport.size.height - 24) : .infinity)
                                .frame(maxWidth: .infinity)
                                .id(Anchor.camera)
                            VStack { reference(sideBySide) }
                                .frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .frame(minHeight: sideBySide ? viewport.size.height : nil)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: active) { _, started in
                        if started { reader.scrollTo(Anchor.camera, anchor: .top) }
                    }
                    .onChange(of: sideBySide) {
                        if active { reader.scrollTo(Anchor.camera, anchor: .top) }
                    }
                }
            }

            controls
                .frame(maxWidth: 460)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .layoutPriority(1)
        }
    }
}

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
    private let actionSymbol: String?
    private let allowsAction: Bool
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
        actionSymbol: String? = nil,
        allowsAction: Bool = true,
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
        self.actionSymbol = actionSymbol
        self.allowsAction = allowsAction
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
        PracticeWorkspace(active: isScanning || isPreparing, referenceFirstWhenStacked: true) { _ in
            cameraPanel
        } reference: { _ in
            VStack(alignment: .leading, spacing: 12) {
                Text(title)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(foreground)
                    .accessibilityAddTraits(.isHeader)
                illustration
                Text(instructions)
                    .font(.title3.weight(.medium))
                    .lineSpacing(4)
                    .foregroundStyle(mutedForeground)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        } controls: {
            if allowsAction {
                Button(action: toggleScanning) {
                    Label(actionTitle, systemImage: actionSymbol ?? (isScanning || isPreparing ? "stop.circle.fill" : "viewfinder"))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(.white)
                }
                .buttonStyle(.glassProminent)
                .tint(isScanning || isPreparing ? warning : accent)
            }
        }
    }

    private var cameraPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            PracticePreview {
                if isScanning {
                    preview
                } else if isPreparing {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "video.slash")
                        .font(.largeTitle)
                        .foregroundStyle(.white)
                }
            }
            .accessibilityHidden(true)

            Label(previewTitle, systemImage: "camera.metering.center.weighted")
                .font(.headline)
                .foregroundStyle(foreground)

            if isScanning {
                Label {
                    Text(statusTitle)
                } icon: {
                    Image(systemName: statusSymbol).foregroundStyle(statusColor)
                }
                .font(.subheadline.weight(.semibold))
            }

            if !isPreparing {
                Text(feedback)
                    .font(.body)
                    .foregroundStyle(foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if session.accepted != nil {
                acceptedGestureMessage
            }
        }
    }

    private var acceptedGestureMessage: some View {
        Label(acceptedTitle, systemImage: "checkmark.seal.fill")
            .font(.body.weight(.semibold))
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
            return foreground
        }
    }
}
