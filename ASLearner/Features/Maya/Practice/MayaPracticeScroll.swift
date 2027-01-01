import SwiftUI

/// One primary action stays at the bottom if the question and controls have space.
/// Landscape and accessibility sizes scroll it with the rest of the exercise.
struct PracticeScroll<Content: View, Advance: View>: View {
    var allowPin = true
    var pinOnlyWhenSplit = false
    var allowsSplit = false
    var scrollTo: PracticeKind?
    @ViewBuilder let content: () -> Content
    @ViewBuilder let advance: () -> Advance
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        GeometryReader { bounds in
            let layout = MayaPageLayout(available: bounds.size, type: size, allowsSplit: allowsSplit)
            let pin = allowPin && (!pinOnlyWhenSplit || layout.split) && bounds.size.height >= 560 && size < .xxLarge
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: bounds.size.height < 620 ? 10 : 14) {
                        content()
                        if !pin { action(layout) }
                    }
                    .frame(maxWidth: layout.width, alignment: .leading)
                    .padding(.horizontal, layout.margin)
                    .padding(.top, layout.split ? 20 : 10).padding(.bottom, 22)
                    .frame(maxWidth: .infinity)
                }
                .task(id: scrollTo) {
                    guard let scrollTo else { return }
                    await Task.yield()
                    if !Task.isCancelled { proxy.scrollTo(scrollTo, anchor: .center) }
                }
            }
            .safeAreaBar(edge: .bottom, spacing: 0) {
                if pin {
                    action(layout)
                        .frame(maxWidth: layout.width)
                        .padding(.horizontal, layout.margin)
                        .padding(.vertical, 8)
                }
            }
            .environment(\.mayaPageLayout, layout)
        }
        .buttonStyle(PracticeButtonStyle())
    }

    private func action(_ layout: MayaPageLayout) -> some View {
        advance()
            .padding(.leading, layout.rail.map { $0 + MayaPageLayout.gap } ?? 0)
    }
}

/// Reserve the same number of slots while the movie is playing. The layout decision
/// uses the whole lesson, so it cannot hint at which words were drawn for this question.
struct PracticeAnswers<Option: View>: View {
    let count: Int
    let lesson: PracticeContent.Lesson
    let words: Bool
    let unlocked: Bool
    @ViewBuilder let option: (Int) -> Option
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mayaPageLayout) private var layout

    var body: some View {
        let compact = words && count == 4 && type <= .xLarge && layout.width >= 310 &&
            lesson.signs.allSatisfy { $0.label.count <= 12 }
        if compact {
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow { cell(0); cell(1) }
                GridRow { cell(2); cell(3) }
            }
        } else {
            VStack(spacing: 9) {
                ForEach(0..<count, id: \.self) { index in cell(index) }
            }
        }
    }

    @ViewBuilder private func cell(_ index: Int) -> some View {
        if unlocked {
            option(index)
        } else {
            RoundedRectangle(cornerRadius: 17)
                .fill(LiquidGlassTheme.accent.opacity(0.10))
                .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
                .overlay { Capsule().fill(Color.practiceHint.opacity(0.18)).frame(width: 56, height: 7) }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}

struct PracticeStepHeader: View {
    let number: Int
    let total: Int
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let layout = size >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) :
                                        AnyLayout(HStackLayout(spacing: 6))
        VStack(spacing: 8) {
            layout {
                Text("Шаг \(number) из \(total)")
                    .monospacedDigit()
                    .font(.subheadline.bold())
                    .fixedSize(horizontal: false, vertical: true)
                if size < .xxLarge { Spacer() }
                PracticeNotice()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LiquidGlassProgressView(value: Double(number) / Double(max(1, total)),
                                    height: 10)
                .transaction { if reduceMotion { $0.disablesAnimations = true } }
                .accessibilityHidden(true)
        }
    }
}
