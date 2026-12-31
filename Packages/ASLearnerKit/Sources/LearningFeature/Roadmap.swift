import LearningDomain
import SwiftUI

public struct RoadmapPosition: PreferenceKey {
    public static let coordinateSpace = "LearningFlowScrollCoordinateSpace"
    public static let defaultValue: CGFloat? = nil

    public static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

/// The course owns ordering, placement and selection. The app supplies the artwork.
public struct LearningRoadmap<Line: View, Marker: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var model: LearningFlowViewModel
    private let line: Line
    private let marker: (LearningNode, Bool, Bool, @escaping () -> Void) -> Marker

    public init(
        model: LearningFlowViewModel, @ViewBuilder line: () -> Line,
        @ViewBuilder marker: @escaping (LearningNode, Bool, Bool, @escaping () -> Void) -> Marker
    ) {
        self.model = model
        self.line = line()
        self.marker = marker
    }

    public var body: some View {
        let current = model.currentAvailableNodeID
        ZStack {
            Color.clear.contentShape(Rectangle()).onTapGesture {
                withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.86)) {
                    model.dismissSelectedNode()
                }
            }
            if !type.isAccessibilitySize { line.padding(.vertical, 52) }
            VStack(spacing: 16) {
                ForEach(Array(model.nodes.enumerated()), id: \.element.id) { index, node in
                    row(node, isLeft: index.isMultiple(of: 2), isCurrent: node.id == current)
                }
            }
        }
    }

    private func row(_ node: LearningNode, isLeft: Bool, isCurrent: Bool) -> some View {
        let button = marker(node, isCurrent, model.detailNode?.id == node.id) {
            withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84)) {
                model.select(node)
            }
        }
        return HStack(spacing: 0) {
            if type.isAccessibilitySize {
                button.frame(maxWidth: .infinity)
            } else {
                if isLeft { button.frame(maxWidth: .infinity, alignment: .trailing) }
                else { Color.clear.frame(maxWidth: .infinity) }
                Spacer().frame(width: 42)
                if isLeft { Color.clear.frame(maxWidth: .infinity) }
                else { button.frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
        .frame(minHeight: 104)
        .id(node.id)
        .background {
            if isCurrent {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: RoadmapPosition.self,
                        value: proxy.frame(in: .named(RoadmapPosition.coordinateSpace)).minY
                    )
                }
            }
        }
    }
}
