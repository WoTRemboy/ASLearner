import SwiftUI

/// A fixed drawing space keeps the facets aligned at both receipt and card sizes.
struct LevelStar: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            context.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            context.scaleBy(x: side / 100, y: side / 100)
            let shine = Color(red: 1, green: 0.97, blue: 0.74)
            let gold = Color(red: 1, green: 0.79, blue: 0.23)
            let amber = Color(red: 0.97, green: 0.49, blue: 0.05)
            let rim = CGRect(x: 6, y: 4, width: 88, height: 88)
            context.fill(Path(ellipseIn: rim.offsetBy(dx: 0, dy: 4)), with: .color(amber))
            context.fill(Path(ellipseIn: rim), with: .linearGradient(
                Gradient(colors: [shine, gold, shine, amber, gold]),
                startPoint: CGPoint(x: 20, y: 8), endPoint: CGPoint(x: 80, y: 90)))
            context.fill(Path(ellipseIn: rim.insetBy(dx: 7, dy: 7)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.27, green: 0.13, blue: 0.52), .practiceAccent]),
                startPoint: CGPoint(x: 50, y: 10), endPoint: CGPoint(x: 50, y: 84)))
            let center = CGPoint(x: 50, y: 50)
            let vertices = (0..<10).map { i in
                let a = CGFloat(i) * .pi / 5 - .pi / 2
                let r: CGFloat = i.isMultiple(of: 2) ? 32 : 16
                return CGPoint(x: center.x + r * cos(a), y: center.y + r * sin(a))
            }
            var star = Path()
            star.addLines(vertices)
            star.closeSubpath()
            context.fill(star, with: .color(gold))
            let facets = [gold, shine, gold, amber, gold, amber, gold, amber, gold, shine]
            for i in vertices.indices {
                var face = Path()
                face.addLines([center, vertices[i], vertices[(i + 1) % vertices.count]])
                context.fill(face, with: .color(facets[i]))
            }
            context.stroke(star, with: .color(shine), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            for (x, y, r) in [(85.0, 17.0, 11.0), (12.0, 73.0, 7.0)] {
                let glint = Path { path in
                    path.move(to: CGPoint(x: x, y: y - r))
                    path.addQuadCurve(to: CGPoint(x: x + r, y: y), control: CGPoint(x: x, y: y))
                    path.addQuadCurve(to: CGPoint(x: x, y: y + r), control: CGPoint(x: x, y: y))
                    path.addQuadCurve(to: CGPoint(x: x - r, y: y), control: CGPoint(x: x, y: y))
                    path.addQuadCurve(to: CGPoint(x: x, y: y - r), control: CGPoint(x: x, y: y))
                }
                context.fill(glint, with: .color(.white))
            }
        }.accessibilityHidden(true)
    }
}

struct LevelCard: View {
    let total: Int
    let finished: Int?
    let compact: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var progress: Int { total % XPRules.levelStep }

    private var meter: some View {
        GeometryReader { track in
            Capsule().fill(LiquidGlassTheme.accent.opacity(0.20))
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.mayaTeal)
                        .frame(width: track.size.width * CGFloat(progress) / CGFloat(XPRules.levelStep))
                }
        }.frame(height: 10).accessibilityHidden(true)
    }

    var body: some View {
        let level = XPRules.level(total)
        let side: CGFloat = compact ? 62 : 86
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                          : AnyLayout(HStackLayout(spacing: 14))
        let shape = RoundedRectangle(cornerRadius: 22)
        VStack(alignment: .leading, spacing: 12) {
            if compact {
                HStack {
                    Text("Опыт и задания").font(.title3.bold())
                    Spacer()
                    Image(systemName: "chevron.right").font(.headline).accessibilityHidden(true)
                }
            }
            layout {
                LevelStar().frame(width: side, height: side)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Уровень \(level)").font(compact ? .title3.bold() : .title2.bold())
                    Text("\(total) XP").font(.headline).foregroundStyle(Color.mayaAmber)
                    if compact { meter.padding(.top, 3) }
                }
            }
            if compact {
                if let finished {
                    Text("Задания недели · \(finished) из 3").font(.subheadline.bold())
                } else {
                    Text("Проверьте дату устройства").font(.subheadline.bold())
                }
            } else {
                Text("На уровне · \(progress) из \(XPRules.levelStep) XP").font(.subheadline)
                meter
                Text("До уровня \(level + 1) · \(XPRules.levelStep - progress) XP").font(.headline)
            }
        }
        .monospacedDigit().multilineTextAlignment(.leading)
        .practiceCard(padding: 18)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}
