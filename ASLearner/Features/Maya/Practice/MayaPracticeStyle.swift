import SwiftUI

extension Color {
    static let practiceHint = Color(red: 0.25, green: 0.26, blue: 0.34)
    static let practiceAccent = Color.LabelColors.blue
    static let mayaTeal = LiquidGlassTheme.progressInk
    static let mayaAmber = Color(red: 0.58, green: 0.27, blue: 0.04)
}

/// Only the top level of the practice hub can offer shortcuts to other sections.
struct MayaHubActions {
    let atEntry: Bool
    let mapReturn: MayaHubPath.MapTrigger?
    let settings: () -> Void
    let lessons: () -> Void
}

extension EnvironmentValues {
    @Entry var mayaHubActions: MayaHubActions? = nil
    @Entry var mayaHubCovered = false
}

/// Keep the invoking row or toolbar action reachable after returning from a map visit.
struct PracticeMapTrigger: ViewModifier {
    let target: MayaHubPath.MapTrigger
    @Environment(\.mayaHubActions) private var hub
    @AccessibilityFocusState private var focus: Bool

    func body(content: Content) -> some View {
        content
            .id(target)
            .accessibilityFocused($focus)
            .task {
                guard hub?.mapReturn == target else { return }
                await Task.yield()
                if !Task.isCancelled { focus = true }
            }
    }
}

/// When a compact navigation title would truncate, put the full heading in the scrollable page.
struct PracticeHeading: View {
    let title: String
    @Environment(\.dynamicTypeSize) private var size
    @AccessibilityFocusState private var heading: Bool

    private let focusOnAppear: Bool

    init(_ title: String, focusOnAppear: Bool = true) {
        self.title = title
        self.focusOnAppear = focusOnAppear
    }

    static func inContent(_ title: String, _ size: DynamicTypeSize) -> Bool {
        size >= .xxLarge || title.count > 23
    }

    var body: some View {
        if Self.inContent(title, size) {
            Text(title).font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($heading)
                .task { if focusOnAppear { heading = true } }
        }
    }
}

private struct PracticeNavigationBar: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    let title: String
    let back: String
    let id: String
    let root: Bool
    let close: Bool
    let canLeave: Bool
    let action: () -> Void
    @Environment(\.mayaHubActions) private var hub
    @Environment(\.mayaHubCovered) private var covered

    func body(content: Content) -> some View {
        content
            .background { LiquidGlassBackground() }
            .navigationTitle(PracticeHeading.inContent(title, size) ? "Майя" : title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(root && !covered ? .automatic : .hidden, for: .tabBar)
            .toolbar {
                if canLeave {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: action) {
                            Image(systemName: close || (root && hub?.atEntry == true) ? "xmark" : "chevron.backward")
                        }
                        .accessibilityLabel(back)
                        .accessibilityIdentifier(id)
                    }
                }
                if root, !covered, let hub {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button(action: hub.lessons) {
                                Label("Карта уроков", systemImage: "map")
                            }
                            .accessibilityIdentifier("maya.map")
                            Button(action: hub.settings) {
                                Label("Память практики", systemImage: "clock.arrow.circlepath")
                            }
                            .accessibilityIdentifier("maya.preferences")
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .accessibilityLabel("Ещё")
                        .accessibilityIdentifier("maya.more")
                        .modifier(PracticeMapTrigger(target: .more))
                    }
                }
            }
    }
}

extension View {
    /// Keep the exit action owned by the current round, including its confirmation and retry states.
    func practiceBar(_ title: String, back: String, id: String, root: Bool = false,
                     close: Bool = false, canLeave: Bool = true, action: @escaping () -> Void) -> some View {
        modifier(PracticeNavigationBar(title: title, back: back, id: id, root: root,
                                       close: close, canLeave: canLeave, action: action))
    }

    func practiceCard(padding: CGFloat = 16, radius: CGFloat = 22) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .modifier(PracticeSurface(radius: radius))
    }

    func practiceSurface(radius: CGFloat = 22) -> some View {
        modifier(PracticeSurface(radius: radius))
    }
}

/// Reading surfaces stay still and legible as native controls float above the scroll view.
private struct PracticeSurface: ViewModifier {
    let radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(opaque ? .white : .white.opacity(0.86), in: shape)
            .overlay {
                shape.strokeBorder(contrast == .increased ? Color.practiceHint : .white, lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: Color.practiceAccent.opacity(opaque ? 0 : 0.08), radius: 12, y: 5)
    }
}

/// The primary action uses the system material. Answers use a steady surface behind the text.
struct PracticeButtonStyle: PrimitiveButtonStyle {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var primary = false

    func makeBody(configuration: Configuration) -> some View {
        if primary && enabled {
            if opaque {
                button(configuration).buttonStyle(.borderedProminent).tint(Color.practiceAccent)
            } else {
                button(configuration).buttonStyle(.glassProminent).tint(Color.practiceAccent)
            }
        } else {
            Button(configuration).buttonStyle(PracticeOptionStyle(primary: primary))
        }
    }

    private func button(_ configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label
                .foregroundStyle(.white)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 28)
        }
        .controlSize(.large)
        .buttonBorderShape(type.isAccessibilitySize ? .roundedRectangle(radius: 22) : .capsule)
    }
}

private struct PracticeOptionStyle: ButtonStyle {
    let primary: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: primary ? 32 : 17, style: .continuous)
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: primary ? 56 : 48)
            .foregroundStyle(enabled ? Color.practiceAccent : .practiceHint)
            .background {
                shape.fill(.white)
                    .shadow(color: Color.practiceAccent.opacity(enabled ? 0.15 : 0), radius: 0,
                            y: configuration.isPressed ? 0 : 2)
            }
            .overlay {
                shape.strokeBorder(Color.practiceAccent.opacity(contrast == .increased ? 0.7 : 0.18))
            }
            .contentShape(shape)
            .offset(y: !reduceMotion && configuration.isPressed ? 2 : 0)
            .opacity(enabled && configuration.isPressed ? 0.8 : 1)
    }
}

/// A horizontal pan can end on a button in a vertical scroll view. Keep the action
/// inset from the edges and never discard the only copy of an unsaved answer on touch-up.
/// Confirm in the round. Presenting a second modal over the course card can
/// rebuild its presenter and discard the pending answer before the decision.
struct PracticeDiscardButton: View {
    var identifier = "practice.abandon"
    let leave: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var confirming = false
    @AccessibilityFocusState private var focus: Bool

    var body: some View {
        if confirming {
            VStack(spacing: 12) {
                Text("Выйти без сохранения?")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Результат этого занятия будет потерян. Прежние записи останутся без изменений.")
                    .font(.subheadline)
                Button("Остаться") { confirming = false }
                    .buttonStyle(PracticeButtonStyle())
                    .accessibilityFocused($focus)
                    .accessibilityHint("Отменить выход и вернуться к сохранению")
                    .task { focus = true }
                Button("Выйти", role: .destructive) {
                    if phase == .active && confirming { leave() }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("practice.confirmDiscard")
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAction(.escape) { confirming = false }
        } else {
            Button("Выйти без сохранения", role: .destructive) {
                if phase == .active { confirming = true }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(identifier)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
        }
    }
}

struct PracticeNotice: View {
    var text = "Черновик · Без оценки"
    var body: some View {
        Label(text, systemImage: "info.circle")
            .font(.footnote.weight(.semibold))
            .padding(.vertical, 1)
            .foregroundStyle(Color.practiceHint)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct PracticeLink: View {
    let icon: String
    let title: String
    let detail: String
    var color = Color.practiceAccent
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        Button(action: open) {
            HStack(spacing: 11) {
                if !size.isAccessibilitySize {
                    PracticeIcon(symbol: icon, color: color, size: 42)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(Color.practiceHint).padding(.vertical, 1)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.subheadline.bold()).foregroundStyle(color)
                    .accessibilityHidden(true)
            }
            .padding(13)
            .frame(minHeight: 60)
            .practiceSurface(radius: 20)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }.buttonStyle(.plain)
    }
}

struct PracticeIcon: View {
    let symbol: String
    var color = Color.practiceAccent
    var size: CGFloat = 46

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: size * 0.34))
            .accessibilityHidden(true)
    }
}
