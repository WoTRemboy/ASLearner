import LearningDomain
import SwiftUI

struct ModuleHeaderCard: View {
    let module: LearningModule
    var transitionID: String?
    var namespace: Namespace.ID?
    var action: (() -> Void)?

    var body: some View {
        Group {
            if let action {
                Button(action: action) {
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                content
            }
        }
        .accessibilityAddTraits(action == nil ? [] : .isButton)
    }

    private var content: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "graduationcap.fill")
                        .accessibilityHidden(true)
                        .font(Font.title2(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(
                            LinearGradient(
                                colors: [
                                    LiquidGlassTheme.accent.opacity(0.95),
                                    LiquidGlassTheme.accent.opacity(0.62)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Color.white.opacity(0.38), lineWidth: 1)
                        }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(module.title)
                            .font(.title3.bold())
                            .foregroundStyle(LiquidGlassTheme.foreground)

                        Text(module.description)
                            .font(.subheadline)
                            .foregroundStyle(LiquidGlassTheme.mutedForeground)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay {
            ZoomTransitionSourceOverlay(id: transitionID, namespace: namespace, cornerRadius: 28)
        }
    }
}

struct ModuleProgressDock: View {
    let progress: Double
    let skippedCount: Int

    var body: some View {
        LiquidGlassCard(cornerRadius: 24, padding: 14) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text(Texts.LearningFlowPage.progress)
                    Spacer()
                    Text("\(Int(progress * 100))%")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LiquidGlassTheme.foreground)

                ModuleProgressBar(value: progress)

                if skippedCount > 0 {
                    Label(Texts.LearningFlowPage.skippedCount(skippedCount), systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(LiquidGlassTheme.foreground)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(Texts.LearningFlowPage.progress)
        .accessibilityValue(summary)
        .padding(.horizontal, 20)
    }

    private var summary: String {
        let percent = "\(Int(progress * 100))%"
        guard skippedCount > 0 else { return percent }
        return percent + ", " + Texts.LearningFlowPage.skippedCount(skippedCount)
    }
}

private struct ModuleProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LiquidGlassTheme.accent.opacity(0.22))
                    .overlay {
                        Capsule()
                            .stroke(LiquidGlassTheme.accent.opacity(0.34), lineWidth: 1)
                    }

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                LiquidGlassTheme.success,
                                LiquidGlassTheme.success.opacity(0.62)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(0, min(1, value)) * proxy.size.width)
            }
        }
        .frame(height: 10)
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: value)
    }
}

struct LearningPathLine: View {
    var body: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [
                        LiquidGlassTheme.accent.opacity(0.25),
                        Color.white.opacity(0.24),
                        LiquidGlassTheme.secondaryAccent.opacity(0.25)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: 5)
            .clipShape(Capsule())
            .glassEffect(.regular.tint(Color.white.opacity(0.10)), in: .capsule)
    }
}

enum CourseFocus: Hashable {
    case marker(String)
    case detail(String)
}

struct LearningNodeCircle: View {
    let node: LearningNode
    let isCurrent: Bool
    var isSelected = false
    let namespace: Namespace.ID
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                marker.opacity(node.status == .locked ? 0.72 : 1).accessibilityHidden(true)
                Text("\(node.order) · \(node.title)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LiquidGlassTheme.foreground)
                if node.status == .skipped {
                    Text(Texts.LearningFlowPage.skipped)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(LiquidGlassTheme.foreground)
                }
                if isCurrent {
                    Text(Texts.LearningFlowPage.nextStep)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.LabelColors.blue)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onChange(of: isCurrent && !reduceMotion, initial: true) { _, shouldPulse in
            let animation = Animation.easeInOut(duration: 1.2).repeatForever(autoreverses: true)
            withAnimation(shouldPulse ? animation : nil) { pulse = shouldPulse }
        }
        .accessibilityLabel(accessibilityDescription)
        // A completion checkmark describes progress, not the current selection.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityRemoveTraits(isSelected ? [] : .isSelected)
        .accessibilityIdentifier("course.step.\(node.order)")
    }

    private var accessibilityDescription: String {
        let state: String = switch node.status {
        case .completed: Texts.LearningFlowPage.completed
        case .locked: Texts.LearningFlowPage.locked
        case .available: Texts.LearningFlowPage.available
        case .skipped: "\(Texts.LearningFlowPage.skipped), \(Texts.LearningFlowPage.canRetry)"
        }
        let step = "\(Texts.LearningFlowPage.unit) \(node.order), \(node.type.title), \(node.title), \(state)"
        return isCurrent ? "\(step), \(Texts.LearningFlowPage.nextStep)" : step
    }

    private var marker: some View {
        ZStack {
            Circle()
                .fill(fillStyle)
                .frame(width: 74, height: 74)
                .glassEffect(glassEffect, in: .circle)
                .overlay {
                    Circle()
                        .stroke(strokeColor, lineWidth: node.status.canStart ? 2 : 1)
                }
                .shadow(color: shadowColor, radius: isCurrent ? 24 : 10, x: 0, y: 10)

            if isCurrent {
                Circle()
                    .stroke(LiquidGlassTheme.accent.opacity(0.36), lineWidth: 8)
                    .frame(width: 86, height: 86)
                    .scaleEffect(pulse ? 1.12 : 0.92)
                    .opacity(pulse ? 0.12 : 0.55)
            }

            if isSelected {
                Circle()
                    .stroke(Color.LabelColors.blue, lineWidth: 3)
                    .frame(width: 84, height: 84)
                    .shadow(color: LiquidGlassTheme.accent.opacity(0.45), radius: 16, x: 0, y: 8)
            }

            Image(systemName: symbolName)
                .font(Font.title2(.bold))
                .foregroundStyle(iconColor)
        }
        .frame(width: 96, height: 96)
        .overlay {
            ZoomTransitionSourceOverlay(id: node.id, namespace: namespace, cornerRadius: 48)
        }
    }

    private var symbolName: String {
        switch node.status {
        case .completed:
            "checkmark"
        case .locked:
            "lock.fill"
        case .skipped:
            "arrow.clockwise"
        case .available:
            GestureRepository.lessons.first { $0.id == node.id }?.accentSymbolName ?? node.type.symbolName
        }
    }

    private var fillStyle: LinearGradient {
        let colors: [Color]
        switch node.status {
        case .completed:
            colors = [LiquidGlassTheme.success, LiquidGlassTheme.success.opacity(0.58)]
        case .available, .skipped:
            colors = [LiquidGlassTheme.accent, LiquidGlassTheme.secondaryAccent.opacity(0.78)]
        case .locked:
            colors = [
                LiquidGlassTheme.accent.opacity(0.46),
                LiquidGlassTheme.secondaryAccent.opacity(0.30)
            ]
        }

        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var glassEffect: Glass {
        switch node.status {
        case .available, .skipped:
            .regular.tint(LiquidGlassTheme.accent.opacity(0.28))
        case .completed:
            .regular.tint(LiquidGlassTheme.success.opacity(0.24))
        case .locked:
            .regular.tint(LiquidGlassTheme.accent.opacity(0.16))
        }
    }

    private var strokeColor: Color {
        switch node.status {
        case .completed:
            LiquidGlassTheme.success.opacity(0.65)
        case .available, .skipped:
            Color.white.opacity(0.72)
        case .locked:
            LiquidGlassTheme.accent.opacity(0.38)
        }
    }

    private var iconColor: Color {
        node.status == .locked ? Color.SupportColors.blue : .white
    }

    private var shadowColor: Color {
        switch node.status {
        case .completed:
            LiquidGlassTheme.success.opacity(0.20)
        case .available, .skipped:
            LiquidGlassTheme.accent.opacity(0.30)
        case .locked:
            LiquidGlassTheme.accent.opacity(0.10)
        }
    }
}

struct LearningNodeDetailCard: View {
    @Environment(\.dynamicTypeSize) private var type
    let node: LearningNode
    let showsBadge: Bool
    let focus: AccessibilityFocusState<CourseFocus?>.Binding
    let onStart: () -> Void

    private var symbolName: String {
        switch node.status {
        case .completed: "checkmark.circle.fill"
        case .locked: "lock.fill"
        case .skipped: "arrow.clockwise"
        case .available: node.type.symbolName
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if showsBadge {
                Image(systemName: symbolName)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 72, height: 72)
                    .background(node.status == .completed ? LiquidGlassTheme.success : LiquidGlassTheme.accent, in: Circle())
                    .overlay {
                        Circle()
                            .stroke(Color.white.opacity(0.46), lineWidth: 5)
                    }
                    .shadow(color: LiquidGlassTheme.accent.opacity(0.24), radius: 18, x: 0, y: 10)
                    .offset(y: 24)
                    .zIndex(1)
                    .accessibilityHidden(true)
            }

            LiquidGlassCard(cornerRadius: 26, padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        let metadata = type.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                            : AnyLayout(HStackLayout(spacing: 8))
                        metadata {
                            if !showsBadge && !type.isAccessibilitySize {
                                Image(systemName: symbolName)
                                    .foregroundStyle(detailTint)
                                    .accessibilityHidden(true)
                            }
                            Text(node.type.title)
                                .font(.caption.bold())
                                .foregroundStyle(Color.SupportColors.blue)

                            Text("\(Texts.LearningFlowPage.unit) \(node.order)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(LiquidGlassTheme.mutedForeground)
                        }

                        if node.status == .skipped {
                            Text(Texts.LearningFlowPage.skipped)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(LiquidGlassTheme.foreground)
                        }

                        Text(node.title)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused(focus, equals: .detail(node.id))
                            .font(.title2.bold())
                            .foregroundStyle(LiquidGlassTheme.foreground)

                        Text(node.status == .locked ? Texts.LearningFlowPage.lockedNode : node.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(LiquidGlassTheme.mutedForeground)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if node.status.canStart {
                        Button(action: onStart) {
                            let actions = type.isAccessibilitySize
                                ? AnyLayout(VStackLayout(spacing: 4))
                                : AnyLayout(HStackLayout(spacing: 6))
                            actions {
                                Text(node.status == .available ? Texts.LearningFlowPage.start : Texts.LearningFlowPage.retry)
                                if node.status != .completed && node.xpReward > 0 {
                                    Text("+\(node.xpReward) \(Texts.LearningFlowPage.xp)")
                                }
                            }
                            .font(.headline)
                            .textCase(.uppercase)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .foregroundStyle(Color.SupportColors.blue)
                            .background(detailTint.opacity(0.16), in: RoundedRectangle(cornerRadius: 18))
                            .overlay {
                                RoundedRectangle(cornerRadius: 18)
                                    .stroke(detailTint.opacity(0.28), lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, showsBadge ? 10 : 0)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var detailTint: Color {
        switch node.status {
        case .completed:
            Color(red: 0.149, green: 0.439, blue: 0.263)
        case .available, .skipped:
            Color.LabelColors.blue
        case .locked:
            LiquidGlassTheme.foreground
        }
    }
}

private struct ZoomTransitionSourceOverlay: View {
    let id: String?
    let namespace: Namespace.ID?
    let cornerRadius: CGFloat

    @ViewBuilder
    var body: some View {
        if let id, let namespace {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.clear)
                .matchedTransitionSource(id: id, in: namespace) { source in
                    source
                        .background(Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }
                .allowsHitTesting(false)
        } else {
            EmptyView()
        }
    }
}
