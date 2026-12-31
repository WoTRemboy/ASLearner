import SwiftUI

/// Measure the current practice content after navigation and window insets.
/// Compact layouts keep the phone reading width and the same order of actions.
nonisolated struct MayaPageLayout: Equatable, Sendable {
    let split: Bool
    let width: CGFloat
    let margin: CGFloat
    let rail: CGFloat?
    let movieWidth: CGFloat?
    static let gap: CGFloat = 24

    init(available: CGSize, type: DynamicTypeSize, allowsSplit: Bool = true) {
        split = allowsSplit && available.width >= 800 && available.height >= 520 && type < .xxLarge
        margin = split ? 24 : 16
        width = min(split ? 1040 : 540, max(0, available.width - 2 * margin))
        rail = split ? min(368, max(320, width * 0.38)) : nil
        // Leave room for progress, clip selection, transport and the bottom action.
        movieWidth = rail.map { min($0, max(240, (available.height - 295) * 360 / 380)) }
    }
}

extension EnvironmentValues {
    @Entry var mayaPageLayout = MayaPageLayout(available: .zero, type: .large)
}

/// The same two sections form one vertical reading order when a column no longer fits.
struct MayaColumns<First: View, Second: View>: View {
    @Environment(\.mayaPageLayout) private var layout
    var spacing: CGFloat = 16
    @ViewBuilder let first: () -> First
    @ViewBuilder let second: () -> Second

    var body: some View {
        let columns = layout.split
            ? AnyLayout(HStackLayout(alignment: .top, spacing: MayaPageLayout.gap))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
        columns {
            VStack(alignment: .leading, spacing: spacing, content: first)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(width: layout.rail)
            VStack(alignment: .leading, spacing: spacing, content: second)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MayaPage<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    var allowsSplit = true
    let content: () -> Content

    var body: some View {
        GeometryReader { viewport in
            let layout = MayaPageLayout(available: viewport.size, type: type, allowsSplit: allowsSplit)
            ScrollView {
                content()
                    .frame(maxWidth: layout.width, alignment: .leading)
                    .padding(.horizontal, layout.margin)
                    .padding(.top, layout.split ? 20 : 10)
                    .padding(.bottom, 28)
                    .frame(maxWidth: .infinity)
            }
            .environment(\.mayaPageLayout, layout)
        }
    }
}

/// Keep one prompt, player and response tree throughout a live window resize.
/// Moving the player between conditional stacks would close its AVPlayerItem.
struct MayaExercisePanels<Prompt: View, Media: View, Response: View>: View {
    @Environment(\.mayaPageLayout) private var layout
    var spacing: CGFloat = 14
    @ViewBuilder let prompt: () -> Prompt
    @ViewBuilder let media: () -> Media
    @ViewBuilder let response: () -> Response

    var body: some View {
        let arrangement = layout.split
            ? AnyLayout(MediaBesideTask(idealWidth: layout.width, spacing: spacing))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
        arrangement {
            VStack(alignment: .leading, spacing: spacing, content: prompt)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: spacing, content: media)
                .frame(width: layout.rail)
            VStack(alignment: .leading, spacing: spacing, content: response)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Reading order stays prompt → example → choices. The video occupies the
/// leading column while the prompt and choices share the remaining width.
private struct MediaBesideTask: Layout {
    let idealWidth: CGFloat
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = min(proposal.width ?? idealWidth, idealWidth)
        let frames = measures(width: width, subviews: subviews)
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, measures(width: bounds.width, subviews: subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private func measures(width: CGFloat, subviews: Subviews) -> [CGRect] {
        let movie = subviews[1].sizeThatFits(.unspecified)
        let x = movie.width + MayaPageLayout.gap
        let panel = ProposedViewSize(width: max(0, width - x), height: nil)
        let prompt = subviews[0].sizeThatFits(panel)
        let response = subviews[2].sizeThatFits(panel)
        return [CGRect(origin: CGPoint(x: x, y: 0), size: prompt),
                CGRect(origin: .zero, size: movie),
                CGRect(origin: CGPoint(x: x, y: prompt.height + spacing), size: response)]
    }
}
