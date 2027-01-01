import SwiftUI

enum MapLayout: Hashable {
    case path, list

    func effective(for size: DynamicTypeSize) -> Self {
        size.isAccessibilitySize ? .list : self
    }
}

struct MapTopicArtwork: View {
    let index: Int
    var diameter: CGFloat = 60
    var numbered = true
    var selected = false

    private static let colors: [Color] = [
        .cyan, .orange, .pink, .purple, .yellow, .teal, .indigo, .mint, .orange, .yellow
    ]

    var body: some View {
        Image("MayaTopic\(index + 1)")
            .resizable().scaledToFit()
            .frame(width: diameter * 0.81, height: diameter * 0.81)
            .frame(width: diameter, height: diameter)
            .background(Self.colors[index].opacity(0.14), in: Circle())
            .background(.white, in: Circle())
            .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
            .overlay {
                if selected {
                    Circle().stroke(Color.practiceAccent, lineWidth: 2)
                }
            }
            .shadow(color: Color.practiceAccent.opacity(0.23), radius: 1, y: 2)
            .shadow(color: Color.practiceAccent.opacity(0.09), radius: 5, y: 3)
            .overlay(alignment: .bottomTrailing) {
                if numbered {
                    Text("\(index + 1)").font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit().foregroundStyle(.white).frame(width: 23, height: 23)
                        .background(LiquidGlassTheme.foreground, in: Circle())
                        .overlay { Circle().strokeBorder(.white, lineWidth: 2) }
                        .offset(x: 3, y: 3)
                }
            }
            .accessibilityHidden(true)
    }
}

/// Resolve the actual medallion centres after text wrapping and rotation.
private struct TopicCenters: PreferenceKey {
    static var defaultValue: [Int: Anchor<CGPoint>] { [:] }
    static func reduce(value: inout [Int: Anchor<CGPoint>], nextValue: () -> [Int: Anchor<CGPoint>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, last in last })
    }
}

struct LessonMapTopics: View {
    let topics: [LessonMapModel.Topic]
    let layout: MapLayout
    let focus: AccessibilityFocusState<MapFocus?>.Binding
    let open: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var size
    private let bends: [CGFloat] = [0, 0.52, 1, 0.45, 0, 0.5, 1, 0.62, 0.08, 0.48]

    var body: some View {
        VStack(spacing: layout == .list ? 10 : 15) {
            ForEach(topics) { topic in
                Button { open(topic.id) } label: {
                    row(topic)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(topic))
                .accessibilityHint("Открыть урок")
                .accessibilityIdentifier("map.lesson.\(topic.id)")
                .accessibilityFocused(focus, equals: .lesson(topic.id))
                .id(MapFocus.lesson(topic.id))
            }
        }
        .scrollTargetLayout()
        .backgroundPreferenceValue(TopicCenters.self) { centers in
            if layout == .path {
                GeometryReader { proxy in
                    let locations = topics.compactMap { topic in centers[topic.id].map { proxy[$0] } }
                    let path = connector(locations)
                    path.stroke(Color.practiceAccent.opacity(0.14), lineWidth: 10)
                    path.stroke(Color.practiceAccent.opacity(0.52),
                                style: .init(lineWidth: 2, lineCap: .round, dash: [3, 6]))
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder private func row(_ topic: LessonMapModel.Topic) -> some View {
        if layout == .path {
            HStack(spacing: 13) {
                MapTopicArtwork(index: topic.id, selected: topic.suggested)
                    .anchorPreference(key: TopicCenters.self, value: .center) { [topic.id: $0] }
                summary(topic)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(minHeight: 72)
                    .practiceSurface(radius: 21)
                    .overlay { border(topic) }
            }
            .padding(.leading, bends[topic.id] * (size >= .xLarge ? 18 : 44))
        } else {
            HStack(spacing: 12) {
                if !size.isAccessibilitySize {
                    MapTopicArtwork(index: topic.id, diameter: 44)
                }
                summary(topic)
            }
            .padding(13)
            .frame(minHeight: 64)
            .practiceSurface(radius: 21)
            .overlay { border(topic) }
        }
    }

    private func summary(_ topic: LessonMapModel.Topic) -> some View {
        HStack(spacing: 7) {
            VStack(alignment: .leading, spacing: 5) {
                if size.isAccessibilitySize {
                    Text("Урок \(topic.id + 1)").font(.subheadline.bold()).foregroundStyle(Color.practiceAccent)
                }
                Text(topic.title).font(.headline)
                if let count = topic.count {
                    HStack(spacing: 5) {
                        if !size.isAccessibilitySize {
                            ZStack {
                                Circle().stroke(Color.practiceHint.opacity(0.28), lineWidth: 2)
                                Circle().trim(from: 0, to: CGFloat(count) / 5)
                                    .stroke(Color.mayaTeal, lineWidth: 2).rotationEffect(.degrees(-90))
                            }.frame(width: 12, height: 12)
                        }
                        Text("В работе · \(count) из 5")
                    }.foregroundStyle(count == 0 ? Color.practiceHint : .mayaTeal)
                } else {
                    Text("5 жестов").foregroundStyle(Color.practiceHint)
                }
                if topic.review {
                    Label("К повторению", systemImage: "arrow.triangle.2.circlepath")
                        .foregroundStyle(Color.mayaAmber)
                } else if topic.suggested {
                    Label("Совет Майи", systemImage: "sparkles")
                        .foregroundStyle(Color.practiceAccent)
                }
            }
            .font(.footnote.weight(.semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            if !size.isAccessibilitySize {
                Image(systemName: "chevron.forward").font(.footnote.bold())
                    .foregroundStyle(Color.practiceAccent)
            }
        }
    }

    @ViewBuilder private func border(_ topic: LessonMapModel.Topic) -> some View {
        if topic.suggested {
            RoundedRectangle(cornerRadius: 21).strokeBorder(Color.practiceAccent, lineWidth: 2)
        }
    }

    private func label(_ topic: LessonMapModel.Topic) -> String {
        let base = "Урок \(topic.id + 1) из 10. \(topic.title). "
        let count = topic.count.map { "В работе \($0) из 5." } ?? "5 жестов."
        let note = topic.review ? " К повторению." : topic.suggested ? " Совет Майи." : ""
        return base + count + note
    }

    private func connector(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for (a, b) in zip(points, points.dropFirst()) {
            let y = (a.y + b.y) / 2
            path.addCurve(to: b, control1: CGPoint(x: a.x, y: y), control2: CGPoint(x: b.x, y: y))
        }
        return path
    }
}
